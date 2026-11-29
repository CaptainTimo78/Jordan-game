extends Node3D
## Queen Alia International Airport — arrivals greybox (walk-through order,
## north to south): gate lounge -> corridor -> passport control -> baggage
## hall -> customs -> arrivals hall -> curb.
##
## Eras: NOW shows a high ceiling of shallow concrete domes (the terminal
## that opened in 2013); THEN (Nostalgic / memory) shows the low tiled
## ceiling, wood panelling, strip lights and a payphone Sami remembers.
## Layout is a stylised greybox, not a survey of the real building.

signal bag_collected

const BAG_DELAY := 14.0

var bags: Array = []          # [{node, t}]
var player_bag: Node3D
var bag_spawned := false
var _bag_timer := -1.0
var _announce_timer := 25.0
var mohammed: NPC
var mohammed_car: Car
var touts: Array[NPC] = []
var passport_gate: StaticBody3D

var _mb_static: MeshBuilder
var _mb_now: MeshBuilder
var _mb_then: MeshBuilder


func _ready() -> void:
	_mb_static = MeshBuilder.new()
	_mb_static.collide = true
	_mb_now = MeshBuilder.new()
	_mb_then = MeshBuilder.new()
	_lighting()
	_floor_and_walls()
	_gate_lounge()
	_corridor()
	_immigration()
	_baggage_hall()
	_customs()
	_arrivals_hall()
	_curb()
	_ceilings()
	_tree_columns()
	_duty_free()
	_flight_boards()
	_amenity_signs()
	_flags()
	_planters()
	_commit_geometry()
	_spawns_and_triggers()
	_people()
	_crowd_flows()
	AudioDirector.set_ambience("airport")


# --- helpers ---------------------------------------------------------------------------

func _wall(x0: float, z0: float, x1: float, z1: float, h := 9.0, mat := "wall_terminal", t := 0.3) -> void:
	var c := Vector3((x0 + x1) * 0.5, h * 0.5, (z0 + z1) * 0.5)
	var size := Vector3(maxf(absf(x1 - x0), t), h, maxf(absf(z1 - z0), t))
	_mb_static.box(mat, c, size)


func _sign(text: String, pos: Vector3, yaw := 0.0, size := 48, color := Color(1, 1, 1), board := "signage_green", board_size := Vector2(4.0, 0.9)) -> void:
	if board != "":
		_mb_static.collide = false
		_mb_static.box(board, pos + Basis(Vector3.UP, yaw) * Vector3(0, 0, -0.06), Vector3(board_size.x, board_size.y, 0.08), Basis(Vector3.UP, yaw))
		_mb_static.collide = true
	var l := Label3D.new()
	l.text = text
	l.font = load("res://assets/ui/font_sign.tres")
	l.font_size = size
	l.pixel_size = 0.005
	l.modulate = color
	l.position = pos
	l.rotation.y = yaw
	add_child(l)


func _light(pos: Vector3, energy := 1.6, rng := 22.0, col := Color(1.0, 0.93, 0.82)) -> void:
	var o := OmniLight3D.new()
	o.position = pos
	o.light_energy = energy
	o.omni_range = rng
	o.light_color = col
	add_child(o)


# --- build -----------------------------------------------------------------------------

func _lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	add_child(sun)
	var we := ModeEnvironment.new()
	we.name = "ModeEnvironment"
	we.modern_environment = load("res://render/environments/interior.tres")
	we.environment = we.modern_environment
	we.sun = sun
	add_child(we)
	var sky := SkyController.new()
	sky.name = "SkyController"
	sky.sun = sun
	sky.environment_node = we
	sky.interior = true
	add_child(sky)
	for z in [10.0, 45.0, 85.0, 115.0, 135.0, 165.0, 182.0]:
		for x in [-14.0, 0.0, 14.0]:
			if z == 45.0 and x != 0.0:
				continue
			_light(Vector3(x, 6.5, z), 1.3, 20.0)


func _floor_and_walls() -> void:
	# Floor in 6 m quads (big single quads warp badly in affine Nostalgic mode).
	var x := -30.0
	while x < 30.0:
		var z := -2.0
		while z < 190.0:
			_mb_static.quad("floor_terminal", Vector3(x, 0, z), Vector3(x + 6, 0, z), Vector3(x + 6, 0, z + 6), Vector3(x, 0, z + 6), Vector3.UP)
			z += 6.0
		x += 6.0
	# Outer shell.
	_wall(-30, -2, -30, 190)
	_wall(30, -2, 30, 190)
	_wall(-30, -2, 30, -2)
	# Exit glass wall at z = 190 with the sliding-door gap x -4..4.
	_mb_static.box("glass", Vector3(-17, 3.5, 190), Vector3(26, 7, 0.2))
	_mb_static.box("glass", Vector3(17, 3.5, 190), Vector3(26, 7, 0.2))
	_mb_static.box("metal_dark", Vector3(0, 7.2, 190), Vector3(60, 0.6, 0.4))


func _gate_lounge() -> void:
	# Gate lounge z -2..20 (x -30..30) with a window wall west onto the apron.
	_wall(-30, 20, -4, 20, 9.0)
	_wall(4, 20, 30, 20, 9.0)
	_mb_static.box("glass", Vector3(-29.8, 3.5, 9), Vector3(0.2, 6.5, 20))
	for row in 4:
		for i in 6:
			var px := -20.0 + i * 3.0
			var pz := 4.0 + row * 3.5
			_mb_static.box("fabric_sofa", Vector3(px, 0.45, pz), Vector3(2.4, 0.12, 0.6))
			_mb_static.box("fabric_sofa", Vector3(px, 0.8, pz + 0.3), Vector3(2.4, 0.6, 0.1))
			_mb_static.box("metal_dark", Vector3(px, 0.2, pz), Vector3(2.2, 0.4, 0.08))
	_sign("بوابة ٧  ·  GATE 7", Vector3(-14, 4.2, -1.8), 0.0, 64, Color(1, 1, 1), "signage_yellow", Vector2(5, 1.1))
	# Apron outside the window with the aircraft you just got off.
	var apron := MeshBuilder.new()
	apron.quad("asphalt_highway", Vector3(-120, -0.05, -40), Vector3(-30.5, -0.05, -40), Vector3(-30.5, -0.05, 60), Vector3(-120, -0.05, 60), Vector3.UP)
	apron.color = Color(0.92, 0.92, 0.9)
	apron.cylinder("car_paint", Vector3(-48, 4.2, -18), 2.0, 38.0, 14, Vector3.BACK)
	apron.box("car_paint", Vector3(-48, 3.6, 2), Vector3(34, 0.4, 5))
	apron.box("car_paint", Vector3(-48, 8.0, 17), Vector3(0.4, 7, 4))
	apron.box("car_paint", Vector3(-48, 4.6, 18), Vector3(12, 0.3, 3))
	apron.color = Color.WHITE
	apron.box("concrete_raw", Vector3(-37, 4.5, 6), Vector3(14, 2.6, 2.8))
	var mi := MeshInstance3D.new()
	mi.mesh = apron.commit()
	add_child(mi)


