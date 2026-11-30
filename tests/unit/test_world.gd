extends "res://tests/unit/test_base.gd"


func test_building_assembler_is_deterministic() -> void:
	var style: BuildingStyle = load("res://world/kit/styles/abdoun.tres")
	var pts := PackedVector2Array([Vector2(0, 0), Vector2(16, 0), Vector2(16, 12), Vector2(0, 12)])
	var a := KitOutput.new()
	var b := KitOutput.new()
	var ra := BuildingAssembler.assemble(a, pts, 900.0, 902.0, style, 1234, {"frontage_edges": [0], "shop_edges": [0]})
	var rb := BuildingAssembler.assemble(b, pts, 900.0, 902.0, style, 1234, {"frontage_edges": [0], "shop_edges": [0]})
	eq(ra.levels, rb.levels, "same levels")
	eq(a.instance_count(), b.instance_count(), "same kit pieces")
	check(a.instance_count() > 20, "a block gets plenty of kit pieces")
	check(a.instances.has("water_tank"), "roof has water tanks")
	check(ra.floor0 >= 902.0, "ground floor sits at the uphill side")
	check(a.shell.collision_faces.size() > 0, "shell has collision")


func test_kit_transforms_are_right_handed() -> void:
	# Both polygon windings, every edge direction: no mirrored pieces.
	var style: BuildingStyle = load("res://world/kit/styles/jabal_amman.tres")
	for pts in [PackedVector2Array([Vector2(0, 0), Vector2(16, 0), Vector2(16, 12), Vector2(0, 12)]),
			PackedVector2Array([Vector2(0, 0), Vector2(0, 12), Vector2(16, 12), Vector2(16, 0)]),
			PackedVector2Array([Vector2(0, 0), Vector2(10, -6), Vector2(18, 6), Vector2(6, 14)])]:
		var out := KitOutput.new()
		BuildingAssembler.assemble(out, pts, 0.0, 1.0, style, 77, {"frontage_edges": [0], "shop_edges": [0, 1, 2, 3]})
		for id in out.instances:
			for xf in out.instances[id].xf:
				check(xf.basis.determinant() > 0.0, "%s placed with a mirrored basis" % id)
		for l in out.labels:
			check(l.xf.basis.determinant() > 0.0, "sign label mirrored")


func test_tiny_footprints_are_skipped() -> void:
	var out := KitOutput.new()
	var r := BuildingAssembler.assemble(out, PackedVector2Array([Vector2(0, 0), Vector2(2, 0), Vector2(2, 2)]), 0, 0, BuildingStyle.new(), 1)
	check(r.is_empty(), "2 m² shed skipped")


func test_osm_fixture_parses() -> void:
	var osm := OsmData.new()
	eq(osm.load_file("res://tests/fixtures/synthetic_block.osm"), OK)
	check(osm.nodes.size() > 500, "nodes parsed")
	check(osm.ways_with("highway").size() >= 10, "roads parsed")
	check(osm.ways_with("building").size() >= 80, "buildings parsed")
	check(osm.nodes_with("shop").size() + osm.nodes_with("amenity").size() > 3, "shops parsed")


func test_imported_network_routes() -> void:
	var net: RoadNetwork = load("res://world/districts/placeholder_block_roads.res")
	check(net != null and net.edge_count() > 5, "network saved by importer")
	var a := net.nearest_node(net.node_pos[0] + Vector3(400, 0, 0))
	var b := net.nearest_node(net.node_pos[0] - Vector3(300, 0, 0))
	var route := net.find_route(a, b)
	check(not route.is_empty(), "A* finds a route across the block")
	var pts := net.route_points(route)
	check(pts.size() > 2, "route has geometry")


