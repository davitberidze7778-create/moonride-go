import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:yandex_maps_mapkit/mapkit.dart' as yandex;
import 'package:yandex_maps_mapkit/mapkit_factory.dart' as mapkit_factory;
import 'package:yandex_maps_mapkit/yandex_map.dart';

const _yandexMapKitApiKey = String.fromEnvironment('YANDEX_MAPKIT_API_KEY');

/// Shared native Yandex MapKit surface used by Passenger and Driver.
/// Search, pricing and trip data stay in their existing app/backend flows.
class MoonrideYandexMap extends StatefulWidget {
  const MoonrideYandexMap({
    super.key,
    required this.center,
    this.pickup,
    this.destination,
    this.driverPosition,
    this.routeLines = const [],
    this.onTap,
    this.zoom = 15,
    this.emptyMessage = 'რუკის საჩვენებლად საჭიროა GPS მდებარეობა.',
  });

  final LatLng? center;
  final LatLng? pickup;
  final LatLng? destination;
  final LatLng? driverPosition;
  final List<List<LatLng>> routeLines;
  final ValueChanged<LatLng>? onTap;
  final double zoom;
  final String emptyMessage;

  @override
  State<MoonrideYandexMap> createState() => _MoonrideYandexMapState();
}

class _MoonrideYandexMapState extends State<MoonrideYandexMap> {
  yandex.MapWindow? _mapWindow;
  yandex.MapObjectCollection? _objects;
  late final _MapInputListener _inputListener =
      _MapInputListener((point) => widget.onTap?.call(point));
  late final AppLifecycleListener _lifecycleListener;
  bool _mapKitStarted = false;
  bool _initialCameraSet = false;

  @override
  void initState() {
    super.initState();
    _startMapKit();
    _lifecycleListener = AppLifecycleListener(
      onResume: _startMapKit,
      onInactive: _stopMapKit,
    );
  }

  @override
  void didUpdateWidget(covariant MoonrideYandexMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.onTap != widget.onTap) {
      final map = _mapWindow?.map;
      if (map != null) {
        map.removeInputListener(_inputListener);
        map.addInputListener(_inputListener);
      }
    }
    _renderMapObjects();
    if (!_initialCameraSet && widget.center != null) {
      _moveTo(widget.center!, widget.zoom);
      _initialCameraSet = true;
    }
  }

  void _startMapKit() {
    if (_yandexMapKitApiKey.isNotEmpty && !_mapKitStarted) {
      _mapKitStarted = true;
      mapkit_factory.mapkit.onStart();
    }
  }

  void _stopMapKit() {
    if (_mapKitStarted) {
      _mapKitStarted = false;
      mapkit_factory.mapkit.onStop();
    }
  }

  void _onMapCreated(yandex.MapWindow window) {
    _mapWindow = window;
    _objects = window.map.mapObjects.addCollection();
    window.map.addInputListener(_inputListener);
    window.map.nightModeEnabled =
        Theme.of(context).brightness == Brightness.dark;
    final center = widget.center;
    if (center != null) {
      _moveTo(center, widget.zoom);
      _initialCameraSet = true;
    }
    _renderMapObjects();
  }

  yandex.Point _point(LatLng value) =>
      yandex.Point(latitude: value.latitude, longitude: value.longitude);

  void _moveTo(LatLng point, double zoom) {
    _mapWindow?.map.move(
      yandex.CameraPosition(_point(point), zoom: zoom, azimuth: 0, tilt: 0),
    );
  }

  void _addDot(LatLng? point, Color color, {double radius = 28}) {
    if (point == null) return;
    final circle = _objects?.addCircle(yandex.Circle(_point(point), radius: radius));
    if (circle == null) return;
    circle
      ..strokeWidth = 2
      ..strokeColor = Colors.white
      ..fillColor = color;
  }

  void _renderMapObjects() {
    final objects = _objects;
    if (objects == null) return;
    objects.clear();

    for (final line in widget.routeLines) {
      if (line.length < 2) continue;
      final points = line.map(_point).toList(growable: false);
      objects.addPolylineWithGeometry(yandex.Polyline(points))
        ..strokeWidth = 6
        ..setStrokeColor(const Color(0xFF168BFF))
        ..outlineWidth = 1.5
        ..outlineColor = Colors.white;
    }

    _addDot(widget.driverPosition, const Color(0xFF1769D2), radius: 34);
    _addDot(widget.center, const Color(0xFF168BFF), radius: 24);
    _addDot(widget.pickup, const Color(0xFF32C987), radius: 28);
    _addDot(widget.destination, const Color(0xFFFFB52E), radius: 30);
  }

  @override
  void dispose() {
    _mapWindow?.map.removeInputListener(_inputListener);
    _stopMapKit();
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_yandexMapKitApiKey.isEmpty) {
      return ColoredBox(
        color: Theme.of(context).colorScheme.surface,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              'Yandex MapKit-ის API გასაღები ჯერ არ არის დამატებული.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    if (widget.center == null && widget.pickup == null) {
      return ColoredBox(
        color: Theme.of(context).colorScheme.surface,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              widget.emptyMessage,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return YandexMap(
      onMapCreated: _onMapCreated,
      platformViewType: PlatformViewType.Hybrid,
    );
  }
}

class _MapInputListener implements yandex.MapInputListener {
  const _MapInputListener(this.onTap);

  final ValueChanged<LatLng> onTap;

  @override
  void onMapTap(yandex.Map map, yandex.Point point) {
    onTap(LatLng(point.latitude, point.longitude));
  }

  @override
  void onMapLongTap(yandex.Map map, yandex.Point point) {
    onTap(LatLng(point.latitude, point.longitude));
  }
}