func _corridor() -> void:
	_wall(-4, 20, -4, 70, 4.5)
	_wall(4, 20, 4, 70, 4.5)
	_mb_static.box("ceiling_old", Vector3(0, 4.6, 45), Vector3(8.6, 0.2, 50))
	_mb_static.collide = false
	_mb_static.box("rubber_belt", Vector3(-2, 0.06, 45), Vector3(1.4, 0.12, 40))
	_mb_static.box("metal_dark", Vector3(-1.2, 0.5, 45), Vector3(0.08, 1.0, 40))
	_mb_static.collide = true
	var ads := [
		["أهلاً بكم في الأردن\nWELCOME TO JORDAN", 28.0],
		["البتراء\nPETRA", 40.0],
		["وادي رم\nWADI RUM", 52.0],
		["البحر الميت\nTHE DEAD SEA", 64.0],
	]
	for a in ads:
		_sign(a[0], Vector3(3.8, 2.2, a[1]), -PI * 0.5, 56, Color(1, 0.97, 0.9), "sign_board", Vector2(6.0, 2.2))


func _immigration() -> void:
	_wall(-30, 70, -4, 70, 9.0)
	_wall(4, 70, 30, 70, 9.0)
	_wall(-30, 100, -2, 100, 9.0)
	_wall(2, 100, 30, 100, 9.0)
	# Booth row at z = 94; only the centre booth's lane (x≈1.6) leads through.
	for bx in [-12.0, -6.0, 0.0, 6.0, 12.0]:
		_mb_static.box("wood", Vector3(bx, 0.6, 94), Vector3(2.4, 1.2, 2.0))
		_mb_static.box("glass", Vector3(bx, 1.75, 93.05), Vector3(2.4, 1.1, 0.06))
		_mb_static.box("metal_dark", Vector3(bx, 2.35, 94), Vector3(2.6, 0.1, 2.2))
		_sign(str(int((bx + 12.0) / 6.0) + 1), Vector3(bx, 2.7, 92.9), PI, 80, Color(1, 1, 1), "signage_green", Vector2(0.8, 0.6))
	for gx in [-15.0, -9.0, -3.0, 3.0, 9.0, 15.0]:
		if gx == 3.0:
			continue
		_mb_static.box("metal_dark", Vector3(gx, 0.55, 94), Vector3(3.6, 1.1, 0.1))
	passport_gate = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 1.1, 0.2)
	cs.shape = box
	passport_gate.add_child(cs)
	passport_gate.position = Vector3(2.1, 0.55, 94)
	var gm := MeshInstance3D.new()
	var gmb := MeshBuilder.new()
	gmb.box("signage_yellow", Vector3.ZERO, Vector3(1.8, 0.12, 0.08))
	gmb.box("metal_dark", Vector3(-0.9, 0, 0), Vector3(0.1, 1.1, 0.1))
	gm.mesh = gmb.commit()
	passport_gate.add_child(gm)
	add_child(passport_gate)
	# Queue posts with ribbons.
	_mb_static.collide = false
	for lane in 3:
		var lx := -10.0 + lane * 10.0
		for k in 5:
			var pz := 76.0 + k * 3.0
			for sx in [-1.2, 1.2]:
				_mb_static.cylinder("metal_dark", Vector3(lx + sx, 0, pz), 0.05, 1.0, 6)
			_mb_static.box("fabric_red", Vector3(lx - 1.2, 0.92, pz + 1.5), Vector3(0.04, 0.06, 3.0))
			_mb_static.box("fabric_red", Vector3(lx + 1.2, 0.92, pz + 1.5), Vector3(0.04, 0.06, 3.0))
	_mb_static.collide = true
	_sign("جوازات أردنية\nJORDANIAN PASSPORTS", Vector3(-10, 5.0, 72), PI, 52, Color(1, 1, 1), "signage_green", Vector2(6.0, 1.6))
	_sign("جميع الجوازات\nALL PASSPORTS", Vector3(10, 5.0, 72), PI, 52, Color(1, 1, 1), "signage_green", Vector2(6.0, 1.6))


func _baggage_hall() -> void:
	_wall(-30, 147, -10, 147, 9.0)
	_wall(-2, 147, 2, 147, 9.0)
	_wall(10, 147, 30, 147, 9.0)
	for c in [Vector2(-10, 122), Vector2(10, 122)]:
		var ring := PackedVector2Array()
		for i in 24:
			var a := TAU * i / 24.0
			ring.append(c + Vector2(cos(a) * 2.6, sin(a) * 9.0))
		_mb_static.walls("metal_dark", ring, 0.0, 0.55)
		_mb_static.polygon("rubber_belt", ring, 0.55)
		_mb_static.box("metal_dark", Vector3(c.x, 2.6, c.y - 10.5), Vector3(2.0, 1.2, 0.2))
	_sign("حزام ٢ — YA 117 فرانكفورت\nBELT 2 — YA 117 FRANKFURT", Vector3(10, 2.6, 111.4), PI, 30, Color(1, 0.9, 0.4), "", Vector2.ZERO)
	_sign("حزام ١ — YA 404 دبي\nBELT 1 — YA 404 DUBAI", Vector3(-10, 2.6, 111.4), PI, 30, Color(1, 0.9, 0.4), "", Vector2.ZERO)
	_sign("استلام الأمتعة  ·  BAGGAGE CLAIM", Vector3(0, 5.5, 101), PI, 60, Color(1, 1, 1), "signage_green", Vector2(8, 1.0))
	# Trolleys.
	_mb_static.collide = false
	for i in 8:
		_mb_static.box("aluminium", Vector3(-26 + i * 0.6, 0.55, 104), Vector3(0.55, 0.8, 1.2))
	_mb_static.collide = true
	# Bags circulating on both belts (the player's bag appears later on belt 2).
	var colors := [Color(0.15, 0.15, 0.17), Color(0.2, 0.25, 0.4), Color(0.4, 0.4, 0.42), Color(0.55, 0.3, 0.2), Color(0.1, 0.35, 0.3)]
	for belt in 2:
		var c: Vector2 = [Vector2(-10, 122), Vector2(10, 122)][belt]
		for i in 9:
			var bag := _make_bag(colors[(i + belt) % colors.size()])
			bags.append({"node": bag, "t": float(i) / 9.0, "c": c})


