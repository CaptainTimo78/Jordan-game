extends Node3D
## A sloped West-Amman street corner built entirely from the kit, used to
## demo and tune the Modern / Nostalgic switch. Also a "location" so the main
## game can drop the player here (Locations.go_to("render_test")).
##
## Shows: limestone shells and plinths on a slope, stacked balconies, arched
## windows, shopfronts with Arabic/English signs, roof forest of tanks/dishes,
## unfinished rebar floor, striped kerbs, lamps, palms, parked cars, a distant
## jebel for fog/haze, and an EraLayer pair (1990s kiosk THEN / glass café NOW).

@export var minute_of_day := 18.0 * 60.0 + 55.0

const SLOPE := 0.11


func _ready() -> void:
	_build_lighting()
	_build_ground()
	_build_streets()
	_build_buildings()
	_build_props()
	_build_far_jebel()
	_build_era_demo()
	_build_spawns()


static func ground_y(x: float, z: float) -> float:
	return -z * SLOPE + sin(x * 0.05) * 0.6 + cos(z * 0.07) * 0.4


func _build_lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	add_child(sun)
	var we := ModeEnvironment.new()
	we.name = "ModeEnvironment"
	we.modern_environment = load("res://render/environments/outdoor.tres")
	we.environment = we.modern_environment
	we.sun = sun
	add_child(we)
	var sky := SkyController.new()
	sky.name = "SkyController"
	sky.sun = sun
	sky.environment_node = we
	sky.fixed_minute = minute_of_day
	add_child(sky)


func _build_ground() -> void:
	var mb := MeshBuilder.new()
	mb.collide = true
	var step := 6.0
	var half := 150.0
	var x := -half
	while x < half:
		var z := -half
		while z < half:
			var p0 := Vector3(x, ground_y(x, z), z)
			var p1 := Vector3(x + step, ground_y(x + step, z), z)
			var p2 := Vector3(x + step, ground_y(x + step, z + step), z + step)
			var p3 := Vector3(x, ground_y(x, z + step), z + step)
			mb.quad("terrain", p0, p1, p2, p3, Vector3.UP)
			z += step
		x += step
	_add_mesh(mb, "Ground", true)


## Road along X at z = 0 and a side street climbing along Z at x = 20.
func _build_streets() -> void:
	var mb := MeshBuilder.new()
	mb.collide = true
	_street(mb, Vector3(-150, 0, 0), Vector3(150, 0, 0), 9.0)
	_street(mb, Vector3(20, 0, -150), Vector3(20, 0, -7.5), 7.0)
	_add_mesh(mb, "Streets", true)


func _street(mb: MeshBuilder, a: Vector3, b: Vector3, width: float) -> void:
	var dir := (b - a).normalized()
	var side := Vector3(-dir.z, 0, dir.x)
	var length := a.distance_to(b)
	var seg := 4.0
	var t := 0.0
	while t < length:
		var t1 := minf(t + seg, length)
		var c0 := a + dir * t
		var c1 := a + dir * t1
		var h0 := ground_y(c0.x, c0.z) + 0.05
		var h1 := ground_y(c1.x, c1.z) + 0.05
		var hw := width * 0.5
		var l0 := c0 + side * hw
		var r0 := c0 - side * hw
		var l1 := c1 + side * hw
		var r1 := c1 - side * hw
		mb.quad("asphalt", _y(r0, h0), _y(r1, h1), _y(l1, h1), _y(l0, h0), Vector3.UP)
		# Centre line dashes.
		if int(t / seg) % 2 == 0:
			var w := 0.12
			mb.quad("road_marking", _y(c0 - side * w, h0 + 0.01), _y(c1 - side * w, h1 + 0.01),
				_y(c1 + side * w, h1 + 0.01), _y(c0 + side * w, h0 + 0.01), Vector3.UP)
		for s: float in [-1.0, 1.0]:
			var kerb_in0 := c0 + side * hw * s
			var kerb_in1 := c1 + side * hw * s
			var kerb_out0 := c0 + side * (hw + 0.2) * s
			var kerb_out1 := c1 + side * (hw + 0.2) * s
			var walk0 := c0 + side * (hw + 2.8) * s
			var walk1 := c1 + side * (hw + 2.8) * s
			var kh := 0.17
			mb.quad("kerb_stripes", _y(kerb_in0, h0), _y(kerb_in1, h1), _y(kerb_in1, h1 + kh), _y(kerb_in0, h0 + kh), -side * s)
			mb.quad("kerb_stripes", _y(kerb_in0, h0 + kh), _y(kerb_in1, h1 + kh), _y(kerb_out1, h1 + kh), _y(kerb_out0, h0 + kh), Vector3.UP)
			mb.quad("sidewalk", _y(kerb_out0, h0 + kh), _y(kerb_out1, h1 + kh), _y(walk1, h1 + kh), _y(walk0, h0 + kh), Vector3.UP)
		t = t1


