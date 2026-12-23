import 'dart:async';
import 'package:magiclane_maps_flutter/magiclane_maps_flutter.dart' as ml;
import '../models/route_models.dart';
import '../utils/formatters.dart';
import 'traffic_service.dart';

class MagicLaneRoutingService {
  static const String _token = String.fromEnvironment('MAGICLANE_TOKEN');
  static bool _sdkInitialized = false;

  static Future<void> ensureInitialized() async {
    if (_sdkInitialized) return;
    if (_token.isEmpty) {
      throw StateError(
        'Missing MAGICLANE_TOKEN (--dart-define=MAGICLANE_TOKEN=...)',
      );
    }
    await ml.GemKit.initialize(appAuthorization: _token);
    _sdkInitialized = true;
  }

  static Future<List<RouteOption>> calculateRoutes({
    required MyPlace origin,
    required MyPlace destination,
  }) async {
    await ensureInitialized();

    final start = ml.Landmark()
      ..name = origin.name
      ..coordinates = ml.Coordinates(
        latitude: origin.coords.latitude,
        longitude: origin.coords.longitude,
      );
    final end = ml.Landmark()
      ..name = destination.name
      ..coordinates = ml.Coordinates(
        latitude: destination.coords.latitude,
        longitude: destination.coords.longitude,
      );

    final prefs = ml.RoutePreferences();
    // Keep traffic call best-effort so offline routing isn't blocked.
    try {
      await TrafficService.fetchLiveIncidents();
    } catch (_) {}

    final completer = Completer<List<RouteOption>>();

    ml.RoutingService.calculateRoute(
      [start, end],
      prefs,
      (err, routes) {
        if (completer.isCompleted) return;
        if (err != ml.GemError.success || routes.isEmpty) {
          completer.completeError(
            Exception('Magic Lane routing failed: $err'),
          );
          return;
        }

        final mapped = <RouteOption>[];
        for (var i = 0; i < routes.length; i++) {
          final r = routes[i];
          final timeDist = r.getTimeDistance();
          final double distanceKm = (timeDist.totalDistanceM) / 1000.0;
          final int durationMin = (timeDist.totalTimeS / 60.0).round();

          final dynamic rDyn = r;
          bool isTollFree = true;
          try {
            final tollSections = rDyn.tollSections;
            if (tollSections is Iterable) {
              isTollFree = tollSections.isEmpty;
            }
          } catch (_) {}

          final List<MapPoint> pts = <MapPoint>[];
          try {
            final coords = rDyn.coordinates;
            if (coords is Iterable) {
              for (final c in coords) {
                pts.add(
                  MapPoint(
                    (c.latitude as num).toDouble(),
                    (c.longitude as num).toDouble(),
                  ),
                );
              }
            }
          } catch (_) {}

          mapped.add(
            RouteOption(
              label: i == 0 ? 'Recommended' : 'Alt Route $i',
              distanceKm: distanceKm,
              durationMin: durationMin,
              tollRm: estimateTollRm(origin, destination, distanceKm, isTollFree),
              points: pts,
              maneuvers: const [],
              isTollFree: isTollFree,
              trafficSegments: const [],
            ),
          );
        }

        completer.complete(mapped);
      },
    );

    return completer.future;
  }
}