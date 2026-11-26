class_name GeoProjection
extends RefCounted
## WGS84 <-> game-world metres.
##
## Transverse Mercator centred on ORIGIN_LON (scale 1.0), with northing measured
## from ORIGIN_LAT. Accurate to centimetres over the whole slice (airport is
## ~25 km from the origin). Game axes: +X = east, -Z = north, +Y = up
## (metres above sea level). Formulas: Snyder, "Map Projections — A Working
## Manual" (USGS PP 1395), §8.

const ORIGIN_LAT := 31.95
const ORIGIN_LON := 35.90

const A := 6378137.0
const F := 1.0 / 298.257223563
const E2 := F * (2.0 - F)
const EP2 := E2 / (1.0 - E2)


static func _meridian_arc(phi: float) -> float:
	var e4 := E2 * E2
	var e6 := e4 * E2
	return A * ((1.0 - E2 / 4.0 - 3.0 * e4 / 64.0 - 5.0 * e6 / 256.0) * phi
		- (3.0 * E2 / 8.0 + 3.0 * e4 / 32.0 + 45.0 * e6 / 1024.0) * sin(2.0 * phi)
		+ (15.0 * e4 / 256.0 + 45.0 * e6 / 1024.0) * sin(4.0 * phi)
		- (35.0 * e6 / 3072.0) * sin(6.0 * phi))


## Returns (east, north) in metres from the origin. Uses doubles internally.
static func project(lat: float, lon: float) -> Vector2:
	var phi := deg_to_rad(lat)
	var lam := deg_to_rad(lon - ORIGIN_LON)
	var sinp := sin(phi)
	var cosp := cos(phi)
	var n := A / sqrt(1.0 - E2 * sinp * sinp)
	var t := tan(phi) * tan(phi)
	var c := EP2 * cosp * cosp
	var a := lam * cosp
	var a2 := a * a
	var x := n * (a + (1.0 - t + c) * a2 * a / 6.0
		+ (5.0 - 18.0 * t + t * t + 72.0 * c - 58.0 * EP2) * a2 * a2 * a / 120.0)
	var y := _meridian_arc(phi) - _meridian_arc(deg_to_rad(ORIGIN_LAT)) + n * tan(phi) * (a2 / 2.0
		+ (5.0 - t + 9.0 * c + 4.0 * c * c) * a2 * a2 / 24.0
		+ (61.0 - 58.0 * t + t * t + 600.0 * c - 330.0 * EP2) * a2 * a2 * a2 / 720.0)
	return Vector2(x, y)


## Inverse of project(): (east, north) metres -> Vector2(lat, lon) degrees.
static func unproject(east: float, north: float) -> Vector2:
	var m := _meridian_arc(deg_to_rad(ORIGIN_LAT)) + north
	var e4 := E2 * E2
	var e6 := e4 * E2
	var mu := m / (A * (1.0 - E2 / 4.0 - 3.0 * e4 / 64.0 - 5.0 * e6 / 256.0))
	var e1 := (1.0 - sqrt(1.0 - E2)) / (1.0 + sqrt(1.0 - E2))
	var phi1 := mu + (3.0 * e1 / 2.0 - 27.0 * pow(e1, 3) / 32.0) * sin(2.0 * mu) \
		+ (21.0 * e1 * e1 / 16.0 - 55.0 * pow(e1, 4) / 32.0) * sin(4.0 * mu) \
		+ (151.0 * pow(e1, 3) / 96.0) * sin(6.0 * mu) \
		+ (1097.0 * pow(e1, 4) / 512.0) * sin(8.0 * mu)
	var s1 := sin(phi1)
	var c1v := cos(phi1)
	var c1 := EP2 * c1v * c1v
	var t1 := tan(phi1) * tan(phi1)
	var n1 := A / sqrt(1.0 - E2 * s1 * s1)
	var r1 := A * (1.0 - E2) / pow(1.0 - E2 * s1 * s1, 1.5)
	var d := east / n1
	var d2 := d * d
	var phi := phi1 - (n1 * tan(phi1) / r1) * (d2 / 2.0
		- (5.0 + 3.0 * t1 + 10.0 * c1 - 4.0 * c1 * c1 - 9.0 * EP2) * d2 * d2 / 24.0
		+ (61.0 + 90.0 * t1 + 298.0 * c1 + 45.0 * t1 * t1 - 252.0 * EP2 - 3.0 * c1 * c1) * d2 * d2 * d2 / 720.0)
	var lam := (d - (1.0 + 2.0 * t1 + c1) * d2 * d / 6.0
		+ (5.0 - 2.0 * c1 + 28.0 * t1 - 3.0 * c1 * c1 + 8.0 * EP2 + 24.0 * t1 * t1) * d2 * d2 * d / 120.0) / c1v
	return Vector2(rad_to_deg(phi), ORIGIN_LON + rad_to_deg(lam))


## Lat/lon (+ elevation) -> game world position (global frame, before floating origin).
static func to_world(lat: float, lon: float, elevation := 0.0) -> Vector3:
	var p := project(lat, lon)
	return Vector3(p.x, elevation, -p.y)


static func world_to_latlon(world: Vector3) -> Vector2:
	return unproject(world.x, -world.z)


## Great-circle distance in metres (for tests / sanity checks).
static func haversine(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
	var r := 6371008.8
	var dlat := deg_to_rad(lat2 - lat1)
	var dlon := deg_to_rad(lon2 - lon1)
	var h := sin(dlat / 2.0) ** 2 + cos(deg_to_rad(lat1)) * cos(deg_to_rad(lat2)) * sin(dlon / 2.0) ** 2
	return 2.0 * r * asin(sqrt(h))
