export type YandexRoutePoint = {
  latitude: number;
  longitude: number;
};

export type YandexRouteLeg = {
  distance_km: number;
  duration_minutes: number;
  route_geometry: {
    type: "LineString";
    coordinates: number[][];
  };
};

export type YandexPlace = {
  title: string;
  address: string;
  latitude: number;
  longitude: number;
};

function finiteCoordinate(value: unknown): value is number {
  return typeof value === "number" && Number.isFinite(value);
}

/**
 * Converts an address or coordinate pair into Yandex Geocoder results.
 * Keep the Yandex key on the Edge Function, never in the mobile client.
 */
export async function yandexGeocode(
  query: string,
  key: string,
  near?: { latitude: number; longitude: number },
  limit = 6,
): Promise<YandexPlace[]> {
  const url = new URL("https://geocode-maps.yandex.ru/v1");
  url.searchParams.set("apikey", key);
  url.searchParams.set("geocode", query);
  url.searchParams.set("lang", "en_US");
  url.searchParams.set("format", "json");
  url.searchParams.set("results", String(Math.max(1, Math.min(limit, 10))));
  if (near && finiteCoordinate(near.latitude) && finiteCoordinate(near.longitude)) {
    url.searchParams.set("ll", `${near.longitude},${near.latitude}`);
    url.searchParams.set("spn", "0.5,0.5");
  }

  const response = await fetch(url, { signal: AbortSignal.timeout(15000) });
  if (!response.ok) {
    const detail = await response.text();
    throw new Error(`Yandex Geocoder error ${response.status}: ${detail.slice(0, 220)}`);
  }

  const json = await response.json();
  const features = json?.response?.GeoObjectCollection?.featureMember;
  if (!Array.isArray(features)) return [];

  const places: YandexPlace[] = [];
  for (const feature of features) {
    const object = feature?.GeoObject;
    const position = object?.Point?.pos;
    if (typeof position !== "string") continue;
    const pair = position.trim().split(/\s+/).map(Number);
    if (pair.length < 2 || !finiteCoordinate(pair[0]) || !finiteCoordinate(pair[1])) continue;

    const title = String(object?.name ?? object?.metaDataProperty?.GeocoderMetaData?.text ?? query).trim();
    const address = String(object?.metaDataProperty?.GeocoderMetaData?.text ??
      [object?.description, object?.name].filter(Boolean).join(", ") ?? title).trim();

    places.push({
      title: title || query,
      address: address || title || query,
      longitude: pair[0],
      latitude: pair[1],
    });
  }
  return places;
}

/**
 * Returns a route leg for every adjacent pair of request points.
 * Yandex Router's polyline point order is latitude, longitude; stored
 * route_geometry uses GeoJSON longitude, latitude for existing clients.
 */
export async function yandexRoute(
  points: YandexRoutePoint[],
  key: string,
): Promise<YandexRouteLeg[]> {
  if (points.length < 2 || points.length > 50) {
    throw new Error("Yandex route must contain between 2 and 50 points.");
  }
  const waypoints = points.map((point) => {
    if (!finiteCoordinate(point.latitude) || point.latitude < -90 || point.latitude > 90 ||
        !finiteCoordinate(point.longitude) || point.longitude < -180 || point.longitude > 180) {
      throw new Error("Invalid Yandex route coordinates.");
    }
    return `${point.latitude},${point.longitude}`;
  }).join("|");

  const url = new URL("https://api.routing.yandex.net/v2/route");
  url.searchParams.set("apikey", key);
  url.searchParams.set("waypoints", waypoints);
  url.searchParams.set("mode", "driving");
  // Omitting traffic=disabled asks Yandex for current traffic data.
  const response = await fetch(url, { signal: AbortSignal.timeout(20000) });
  if (!response.ok) {
    const detail = await response.text();
    throw new Error(`Yandex Router error ${response.status}: ${detail.slice(0, 220)}`);
  }

  const json = await response.json();
  const legs = json?.route?.legs;
  if (!Array.isArray(legs) || legs.length !== points.length - 1) {
    throw new Error("Yandex Router returned an incomplete set of route legs.");
  }

  return legs.map((leg: any, index: number) => {
    if (leg?.status !== "OK" || !Array.isArray(leg?.steps)) {
      throw new Error(`Yandex Router could not build route segment ${index + 1}.`);
    }
    let distanceMeters = 0;
    let durationSeconds = 0;
    const coordinates: number[][] = [];
    for (const step of leg.steps) {
      if (finiteCoordinate(step?.length)) distanceMeters += step.length;
      if (finiteCoordinate(step?.duration)) durationSeconds += step.duration;
      const routePoints = step?.polyline?.points;
      if (!Array.isArray(routePoints)) continue;
      for (const pair of routePoints) {
        if (!Array.isArray(pair) || pair.length < 2 ||
            !finiteCoordinate(pair[0]) || !finiteCoordinate(pair[1])) continue;
        const coordinate = [pair[1], pair[0]];
        const previous = coordinates[coordinates.length - 1];
        if (!previous || previous[0] !== coordinate[0] || previous[1] !== coordinate[1]) {
          coordinates.push(coordinate);
        }
      }
    }
    if (distanceMeters <= 0 || durationSeconds <= 0 || coordinates.length < 2) {
      throw new Error(`Yandex Router returned incomplete geometry for segment ${index + 1}.`);
    }
    return {
      distance_km: Number((distanceMeters / 1000).toFixed(3)),
      duration_minutes: Number((durationSeconds / 60).toFixed(2)),
      route_geometry: {
        type: "LineString" as const,
        coordinates,
      },
    };
  });
}
