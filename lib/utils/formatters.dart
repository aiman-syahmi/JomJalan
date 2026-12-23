import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../models/route_models.dart';

double estimateTollRm(
    MyPlace from,
    MyPlace to,
    double distanceKm,
    bool isTollFree,
    ) {
  if (isTollFree) return 0.0;
  final pair = '${from.name}|${to.name}';
  if (pair.contains('Johor') && pair.contains('Kuala Lumpur')) return 47.40;
  if (pair.contains('Gelang Patah') && pair.contains('Kuala Lumpur')) return 51.80;
  if (pair.contains('Melaka') && pair.contains('Kuala Lumpur')) return 18.70;
  if (pair.contains('Ipoh') && pair.contains('Kuala Lumpur')) return 24.40;
  if (pair.contains('Penang') && pair.contains('Kuala Lumpur')) return 43.30;
  if (distanceKm < 25) return 0.0;
  return double.parse((distanceKm * 0.136).toStringAsFixed(2));
}

int estimateTollPlazaCount(
    List<dynamic> maneuvers, {
      required bool isTollFree,
      required double distanceKm,
    }) {
  if (isTollFree || distanceKm < 25) return 0;

  int count = 0;
  String? lastTollKey;

  for (final m in maneuvers) {
    if (m is! Map) continue;
    final isToll = m['toll'] == true;
    if (!isToll) {
      lastTollKey = null;
      continue;
    }

    final names = (m['street_names'] is List)
        ? (m['street_names'] as List).join('/').toLowerCase().trim()
        : (m['instruction']?.toString().toLowerCase().trim() ?? '');
    final key = names.isNotEmpty ? names : 'toll';

    if (key != lastTollKey) {
      count++;
      lastTollKey = key;
    }
  }

  if (count == 0) {
    return (distanceKm / 95).ceil().clamp(1, 12);
  }
  return count;
}

String formatTollAmount(RouteOption route, {bool includeEst = false}) {
  if (route.isTollFree || route.tollRm <= 0) return 'Free';
  final prefix = route.isTollEstimate ? '~RM ' : 'RM ';
  final suffix = (includeEst && route.isTollEstimate) ? ' est.' : '';
  return '$prefix${route.tollRm.toStringAsFixed(2)}$suffix';
}

String formatTollCount(RouteOption route) {
  if (route.isTollFree || route.tollPlazaCount <= 0) return '0 tolls';
  final prefix = route.isTollEstimate ? '~' : '';
  final unit = route.tollPlazaCount == 1 ? 'toll' : 'tolls';
  return '$prefix${route.tollPlazaCount} $unit';
}

String formatDuration(int totalMin) {
  final h = totalMin ~/ 60;
  final m = totalMin % 60;
  if (h == 0) return '$m min';
  if (m == 0) return '${h}h';
  return '${h}h ${m}m';
}

String formatEta(int durationMin) {
  final eta = DateTime.now().add(Duration(minutes: durationMin));
  final hour12 = eta.hour % 12 == 0 ? 12 : eta.hour % 12;
  final min = eta.minute.toString().padLeft(2, '0');
  final period = eta.hour >= 12 ? 'PM' : 'AM';
  return 'ETA $hour12:$min $period';
}

({String label, Color color}) estimateTraffic(RouteOption r) {
  final hour = DateTime.now().hour;
  final isWeekday = DateTime.now().weekday <= 5;
  final isPeak = isWeekday && ((hour >= 7 && hour <= 9) || (hour >= 17 && hour <= 20));
  final isMidday = hour >= 12 && hour <= 14;

  if (isPeak) {
    return r.isTollFree
        ? (label: 'Heavy Traffic', color: const Color(0xFFFF5566))
        : (label: 'Moderate Traffic', color: const Color(0xFFFFA726));
  }
  if (isMidday) {
    return (label: 'Moderate Traffic', color: const Color(0xFFFFA726));
  }
  return (label: 'Light Traffic', color: const Color(0xFF25D366));
}

({String text, Color color})? upcomingCongestionAhead(
    RouteOption route,
    int currentPointIndex,
    ) {
  if (route.points.isEmpty || route.trafficSegments.isEmpty) return null;

  final clampedIdx = currentPointIndex.clamp(0, route.points.length - 1);

  for (final seg in route.trafficSegments) {
    if (seg.level == TrafficLevel.clear) continue;
    if (seg.endIndex < clampedIdx) continue;

    final targetIdx = seg.startIndex <= clampedIdx ? clampedIdx : seg.startIndex;
    final metersAhead = _polylineDistanceMeters(
      route.points,
      clampedIdx,
      targetIdx.clamp(0, route.points.length - 1),
    );

    final severity =
    seg.level == TrafficLevel.heavy ? 'Heavy jam' : 'Slow traffic';
    final distLabel = metersAhead < 150
        ? 'right ahead'
        : metersAhead < 1000
        ? 'in ${(metersAhead / 50).round() * 50} m'
        : 'in ${(metersAhead / 1000).toStringAsFixed(1)} km';

    final color = seg.level == TrafficLevel.heavy
        ? const Color(0xFFFF5566)
        : const Color(0xFFFFA726);

    return (text: '$severity $distLabel', color: color);
  }

  return null;
}

double _polylineDistanceMeters(List<MapPoint> pts, int fromIdx, int toIdx) {
  if (toIdx <= fromIdx) return 0;
  double total = 0;
  for (int i = fromIdx; i < toIdx && i + 1 < pts.length; i++) {
    total += Geolocator.distanceBetween(
      pts[i].latitude,
      pts[i].longitude,
      pts[i + 1].latitude,
      pts[i + 1].longitude,
    );
  }
  return total;
}

IconData maneuverIcon(int? type) {
  switch (type) {
    case 10:
    case 11:
    case 12:
      return Icons.turn_right;
    case 15:
    case 16:
    case 17:
      return Icons.turn_left;
    case 13:
    case 14:
      return Icons.u_turn_right;
    case 4:
    case 5:
    case 6:
      return Icons.flag;
    default:
      return Icons.straight;
  }
}