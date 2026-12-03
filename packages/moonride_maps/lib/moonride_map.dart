import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:turf/turf.dart' show LineString, Point, Position;

const _mapboxPublicToken = String.fromEnvironment('MAPBOX_PUBLIC_TOKEN');

class MoonrideMapMarker {
  const MoonrideMapMarker({
    required this.point,
    this.color = const Color(0xFF4B9BFF),
    this.radius = 8,
  });

  final LatLng point;
  final Color color;
  final double radius;
}

/// Shared Mapbox-only map surface for Passenger, Driver and Admin applications.
class MoonrideMap extends StatefulWidget {
  const MoonrideMap({
    super.key,
    this.center,
    this.pickup,
    this.destination,
    this.driverPosition,
    this.routeLines = const [],
    this.markers = const [],
    this.onTap,
    this.zoom = 14,
    this.emptyMessage = 'რუკა დროებით მიუწვდომელია.',
  });

  final LatLng? center;
  final LatLng? pickup;
  final LatLng? destination;
  final LatLng? driverPosition;
  final List<List<LatLng>> routeLines;
  final List<MoonrideMapMarker> markers;
  final ValueChanged<LatLng>? onTap;
  final double zoom;
  final String emptyMessage;

  @override
  State<MoonrideMap> createState() => _MoonrideMapState();
}

class _MoonrideMapState extends State<MoonrideMap> {
  MapboxMap? _map;
  CircleAnnotationManager? _circleManager;
  PolylineAnnotationManager? _lineManager;
  bool _rendering = false;

  @override
  void initState() {
    super.initState();
    if (_mapboxPublicToken.isNotEmpty) {
      MapboxOptions.setAccessToken(_mapboxPublicToken);
    }
  }

  @override
  void didUpdateWidget(covariant MoonrideMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.center != widget.center && widget.center != null) {
      _moveCamera(widget.center!);
    }
    unawaited(_renderMapObjects());
  }

  Future<void> _onMapCreated(MapboxMap map) async {
    _map = map;
    final center = widget.center;
    if (center != null) {
      await map.setCamera(_cameraFor(center));
    }
    map.addInteraction(
      TapInteraction.onMap((context) {
        final coordinates = context.point.coordinates;
        widget.onTap?.call(LatLng(coordinates.lat.toDouble(), coordinates.lng.toDouble()));
      }),
    );
    _circleManager = await map.annotations.createCircleAnnotationManager();
    _lineManager = await map.annotations.createPolylineAnnotationManager();
    await _renderMapObjects();
  }

  CameraOptions _cameraFor(LatLng point) => CameraOptions(
        center: Point(coordinates: Position(point.longitude, point.latitude)),
        zoom: widget.zoom,
      );

  void _moveCamera(LatLng point) {
    final map = _map;
    if (map != null) unawaited(map.setCamera(_cameraFor(point)));
  }

  Future<void> _renderMapObjects() async {
    final circles = _circleManager;
    final lines = _lineManager;
    if (circles == null || lines == null || _rendering) return;
    _rendering = true;
    try {
      await circles.deleteAll();
      await lines.deleteAll();

      final routeOptions = <PolylineAnnotationOptions>[];
      for (final route in widget.routeLines) {
        if (route.length < 2) continue;
        routeOptions.add(PolylineAnnotationOptions(
          geometry: LineString(
            coordinates: route
                .map((point) => Position(point.longitude, point.latitude))
                .toList(growable: false),
          ),
          lineColor: const Color(0xFF168BFF).toARGB32(),
          lineWidth: 5,
          lineOpacity: 0.95,
        ));
      }
      if (routeOptions.isNotEmpty) await lines.createMulti(routeOptions);

      final markers = <MoonrideMapMarker>[
        ...widget.markers,
        if (widget.driverPosition != null)
          MoonrideMapMarker(point: widget.driverPosition!, color: const Color(0xFF1769D2), radius: 10),
        if (widget.center != null)
          MoonrideMapMarker(point: widget.center!, color: const Color(0xFF168BFF), radius: 7),
        if (widget.pickup != null)
          MoonrideMapMarker(point: widget.pickup!, color: const Color(0xFF32C987), radius: 9),
        if (widget.destination != null)
          MoonrideMapMarker(point: widget.destination!, color: const Color(0xFFFFB52E), radius: 9),
      ];
      final circleOptions = markers.map((marker) => CircleAnnotationOptions(
        geometry: Point(coordinates: Position(marker.point.longitude, marker.point.latitude)),
        circleRadius: marker.radius,
        circleColor: marker.color.toARGB32(),
        circleStrokeColor: Colors.white.toARGB32(),
        circleStrokeWidth: 2,
      )).toList(growable: false);
      if (circleOptions.isNotEmpty) await circles.createMulti(circleOptions);
    } catch (error, stackTrace) {
      debugPrint('Mapbox annotation update failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      _rendering = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_mapboxPublicToken.isEmpty) {
      return ColoredBox(
        color: Theme.of(context).colorScheme.surface,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text(widget.emptyMessage, textAlign: TextAlign.center),
          ),
        ),
      );
    }

    return MapWidget(
      styleUri: MapboxStyles.DARK,
      viewport: CameraViewportState(
        center: Point(coordinates: Position(
          widget.center?.longitude ?? 0,
          widget.center?.latitude ?? 0,
        )),
        zoom: widget.center == null ? 1.8 : widget.zoom,
      ),
      onMapCreated: _onMapCreated,
    );
  }
}
