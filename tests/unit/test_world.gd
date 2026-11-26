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