static func _y(p: Vector3, h: float) -> Vector3:
	return Vector3(p.x, h, p.z)


func _build_buildings() -> void:
	var abdoun: BuildingStyle = load("res://world/kit/styles/abdoun.tres")
	var old: BuildingStyle = load("res://world/kit/styles/jabal_amman.tres")
	# [center x, center z, width, depth, levels, style, shop?, seed]
	var specs := [
		[-34.0, -14.0, 16.0, 12.0, 4, abdoun, true, 11],
		[-14.0, -15.0, 14.0, 13.0, 5, abdoun, true, 23],
		[4.0, -14.5, 12.0, 12.0, 3, old, true, 37],
		[38.0, -15.0, 15.0, 13.0, 4, abdoun, false, 41],
		[58.0, -14.0, 14.0, 11.0, 3, old, true, 53],
		[-30.0, 14.0, 18.0, 12.0, 4, old, false, 67],
		[-8.0, 15.0, 14.0, 13.0, 3, abdoun, true, 71],
		[36.0, 15.5, 16.0, 14.0, 5, abdoun, false, 83],
		[2.0, -40.0, 14.0, 12.0, 4, old, false, 97],
		[38.0, -42.0, 14.0, 14.0, 3, abdoun, false, 101],
	]
	var out := KitOutput.new()
	for s in specs:
		var cx: float = s[0]
		var cz: float = s[1]
		var hw: float = s[2] * 0.5
		var hd: float = s[3] * 0.5
		var pts := PackedVector2Array([Vector2(cx - hw, cz - hd), Vector2(cx + hw, cz - hd), Vector2(cx + hw, cz + hd), Vector2(cx - hw, cz + hd)])
		var gmin := INF
		var gmax := -INF
		for p in pts:
			var g := ground_y(p.x, p.y)
			gmin = minf(gmin, g)
			gmax = maxf(gmax, g)
		# Edge facing the main road (z = 0): edge 2 for buildings north of it, edge 0 for south.
		var front := 2 if cz < 0.0 else 0
		BuildingAssembler.assemble(out, pts, gmin, gmax + 0.2, s[5], s[7], {
			"levels": s[4], "frontage_edges": [front], "shop_edges": [front] if s[6] else [], "shop_kind": "generic"})
	var holder := Node3D.new()
	holder.name = "Buildings"
	add_child(holder)
	out.build(holder)


