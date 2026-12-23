import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:maplibre_gl/maplibre_gl.dart';
import '../models/route_models.dart';
import '../utils/formatters.dart';
import 'toll_lookup_service.dart';
import 'traffic_service.dart';

class ValhallaService {
  static const String valhallaUrl = String.fromEnvironment(
    'VALHALLA_URL',
    defaultValue: 'http://127.0.0.1:8002',
  );

  static const int requestTimeoutSeconds = int.fromEnvironment(
    'VALHALLA_TIMEOUT_SEC',
    defaultValue: 20,
  );

  static const String userAgent = 'JomJalan/1.0';

  static Uri _routeUri() {
    final cleaned = valhallaUrl
        .trim()
        .replaceAll(RegExp(r'^\[|\]$'), '')
        .replaceAll(RegExp(r'/+$'), '');
    final endpoint = cleaned.endsWith('/route') ? cleaned : '$cleaned/route';
    return Uri.parse(endpoint);
  }

  static Future<dynamic> _fetch({
    required MyPlace origin,
    required MyPlace destination,
    required bool avoidTolls,
    int alternates = 0,
  }) async {
    final uri = _routeUri();
    final body = {
      'locations': [
        {'lat': origin.coords.latitude, 'lon': origin.coords.longitude},
        {'lat': destination.coords.latitude, 'lon': destination.coords.longitude},
      ],
      'costing': 'auto',
      'costing_options': {
        'auto': {
          'use_tolls': avoidTolls ? 0.0 : 1.0,
          'country_crossing_cost': 0.0,
          'country_crossing_penalty': 0.0,
        },
      },
      'directions_options': {'units': 'kilometers'},
      if (alternates > 0) 'alternates': alternates,
    };

    try {
      final response = await http
          .post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'User-Agent': userAgent,
        },
        body: jsonEncode(body),
      )
          .timeout(Duration(seconds: requestTimeoutSeconds));
      if (response.statusCode != 200) {
        debugPrint(
          '❌ Valhalla ${response.statusCode} (avoidTolls=$avoidTolls): ${response.body}',
        );
        return null;
      }
      return jsonDecode(response.body);
    } catch (e) {
      debugPrint(
        '❌ Valhalla request failed ($uri, avoidTolls=$avoidTolls): $e',
      );
      return null;
    }
  }

  static RouteOption? _parseTrip(
      Map<String, dynamic> trip, {
        required MyPlace origin,
        required MyPlace destination,
        required String label,
        required bool isTollFree,
        required List<TrafficIncident> incidents,
      }) {
    final summary = trip['summary'] as Map<String, dynamic>?;
    final legs = trip['legs'] as List<dynamic>?;
    if (summary == null || legs == null || legs.isEmpty) {
      return null;
    }

    final leg = legs[0] as Map<String, dynamic>;
    final shape = leg['shape'] as String?;
    if (shape == null || shape.isEmpty) {
      return null;
    }

    final double distanceKm = (summary['length'] as num).toDouble();
    final int durationMin = ((summary['time'] as num).toDouble() / 60.0).round();
    final List<dynamic> maneuvers =
        (leg['maneuvers'] as List<dynamic>?) ?? const [];
    final List<LatLng> points = decodePolyline6(shape);
    final List<MapPoint> routePoints =
    points.map((point) => MapPoint(point.latitude, point.longitude)).toList();

    final bool hasTollFlag = (summary['has_toll'] == true);
    final bool effectivelyTollFree = isTollFree || !hasTollFlag;

    final double fallbackTollRm = estimateTollRm(
      origin,
      destination,
      distanceKm,
      effectivelyTollFree,
    );
    final int fallbackPlazaCount = estimateTollPlazaCount(
      maneuvers,
      isTollFree: effectivelyTollFree,
      distanceKm: distanceKm,
    );

    final TollLookupResult lookup = TollLookupService.matchRoute(
      origin: origin,
      destination: destination,
      points: routePoints,
      isTollFree: effectivelyTollFree,
      fallbackRm: fallbackTollRm,
      fallbackCount: fallbackPlazaCount,
    );

    return RouteOption(
      label: label,
      distanceKm: distanceKm,
      durationMin: durationMin,
      tollRm: lookup.tollRm,
      tollPlazaCount: lookup.plazaCount,
      isTollEstimate: !lookup.isExact,
      points: routePoints,
      maneuvers: maneuvers,
      isTollFree: effectivelyTollFree,
      trafficSegments: TrafficService.buildSegmentsForRoute(
        points: points,
        incidents: incidents,
        useHeuristicFallback: false,
        isTollFree: effectivelyTollFree,
      ),
    );
  }

  static Future<List<RouteOption>> calculateRoutes({
    required MyPlace origin,
    required MyPlace destination,
  }) async {
    await TollLookupService.ensureLoaded();

    final fetchFutures = Future.wait([
      _fetch(
        origin: origin,
        destination: destination,
        avoidTolls: false,
        alternates: 2,
      ),
      _fetch(
        origin: origin,
        destination: destination,
        avoidTolls: true,
        alternates: 0,
      ),
    ]);
    final incidentsFuture = TrafficService.fetchLiveIncidents();

    final results = await fetchFutures;
    final incidents = await incidentsFuture;

    final List<RouteOption> collected = [];
    final highwayData = results[0] as Map<String, dynamic>?;
    final tollFreeData = results[1] as Map<String, dynamic>?;

    if (highwayData != null && highwayData['trip'] != null) {
      final primary = _parseTrip(
        highwayData['trip'] as Map<String, dynamic>,
        origin: origin,
        destination: destination,
        label: 'Highway (Fastest)',
        isTollFree: false,
        incidents: incidents,
      );
      if (primary != null) {
        collected.add(primary);
      }

      final alts = highwayData['alternates'] as List<dynamic>? ?? [];
      for (var i = 0; i < alts.length; i++) {
        final altTrip = alts[i]['trip'] as Map<String, dynamic>?;
        if (altTrip != null) {
          final opt = _parseTrip(
            altTrip,
            origin: origin,
            destination: destination,
            label: 'Alt Highway ${i + 1}',
            isTollFree: false,
            incidents: incidents,
          );
          if (opt != null) {
            final scaledToll = opt.isTollEstimate && opt.tollRm > 0
                ? double.parse(
              (opt.tollRm * (0.9 + (i * 0.18))).toStringAsFixed(2),
            )
                : opt.tollRm;
            collected.add(
              RouteOption(
                label: opt.label,
                distanceKm: opt.distanceKm,
                durationMin: opt.durationMin,
                tollRm: scaledToll,
                tollPlazaCount: opt.tollPlazaCount,
                isTollEstimate: opt.isTollEstimate,
                points: opt.points,
                maneuvers: opt.maneuvers,
                isTollFree: opt.isTollFree,
                trafficSegments: opt.trafficSegments,
              ),
            );
          }
        }
      }
    }

    if (tollFreeData != null && tollFreeData['trip'] != null) {
      final noTollOpt = _parseTrip(
        tollFreeData['trip'] as Map<String, dynamic>,
        origin: origin,
        destination: destination,
        label: 'No Toll (Federal Rd)',
        isTollFree: true,
        incidents: incidents,
      );
      if (noTollOpt != null) {
        final isDuplicate = collected.any(
              (r) =>
          (r.distanceKm - noTollOpt.distanceKm).abs() < 0.8 &&
              (r.durationMin - noTollOpt.durationMin).abs() <= 2 &&
              r.isTollFree,
        );
        if (!isDuplicate) {
          collected.add(noTollOpt);
        }
      }
    }

    if (collected.isEmpty) {
      throw Exception('No routes returned from Valhalla.');
    }
    return collected;
  }

  static List<LatLng> decodePolyline6(String encoded) {
    final List<LatLng> points = [];
    int index = 0;
    int lat = 0;
    int lng = 0;

    while (index < encoded.length) {
      int b;
      int shift = 0;
      int result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      final int dlat =
      (result & 1) != 0 ? -((result >> 1) + 1) : (result >> 1);
      lat += dlat;

      shift = 0;
      result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      final int dlng =
      (result & 1) != 0 ? -((result >> 1) + 1) : (result >> 1);
      lng += dlng;

      points.add(LatLng(lat / 1e6, lng / 1e6));
    }
    return points;
  }
}