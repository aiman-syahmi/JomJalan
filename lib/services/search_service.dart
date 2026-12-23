import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/route_models.dart';

const List<MyPlace> malaysiaPlaces = [
  MyPlace('Johor Bahru Sentral', 'Johor', MapPoint(1.4648, 103.7646)),
  MyPlace('Gelang Patah', 'Iskandar Puteri, Johor', MapPoint(1.4486, 103.5882)),
  MyPlace('Skudai', 'Johor Bahru, Johor', MapPoint(1.5374, 103.6578)),
  MyPlace('Senai Airport (JHB)', 'Kulai, Johor', MapPoint(1.6413, 103.6696)),
  MyPlace('Kuala Lumpur (KLCC)', 'Federal Territory', MapPoint(3.1579, 101.7116)),
  MyPlace('Melaka Sentral', 'Melaka', MapPoint(2.2194, 102.2496)),
  MyPlace('Seremban', 'Negeri Sembilan', MapPoint(2.7258, 101.9424)),
  MyPlace('Ipoh', 'Perak', MapPoint(4.5975, 101.0901)),
  MyPlace('Penang (George Town)', 'Pulau Pinang', MapPoint(5.4141, 100.3288)),
  MyPlace('Kuantan', 'Pahang', MapPoint(3.8077, 103.3260)),
];

class SearchException implements Exception {
  final String message;
  final int? statusCode;
  SearchException(this.message, {this.statusCode});

  @override
  String toString() =>
      statusCode != null ? 'SearchException ($statusCode): $message' : message;
}

Future<List<MyPlace>> searchPlacesOnline(
    String query, {
      bool fallbackToPresetsOnError = false,
    }) async {
  final trimmed = query.trim();
  if (trimmed.isEmpty) return malaysiaPlaces;
  if (trimmed.length < 3) return const [];

  final uri = Uri.parse(
    'https://photon.komoot.io/api/'
        '?q=${Uri.encodeComponent(trimmed)}'
        '&limit=8&lat=1.5&lon=103.7',
  );

  try {
    final res = await http.get(
      uri,
      headers: {
        'Accept': 'application/json',
        'User-Agent': 'JomJalan/1.0 (contact@jomjalan.local)',
      },
    ).timeout(const Duration(seconds: 12));

    if (res.statusCode != 200) {
      debugPrint('❌ Photon ${res.statusCode} for "$trimmed": ${res.body}');
      if (fallbackToPresetsOnError) return malaysiaPlaces;
      throw SearchException('Photon returned HTTP ${res.statusCode}',
          statusCode: res.statusCode);
    }

    final decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) {
      throw SearchException('Unexpected Photon response format');
    }

    final features = (decoded['features'] as List<dynamic>? ?? const []);
    final places = <MyPlace>[];

    for (final raw in features) {
      if (raw is! Map<String, dynamic>) continue;
      final props = (raw['properties'] as Map<String, dynamic>? ?? const {});
      final geom = (raw['geometry'] as Map<String, dynamic>? ?? const {});
      final coords = (geom['coordinates'] as List<dynamic>? ?? const []);
      if (coords.length < 2) continue;

      final lon = (coords[0] as num).toDouble();
      final lat = (coords[1] as num).toDouble();

      final name =
      (props['name'] ?? props['street'] ?? 'Unnamed Place').toString();
      final city =
      (props['city'] ?? props['county'] ?? props['state'] ?? '').toString();
      final state = (props['state'] ?? props['country'] ?? '').toString();
      final subtitle = [city, state]
          .where((s) => s.isNotEmpty && s.toLowerCase() != name.toLowerCase())
          .toSet()
          .join(', ');

      places.add(
        MyPlace(
          name,
          subtitle.isEmpty ? 'Malaysia' : subtitle,
          MapPoint(lat, lon),
        ),
      );
    }

    return places;
  } catch (e) {
    debugPrint('❌ Photon search failed ($uri): $e');
    if (fallbackToPresetsOnError) return malaysiaPlaces;
    if (e is SearchException) rethrow;
    throw SearchException('Unable to reach place search: $e');
  }
}