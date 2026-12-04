export type MapboxRoutePoint = {
  latitude: number;
  longitude: number;
};

export type MapboxRouteLeg = {
  distance_km: number;
  duration_minutes: number;
  route_geometry: {
    type: "LineString";
    coordinates: number[][];
  };
};

export type MapboxPlace = {
  title: string;
  address: string;
  latitude: number;
  longitude: number;
  mapbox_id?: string;
};

function assertCoordinate(point: MapboxRoutePoint): void {
  if (!Number.isFinite(point.latitude) || point.latitude < -90 || point.latitude > 90 ||
      !Number.isFinite(point.longitude) || point.longitude < -180 || point.longitude > 180) {
    throw new Error("Invalid Mapbox coordinates.");
  }
}

async function mapboxJson(url: URL, label: string): Promise<Record<string, any>> {
  const response = await fetch(url);
  const raw = await response.text();
  if (!response.ok) {
    throw new Error(`Mapbox ${label} error ${response.status}: ${raw.slice(0, 240)}`);
  }
  let data: Record<string, any>;
  try {
    data = JSON.parse(raw);
  } catch {
    throw new Error(`Mapbox ${label} returned invalid JSON.`);
  }
  return data;
}

/** Forward-geocode addresses with permanent storage rights for saved ride points. */
export async function mapboxSearchPlaces(
  query: string,
  token: string,
  near?: MapboxRoutePoint,
  limit = 6,
  language = "ka,en,ru,tr",
): Promise<MapboxPlace[]> {
  const clean = query.trim().slice(0, 256);
  if (clean.length < 2) return [];
  if (near) assertCoordinate(near);

  const url = new URL("https://api.mapbox.com/search/geocode/v6/forward");
  url.searchParams.set("q", clean);
  url.searchParams.set("access_token", token);
  url.searchParams.set("limit", String(Math.max(1, Math.min(limit, 10))));
  url.searchParams.set("types", "address,street,place,neighborhood,locality,postcode");
  url.searchParams.set("permanent", "true");
  url.searchParams.set("language", language);
  if (near) url.searchParams.set("proximity", `${near.longitude},${near.latitude}`);

  const data = await mapboxJson(url, "Search Box");
  const features = Array.isArray(data.features) ? data.features : [];
  return features.flatMap((feature: any) => {
    const coordinates = feature?.geometry?.coordinates;
    const properties = feature?.properties ?? {};
    const longitude = Array.isArray(coordinates) ? Number(coordinates[0]) : Number(properties?.coordinates?.longitude);
    const latitude = Array.isArray(coordinates) ? Number(coordinates[1]) : Number(properties?.coordinates?.latitude);
    if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) return [];
    const title = String(properties.name ?? properties.name_preferred ?? properties.full_address ?? "").trim();
    const address = String(properties.full_address ?? properties.place_formatted ?? title).trim();
    if (!title && !address) return [];
    return [{
      title: title || address,
      address: address || title,
      latitude,
      longitude,
      mapbox_id: typeof properties.mapbox_id === "string" ? properties.mapbox_id : undefined,
    }];
  });
}

/** Reverse geocode a point with permanent storage rights for saved ride points. */
export async function mapboxReverseGeocode(
  longitude: number,
  latitude: number,
  token: string,
  language = "ka,en,ru,tr",
): Promise<MapboxPlace[]> {
  const point = { longitude, latitude };
  assertCoordinate(point);
  const url = new URL("https://api.mapbox.com/search/geocode/v6/reverse");
  url.searchParams.set("longitude", String(longitude));
  url.searchParams.set("latitude", String(latitude));
  url.searchParams.set("limit", "1");
  url.searchParams.set("access_token", token);
  url.searchParams.set("permanent", "true");
  url.searchParams.set("language", language);
  const data = await mapboxJson(url, "reverse geocoding");
  const feature = Array.isArray(data.features) ? data.features[0] : undefined;
  if (!feature) return [];
  const properties = feature.properties ?? {};
  const coordinates = feature.geometry?.coordinates;
  const resolvedLongitude = Array.isArray(coordinates) ? Number(coordinates[0]) : longitude;
  const resolvedLatitude = Array.isArray(coordinates) ? Number(coordinates[1]) : latitude;
  const title = String(properties.name ?? properties.name_preferred ?? properties.full_address ?? "").trim();
  const address = String(properties.full_address ?? properties.place_formatted ?? title).trim();
  return [{
    title: title || address || `${latitude}, ${longitude}`,
    address: address || title || `${latitude}, ${longitude}`,
    latitude: resolvedLatitude,
    longitude: resolvedLongitude,
    mapbox_id: typeof properties.mapbox_id === "string" ? properties.mapbox_id : undefined,
  }];
}

/** Returns one road-routed Mapbox Directions leg for each consecutive pair. */
export async function mapboxRoute(
  points: MapboxRoutePoint[],
  token: string,
): Promise<MapboxRouteLeg[]> {
  if (points.length < 2 || points.length > 25) {
    throw new Error("Mapbox route must contain between 2 and 25 points.");
  }
  points.forEach(assertCoordinate);

  const legs: MapboxRouteLeg[] = [];
  for (let index = 0; index < points.length - 1; index++) {
    const start = points[index];
    const end = points[index + 1];
    const coordinates = `${start.longitude},${start.latitude};${end.longitude},${end.latitude}`;
    const url = new URL(`https://api.mapbox.com/directions/v5/mapbox/driving-traffic/${coordinates}`);
    url.searchParams.set("access_token", token);
    url.searchParams.set("geometries", "geojson");
    url.searchParams.set("overview", "full");
    url.searchParams.set("steps", "false");
    url.searchParams.set("annotations", "distance,duration,congestion");

    const data = await mapboxJson(url, "Directions");
    const route = Array.isArray(data.routes) ? data.routes[0] : undefined;
    const geometry = route?.geometry;
    if (!route || !Number.isFinite(route.distance) || !Number.isFinite(route.duration) ||
        geometry?.type !== "LineString" || !Array.isArray(geometry.coordinates) || geometry.coordinates.length < 2) {
      throw new Error(`Mapbox Directions returned an incomplete route segment ${index + 1}.`);
    }
    legs.push({
      distance_km: Number((route.distance / 1000).toFixed(3)),
      duration_minutes: Number((route.duration / 60).toFixed(2)),
      route_geometry: {
        type: "LineString",
        coordinates: geometry.coordinates.map((pair: any[]) => [Number(pair[0]), Number(pair[1])]),
      },
    });
  }
  return legs;
}
