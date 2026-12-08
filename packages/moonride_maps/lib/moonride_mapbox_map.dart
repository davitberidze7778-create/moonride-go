import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mb;

/// Shared Mapbox SDK bootstrap. The public token is injected at build time
/// through MAPBOX_PUBLIC_TOKEN and is never committed to the repository.
const moonrideMapboxPublicToken =
    String.fromEnvironment('MAPBOX_PUBLIC_TOKEN');

void initializeMoonrideMapbox() {
  final tokenType = moonrideMapboxPublicToken.startsWith('pk.')
      ? 'public'
      : moonrideMapboxPublicToken.startsWith('sk.')
          ? 'secret-not-valid-for-client'
          : 'missing-or-unrecognized';
  debugPrint('MOONRIDE_MAPBOX token-present=${moonrideMapboxPublicToken.isNotEmpty} token-type=$tokenType');
  if (moonrideMapboxPublicToken.startsWith('pk.')) {
    mb.MapboxOptions.setAccessToken(moonrideMapboxPublicToken);
  }
}

/// One Mapbox renderer shared by MoonrideGo, MDriver and MOONRIDE.
/// Route quotes and dispatch remain backend-owned; this widget only renders
/// coordinates already supplied by the applications.
class MoonrideMapboxMap extends StatefulWidget {
  const MoonrideMapboxMap({
    super.key,
    this.center,
    this.pickup,
    this.destination,
    this.driverPosition,
    this.markers = const [],
    this.routeLines = const [],
    this.onTap,
    this.zoom = 15,
    this.emptyMessage = 'მდებარეობის საჩვენებლად ჩართე GPS.',
  });

  final LatLng? center;
  final LatLng? pickup;
  final LatLng? destination;
  final LatLng? driverPosition;
  final List<LatLng> markers;
  final List<List<LatLng>> routeLines;
  final ValueChanged<LatLng>? onTap;
  final double zoom;
  final String emptyMessage;

  @override
  State<MoonrideMapboxMap> createState() => _MoonrideMapboxMapState();
}

class _MoonrideMapboxMapState extends State<MoonrideMapboxMap> {
  mb.MapboxMap? _map;
  mb.CircleAnnotationManager? _circleManager;
  mb.PolylineAnnotationManager? _lineManager;
  String? _mapLoadError;
  bool _styleLoaded = false;
  bool _mapLoaded = false;
  Timer? _styleLoadWatchdog;
  bool _standardStyleConfigured = false;

  void _startStyleLoadWatchdog() {
    _styleLoadWatchdog?.cancel();
    _styleLoadWatchdog = Timer(const Duration(seconds: 18), () {
      if (mounted && !_mapLoaded && _mapLoadError == null) {
        setState(() => _mapLoadError = 'რუკის დეტალები დროულად ვერ ჩაიტვირთა.');
      }
    });
  }

  Future<void> _handleStyleLoaded() async {
    if (mounted) {
      setState(() {
        _styleLoaded = true;
        _mapLoadError = null;
      });
    }
    final map = _map;
    if (map != null && !_standardStyleConfigured) {
      try {
        await map.setStyleImportConfigProperty(
          'basemap',
          'lightPreset',
          'day',
        );
        await map.setStyleImportConfigProperty(
          'basemap',
          'show3dObjects',
          false,
        );
        _standardStyleConfigured = true;
      } catch (_) {
        // Keep the standard style defaults if a runtime setting is unavailable.
      }
    }
    if (!mounted) return;
    await _renderAnnotations();
    await _fitCameraToRoute();
  }

  Future<void> _handleMapLoaded() async {
    _styleLoadWatchdog?.cancel();
    if (mounted) {
      setState(() {
        _mapLoaded = true;
        _styleLoaded = true;
        _mapLoadError = null;
      });
    }
    await _renderAnnotations();
    await _fitCameraToRoute();
  }