func _make_bag(col: Color) -> Node3D:
	var mi := MeshInstance3D.new()
	var mb := MeshBuilder.new()
	mb.color = col
	mb.box("car_paint", Vector3(0, 0.2, 0), Vector3(0.75, 0.4, 0.5))
	mb.color = Color(0.1, 0.1, 0.1)
	mb.box("car_paint", Vector3(0, 0.43, 0), Vector3(0.3, 0.05, 0.05))
	mi.mesh = mb.commit()
	add_child(mi)
	return mi


func _customs() -> void:
	_sign("لا شيء للتصريح\nNOTHING TO DECLARE", Vector3(-6, 3.4, 146.8), PI, 44, Color(1, 1, 1), "signage_green", Vector2(5, 1.3))
	_sign("بضائع للتصريح\nGOODS TO DECLARE", Vector3(6, 3.4, 146.8), PI, 44, Color(1, 1, 1), "fabric_red", Vector2(5, 1.3))


func _arrivals_hall() -> void:
	# Greeters' rail.
	_mb_static.box("aluminium", Vector3(-12, 1.0, 158), Vector3(20, 0.08, 0.08))
	_mb_static.box("aluminium", Vector3(12, 1.0, 158), Vector3(20, 0.08, 0.08))
	for x in range(-22, 23, 4):
		if absi(x) > 1:
			_mb_static.cylinder("aluminium", Vector3(x, 0, 158), 0.04, 1.0, 6)
	# Kiosks.
	_mb_static.box("wood", Vector3(-24, 0.55, 175), Vector3(4, 1.1, 2))
	_sign("قهوة  ·  COFFEE", Vector3(-24, 2.6, 173.9), PI, 44, Color(1, 0.95, 0.85), "sign_board", Vector2(4, 0.8))
	_mb_static.box("wood", Vector3(24, 0.55, 168), Vector3(4, 1.1, 2))
	_sign("صرافة  ·  EXCHANGE", Vector3(24, 2.6, 166.9), PI, 44, Color(1, 0.95, 0.85), "signage_yellow", Vector2(4, 0.8))
	_sign("الخروج  ·  EXIT  ·  TAXI", Vector3(0, 6.0, 188.5), PI, 64, Color(1, 1, 1), "signage_green", Vector2(10, 1.1))
	# NOW: SIM-card counter. THEN: a coin payphone on the wall.
	_mb_now.box("appliance", Vector3(24, 0.55, 180), Vector3(4, 1.1, 2))
	var now_sim := EraLayer.new()
	now_sim.era = EraLayer.Era.NOW
	add_child(now_sim)
	var s1 := Label3D.new()
	s1.text = "شرائح اتصال  ·  SIM CARDS"
	s1.font = load("res://assets/ui/font_sign.tres")
	s1.font_size = 44
	s1.pixel_size = 0.005
	s1.position = Vector3(24, 2.2, 178.9)
	s1.rotation.y = PI
	now_sim.add_child(s1)
	_mb_then.box("signage_yellow", Vector3(29.7, 1.6, 180), Vector3(0.3, 0.8, 0.5))
	_mb_then.box("metal_dark", Vector3(29.5, 1.5, 180), Vector3(0.2, 0.3, 0.12))
	var then_sign := EraLayer.new()
	then_sign.era = EraLayer.Era.THEN
	add_child(then_sign)
	var s2 := Label3D.new()
	s2.text = "هاتف عمومي\nPUBLIC TELEPHONE"
	s2.font = load("res://assets/ui/font_sign.tres")
	s2.font_size = 36
	s2.pixel_size = 0.005
	s2.position = Vector3(29.6, 2.3, 180)
	s2.rotation.y = -PI * 0.5
	then_sign.add_child(s2)


func _curb() -> void:
	var mb := MeshBuilder.new()
	mb.collide = true
	mb.quad("sidewalk", Vector3(-60, 0, 190), Vector3(60, 0, 190), Vector3(60, 0, 198), Vector3(-60, 0, 198), Vector3.UP)
	mb.quad("kerb_stripes", Vector3(-60, 0, 198), Vector3(60, 0, 198), Vector3(60, -0.17, 198), Vector3(-60, -0.17, 198), Vector3.BACK)
	mb.quad("asphalt", Vector3(-60, -0.17, 198), Vector3(60, -0.17, 198), Vector3(60, -0.17, 216), Vector3(-60, -0.17, 216), Vector3.UP)
	mb.quad("sidewalk", Vector3(-60, 0, 216), Vector3(60, 0, 216), Vector3(60, 0, 222), Vector3(-60, 0, 222), Vector3.UP)
	mb.quad("kerb_stripes", Vector3(-60, -0.17, 216), Vector3(60, -0.17, 216), Vector3(60, 0, 216), Vector3(-60, 0, 216), Vector3.FORWARD)
	mb.quad("terrain", Vector3(-200, -0.3, 222), Vector3(200, -0.3, 222), Vector3(200, -1.5, 600), Vector3(-200, -1.5, 600), Vector3.UP)
	mb.collide = false
	# Canopy.
	mb.box("concrete_raw", Vector3(0, 6.2, 194), Vector3(120, 0.3, 9))
	for x in range(-56, 57, 14):
		mb.cylinder("concrete_raw", Vector3(x, 0, 197.4), 0.3, 6.1, 10)
	var mi := MeshInstance3D.new()
	mi.mesh = mb.commit()
	add_child(mi)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = mb.collision_shape()
	sb.add_child(cs)
	add_child(sb)
	# Yellow taxis waiting.
	var props := KitOutput.new()
	for i in 4:
		props.add_instance("car_parked", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-30 + i * 6.0, -0.17, 201)), Color(0.95, 0.8, 0.15))
	props.add_instance("tree_palm", Transform3D(Basis.IDENTITY, Vector3(-20, 0, 219)))
	props.add_instance("tree_palm", Transform3D(Basis.IDENTITY, Vector3(20, 0, 219)))
	props.add_instance("street_lamp", Transform3D(Basis(Vector3.UP, PI), Vector3(-36, 0, 219)))
	props.add_instance("street_lamp", Transform3D(Basis(Vector3.UP, PI), Vector3(36, 0, 219)))
	props.build(self)


