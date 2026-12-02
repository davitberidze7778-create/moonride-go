/// Provider-independent map and location contracts for MOONRIDE GO.
///
/// This file deliberately has no Mapbox, Yandex, TomTom, Google Maps, or
/// Flutter map SDK dependency. Business features can use these value objects
/// before a concrete map provider is selected and integrated.
library;

enum MoonrideMapProvider {
  unconfigured,
  mapbox,
  tomtom,
  yandex,
  openStreetMap,
}

class GeoPoint {
  const GeoPoint({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;

  bool get isValid =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180;

  @override
  bool operator ==(Object other) =>
      other is GeoPoint &&
      other.latitude == latitude &&
      other.longitude == longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);
}

class MapMarkerData {
  const MapMarkerData({
    required this.id,
    required this.position,
    this.label,
    this.kind = MapMarkerKind.generic,
  });

  final String id;
  final GeoPoint position;
  final String? label;
  final MapMarkerKind kind;
}

enum MapMarkerKind { generic, pickup, stop, destination, driver }

class RouteLegData {
  const RouteLegData({
    required this.sequence,
    required this.start,
    required this.end,
    this.distanceMeters,
    this.durationSeconds,
  });

  final int sequence;
  final GeoPoint start;
  final GeoPoint end;
  final double? distanceMeters;
  final double? durationSeconds;
}

class RoutePreviewData {
  const RoutePreviewData({
    required this.id,
    required this.legs,
    this.totalDistanceMeters,
    this.totalDurationSeconds,
    this.encodedGeometry,
    this.provider = MoonrideMapProvider.unconfigured,
  });

  final String id;
  final List<RouteLegData> legs;
  final double? totalDistanceMeters;
  final double? totalDurationSeconds;

  /// Optional provider-neutral geometry payload. It is not interpreted by
  /// the domain layer; a concrete adapter may decode it when appropriate.
  final String? encodedGeometry;
  final MoonrideMapProvider provider;
}

/// UI-facing boundary for a future map renderer.
///
/// Implementations belong in provider-specific adapter files. Repositories,
/// fare calculations, dispatch and trip state must never depend on an SDK.
abstract interface class MoonrideMapAdapter {
  MoonrideMapProvider get provider;

  Future<void> moveCamera(GeoPoint center, {double? zoom});

  Future<void> showMarkers(List<MapMarkerData> markers);

  Future<void> showRoute(RoutePreviewData route);

  Future<void> clearRoute();

  Future<void> dispose();
}
