// Coordinate helpers for mainland-China map display.
// WGS-84 (GPS) coordinates are converted to GCJ-02 for display on mainland
// tiles; Taiwan and overseas areas stay on WGS-84 with OSM tiles.
// Standard WGS-84 / GCJ-02 conversion and public AutoNavi tile helpers.

const PI = 3.1415926535897932384626;
const A = 6378245.0; // Semi-major axis
const EE = 0.00669342162296594323; // Flattening

export function isTaiwan(lat: number, lng: number): boolean {
  return lng > 119.0 && lng < 122.5 && lat > 21.5 && lat < 25.5;
}

export function outOfChina(lng: number, lat: number): boolean {
  return !(lng > 73.68 && lng < 135.03 && lat > 18.2 && lat < 53.46);
}

export function isInChinaMainland(lat: number, lng: number): boolean {
  return !isTaiwan(lat, lng) && !outOfChina(lng, lat);
}

function transformLat(x: number, y: number): number {
  let ret = -100.0 + 2.0 * x + 3.0 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * Math.sqrt(Math.abs(x));
  ret += (20.0 * Math.sin(6.0 * x * PI) + 20.0 * Math.sin(2.0 * x * PI)) * 2.0 / 3.0;
  ret += (20.0 * Math.sin(y * PI) + 40.0 * Math.sin(y / 3.0 * PI)) * 2.0 / 3.0;
  ret += (160.0 * Math.sin(y / 12.0 * PI) + 320 * Math.sin(y * PI / 30.0)) * 2.0 / 3.0;
  return ret;
}

function transformLng(x: number, y: number): number {
  let ret = 300.0 + x + 2.0 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * Math.sqrt(Math.abs(x));
  ret += (20.0 * Math.sin(6.0 * x * PI) + 20.0 * Math.sin(2.0 * x * PI)) * 2.0 / 3.0;
  ret += (20.0 * Math.sin(x * PI) + 40.0 * Math.sin(x / 3.0 * PI)) * 2.0 / 3.0;
  ret += (150.0 * Math.sin(x / 12.0 * PI) + 300.0 * Math.sin(x / 30.0 * PI)) * 2.0 / 3.0;
  return ret;
}

function delta(lat: number, lng: number): { dLat: number; dLng: number } {
  let dLat = transformLat(lng - 105.0, lat - 35.0);
  let dLng = transformLng(lng - 105.0, lat - 35.0);
  const radLat = (lat / 180.0) * PI;
  let magic = Math.sin(radLat);
  magic = 1 - EE * magic * magic;
  const sqrtMagic = Math.sqrt(magic);
  dLat = (dLat * 180.0) / (((A * (1 - EE)) / (magic * sqrtMagic)) * PI);
  dLng = (dLng * 180.0) / ((A / sqrtMagic) * Math.cos(radLat) * PI);
  return { dLat, dLng };
}

export function wgs84ToGcj02(lat: number, lng: number): { lat: number; lng: number } {
  if (!isInChinaMainland(lat, lng)) {
    return { lat, lng };
  }
  const { dLat, dLng } = delta(lat, lng);
  return { lat: lat + dLat, lng: lng + dLng };
}

export function gcj02ToWgs84(lat: number, lng: number): { lat: number; lng: number } {
  if (!isInChinaMainland(lat, lng)) {
    return { lat, lng };
  }
  // Fixed-point iteration of the standard one-step inverse
  // (lat * 2 - mglat, lng * 2 - mglng): a single step leaves up to ~2e-5
  // degrees of error in some mainland cities, so re-apply the delta at the
  // estimated WGS-84 point until the round-trip error is well below 1e-5.
  let wgsLat = lat;
  let wgsLng = lng;
  for (let i = 0; i < 3; i++) {
    const { dLat, dLng } = delta(wgsLat, wgsLng);
    wgsLat = lat - dLat;
    wgsLng = lng - dLng;
  }
  return { lat: wgsLat, lng: wgsLng };
}

export function getTileLayerConfig(lat: number, lng: number) {
  if (isInChinaMainland(lat, lng)) {
    return {
      regionKey: 'CN' as const,
      url: 'https://webrd0{s}.is.autonavi.com/appmaptile?lang=zh_cn&size=1&scale=1&style=8&x={x}&y={y}&z={z}',
      subdomains: '1234',
      attribution: '&copy; AutoNavi',
    };
  }
  return {
    regionKey: 'OSM' as const,
    url: 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
    subdomains: 'abc',
    attribution: '&copy; OpenStreetMap contributors',
  };
}