func _ceilings() -> void:
	# NOW: shallow concrete domes on a grid (immigration, baggage, arrivals halls).
	for z in [80.0, 98.0, 116.0, 134.0, 152.0, 170.0, 188.0]:
		for x in [-21.0, -7.0, 7.0, 21.0]:
			_dome(Vector3(x, 9.0, z - 6.0), 7.2)
	# Roof slab at the dome crowns, so the domes read as recessed into it.
	_mb_now.box("ceiling_dome", Vector3(0, 9.0 + 7.2 * 0.4 + 0.15, 120), Vector3(60, 0.3, 140), Basis.IDENTITY)
	for z in range(70, 191, 18):
		_mb_now.box("ceiling_dome", Vector3(0, 8.85, z), Vector3(60, 0.3, 0.5))
	# THEN: low suspended tile ceiling with strip lights + wood panelling.
	_mb_then.box("ceiling_old", Vector3(0, 4.2, 120), Vector3(60, 0.15, 140))
	for z in range(54, 190, 6):
		for x in [-18.0, -6.0, 6.0, 18.0]:
			_mb_then.box("sign_light", Vector3(x, 4.1, z), Vector3(1.6, 0.06, 0.25))
	for side in [-29.8, 29.8]:
		_mb_then.box("wood", Vector3(side, 1.2, 120), Vector3(0.1, 2.4, 140))


func _dome(center: Vector3, r: float) -> void:
	# Upside-down shallow cap, open at the bottom.
	var rings := 4
	var segs := 12
	for i in rings:
		var a0 := (PI * 0.5) * i / rings
		var a1 := (PI * 0.5) * (i + 1) / rings
		for s in segs:
			var b0 := TAU * s / segs
			var b1 := TAU * (s + 1) / segs
			var p := func(a: float, b: float) -> Vector3:
				return center + Vector3(sin(a) * cos(b) * r, cos(a) * r * 0.4, sin(a) * sin(b) * r)
			var q0: Vector3 = p.call(a0, b0)
			var q1: Vector3 = p.call(a0, b1)
			var q2: Vector3 = p.call(a1, b1)
			var q3: Vector3 = p.call(a1, b0)
			var n := (center - (q0 + q2) * 0.5).normalized()
			_mb_now.quad("ceiling_dome", q0, q1, q2, q3, n)
	_mb_now.cylinder("sign_light", center + Vector3(0, r * 0.4 - 0.05, 0), 0.9, 0.05, 10)


## The 2013 terminal's roof rests on branching "tree" columns: a round trunk
## that splits into four arms reaching up to the dome edges. The trunk is
## always there (THEN shows it as a plain column under the tiled ceiling).
func _tree_columns() -> void:
	for z in [83.0, 119.0, 137.0, 155.0, 173.0]:
		for x in [-14.0, 14.0]:
			_mb_static.cylinder("ceiling_dome", Vector3(x, 0, z), 0.42, 4.2, 12)
			_mb_static.collide = false
			_mb_static.cylinder("plinth_stone", Vector3(x, 0, z), 0.5, 0.35, 12)
			_mb_static.collide = true
			_mb_now.cylinder("ceiling_dome", Vector3(x, 4.2, z), 0.42, 1.3, 12, Vector3.UP, true, 0.34)
			for k in 4:
				var a := PI * 0.25 + k * PI * 0.5
				var tip := Vector3(x + cos(a) * 4.6, 9.05, z + sin(a) * 4.6)
				var base := Vector3(x, 5.4, z)
				var axis := tip - base
				_mb_now.cylinder("ceiling_dome", base, 0.3, axis.length(), 8, axis, true, 0.16)
			_mb_now.sphere("ceiling_dome", Vector3(x, 5.45, z), Vector3(0.48, 0.4, 0.48), 4, 10)