  Future<void> _retryMapStyle() async {
    final map = _map;
    if (map == null) return;
    if (mounted) setState(() { _mapLoadError = null; _styleLoaded = false; _mapLoaded = false; });
    _standardStyleConfigured = false;
    _startStyleLoadWatchdog();
    try {
      await map.loadStyleURI(mb.MapboxStyles.STANDARD);
    } catch (_) {
      if (mounted) setState(() => _mapLoadError = 'რუკის ხელახლა ჩატვირთვა ვერ მოხერხდა.');
    }
  }

  @override
  void didUpdateWidget(covariant MoonrideMapboxMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    _renderAnnotations();

    // Once a route arrives, frame the whole route inside the part of the map
    // that remains visible above the passenger's bottom sheet.
    if (widget.routeLines != oldWidget.routeLines &&
        widget.routeLines.any((route) => route.length >= 2)) {
      _fitCameraToRoute();
      return;
    }

    final nextCenter = widget.center ?? widget.pickup;
    final oldCenter = oldWidget.center ?? oldWidget.pickup;
    if (nextCenter != null && nextCenter != oldCenter) {
      _map?.setCamera(mb.CameraOptions(
        center: mb.Point(
          coordinates: mb.Position(nextCenter.longitude, nextCenter.latitude),
        ),
        zoom: widget.zoom,
      ));
    }
  }

  Future<void> _onMapCreated(mb.MapboxMap map) async {
    _map = map;
    debugPrint('MOONRIDE_MAPBOX map-created');
    _startStyleLoadWatchdog();
    _circleManager = await map.annotations.createCircleAnnotationManager();
    _lineManager = await map.annotations.createPolylineAnnotationManager();
    map.addInteraction(mb.TapInteraction.onMap((context) {
      final coordinate = context.point.coordinates;
      widget.onTap?.call(LatLng(coordinate.lat.toDouble(), coordinate.lng.toDouble()));
    }));
    await _renderAnnotations();
    await _fitCameraToRoute();
  }

  Future<void> _fitCameraToRoute() async {
    final map = _map;
    if (map == null) return;

    final coordinates = <mb.Point>[];
    for (final route in widget.routeLines) {
      if (route.length < 2) continue;
      for (final point in route) {
        coordinates.add(mb.Point(
          coordinates: mb.Position(point.longitude, point.latitude),
        ));
      }
    }
    if (coordinates.length < 2) return;

    try {
      final screenHeight = MediaQuery.sizeOf(context).height;
      final camera = await map.cameraForCoordinatesPadding(
        coordinates,
        mb.CameraOptions(bearing: 0, pitch: 0),
        mb.MbxEdgeInsets(
          top: 104,
          left: 44,
          bottom: screenHeight * 0.64,
          right: 44,
        ),
        15.5,
        null,
      );
      await map.setCamera(camera);
    } catch (_) {
      // Keep the user's current camera if route framing is unavailable.
    }
  }

  Future<void> _renderAnnotations() async {
    final circles = _circleManager;
    final lines = _lineManager;
    if (circles == null || lines == null || !_styleLoaded) return;

    await circles.deleteAll();
    await lines.deleteAll();

    final circleOptions = <mb.CircleAnnotationOptions>[];
    void addPoint(LatLng? point, int color, double radius) {
      if (point == null) return;
      circleOptions.add(mb.CircleAnnotationOptions(
        geometry: mb.Point(
          coordinates: mb.Position(point.longitude, point.latitude),
        ),
        circleColor: color,
        circleRadius: radius,
        circleStrokeColor: Colors.white.value,
        circleStrokeWidth: 2,
      ));
    }

    addPoint(widget.center, Color(0xFF4B9BFF).value, 7);
    addPoint(widget.pickup, Color(0xFF32C987).value, 9);
    addPoint(widget.destination, Color(0xFFFFC45C).value, 9);
    addPoint(widget.driverPosition, Color(0xFF1769D2).value, 9);
    for (final point in widget.markers) {
      addPoint(point, Color(0xFF4B9BFF).value, 8);
    }
    if (circleOptions.isNotEmpty) {
      await circles.createMulti(circleOptions);
    }

    final lineOptions = <mb.PolylineAnnotationOptions>[];
    for (final route in widget.routeLines) {
      if (route.length < 2) continue;
      lineOptions.add(mb.PolylineAnnotationOptions(
        geometry: mb.LineString(coordinates: route
            .map((point) => mb.Position(point.longitude, point.latitude))
            .toList(growable: false)),
        lineColor: Color(0xFF168BFF).value,
        lineWidth: 5,
      ));
    }
    if (lineOptions.isNotEmpty) {
      await lines.createMulti(lineOptions);
    }
  }