func _build_props() -> void:
	var out := KitOutput.new()
	var x := -140.0
	while x < 140.0:
		for s: float in [-1.0, 1.0]:
			var z := s * 6.6
			var y := ground_y(x, z) + 0.22
			var basis := Basis(Vector3.UP, PI if s > 0.0 else 0.0)
			out.add_instance("street_lamp", Transform3D(basis, Vector3(x, y, z)))
		x += 24.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var car_colors := [Color(0.95, 0.95, 0.93), Color(0.95, 0.95, 0.93), Color(0.15, 0.15, 0.16), Color(0.6, 0.62, 0.64),
		Color(0.55, 0.08, 0.08), Color(0.12, 0.2, 0.4), Color(0.85, 0.85, 0.8)]
	for i in 14:
		var cx := rng.randf_range(-120.0, 120.0)
		if absf(cx - 20.0) < 9.0:
			continue
		var side := -1.0 if i % 2 == 0 else 1.0
		var z := side * 3.4
		var y := ground_y(cx, z) + 0.05
		var xf := Transform3D(Basis(Vector3.UP, PI * 0.5 + rng.randf_range(-0.05, 0.05)), Vector3(cx, y, z))
		match i % 4:
			0:
				out.add_instance("car_classic", xf, [Color(0.94, 0.93, 0.9), Color(0.55, 0.12, 0.1), Color(0.2, 0.22, 0.26)][rng.randi() % 3])
			1:
				out.add_instance("car_parked", xf, Color(0.96, 0.78, 0.12))
				out.add_instance("taxi_sign", xf)
			_:
				out.add_instance("car_parked", xf, car_colors[rng.randi() % car_colors.size()])
	for p: Vector3 in [Vector3(-22, 0, -7.6), Vector3(10, 0, -7.6), Vector3(-44, 0, 7.6), Vector3(28, 0, 7.6), Vector3(50, 0, -7.6)]:
		out.add_instance("tree_palm" if int(p.x) % 2 == 0 else "tree_olive",
			Transform3D(Basis(Vector3.UP, p.x), Vector3(p.x, ground_y(p.x, p.z) + 0.17, p.z)))
	out.add_instance("dumpster", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-6, ground_y(-6, -3.4) + 0.05, -3.4)))
	out.add_instance("dumpster", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(46, ground_y(46, 3.4) + 0.05, 3.4)))
	var sxf := Transform3D(Basis(Vector3.UP, 0.0), Vector3(16, ground_y(16, -7.2) + 0.17, -7.2))
	out.add_instance("street_sign", sxf)
	out.add_label("شارع الأميرة بسمة\nPrincess Basma St.", sxf.translated_local(Vector3(0, 2.45, 0.02)), Color(0.97, 0.97, 0.95), 22)
	out.add_instance("traffic_light", Transform3D(Basis(Vector3.UP, PI), Vector3(25.5, ground_y(25.5, -6.4) + 0.17, -6.4)))
	var bb := Transform3D(Basis(Vector3.UP, 0.3), Vector3(75, ground_y(75, -30), -30))
	out.add_instance("billboard", bb, Color(0.8, 0.25, 0.1))
	out.add_label("يلّا عمّان\nYALLA AMMAN", bb.translated_local(Vector3(0, 8.6, 0.2)), Color(1, 0.97, 0.9), 160)
	var holder := Node3D.new()
	holder.name = "StreetProps"
	add_child(holder)
	out.build(holder)


## A jebel across the wadi: low-poly hill covered in small white blocks.
func _build_far_jebel() -> void:
	var mb := MeshBuilder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var cx := 40.0
	var cz := -520.0
	var hill := func(x: float, z: float) -> float:
		var d := Vector2(x - cx, z - cz).length()
		return 60.0 * exp(-d * d / (260.0 * 260.0)) - 10.0
	var step := 30.0
	var x := -500.0
	while x < 600.0:
		var z := -900.0
		while z < -200.0:
			var p0 := Vector3(x, hill.call(x, z), z)
			var p1 := Vector3(x + step, hill.call(x + step, z), z)
			var p2 := Vector3(x + step, hill.call(x + step, z + step), z + step)
			var p3 := Vector3(x, hill.call(x, z + step), z + step)
			mb.quad("terrain", p0, p1, p2, p3, Vector3.UP)
			z += step
		x += step
	for i in 420:
		var p := Vector2(rng.randf_range(-350, 450), rng.randf_range(-800, -280))
		var h: float = hill.call(p.x, p.y)
		if h < 2.0:
			continue
		var size := Vector3(rng.randf_range(8, 16), rng.randf_range(6, 15), rng.randf_range(8, 14))
		mb.color = Color(1, 1, 1).lerp(Color(0.92, 0.86, 0.74), rng.randf())
		mb.box("limestone", Vector3(p.x, h + size.y * 0.5 - 1.0, p.y), size, Basis(Vector3.UP, rng.randf() * PI), true)
	mb.color = Color.WHITE
	_add_mesh(mb, "FarJebel", false)