## Duty free in the baggage hall (yes, there's one on arrival): glass front,
## lit shelves of perfume, chocolates, cigarettes, and a pile of baskets.
func _duty_free() -> void:
	var x0 := -29.7
	var x1 := -21.0
	var z0 := 106.0
	var z1 := 121.0
	_mb_static.box("glass", Vector3(x1, 1.6, (z0 + 110.0) * 0.5), Vector3(0.08, 3.2, 110.0 - z0))
	_mb_static.box("glass", Vector3(x1, 1.6, (113.0 + z1) * 0.5), Vector3(0.08, 3.2, z1 - 113.0))
	_mb_static.box("glass", Vector3((x0 + x1) * 0.5, 1.6, z0), Vector3(x1 - x0, 3.2, 0.08))
	_mb_static.box("glass", Vector3((x0 + x1) * 0.5, 1.6, z1), Vector3(x1 - x0, 3.2, 0.08))
	_mb_static.box("metal_dark", Vector3((x0 + x1) * 0.5, 3.35, (z0 + z1) * 0.5), Vector3(x1 - x0 + 0.2, 0.3, z1 - z0 + 0.2))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var goods := [Color("c9a24a"), Color("7a1f2b"), Color("e8e2d4"), Color("2b4f7a"), Color("d46a8c"), Color("3d6b3a"), Color("101010"), Color("c84c2a")]
	for row in 3:
		var sx := x0 + 1.6 + row * 2.6
		_mb_static.box("wood", Vector3(sx, 0.9, (z0 + z1) * 0.5), Vector3(0.6, 1.8, 11.0))
		_mb_static.collide = false
		for shelf in 4:
			var y := 0.35 + shelf * 0.42
			var z := z0 + 2.7
			while z < z1 - 2.6:
				_mb_static.color = goods[rng.randi() % goods.size()]
				var h := rng.randf_range(0.14, 0.3)
				for side: float in [-0.25, 0.25]:
					_mb_static.box("paint", Vector3(sx + side, y + h * 0.5, z), Vector3(0.12, h, rng.randf_range(0.1, 0.22)))
				z += rng.randf_range(0.22, 0.34)
		_mb_static.color = Color.WHITE
		_mb_static.collide = true
	_mb_static.box("wood", Vector3(x1 - 1.2, 0.55, 118.0), Vector3(1.6, 1.1, 2.4))
	_mb_static.collide = false
	_mb_static.color = Color(0.85, 0.15, 0.15)
	for k in 4:
		_mb_static.box("paint", Vector3(x1 - 0.6, 0.12 + k * 0.1, 109.2), Vector3(0.45, 0.1, 0.35))
	_mb_static.color = Color.WHITE
	_mb_static.collide = true
	_sign("السوق الحرة\nDUTY FREE", Vector3(x1 + 0.08, 3.95, 113.5), PI * 0.5, 54, Color(1, 0.92, 0.75), "metal_dark", Vector2(5.0, 1.2))
	_light(Vector3(-25, 3.0, 113.5), 1.4, 10.0, Color(1.0, 0.9, 0.75))


## Arrival boards: one for passengers in the baggage hall, one above the
## customs exit facing the families waiting behind the rail.
func _flight_boards() -> void:
	var rows := [
		["الرحلة   من   الموعد   الحالة", "FLIGHT  FROM        TIME   STATUS"],
		["YA 404  دبي", "YA 404  DUBAI       17:40  LANDED  هبطت"],
		["YA 117  فرانكفورت", "YA 117  FRANKFURT   18:05  LANDED  هبطت"],
		["YA 262  القاهرة", "YA 262  CAIRO       18:30  ON TIME  في موعدها"],
		["YA 518  اسطنبول", "YA 518  ISTANBUL    18:55  DELAYED  متأخرة"],
		["YA 731  جدة", "YA 731  JEDDAH      19:20  ON TIME  في موعدها"],
		["YA 090  لندن", "YA 090  LONDON      19:45  EXPECTED  متوقعة"],
	]
	for b in [[Vector3(18, 4.8, 146.6), PI], [Vector3(-17, 5.4, 147.35), 0.0]]:
		var pos: Vector3 = b[0]
		var yaw: float = b[1]
		var basis := Basis(Vector3.UP, yaw)
		_mb_static.collide = false
		_mb_static.box("metal_dark", pos + basis * Vector3(0, 0, -0.08), Vector3(7.6, 3.6, 0.14), basis)
		_mb_static.collide = true
		for i in rows.size():
			var l := Label3D.new()
			l.text = rows[i][1]
			l.font = load("res://assets/ui/font_sign.tres")
			l.font_size = 34
			l.pixel_size = 0.0055
			l.modulate = Color(1.0, 0.82, 0.25) if i > 0 else Color(0.8, 0.85, 0.9)
			if rows[i][1].contains("DELAYED"):
				l.modulate = Color(1.0, 0.4, 0.3)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			l.position = pos + basis * Vector3(-3.5, 1.4 - i * 0.46, 0.01)
			l.rotation.y = yaw
			l.outline_size = 0
			add_child(l)
		var t := Label3D.new()
		t.text = "القادمون  ·  ARRIVALS"
		t.font = load("res://assets/ui/font_sign.tres")
		t.font_size = 52
		t.pixel_size = 0.005
		t.modulate = Color(1, 1, 1)
		t.position = pos + basis * Vector3(0, 2.15, 0.01)
		t.rotation.y = yaw
		add_child(t)


func _amenity_signs() -> void:
	_sign("<  مصلّى  ·  PRAYER ROOM", Vector3(-29.75, 3.2, 160.0), PI * 0.5, 40, Color(1, 1, 1), "signage_green", Vector2(4.6, 0.7))
	_sign("<  دورات المياه  ·  TOILETS", Vector3(-29.75, 3.2, 167.0), PI * 0.5, 40, Color(1, 1, 1), "signage_green", Vector2(4.6, 0.7))
	_sign("مصلّى  ·  PRAYER ROOM  >", Vector3(29.75, 3.4, 130.0), -PI * 0.5, 40, Color(1, 1, 1), "signage_green", Vector2(4.6, 0.7))
	_sign("ATM  صراف آلي", Vector3(24, 2.6, 161.2), PI, 40, Color(1, 1, 1), "signage_yellow", Vector2(2.6, 0.6))
	# Prayer-room doorway on the west wall of the arrivals hall.
	_mb_static.collide = false
	_mb_static.box("wood", Vector3(-29.8, 1.15, 162.6), Vector3(0.12, 2.3, 1.6))
	_mb_static.box("limestone", Vector3(-29.75, 2.45, 162.6), Vector3(0.15, 0.25, 2.0))
	_mb_static.collide = true
	# ATM machine.
	_mb_static.box("appliance", Vector3(24, 0.9, 161.6), Vector3(1.0, 1.8, 0.7))
	_mb_static.collide = false
	_mb_static.box("glass_lit", Vector3(24, 1.3, 161.24), Vector3(0.5, 0.35, 0.02))
	_mb_static.collide = true


## Jordan's flag: black, white, green stripes and a red chevron with the
## seven-pointed white star. Hung large over the exit and in passport control.
func _flags() -> void:
	var flag := _flag_mesh(4.8)
	for f in [[Vector3(-12, 7.4, 189.6), PI], [Vector3(12, 7.4, 189.6), PI], [Vector3(-20, 7.2, 70.4), PI], [Vector3(20, 7.2, 70.4), PI]]:
		var mi := MeshInstance3D.new()
		mi.mesh = flag
		mi.position = f[0]
		mi.rotation.y = f[1]
		add_child(mi)