  @override
  void dispose() {
    _styleLoadWatchdog?.cancel();
    _circleManager?.deleteAll();
    _lineManager?.deleteAll();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (moonrideMapboxPublicToken.isEmpty) {
      return ColoredBox(
        color: Theme.of(context).colorScheme.surface,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              'რუკის სერვისი კონფიგურაციის დასრულების შემდეგ ჩაირთვება.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final initialCenter = widget.center ?? widget.pickup;
    if (initialCenter == null) {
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

    return Stack(
      fit: StackFit.expand,
      children: [
        mb.MapWidget(
          key: const ValueKey('moonride-mapbox-map'),
          styleUri: mb.MapboxStyles.STANDARD,
          viewport: mb.CameraViewportState(
            center: mb.Point(
              coordinates: mb.Position(
                initialCenter.longitude,
                initialCenter.latitude,
              ),
            ),
            zoom: widget.zoom,
          ),
          onMapCreated: _onMapCreated,
          onStyleLoadedListener: (_) {
            debugPrint('MOONRIDE_MAPBOX style-loaded');
            _handleStyleLoaded();
          },
          onMapLoadErrorListener: (event) {
            final safeMessage = event.message
                .replaceAll(
                  RegExp(r'access_token=[^&\s]+'),
                  'access_token=[REDACTED]',
                )
                .replaceAll(
                  RegExp(r'pk\\.[A-Za-z0-9._-]+'),
                  'pk.[REDACTED]',
                )
                .replaceAll(
                  RegExp(r'sk\\.[A-Za-z0-9._-]+'),
                  'sk.[REDACTED]',
                );
            debugPrint('MOONRIDE_MAPBOX map-load-error: $safeMessage');
            if (mounted) {
              _styleLoadWatchdog?.cancel();
              setState(() {
                _styleLoaded = false;
                _mapLoaded = false;
                _mapLoadError = safeMessage.isEmpty
                    ? 'რუკის სტილის ჩატვირთვა ვერ მოხერხდა.'
                    : safeMessage;
              });
            }
          },
          onMapLoadedListener: (_) {
            debugPrint('MOONRIDE_MAPBOX map-loaded');
            _handleMapLoaded();
          },
        ),
        if (!_mapLoaded && _mapLoadError == null)
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [
                  BoxShadow(color: Color(0x22000000), blurRadius: 12),
                ],
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 10),
                  Text(
                    'რუკა იტვირთება...',
                    style: TextStyle(
                      color: Color(0xFF09213B),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (_mapLoadError != null)
          Center(
            child: Container(
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFF071B31).withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFFFC45C)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.map_outlined, color: Color(0xFFFFC45C), size: 32),
                  const SizedBox(height: 10),
                  const Text(
                    'რუკა ვერ ჩაიტვირთა',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'შეამოწმე ინტერნეტი და სცადე ხელახლა.',
                    style: TextStyle(color: Color(0xFFB9C9DD)),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    _mapLoadError!,
                    style: const TextStyle(
                      color: Color(0xFFFFD58A),
                      fontSize: 11,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _retryMapStyle,
                    icon: const Icon(Icons.refresh),
                    label: const Text('ხელახლა ჩატვირთვა'),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
