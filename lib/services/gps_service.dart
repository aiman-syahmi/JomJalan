import 'dart:math';
import 'package:geolocator/geolocator.dart';
import '../models/route_models.dart';

class GpsService {
  static Future<bool> ensurePermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return false;
    }
    if (permission == LocationPermission.deniedForever) return false;
    return true;
  }

  static Future<MyPlace?> getCurrentLocationPlace() async {
    final hasPerm = await ensurePermission();
    if (!hasPerm) return null;

    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
      ),
    );

    return MyPlace(
      'Current Location',
      'GPS (${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)})',
      MapPoint(pos.latitude, pos.longitude),
    );
  }

  static double computeBearing(MapPoint from, MapPoint to) {
    final lat1 = from.latitude * 0.017453292519943295;
    final lat2 = to.latitude * 0.017453292519943295;
    final dLon = (to.longitude - from.longitude) * 0.017453292519943295;
    final y = sin(dLon) * cos(lat2);
    final x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon);
    return (atan2(y, x) * 57.29577951308232 + 360) % 360;
  }

  static Stream<Position> positionStream() {
    return Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 3,
      ),
    );
  }
}