import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import '../models/route_models.dart';
import '../services/gps_service.dart';
import '../services/search_service.dart';
import '../services/valhalla_service.dart';
import '../services/voice_service.dart';
import '../widgets/maneuver_banner.dart';
import '../widgets/place_picker.dart';
import '../widgets/route_cards.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  MapLibreMapController? _mapController;
  bool _styleLoaded = false;
  int _routeRequestId = 0;
  Timer? _routeWatchdog;
  Timer? _redrawRetryTimer;
  bool _drawingRoutes = false;
  int _drawSeq = 0;

  MyPlace? _origin = malaysiaPlaces.isNotEmpty ? malaysiaPlaces[0] : null;
  MyPlace? _destination =
  malaysiaPlaces.length > 4 ? malaysiaPlaces[4] : null;

  final TextEditingController _fromCtrl = TextEditingController();
  final TextEditingController _toCtrl = TextEditingController();

  bool _isLoading = false;
  String? _errorText;

  List<RouteOption> _routes = [];
  int _selectedRouteIndex = 0;
  int _activeManeuverIndex = 0;
  RouteSortMode _sortMode = RouteSortMode.timeLowToHigh;

  bool _isNavigating = false;
  bool _gpsActive = false;
  bool _isMuted = false;
  final VoiceService _voice = VoiceService();
  Symbol? _userMarker;
  bool _arrowIconLoaded = false;
  StreamSubscription<Position>? _positionSub;
  MapPoint? _lastGpsPoint;

  @override
  void initState() {
    super.initState();
    _fromCtrl.text = _origin?.name ?? '';
    _toCtrl.text = _destination?.name ?? '';
  }

  @override
  void dispose() {
    _routeRequestId++;
    _routeWatchdog?.cancel();
    _redrawRetryTimer?.cancel();
    _positionSub?.cancel();
    _voice.stop();
    _fromCtrl.dispose();
    _toCtrl.dispose();
    super.dispose();
  }

  Future<void> _toggleVoiceMute() async {
    final muted = await _voice.toggleMute();
    if (mounted) {
      setState(() => _isMuted = muted);
    }
  }

  Future<void> _ensureArrowIcon() async {
    final controller = _mapController;
    if (controller == null || !_styleLoaded || _arrowIconLoaded) return;

    const double size = 64;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    final borderPaint = ui.Paint()
      ..color = Colors.white
      ..style = ui.PaintingStyle.fill
      ..isAntiAlias = true;

    final fillPaint = ui.Paint()
      ..color = const Color(0xFF00F2FF)
      ..style = ui.PaintingStyle.fill
      ..isAntiAlias = true;

    final outer = ui.Path()
      ..moveTo(size / 2, 4)
      ..lineTo(size - 8, size - 8)
      ..lineTo(size / 2, size - 20)
      ..lineTo(8, size - 8)
      ..close();

    final inner = ui.Path()
      ..moveTo(size / 2, 10)
      ..lineTo(size - 14, size - 13)
      ..lineTo(size / 2, size - 24)
      ..lineTo(14, size - 13)
      ..close();

    canvas.drawPath(outer, borderPaint);
    canvas.drawPath(inner, fillPaint);

    final picture = recorder.endRecording();
    final img = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    if (byteData != null && mounted && _mapController != null) {
      try {
        await _mapController!.addImage(
          'nav_arrow',
          byteData.buffer.asUint8List(),
        );
        _arrowIconLoaded = true;
      } catch (_) {
        // Style may have changed mid-flight; retry next focus.
      }
    }
  }

  void _scheduleRouteRedraw(
      {Duration delay = const Duration(milliseconds: 900)}) {
    _redrawRetryTimer?.cancel();
    _redrawRetryTimer = Timer(delay, () {
      if (!mounted || _routes.isEmpty || _isNavigating) return;
      unawaited(_drawAllRoutesOnMap(notifyOnTimeout: false));
    });
  }

  Future<void> _calculateRoutes() async {
    if (_isLoading) return;
    FocusScope.of(context).unfocus();

    if (_origin == null || _destination == null) {
      if (mounted) {
        setState(() {
          _errorText = 'Please select both starting and destination locations.';
        });
      }
      return;
    }

    final int requestId = ++_routeRequestId;
    _routeWatchdog?.cancel();
    _redrawRetryTimer?.cancel();

    await _positionSub?.cancel();
    _positionSub = null;
    await _voice.stop();

    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorText = null;
      _isNavigating = false;
      _gpsActive = false;
      _activeManeuverIndex = 0;
    });

    _routeWatchdog = Timer(const Duration(seconds: 28), () {
      if (!mounted || requestId != _routeRequestId || !_isLoading) return;
      _routeRequestId++;
      setState(() {
        _isLoading = false;
        _errorText = 'Routing timed out on 5G. Tap Go to retry.';
      });
    });

    try {
      final collected = await ValhallaService.calculateRoutes(
        origin: _origin!,
        destination: _destination!,
      ).timeout(const Duration(seconds: 35));

      if (!mounted || requestId != _routeRequestId) return;

      setState(() {
        _routes = collected;
        _selectedRouteIndex = 0;
        _activeManeuverIndex = 0;
        _applySort(_sortMode, redraw: false);
      });

      await _drawAllRoutesOnMap(notifyOnTimeout: true)
          .timeout(const Duration(seconds: 12), onTimeout: () {});
      _scheduleRouteRedraw();
    } catch (e) {
      if (!mounted || requestId != _routeRequestId) return;
      setState(() => _errorText = 'Routing error: $e');
    } finally {
      _routeWatchdog?.cancel();
      if (mounted && requestId == _routeRequestId) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _applySort(RouteSortMode mode, {bool redraw = true}) {
    final currentlySelected =
    (_routes.isNotEmpty && _selectedRouteIndex < _routes.length)
        ? _routes[_selectedRouteIndex]
        : null;

    _sortMode = mode;
    _routes.sort((a, b) {
      switch (mode) {
        case RouteSortMode.costHighToLow:
          return b.tollRm.compareTo(a.tollRm);
        case RouteSortMode.costLowToHigh:
          return a.tollRm.compareTo(b.tollRm);
        case RouteSortMode.timeHighToLow:
          return b.durationMin.compareTo(a.durationMin);
        case RouteSortMode.timeLowToHigh:
          return a.durationMin.compareTo(b.durationMin);
      }
    });

    if (currentlySelected != null) {
      final newIdx = _routes.indexOf(currentlySelected);
      _selectedRouteIndex = newIdx >= 0 ? newIdx : 0;
    } else {
      _selectedRouteIndex = 0;
    }

    if (redraw && mounted) {
      setState(() {});
      unawaited(_drawAllRoutesOnMap(notifyOnTimeout: false));
    }
  }

  Future<void> _selectRoute(int index) async {
    if (index < 0 || index >= _routes.length || !mounted) return;
    setState(() {
      _selectedRouteIndex = index;
      _activeManeuverIndex = 0;
    });
    await _drawAllRoutesOnMap(notifyOnTimeout: false);
  }

  List<LatLng> _sanitizePolyline(List<MapPoint> points) {
    return points
        .where((p) =>
    p.latitude.isFinite &&
        p.longitude.isFinite &&
        p.latitude.abs() <= 90 &&
        p.longitude.abs() <= 180)
        .map((p) => LatLng(p.latitude, p.longitude))
        .toList();
  }

  Future<void> _drawAllRoutesOnMap({bool notifyOnTimeout = false}) async {
    final controller = _mapController;
    if (controller == null || !_styleLoaded || _routes.isEmpty || !mounted) {
      return;
    }
    if (_drawingRoutes) return;

    _drawingRoutes = true;
    final int mySeq = ++_drawSeq;
    bool hadTimeout = false;

    try {
      final safeSelected = _selectedRouteIndex.clamp(0, _routes.length - 1);

      Future<void> runGuarded(
          String label,
          Future<void> Function() action, {
            Duration timeout = const Duration(seconds: 4),
          }) async {
        if (!mounted || _mapController != controller || mySeq != _drawSeq) {
          return;
        }
        try {
          await action().timeout(timeout);
        } on TimeoutException {
          hadTimeout = true;
          debugPrint('MapLibre $label timed out after ${timeout.inSeconds}s');
        } catch (e) {
          debugPrint('MapLibre $label failed: $e');
        }
      }

      await runGuarded('clearLines', () => controller.clearLines());
      if (_userMarker != null && mySeq == _drawSeq) {
        final marker = _userMarker!;
        _userMarker = null;
        await runGuarded(
          'removeSymbol',
              () => controller.removeSymbol(marker),
          timeout: const Duration(seconds: 2),
        );
      }

      for (int i = 0; i < _routes.length; i++) {
        if (i == safeSelected || !mounted || mySeq != _drawSeq) continue;
        final r = _routes[i];
        final altPoints = _sanitizePolyline(r.points);
        if (altPoints.length < 2) continue;

        await runGuarded(
          'addLine(alt $i)',
              () => controller.addLine(
            LineOptions(
              geometry: altPoints,
              lineColor: r.isTollFree ? '#4b6b5c' : '#525866',
              lineWidth: 4.0,
              lineOpacity: 0.65,
            ),
          ),
        );
      }

      if (!mounted || mySeq != _drawSeq) return;
      final active = _routes[safeSelected];
      final activeLatLngs = _sanitizePolyline(active.points);
      if (activeLatLngs.length < 2) return;

      await runGuarded(
        'addLine(active)',
            () => controller.addLine(
          LineOptions(
            geometry: activeLatLngs,
            lineColor: active.isTollFree ? '#25d366' : '#00f2ff',
            lineWidth: 7.0,
            lineOpacity: 1.0,
          ),
        ),
      );

      if (!mounted || mySeq != _drawSeq) return;
      double minLat = activeLatLngs.first.latitude;
      double maxLat = activeLatLngs.first.latitude;
      double minLng = activeLatLngs.first.longitude;
      double maxLng = activeLatLngs.first.longitude;
      for (final p in activeLatLngs) {
        if (p.latitude < minLat) minLat = p.latitude;
        if (p.latitude > maxLat) maxLat = p.latitude;
        if (p.longitude < minLng) minLng = p.longitude;
        if (p.longitude > maxLng) maxLng = p.longitude;
      }

      final bool hasBoundsSpan =
          (maxLat - minLat).abs() > 1e-5 || (maxLng - minLng).abs() > 1e-5;
      if (!hasBoundsSpan) return;

      await runGuarded(
        'animateCamera',
            () => controller.animateCamera(
          CameraUpdate.newLatLngBounds(
            LatLngBounds(
              southwest: LatLng(minLat, minLng),
              northeast: LatLng(maxLat, maxLng),
            ),
            left: 48,
            top: 220,
            right: 48,
            bottom: 240,
          ),
        ),
        timeout: const Duration(seconds: 4),
      );

      if (notifyOnTimeout && hadTimeout && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Map line draw timed out on 5G; retrying...'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } finally {
      if (mySeq == _drawSeq) {
        _drawingRoutes = false;
      }
    }
  }

  Future<void> _focusCameraOnPoint(LatLng target, {double bearing = 0}) async {
    final controller = _mapController;
    if (controller == null || !_styleLoaded || !mounted) return;
    await _ensureArrowIcon();

    try {
      if (_userMarker != null) {
        try {
          await controller.removeSymbol(_userMarker!);
        } catch (_) {}
      }
      _userMarker = await controller.addSymbol(
        SymbolOptions(
          geometry: target,
          iconImage: 'nav_arrow',
          iconSize: 0.75,
          iconRotate: bearing,
        ),
      );
      await controller.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(
            target: target,
            zoom: 17.0,
            tilt: 0.0,
            bearing: bearing,
          ),
        ),
      );
    } catch (e) {
      debugPrint('Focus camera failed: $e');
    }
  }

  Future<void> _startNavigation() async {
    if (_routes.isEmpty) return;
    _redrawRetryTimer?.cancel();
    final safeIdx = _selectedRouteIndex.clamp(0, _routes.length - 1);
    final active = _routes[safeIdx];
    if (active.points.isEmpty) return;

    setState(() {
      _isNavigating = true;
      _activeManeuverIndex = 0;
      _gpsActive = false;
    });

    final startPoint = active.points.first;
    final nextPoint = active.points.length > 1 ? active.points[1] : startPoint;
    final initialHeading = GpsService.computeBearing(startPoint, nextPoint);
    await _focusCameraOnPoint(
      LatLng(startPoint.latitude, startPoint.longitude),
      bearing: initialHeading,
    );

    if (active.maneuvers.isNotEmpty) {
      final firstInstr =
          active.maneuvers.first['instruction']?.toString() ?? '';
      if (firstInstr.isNotEmpty) {
        _voice.speak(firstInstr);
      }
    }

    final hasPerm = await GpsService.ensurePermission();
    if (!hasPerm || !mounted) return;

    await _positionSub?.cancel();
    _positionSub = GpsService.positionStream().listen((Position pos) {
      if (!_isNavigating || !mounted) return;
      final currentPoint = MapPoint(pos.latitude, pos.longitude);
      double heading = initialHeading;

      if (pos.heading > 0 && pos.speed > 1.0) {
        heading = pos.heading;
      } else if (_lastGpsPoint != null) {
        final dist = Geolocator.distanceBetween(
          _lastGpsPoint!.latitude,
          _lastGpsPoint!.longitude,
          currentPoint.latitude,
          currentPoint.longitude,
        );
        if (dist > 3.0) {
          heading = GpsService.computeBearing(_lastGpsPoint!, currentPoint);
        }
      }

      _lastGpsPoint = currentPoint;
      if (!_gpsActive && mounted) {
        setState(() => _gpsActive = true);
      }
      unawaited(
        _focusCameraOnPoint(
          LatLng(currentPoint.latitude, currentPoint.longitude),
          bearing: heading,
        ),
      );
    });
  }

  Future<void> _stopNavigation() async {
    await _positionSub?.cancel();
    _positionSub = null;
    final fallbackPoint = _lastGpsPoint;
    _lastGpsPoint = null;
    await _voice.stop();
    if (!mounted) return;

    setState(() {
      _isNavigating = false;
      _gpsActive = false;
      _activeManeuverIndex = 0;
    });

    final resetTarget = fallbackPoint != null
        ? LatLng(fallbackPoint.latitude, fallbackPoint.longitude)
        : (_origin != null
        ? LatLng(_origin!.coords.latitude, _origin!.coords.longitude)
        : const LatLng(1.4648, 103.7646));

    try {
      await _mapController?.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(
            target: resetTarget,
            zoom: 11.0,
            bearing: 0.0,
            tilt: 0.0,
          ),
        ),
      );
    } catch (e) {
      debugPrint('Reset camera bearing failed: $e');
    }

    await _drawAllRoutesOnMap(notifyOnTimeout: false);
  }

  Future<void> _stepToManeuver(int delta) async {
    if (_routes.isEmpty) return;
    final safeIdx = _selectedRouteIndex.clamp(0, _routes.length - 1);
    final active = _routes[safeIdx];
    if (active.maneuvers.isEmpty) return;

    final nextIdx =
    (_activeManeuverIndex + delta).clamp(0, active.maneuvers.length - 1);
    setState(() => _activeManeuverIndex = nextIdx);

    final man = active.maneuvers[nextIdx];
    final instr = man['instruction']?.toString() ?? '';
    if (_isNavigating && instr.isNotEmpty) {
      _voice.speak(instr);
    }

    if (_isNavigating && active.points.isNotEmpty) {
      final shapeIdx = ((man['begin_shape_index'] as num?)?.toInt() ?? 0)
          .clamp(0, active.points.length - 1);
      final pt = active.points[shapeIdx];
      final nextPt = (shapeIdx + 1 < active.points.length)
          ? active.points[shapeIdx + 1]
          : pt;
      await _focusCameraOnPoint(
        LatLng(pt.latitude, pt.longitude),
        bearing: GpsService.computeBearing(pt, nextPt),
      );
    }
  }

  void _swapLocations() {
    setState(() {
      final temp = _origin;
      _origin = _destination;
      _destination = temp;
      _fromCtrl.text = _origin?.name ?? '';
      _toCtrl.text = _destination?.name ?? '';
    });
    if (_routes.isNotEmpty &&
        _origin != null &&
        _destination != null &&
        !_isLoading) {
      unawaited(_calculateRoutes());
    }
  }

  @override
  Widget build(BuildContext context) {
    final safeSelected = _routes.isNotEmpty
        ? _selectedRouteIndex.clamp(0, _routes.length - 1)
        : 0;
    final activeRoute = _routes.isNotEmpty ? _routes[safeSelected] : null;
    final activeManeuver =
    (activeRoute != null && activeRoute.maneuvers.isNotEmpty)
        ? activeRoute.maneuvers[_activeManeuverIndex
        .clamp(0, activeRoute.maneuvers.length - 1)]
        : null;

    final initialTarget = _origin != null
        ? LatLng(_origin!.coords.latitude, _origin!.coords.longitude)
        : const LatLng(1.4648, 103.7646);

    return Scaffold(
      body: Stack(
        children: [
          MapLibreMap(
            styleString:
            'https://basemaps.cartocdn.com/gl/dark-matter-gl-style/style.json',
            initialCameraPosition:
            CameraPosition(target: initialTarget, zoom: 11.0),
            tiltGesturesEnabled: false,
            onMapCreated: (controller) => _mapController = controller,
            onStyleLoadedCallback: () async {
              _arrowIconLoaded = false;
              if (!mounted) return;
              setState(() => _styleLoaded = true);
              await _ensureArrowIcon();
              await _drawAllRoutesOnMap(notifyOnTimeout: false);
            },
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_isNavigating &&
                      activeManeuver != null &&
                      activeRoute != null)
                    Material(
                      type: MaterialType.transparency,
                      child: ManeuverBanner(
                        activeRoute: activeRoute,
                        activeManeuver: activeManeuver,
                        activeManeuverIndex: _activeManeuverIndex,
                        currentPointIndex:
                        (activeManeuver['begin_shape_index'] as num?)
                            ?.toInt() ??
                            0,
                        isNavigating: _isNavigating,
                        gpsActive: _gpsActive,
                        onPrev: _activeManeuverIndex > 0
                            ? () => _stepToManeuver(-1)
                            : null,
                        onNext: _activeManeuverIndex <
                            activeRoute.maneuvers.length - 1
                            ? () => _stepToManeuver(1)
                            : null,
                      ),
                    ),
                  if (!_isNavigating)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xEE14151C),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFF232530)),
                        boxShadow: const [
                          BoxShadow(color: Colors.black45, blurRadius: 12),
                        ],
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                GestureDetector(
                                  onTap: () => openPlacePicker(
                                    context: context,
                                    isOrigin: true,
                                    onPlaceSelected: (place) {
                                      setState(() {
                                        _origin = place;
                                        _fromCtrl.text = place.name;
                                      });
                                      if (place.name == 'Current Location') {
                                        _mapController?.animateCamera(
                                          CameraUpdate.newLatLngZoom(
                                            LatLng(
                                              place.coords.latitude,
                                              place.coords.longitude,
                                            ),
                                            15.0,
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                  child: AbsorbPointer(
                                    child: TextField(
                                      controller: _fromCtrl,
                                      style: const TextStyle(
                                          fontSize: 13.5, color: Colors.white),
                                      decoration: const InputDecoration(
                                        isDense: true,
                                        prefixIcon: Icon(Icons.my_location,
                                            size: 18, color: Color(0xFF00F2FF)),
                                        hintText: 'From',
                                        filled: true,
                                        fillColor: Color(0xFF1A1B26),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.all(
                                              Radius.circular(10)),
                                          borderSide: BorderSide.none,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                GestureDetector(
                                  onTap: () => openPlacePicker(
                                    context: context,
                                    isOrigin: false,
                                    onPlaceSelected: (place) {
                                      setState(() {
                                        _destination = place;
                                        _toCtrl.text = place.name;
                                      });
                                    },
                                  ),
                                  child: AbsorbPointer(
                                    child: TextField(
                                      controller: _toCtrl,
                                      style: const TextStyle(
                                          fontSize: 13.5, color: Colors.white),
                                      decoration: const InputDecoration(
                                        isDense: true,
                                        prefixIcon: Icon(Icons.location_on,
                                            size: 18, color: Color(0xFFFF5566)),
                                        hintText: 'Where to?',
                                        filled: true,
                                        fillColor: Color(0xFF1A1B26),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.all(
                                              Radius.circular(10)),
                                          borderSide: BorderSide.none,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            children: [
                              IconButton(
                                onPressed: _swapLocations,
                                tooltip: 'Swap From / To',
                                icon: const Icon(Icons.swap_vert,
                                    color: Colors.white70),
                              ),
                              ElevatedButton(
                                onPressed: _isLoading ? null : _calculateRoutes,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF00F2FF),
                                  foregroundColor: const Color(0xFF090A0E),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 10),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10)),
                                ),
                                child: _isLoading
                                    ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.black),
                                )
                                    : const Text('Go',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            bottom: 18,
            child: _isNavigating && activeRoute != null
                ? ActiveNavBar(
              activeRoute: activeRoute,
              isMuted: _isMuted,
              onToggleMute: _toggleVoiceMute,
              onExit: _stopNavigation,
            )
                : RouteComparisonSheet(
              routes: _routes,
              selectedIndex: safeSelected,
              sortMode: _sortMode,
              errorText: _errorText,
              onSortChanged: (mode) => _applySort(mode),
              onRouteSelected: _selectRoute,
              onStartNavigation: _startNavigation,
            ),
          ),
        ],
      ),
    );
  }
}