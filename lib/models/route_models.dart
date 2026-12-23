import 'dart:core';

enum RouteSortMode {
  costHighToLow,
  costLowToHigh,
  timeHighToLow,
  timeLowToHigh,
}

enum TrafficLevel { clear, moderate, heavy }

class TrafficSegment {
  final int startIndex;
  final int endIndex;
  final TrafficLevel level;

  const TrafficSegment({
    required this.startIndex,
    required this.endIndex,
    required this.level,
  });
}

class MapPoint {
  final double latitude;
  final double longitude;

  const MapPoint(this.latitude, this.longitude);
}

class MyPlace {
  final String name;
  final String subtitle;
  final MapPoint coords;

  const MyPlace(this.name, this.subtitle, this.coords);
}

class RouteOption {
  final String label;
  final double distanceKm;
  final int durationMin;
  final double tollRm;
  final int tollPlazaCount;
  final bool isTollEstimate;
  final List<MapPoint> points;
  final List<dynamic> maneuvers;
  final bool isTollFree;
  final List<TrafficSegment> trafficSegments;

  const RouteOption({
    required this.label,
    required this.distanceKm,
    required this.durationMin,
    required this.tollRm,
    this.tollPlazaCount = 0,
    this.isTollEstimate = true,
    required this.points,
    required this.maneuvers,
    required this.isTollFree,
    this.trafficSegments = const [],
  });
}