## Same spot, two eras: the corner kiosk Sami remembers vs the café there now.
func _build_era_demo() -> void:
	var pos := Vector3(-48, ground_y(-48, -7.5) + 0.17, -7.6)
	var then_layer := EraLayer.new()
	then_layer.name = "Then_Kiosk"
	then_layer.era = EraLayer.Era.THEN
	then_layer.position = pos
	add_child(then_layer)
	var mb := MeshBuilder.new()
	mb.box("plaster", Vector3(0, 1.2, 0), Vector3(2.4, 2.4, 2.0))
	mb.box("metal_dark", Vector3(0, 2.5, 0.2), Vector3(2.9, 0.08, 2.6), Basis(Vector3.RIGHT, 0.12))
	mb.box("sign_board", Vector3(0, 2.15, 1.02), Vector3(2.2, 0.45, 0.05))
	mb.box("shutter", Vector3(0, 1.1, 1.01), Vector3(1.8, 1.0, 0.04))
	mb.box("metal_dark", Vector3(1.6, 1.0, 0.6), Vector3(0.35, 2.0, 0.3))
	var mi := MeshInstance3D.new()
	mi.mesh = mb.commit()
	then_layer.add_child(mi)
	var sign := Label3D.new()
	sign.text = "كشك أبو سمير — سجائر · كاسيت · بطاقات\nAbu Samir Kiosk — Smokes · Cassettes · Phone cards"
	sign.font = load("res://assets/ui/font_sign.tres")
	sign.font_size = 26
	sign.pixel_size = 0.006
	sign.position = Vector3(0, 2.15, 1.06)
	then_layer.add_child(sign)

	var now_layer := EraLayer.new()
	now_layer.name = "Now_Cafe"
	now_layer.era = EraLayer.Era.NOW
	now_layer.position = pos
	add_child(now_layer)
	var mb2 := MeshBuilder.new()
	mb2.box("glass", Vector3(0, 1.5, 0), Vector3(4.5, 3.0, 3.2))
	mb2.box("metal_dark", Vector3(0, 3.05, 0), Vector3(4.7, 0.12, 3.4))
	mb2.box("wood", Vector3(0, 0.5, 2.2), Vector3(3.0, 0.08, 0.9))
	var mi2 := MeshInstance3D.new()
	mi2.mesh = mb2.commit()
	now_layer.add_child(mi2)
	var sign2 := Label3D.new()
	sign2.text = "SPECIALTY COFFEE · قهوة مختصة"
	sign2.font = load("res://assets/ui/font_sign.tres")
	sign2.font_size = 30
	sign2.pixel_size = 0.006
	sign2.position = Vector3(0, 2.7, 1.62)
	now_layer.add_child(sign2)


func _build_spawns() -> void:
	var spawns := Node3D.new()
	spawns.name = "Spawns"
	add_child(spawns)
	var m := Marker3D.new()
	m.name = "default"
	m.position = Vector3(-60, ground_y(-60, 5.8) + 0.4, 5.8)
	m.rotation.y = -PI * 0.5
	spawns.add_child(m)


func _add_mesh(mb: MeshBuilder, node_name: String, with_collision: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mb.commit()
	add_child(mi)
	if with_collision:
		var body := StaticBody3D.new()
		body.name = node_name + "Collision"
		add_child(body)
		var cs := CollisionShape3D.new()
		cs.shape = mb.collision_shape()
		body.add_child(cs)
