
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import '../models/route_models.dart';

class TollLookupResult {
  final double tollRm;
  final int plazaCount;
  final bool isExact;

  const TollLookupResult({
    required this.tollRm,
    required this.plazaCount,
    required this.isExact,
  });
}

class _OpenPlaza {
  final String name;
  final double lat;
  final double lon;
  final double fare;

  const _OpenPlaza({
    required this.name,
    required this.lat,
    required this.lon,
    required this.fare,
  });
}

class _ClosedPair {
  final List<String> keywords;
  final double fare;
  final int plazas;

  const _ClosedPair({
    required this.keywords,
    required this.fare,
    required this.plazas,
  });
}

class TollLookupService {
  static bool _loaded = false;
  static String version = 'unloaded';
  static final List<_OpenPlaza> _openPlazas = [];
  static final List<_ClosedPair> _closedPairs = [];

  static Future<void> ensureLoaded({
    String assetPath = 'assets/data/my_tolls.json',
  }) async {
    if (_loaded) return;
    try {
      final raw = await rootBundle.loadString(assetPath);
      final data = jsonDecode(raw) as Map<String, dynamic>;
      version = data['version']?.toString() ?? 'unknown';

      _openPlazas.clear();
      for (final item in (data['open_plazas'] as List? ?? const [])) {
        if (item is! Map<String, dynamic>) continue;
        _openPlazas.add(
          _OpenPlaza(
            name: item['name']?.toString() ?? '',
            lat: (item['lat'] as num).toDouble(),
            lon: (item['lon'] as num).toDouble(),
            fare: (item['fare'] as num).toDouble(),
          ),
        );
      }

      _closedPairs.clear();
      for (final item in (data['closed_pairs'] as List? ?? const [])) {
        if (item is! Map<String, dynamic>) continue;
        final from = (item['from']?.toString() ?? '').toLowerCase().trim();
        final to = (item['to']?.toString() ?? '').toLowerCase().trim();
        if (from.isEmpty || to.isEmpty) continue;
        _closedPairs.add(
          _ClosedPair(
            keywords: [from, to],
            fare: (item['fare'] as num).toDouble(),
            plazas: (item['plazas'] as num?)?.toInt() ?? 2,
          ),
        );
      }
      _loaded = true;
    } catch (_) {
      // Leave _loaded = false so fallback stays active.
    }
  }

  static TollLookupResult matchRoute({
    required MyPlace origin,
    required MyPlace destination,
    required List<MapPoint> points,
    required bool isTollFree,
    required double fallbackRm,
    required int fallbackCount,
  }) {
    if (isTollFree) {
      return const TollLookupResult(tollRm: 0.0, plazaCount: 0, isExact: true);
    }

    if (!_loaded) {
      return TollLookupResult(
        tollRm: fallbackRm,
        plazaCount: fallbackCount,
        isExact: false,
      );
    }

    final fromText = '${origin.name} ${origin.subtitle}'.toLowerCase();
    final toText = '${destination.name} ${destination.subtitle}'.toLowerCase();

    // 1. Check closed-system corridor pairs (bidirectional match).
    for (final pair in _closedPairs) {
      final a = pair.keywords[0];
      final b = pair.keywords[1];
      final forward = fromText.contains(a) && toText.contains(b);
      final reverse = fromText.contains(b) && toText.contains(a);
      if (forward || reverse) {
        return TollLookupResult(
          tollRm: pair.fare,
          plazaCount: pair.plazas,
          isExact: true,
        );
      }
    }

    // 2. Snap open plazas along the polyline (within 350 m).
    if (_openPlazas.isNotEmpty && points.isNotEmpty) {
      const double snapRadiusMeters = 350.0;
      double openFare = 0.0;
      int matchedOpen = 0;

      for (final plaza in _openPlazas) {
        final hit = points.any(
              (pt) =>
          Geolocator.distanceBetween(
            pt.latitude,
            pt.longitude,
            plaza.lat,
            plaza.lon,
          ) <=
              snapRadiusMeters,
        );
        if (hit) {
          matchedOpen++;
          openFare += plaza.fare;
        }
      }

      if (matchedOpen > 0) {
        return TollLookupResult(
          tollRm: double.parse(openFare.toStringAsFixed(2)),
          plazaCount: matchedOpen,
          isExact: true,
        );
      }
    }

    // 3. Fallback to heuristic.
    return TollLookupResult(
      tollRm: fallbackRm,
      plazaCount: fallbackCount,
      isExact: false,
    );
  }
}