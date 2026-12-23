import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:maplibre_gl/maplibre_gl.dart';
import '../models/route_models.dart';

class TrafficIncident {
  final LatLng coords;
  final TrafficLevel level;
  final double radiusMeters;
  final String? summary;

  const TrafficIncident({
    required this.coords,
    required this.level,
    this.radiusMeters = 1500,
    this.summary,
  });
}

class TrafficService {
  // Point this to your LLM Trafik / Supabase / Cloudflare Worker JSON proxy
  // returning a list of incidents: [{"lat": 1.5, "lon": 103.7, "severity": "heavy", "radius_m": 2000}]
  static const String? liveFeedUrl = null;

  static List<TrafficIncident>? _cachedIncidents;
  static DateTime? _cacheTimestamp;
  static const Duration _cacheTtl = Duration(minutes: 3);

  static Future<List<TrafficIncident>> fetchLiveIncidents({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _cachedIncidents != null &&
        _cacheTimestamp != null &&
        DateTime.now().difference(_cacheTimestamp!) < _cacheTtl) {
      return _cachedIncidents!;
    }

    final url = liveFeedUrl;
    if (url == null || url.isEmpty) {
      return const [];
    }

    try {
      final res = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) {
        debugPrint('⚠️ Traffic feed ${res.statusCode}');
        return _cachedIncidents ?? const [];
      }

      final decoded = jsonDecode(res.body);
      final List<dynamic> rawList = decoded is List
          ? decoded
          : (decoded['incidents'] as List<dynamic>? ?? const []);

      final parsed = <TrafficIncident>[];
      for (final item in rawList) {
        if (item is! Map<String, dynamic>) continue;
        final lat = (item['lat'] as num?)?.toDouble();
        final lon = (item['lon'] as num?)?.toDouble();
        if (lat == null || lon == null) continue;

        final sev = (item['severity'] ?? item['level'] ?? 'moderate')
            .toString()
            .toLowerCase();
        final level = (sev.contains('heavy') || sev.contains('jam') || sev.contains('red'))
            ? TrafficLevel.heavy
            : (sev.contains('clear') || sev.contains('light') || sev.contains('green'))
                ? TrafficLevel.clear
                : TrafficLevel.moderate;

        parsed.add(
          TrafficIncident(
            coords: LatLng(lat, lon),
            level: level,
            radiusMeters: ((item['radius_m'] as num?)?.toDouble() ?? 1500)
                .clamp(300, 15000),
            summary: item['summary']?.toString(),
          ),
        );
      }

      _cachedIncidents = parsed;
      _cacheTimestamp = DateTime.now();
      return parsed;
    } catch (e) {
      debugPrint('⚠️ Traffic feed error: $e');
      return _cachedIncidents ?? const [];
    }
  }

  /// Builds contiguous segments from live incidents; if none match the route,
  /// returns `const []` (or an optional fallback) so you never show fake jams.
  static List<TrafficSegment> buildSegmentsForRoute({
    required List<LatLng> points,
    required List<TrafficIncident> incidents,
    bool useHeuristicFallback = false,
    bool isTollFree = false,
  }) {
    if (points.length < 2) return const [];

    if (incidents.isEmpty) {
      if (!useHeuristicFallback || points.length < 8) return const [];
      return _heuristicFallback(points, isTollFree);
    }

    final levels = List<TrafficLevel>.filled(points.length, TrafficLevel.clear);
    var anyHit = false;

    for (final inc in incidents) {
      for (int i = 0; i < points.length; i++) {
        final dist = Geolocator.distanceBetween(
          points[i].latitude,
          points[i].longitude,
          inc.coords.latitude,
          inc.coords.longitude,
        );
        if (dist <= inc.radiusMeters) {
          anyHit = true;
          if (inc.level.index > levels[i].index) {
            levels[i] = inc.level;
          }
        }
      }
    }

    if (!anyHit) {
      return useHeuristicFallback && points.length >= 8
          ? _heuristicFallback(points, isTollFree)
          : const [];
    }

    final segments = <TrafficSegment>[];
    int start = 0;
    TrafficLevel current = levels[0];

    for (int i = 1; i < points.length; i++) {
      if (levels[i] != current) {
        segments.add(TrafficSegment(startIndex: start, endIndex: i, level: current));
        start = i;
        current = levels[i];
      }
    }
    segments.add(
      TrafficSegment(startIndex: start, endIndex: points.length - 1, level: current),
    );
    return segments;
  }

  static List<TrafficSegment> _heuristicFallback(
    List<LatLng> points,
    bool isTollFree,
  ) {
    final hour = DateTime.now().hour;
    final isWeekday = DateTime.now().weekday <= 5;
    final isPeak =
        isWeekday && ((hour >= 7 && hour <= 9) || (hour >= 17 && hour <= 20));
    if (!isPeak) return const [];

    final n = points.length;
    final s1 = (n * 0.25).round();
    final s2 = (n * 0.55).round();
    return [
      TrafficSegment(startIndex: 0, endIndex: s1, level: TrafficLevel.clear),
      TrafficSegment(
        startIndex: s1,
        endIndex: s2,
        level: isTollFree ? TrafficLevel.heavy : TrafficLevel.moderate,
      ),
      TrafficSegment(startIndex: s2, endIndex: n - 1, level: TrafficLevel.clear),
    ];
  }
}