static func _flag_mesh(w: float) -> ArrayMesh:
	var h := w * 0.5
	var mb := MeshBuilder.new()
	var cols := [Color(0.05, 0.05, 0.05), Color(0.97, 0.97, 0.97), Color(0.0, 0.48, 0.24)]
	for i in 3:
		mb.color = cols[i]
		var y0 := h * 0.5 - h * (i + 1) / 3.0
		var y1 := h * 0.5 - h * i / 3.0
		mb.quad("paint", Vector3(-w * 0.5, y0, 0), Vector3(w * 0.5, y0, 0), Vector3(w * 0.5, y1, 0), Vector3(-w * 0.5, y1, 0), Vector3.BACK)
		mb.quad("paint", Vector3(-w * 0.5, y0, -0.01), Vector3(-w * 0.5, y1, -0.01), Vector3(w * 0.5, y1, -0.01), Vector3(w * 0.5, y0, -0.01), Vector3.FORWARD)
	mb.color = Color(0.81, 0.07, 0.15)
	var tip := Vector3(-w * 0.5 + w * 0.5, 0, 0.01)
	mb.tri("paint", Vector3(-w * 0.5, h * 0.5, 0.01), tip, Vector3(-w * 0.5, -h * 0.5, 0.01), Vector3.BACK)
	mb.tri("paint", Vector3(-w * 0.5, h * 0.5, -0.02), Vector3(-w * 0.5, -h * 0.5, -0.02), tip - Vector3(0, 0, 0.03), Vector3.FORWARD)
	mb.color = Color(1, 1, 1)
	var c := Vector3(-w * 0.5 + h * 0.36, 0, 0.02)
	var ro := h * 0.09
	var ri := ro * 0.48
	for k in 7:
		var a0 := TAU * k / 7.0 - PI * 0.5
		var a1 := a0 + TAU / 14.0
		var a2 := a0 + TAU / 7.0
		var p0 := c + Vector3(cos(a0), -sin(a0), 0) * ro
		var p1 := c + Vector3(cos(a1), -sin(a1), 0) * ri
		var p2 := c + Vector3(cos(a2), -sin(a2), 0) * ro
		mb.tri("paint", c, p0, p1, Vector3.BACK)
		mb.tri("paint", c, p1, p2, Vector3.BACK)
	mb.box("metal_dark", Vector3(0, h * 0.5 + 0.06, -0.005), Vector3(w + 0.1, 0.06, 0.06))
	return mb.commit()


func _planters() -> void:
	var props := KitOutput.new()
	var spots := [Vector3(-26, 0, 152), Vector3(26, 0, 152), Vector3(-26, 0, 186), Vector3(26, 0, 186), Vector3(-6, 0, 186.5), Vector3(6, 0, 186.5),
		Vector3(-26, 0, 2), Vector3(26, 0, 2), Vector3(-26, 0, 75), Vector3(26, 0, 75)]
	for p: Vector3 in spots:
		props.add_instance("planter", Transform3D(Basis.IDENTITY, p))
		props.add_instance("tree_palm", Transform3D(Basis.IDENTITY.scaled(Vector3(0.42, 0.42, 0.42)), p + Vector3(0, 0.55, 0)))
	props.build(self, null, "Planters")


func _commit_geometry() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Shell"
	mi.mesh = _mb_static.commit()
	add_child(mi)
	var sb := StaticBody3D.new()
	sb.name = "ShellCollision"
	var cs := CollisionShape3D.new()
	cs.shape = _mb_static.collision_shape()
	sb.add_child(cs)
	add_child(sb)
	var now := EraLayer.new()
	now.name = "Now_Domes"
	now.era = EraLayer.Era.NOW
	add_child(now)
	var mn := MeshInstance3D.new()
	mn.mesh = _mb_now.commit()
	now.add_child(mn)
	var then := EraLayer.new()
	then.name = "Then_OldTerminal"
	then.era = EraLayer.Era.THEN
	add_child(then)
	var mt := MeshInstance3D.new()
	mt.mesh = _mb_then.commit()
	then.add_child(mt)


func _spawns_and_triggers() -> void:
	var spawns := Node3D.new()
	spawns.name = "Spawns"
	add_child(spawns)
	var m := Marker3D.new()
	m.name = "default"
	m.position = Vector3(-10, 0.1, 2.5)
	m.rotation.y = PI
	spawns.add_child(m)
	var m2 := Marker3D.new()
	m2.name = "curb"
	m2.position = Vector3(0, 0.1, 193)
	m2.rotation.y = PI
	spawns.add_child(m2)
	for mk in [["passport_hall", Vector3(0, 0, 76)], ["officer", Vector3(1.6, 0, 92.5)], ["belt2", Vector3(10, 0, 112)], ["exit_doors", Vector3(0, 0, 189)]]:
		var n := Node3D.new()
		n.name = "Marker_" + mk[0]
		n.set_meta("marker_id", mk[0])
		n.add_to_group("quest_marker")
		n.position = mk[1]
		add_child(n)
	TriggerZone.create(self, "airport_corridor", Vector3(0, 1.5, 30), Vector3(8, 3, 4), "airport_left_gate")
	TriggerZone.create(self, "passport_queue", Vector3(0, 1.5, 80), Vector3(40, 3, 6), "reached_passport")
	TriggerZone.create(self, "baggage_hall", Vector3(0, 1.5, 106), Vector3(50, 3, 6), "reached_baggage")
	TriggerZone.create(self, "arrivals_hall", Vector3(0, 1.5, 152), Vector3(50, 3, 4), "reached_arrivals")
	TriggerZone.create(self, "airport_curb", Vector3(0, 1.5, 194), Vector3(30, 3, 6), "reached_curb")