func test_trim_polyline() -> void:
	var pts := PackedVector3Array([Vector3(0, 0, 0), Vector3(10, 0, 0), Vector3(20, 0, 0)])
	var t := OsmImporter.trim_polyline(pts, 3.0, 4.0)
	near(t[0].x, 3.0, 0.001, "start trimmed")
	near(t[t.size() - 1].x, 16.0, 0.001, "end trimmed")
	check(OsmImporter.trim_polyline(pts, 10.0, 10.0).is_empty(), "fully consumed edge")


func test_placeholder_district_tiles_exist() -> void:
	var d: DistrictDef = load("res://world/districts/placeholder_block.tres")
	check(d != null and d.status == DistrictDef.Status.BUILT, "district built")
	check(d.tiles.size() > 0, "tiles listed")
	for c in d.tiles:
		check(ResourceLoader.exists(d.tile_path(c)), "tile %s saved" % c)


func test_lanes_keep_cars_off_parked_cars() -> void:
	# Parked cars sit with their centre at hw - 1.05 and are 1.8 m wide.
	for cls in ["residential", "secondary", "primary", "tertiary"]:
		var w: float = OsmImporter.ROAD_CLASSES[cls][0]
		var hw := w * 0.5
		var lane := RouteBuilder.lane_for(cls, w)
		var parked_inner := hw - 1.05 - 0.9
		check(lane + 0.9 < parked_inner + 0.05 or lane == 0.0, "%s: moving car (lane %.2f) clears parked cars (inner edge %.2f)" % [cls, lane, parked_inner])
		check(lane - 0.9 > -hw, "%s: stays on the road" % cls)
	eq(RouteBuilder.lane_for("residential", 6.5), 0.0, "narrow street: drive down the middle")


func test_placeholder_route_has_lanes_and_red_light() -> void:
	var r: Dictionary = RouteBuilder.build_opening_route()
	var pts: PackedVector3Array = r.points
	var lanes: PackedFloat32Array = r.get("lanes", PackedFloat32Array())
	eq(lanes.size(), pts.size(), "one lane offset per route point")
	if r.source == "placeholder":
		check(r.red_light > 0.0 and r.red_light < r.corridor_stop, "red light sits on the corridor before the city")
		near(lanes[0], 6.6, 0.01, "highway: middle lane")
		check(absf(lanes[lanes.size() - 1]) < 2.0, "city: near the centreline")


func test_street_crowd_finds_sidewalks() -> void:
	var crowd := StreetCrowd.new()
	crowd._load_networks()
	check(crowd.segments.size() > 10, "sidewalk segments from the imported network (%d)" % crowd.segments.size())
	var seg: Dictionary = crowd.segments[0]
	check((seg.pts as PackedVector3Array).size() >= 2, "segment has points")
	crowd.free()


func test_cars_never_drive_through_the_car_ahead() -> void:
	var c := Car.new()
	tree.root.add_child(c)
	var pts := PackedVector3Array([Vector3(0, 0, 0), Vector3(0, 0, -500)])
	c.set_route(pts)
	c.driving = true
	c.speed = 25.0
	c.lead_s = 30.0
	for k in 10:
		c._process(0.5)   # long frames: braking alone could overshoot
	check(c.s <= 30.0 - Car.FOLLOW_GAP + 0.01, "stopped behind the car ahead (s=%.2f)" % c.s)
	c.lead_s = INF
	c.stop_at(60.0)
	for k in 20:
		c._process(0.5)
	check(c.s <= 60.01, "and never through a red light (s=%.2f)" % c.s)
	c.queue_free()


func test_home_building_spawns_are_defined() -> void:
	var home: Dictionary = al("Locations").get_def("amman").get("home_building", {})
	check(not home.is_empty(), "amman has a home building")
	var apt: Dictionary = al("Locations").get_def("apartment")
	eq(str(apt.get("world", "")), "amman", "the flat lives in the amman world")
	check(apt.spawns.default.has("home"), "flat spawn is a home-building marker")
	eq(al("Locations").world_of("apartment"), "amman", "world_of resolves the flat")
