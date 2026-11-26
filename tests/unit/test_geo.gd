extends "res://tests/unit/test_base.gd"


func test_origin_projects_to_zero() -> void:
	var p := GeoProjection.project(GeoProjection.ORIGIN_LAT, GeoProjection.ORIGIN_LON)
	near(p.x, 0.0, 0.01, "east")
	near(p.y, 0.0, 0.01, "north")


func test_round_trip_airport() -> void:
	var p := GeoProjection.project(31.7226, 35.9932)
	var ll := GeoProjection.unproject(p.x, p.y)
	near(ll.x, 31.7226, 0.00002, "lat")
	near(ll.y, 35.9932, 0.00002, "lon")


func test_distance_matches_wgs84_geodesic() -> void:
	# Airport -> Abdoun Circle. Reference: geographiclib Geodesic.WGS84.Inverse
	# = 26939.7 m. (Spherical haversine says ~26996 m — 0.2% off, as expected
	# for a sphere; the projection is ellipsoidal.)
	var a := GeoProjection.to_world(31.7226, 35.9932)
	var b := GeoProjection.to_world(31.9466, 35.8830)
	var d := Vector2(a.x - b.x, a.z - b.z).length()
	near(d, 26939.7, 3.0, "projected distance vs WGS84 geodesic")
	var h := GeoProjection.haversine(31.7226, 35.9932, 31.9466, 35.8830)
	near(d, h, h * 0.005, "within 0.5% of spherical haversine")


func test_north_is_negative_z() -> void:
	var north := GeoProjection.to_world(31.96, 35.90)
	check(north.z < 0.0, "north of origin should have negative z")
	var east := GeoProjection.to_world(31.95, 35.91)
	check(east.x > 0.0, "east of origin should have positive x")


func test_dem_samples_amman_heights() -> void:
	var dem: DemGrid = load("res://data/geo/amman_dem.res")
	check(dem != null and dem.is_valid(), "DEM resource loads")
	var abdoun := GeoProjection.to_world(31.9466, 35.8830)
	var downtown := GeoProjection.to_world(31.9516, 35.9396)
	var ha := dem.sample(abdoun.x, abdoun.z)
	var hd := dem.sample(downtown.x, downtown.z)
	check(ha > 800.0 and ha < 1000.0, "Abdoun ~900 m (got %.0f)" % ha)
	check(hd > 650.0 and hd < 850.0, "Downtown ~750 m (got %.0f)" % hd)
	check(ha > hd + 80.0, "Abdoun sits well above Al-Balad")