func _people() -> void:
	var officer := NPC.spawn(self, "officer", Vector3(0, 0, 94.9), 0.0, "", "airport_officer", "Passport officer", "ضابط الجوازات")
	officer.collision_layer = 0
	if officer.interactable:
		officer.interactable.position = Vector3(0, 1.2, -1.8)
		officer.interactable.prompt_en = "Hand over passport"
		officer.interactable.prompt_ar = "الجواز"
		officer.interactable.condition = "not flag('passed_passport')"
	# Queue + hall crowd.
	var looks := ["traveler", "woman", "elder", "woman2", "kid", "traveler"]
	var i := 0
	for p in [Vector3(-10, 0, 82), Vector3(-10, 0, 85), Vector3(-9.6, 0, 79), Vector3(10, 0, 84), Vector3(10.3, 0, 81),
			Vector3(-14, 0, 10), Vector3(-5, 0, 13), Vector3(-9, 0, 125), Vector3(13, 0, 117), Vector3(-6, 0, 140)]:
		NPC.spawn(self, looks[i % looks.size()], p, PI + randf_range(-0.4, 0.4))
		i += 1
	# Greeters behind the rail — families waiting with balloons and signs.
	var greeter_looks := ["traditional", "hijab", "kid", "elder", "abaya", "casual_m", "casual_f", "thobe"]
	var gi := 0
	for x in [-18.0, -15.0, -11.0, -8.0, 8.0, 11.5, 15.0, 19.0]:
		var g := NPC.spawn(self, greeter_looks[gi % greeter_looks.size()], Vector3(x, 0, 160.5), 0.0)
		if gi in [1, 5]:
			g.rig.set_pose("wave")
		elif gi == 3:
			g.rig.set_pose("phone")
		gi += 1
	var balloons := MeshBuilder.new()
	for k in 3:
		balloons.color = [Color(0.9, 0.15, 0.2), Color(0.1, 0.55, 0.3), Color(1, 1, 1)][k]
		var top := Vector3(-11.0 + (k - 1) * 0.25, 2.5 + k * 0.12, 160.3)
		balloons.sphere("paint", top, Vector3(0.2, 0.25, 0.2), 4, 8)
		balloons.color = Color(0.9, 0.9, 0.9)
		balloons.box("paint", (top + Vector3(-11.0, 0.95, 160.4)) * 0.5, Vector3(0.01, top.y - 0.95, 0.01))
	var bmi := MeshInstance3D.new()
	bmi.mesh = balloons.commit()
	add_child(bmi)
	var placard := Label3D.new()
	placard.text = "أهلاً أبو خالد\nWELCOME ABU KHALED"
	placard.font = load("res://assets/ui/font_sign.tres")
	placard.font_size = 30
	placard.pixel_size = 0.004
	placard.position = Vector3(11.5, 1.5, 159.9)
	placard.rotation.y = PI
	add_child(placard)
	# Taxi touts by the exit.
	for x in [-6.0, 6.5]:
		var t := NPC.spawn(self, "tout", Vector3(x, 0, 184), PI, "", "airport_touts", "Taxi driver", "سائق تكسي")
		if t.interactable:
			t.interactable.prompt_en = "Haggle"
			t.interactable.prompt_ar = "فاصل"
		touts.append(t)


const TRAVELLERS := ["casual_m", "casual_f", "hijab", "traditional", "thobe", "abaya", "suit", "travel", "elder", "casual_m", "kid", "hijab"]


func _walker(outfit: String, path: Array, speed: float, mode := "respawn", delay := 0.0) -> PathWalker:
	var w := PathWalker.new()
	w.outfit = outfit
	w.seed_value = randi() % 10000
	w.speed = speed
	w.mode = mode
	var pts := PackedVector3Array()
	for p: Vector3 in path:
		pts.append(p)
	w.path = pts
	add_child(w)
	if delay > 0.0:
		w.delay_start(delay)
	return w


func _rig(outfit: String, pos: Vector3, yaw: float, pose := "stand") -> HumanRig:
	var r := HumanRig.make(outfit, randi() % 10000)
	r.position = pos
	r.rotation.y = yaw
	add_child(r)
	r.set_pose(pose)
	return r


## A terminal that feels like an evening bank of arrivals: your flight's
## passengers ahead of you, travellers with trolleys streaming out of
## customs, families at the rail, a cleaner, a porter, police at the doors.
func _crowd_flows() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	var light := InputRouter.touch_mode   # phones get about half the crowd
	# Passengers off the same flight, walking toward passport control.
	for i in (3 if light else 6):
		var x := rng.randf_range(-2.6, 2.6)
		var w := _walker("", [Vector3(-16 + rng.randf() * 6, 0, 12), Vector3(x * 0.4, 0, 21), Vector3(x, 0, 45), Vector3(x, 0, 68),
			Vector3(rng.randf_range(-12, 12), 0, 74)], rng.randf_range(1.15, 1.45), "respawn", i * 4.5)
		w.outfits = TRAVELLERS
		w.respawn_delay = 18.0
		w._dress()
	# Out of customs, through the gap in the rail, out of the doors.
	for i in (5 if light else 9):
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := side * rng.randf_range(3.0, 8.0)
		var w := _walker("", [Vector3(x, 0, 141), Vector3(x, 0, 150), Vector3(rng.randf_range(-1.0, 1.0), 0, 156),
			Vector3(rng.randf_range(-1.0, 1.0), 0, 160.5), Vector3(rng.randf_range(-7, 7), 0, 172), Vector3(rng.randf_range(-2.6, 2.6), 0, 189.5),
			Vector3(rng.randf_range(-3, 3), 0, 195)], rng.randf_range(1.0, 1.35), "respawn", i * 3.1)
		w.outfits = TRAVELLERS
		w.trolley = rng.randf() < 0.55
		w.pause_chance = 0.12
		w.respawn_delay = 10.0
		w._dress()
	# Greeters drifting from the doors to the rail and back.
	for i in 3:
		var w := _walker(["casual_m", "hijab", "traditional"][i], [Vector3(rng.randf_range(-3, 3), 0, 193), Vector3(rng.randf_range(-6, 6), 0, 180),
			Vector3([-17.0, 14.0, -5.0][i], 0, 161.2)], 1.1, "pingpong", i * 6.0)
		w.pause_chance = 1.0
	# Staff.
	var cleaner := _walker("staff", [Vector3(-20, 0, 139), Vector3(20, 0, 139)], 0.55, "pingpong")
	cleaner.cart = true
	cleaner._dress()
	var porter := _walker("porter", [Vector3(-20, 0, 169), Vector3(18, 0, 169), Vector3(18, 0, 181), Vector3(-20, 0, 181)], 0.95, "loop")
	porter.trolley = true
	porter._dress()
	_walker("staff", [Vector3(26, 0, 30), Vector3(26, 0, 140)], 0.8, "pingpong").pause_chance = 0.3
	_rig("officer", Vector3(-3.4, 0, 186.6), PI)
	_rig("officer", Vector3(3.6, 0, 193.5), 0.3, "phone")
	_rig("officer", Vector3(-14.5, 0, 99.0), 0.0)
	# Waiting at the belts, some with trolleys parked beside them.
	var belt_waiters := 0
	for c in [Vector2(-10, 122), Vector2(10, 122)]:
		for k in (3 if light else 7):
			var a := rng.randf_range(0.0, TAU)
			var p := Vector3(c.x + cos(a) * 4.0, 0, c.y + sin(a) * 10.4)
			if p.distance_to(Vector3(6.5, 0, 122)) < 2.5:
				continue   # keep the player's spot free
			_rig(TRAVELLERS[rng.randi() % TRAVELLERS.size()], p, atan2(p.x - c.x, p.z - c.y), "phone" if rng.randf() < 0.25 else "stand")
			belt_waiters += 1
	# Passport queue: a few more people in the lines.
	for k in (4 if light else 8):
		var lx: float = [-10.0, 10.0][k % 2]
		_rig(TRAVELLERS[rng.randi() % TRAVELLERS.size()], Vector3(lx + rng.randf_range(-0.4, 0.4), 0, 88.0 - k * 1.6), PI + rng.randf_range(-0.3, 0.3))
	# Gate lounge: people still sitting, scrolling phones.
	for row in 4:
		for i in 6:
			if rng.randf() < (0.75 if light else 0.45):
				continue
			var px: float = -20.0 + i * 3.0 + [-0.75, 0.0, 0.75][rng.randi() % 3]
			_rig(TRAVELLERS[rng.randi() % TRAVELLERS.size()], Vector3(px, 0, 4.0 + row * 3.5), 0.0, "sit")
	# Coffee kiosk: two tables of men with tea and coffee.
	for t in [Vector3(-22.5, 0, 179.5), Vector3(-25.5, 0, 181.5)]:
		var tea := MeshInstance3D.new()
		tea.mesh = Kit.mesh("chairs_tea")
		tea.position = t
		tea.rotation.y = PI
		add_child(tea)
		for x: float in [-0.55, 0.55]:
			_rig(["traditional", "elder", "casual_m", "thobe"][rng.randi() % 4], t + Vector3(-x, 0, 0.0), PI, "sit")
	print("Airport: crowd of %d" % get_children().filter(func(n): return n is HumanRig or n is PathWalker).size())


# --- runtime ---------------------------------------------------------------------------

func open_passport_gate() -> void:
	if is_instance_valid(passport_gate):
		AudioDirector.play_sfx("stamp")
		var tw := create_tween()
		tw.tween_property(passport_gate, "rotation:y", -PI * 0.5, 0.6)
		passport_gate.collision_layer = 0


func start_bag_timer() -> void:
	if _bag_timer < 0.0 and not bag_spawned:
		_bag_timer = BAG_DELAY


func _process(delta: float) -> void:
	for b in bags:
		b.t = fmod(b.t + delta * 0.018, 1.0)
		var a: float = b.t * TAU
		var c: Vector2 = b.c
		var node: Node3D = b.node
		if is_instance_valid(node):
			node.position = Vector3(c.x + cos(a) * 2.25, 0.56, c.y + sin(a) * 8.6)
			node.rotation.y = -a
	if _bag_timer > 0.0:
		_bag_timer -= delta
		if _bag_timer <= 0.0:
			_spawn_player_bag()
	_announce_timer -= delta
	if _announce_timer <= 0.0:
		_announce_timer = 55.0
		if not DialogueManager.is_ambient_playing() and not DialogueManager.is_in_conversation():
			AudioDirector.play_sfx("chime", -6.0)
			DialogueManager.play("airport_announcements", "ambient", "a%d" % (randi() % 3))


func _spawn_player_bag() -> void:
	bag_spawned = true
	player_bag = _make_bag(Color(0.75, 0.12, 0.1))
	var ribbon := MeshInstance3D.new()
	var mb := MeshBuilder.new()
	mb.box("signage_yellow", Vector3(0.3, 0.42, 0), Vector3(0.05, 0.1, 0.18))
	ribbon.mesh = mb.commit()
	player_bag.add_child(ribbon)
	bags.append({"node": player_bag, "t": 0.0, "c": Vector2(10, 122)})
	var it := Interactable.attach(player_bag, "player_bag", "Grab your bag (red, yellow ribbon)", "شنطتك", 2.6)
	it.interacted.connect(_on_bag_grabbed)
	EventBus.notify.emit("Belt 2 is moving. Red suitcase, yellow ribbon — that's yours.")


func _on_bag_grabbed(_by: Node3D) -> void:
	for b in bags:
		if b.node == player_bag:
			bags.erase(b)
			break
	player_bag.queue_free()
	GameState.give_item("suitcase")
	GameState.set_flag("got_bag")
	AudioDirector.play_sfx("door", -6.0, 0.7)
	bag_collected.emit()


## Mohammed pulls up at the curb, hazards on, after the phone call.
func spawn_mohammed() -> void:
	if is_instance_valid(mohammed_car):
		return
	mohammed_car = Car.new()
	mohammed_car.paint = Color(0.95, 0.94, 0.9)
	mohammed_car.model = "classic"   # his late father's saloon
	mohammed_car.position = Vector3(14, -0.17, 203)
	mohammed_car.rotation.y = -PI * 0.5
	add_child(mohammed_car)
	AudioDirector.play_at("horn", mohammed_car, 0.0)
	mohammed = NPC.spawn(self, "mohammed", Vector3(12.5, 0, 196.5), PI * 0.5, "mohammed", "mq01_greeting")
	if mohammed.interactable:
		mohammed.interactable.prompt_en = "Hug Mohammed"
		mohammed.interactable.prompt_ar = "سلّم على محمد"
		mohammed.interactable.condition = "not flag('greeted_mohammed')"
	var door := mohammed_car.add_door("Get in the car", "اركب السيارة")
	door.condition = "flag('greeted_mohammed')"
	door.interacted.connect(func(_b): GameState.set_flag("in_mohammed_car"))
