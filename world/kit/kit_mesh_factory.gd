class_name KitMeshFactory
extends RefCounted
## Greybox geometry for every kit piece (see Kit.PIECES). Facade space:
## X along the wall, Y up from storey floor, +Z out of the wall.


static func build(id: String) -> ArrayMesh:
	var mb := MeshBuilder.new()
	match id:
		"window_rect": _window_rect(mb, 1.3, 1.4, false)
		"window_grille": _window_rect(mb, 1.3, 1.4, true)
		"window_arch": _window_arch(mb)
		"window_pair": _window_pair(mb)
		"balcony": _balcony(mb, false)
		"balcony_stone": _balcony(mb, true)
		"door_entrance": _door(mb)
		"shopfront": _shopfront(mb)
		"ac_unit": _ac_unit(mb)
		"water_tank": _water_tank(mb)
		"satellite_dish": _dish(mb)
		"solar_heater": _solar(mb)
		"rebar_column": _rebar(mb)
		"street_lamp": _lamp(mb)
		"tree_olive": _olive(mb)
		"tree_palm": _palm(mb)
		"car_parked": car_body(mb)
		"billboard": _billboard(mb)
		"car_classic": classic_body(mb)
		"taxi_sign": _taxi_sign(mb)
		"traffic_light": _traffic_light(mb)
		"dumpster": _dumpster(mb)
		"street_sign": _street_sign(mb)
		"chairs_tea": _chairs_tea(mb)
		"planter": _planter(mb)
		"awning": _awning(mb)
		"laundry": _laundry(mb)
		"window_shutter": _window_shutter(mb)
		"roof_room": _roof_room(mb)
		"antenna": _antenna(mb)
		"water_crate": _water_crate(mb)
		"sheep": _sheep(mb, false)
		"sheep_graze": _sheep(mb, true)
		"dog": _dog(mb)
		_:
			push_warning("KitMeshFactory: unknown piece %s" % id)
			mb.box("plaster", Vector3(0, 0.5, 0.1), Vector3(1, 1, 0.2))
	return mb.commit()


static func _frame(mb: MeshBuilder, w: float, h: float, y0: float, t := 0.06, mat := "aluminium") -> void:
	mb.box(mat, Vector3(0, y0 + t * 0.5, 0.03), Vector3(w + t * 2.0, t, t))
	mb.box(mat, Vector3(0, y0 + h - t * 0.5, 0.03), Vector3(w + t * 2.0, t, t))
	mb.box(mat, Vector3(-w * 0.5 - t * 0.5, y0 + h * 0.5, 0.03), Vector3(t, h, t))
	mb.box(mat, Vector3(w * 0.5 + t * 0.5, y0 + h * 0.5, 0.03), Vector3(t, h, t))


static func _window_rect(mb: MeshBuilder, w: float, h: float, grille: bool) -> void:
	var sill := 0.95
	# Stone surround (slightly proud of the wall) and projecting sill.
	mb.box("limestone_old", Vector3(0, sill + h + 0.08, 0.025), Vector3(w + 0.3, 0.16, 0.05))
	mb.box("limestone_old", Vector3(-w * 0.5 - 0.1, sill + h * 0.5, 0.02), Vector3(0.12, h, 0.04))
	mb.box("limestone_old", Vector3(w * 0.5 + 0.1, sill + h * 0.5, 0.02), Vector3(0.12, h, 0.04))
	mb.box("limestone_old", Vector3(0, sill - 0.04, 0.08), Vector3(w + 0.34, 0.08, 0.16))
	mb.quad("glass_lit", Vector3(-w * 0.5, sill, 0.012), Vector3(w * 0.5, sill, 0.012),
		Vector3(w * 0.5, sill + h, 0.012), Vector3(-w * 0.5, sill + h, 0.012), Vector3.BACK)
	_frame(mb, w, h, sill)
	mb.box("aluminium", Vector3(0, sill + h * 0.5, 0.035), Vector3(0.05, h, 0.05))
	if grille:
		for i in 7:
			var x := -w * 0.5 + w * (i + 0.5) / 7.0
			mb.box("metal_dark", Vector3(x, sill + h * 0.5, 0.11), Vector3(0.025, h, 0.025))
		for j in 3:
			mb.box("metal_dark", Vector3(0, sill + 0.2 + j * (h - 0.4) / 2.0, 0.11), Vector3(w, 0.025, 0.025))


static func _arch_points(w: float, rect_h: float, y0: float, segs := 10) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var r := w * 0.5
	pts.append(Vector3(-r, y0, 0.012))
	pts.append(Vector3(r, y0, 0.012))
	for i in range(segs + 1):
		var a := PI * i / segs
		pts.append(Vector3(cos(a) * r, y0 + rect_h + sin(a) * r, 0.012))
	return pts


static func _window_arch(mb: MeshBuilder) -> void:
	var w := 1.1
	var rect_h := 1.3
	var sill := 0.85
	var r := w * 0.5
	var pts := _arch_points(w, rect_h, sill)
	var center := Vector3(0, sill + rect_h * 0.5, 0.012)
	for i in pts.size():
		mb.tri("glass_lit", center, pts[i], pts[(i + 1) % pts.size()], Vector3.BACK)
	# Stone voussoirs around the arch + keystone.
	var segs := 9
	for i in segs:
		var a0 := PI * i / segs
		var a1 := PI * (i + 1) / segs
		var p0 := Vector3(cos(a0) * (r + 0.1), sill + rect_h + sin(a0) * (r + 0.1), 0.03)
		var p1 := Vector3(cos(a1) * (r + 0.1), sill + rect_h + sin(a1) * (r + 0.1), 0.03)
		mb.beam("limestone_old", p0, p1, 0.16)
	mb.box("limestone", Vector3(0, sill + rect_h + r + 0.12, 0.05), Vector3(0.22, 0.3, 0.1))
	mb.box("limestone_old", Vector3(-r - 0.1, sill + rect_h * 0.5, 0.02), Vector3(0.14, rect_h, 0.05))
	mb.box("limestone_old", Vector3(r + 0.1, sill + rect_h * 0.5, 0.02), Vector3(0.14, rect_h, 0.05))
	mb.box("limestone_old", Vector3(0, sill - 0.04, 0.08), Vector3(w + 0.36, 0.08, 0.16))
	# Frame: sides, bottom, arched top.
	mb.box("aluminium", Vector3(-r, sill + rect_h * 0.5, 0.03), Vector3(0.05, rect_h, 0.05))
	mb.box("aluminium", Vector3(r, sill + rect_h * 0.5, 0.03), Vector3(0.05, rect_h, 0.05))
	mb.box("aluminium", Vector3(0, sill, 0.03), Vector3(w, 0.05, 0.05))
	mb.box("aluminium", Vector3(0, sill + rect_h * 0.5 + r * 0.5, 0.035), Vector3(0.04, rect_h + r, 0.04))
	for i in 8:
		var a0 := PI * i / 8.0
		var a1 := PI * (i + 1) / 8.0
		mb.beam("aluminium", Vector3(cos(a0) * r, sill + rect_h + sin(a0) * r, 0.03),
			Vector3(cos(a1) * r, sill + rect_h + sin(a1) * r, 0.03), 0.05)


static func _window_pair(mb: MeshBuilder) -> void:
	for sx in [-0.55, 0.55]:
		var w := 0.8
		var h := 1.5
		var sill := 0.9
		mb.quad("glass_lit", Vector3(sx - w * 0.5, sill, 0.012), Vector3(sx + w * 0.5, sill, 0.012),
			Vector3(sx + w * 0.5, sill + h, 0.012), Vector3(sx - w * 0.5, sill + h, 0.012), Vector3.BACK)
		mb.box("aluminium", Vector3(sx, sill + h, 0.03), Vector3(w + 0.1, 0.05, 0.05))
		mb.box("aluminium", Vector3(sx, sill, 0.03), Vector3(w + 0.1, 0.05, 0.05))
		mb.box("aluminium", Vector3(sx - w * 0.5, sill + h * 0.5, 0.03), Vector3(0.05, h, 0.05))
		mb.box("aluminium", Vector3(sx + w * 0.5, sill + h * 0.5, 0.03), Vector3(0.05, h, 0.05))
	mb.box("limestone_old", Vector3(0, 0.86, 0.08), Vector3(2.3, 0.08, 0.16))
	mb.box("limestone_old", Vector3(0, 2.5, 0.03), Vector3(2.3, 0.12, 0.06))


static func _balcony(mb: MeshBuilder, stone: bool) -> void:
	var w := 2.8
	var d := 1.15
	# Slab + soffit edge.
	mb.collide = true
	mb.box("concrete_raw", Vector3(0, -0.08, d * 0.5), Vector3(w, 0.16, d))
	mb.collide = false
	mb.box("limestone", Vector3(0, -0.08, d), Vector3(w + 0.04, 0.2, 0.04))
	if stone:
		mb.box("limestone", Vector3(0, 0.5, d - 0.06), Vector3(w, 1.0, 0.12))
		mb.box("limestone", Vector3(-w * 0.5 + 0.06, 0.5, d * 0.5), Vector3(0.12, 1.0, d))
		mb.box("limestone", Vector3(w * 0.5 - 0.06, 0.5, d * 0.5), Vector3(0.12, 1.0, d))
		mb.box("limestone_old", Vector3(0, 1.03, d - 0.06), Vector3(w + 0.06, 0.06, 0.18))
	else:
		mb.box("metal_dark", Vector3(0, 1.0, d - 0.03), Vector3(w, 0.05, 0.05))
		mb.box("metal_dark", Vector3(-w * 0.5, 1.0, d * 0.5), Vector3(0.05, 0.05, d))
		mb.box("metal_dark", Vector3(w * 0.5, 1.0, d * 0.5), Vector3(0.05, 0.05, d))
		var n := int(w / 0.14)
		for i in n + 1:
			var x := -w * 0.5 + w * i / n
			mb.box("metal_dark", Vector3(x, 0.5, d - 0.03), Vector3(0.022, 1.0, 0.022))
	# Balcony door behind.
	mb.quad("glass_lit", Vector3(-0.6, 0.0, 0.012), Vector3(0.6, 0.0, 0.012),
		Vector3(0.6, 2.25, 0.012), Vector3(-0.6, 2.25, 0.012), Vector3.BACK)
	_frame(mb, 1.2, 2.25, 0.0)
	mb.box("aluminium", Vector3(0, 1.125, 0.035), Vector3(0.05, 2.25, 0.05))


static func _door(mb: MeshBuilder) -> void:
	mb.box("limestone_old", Vector3(0, 1.5, 0.06), Vector3(2.0, 3.0, 0.12))
	mb.quad("metal_dark", Vector3(-0.65, 0.15, 0.125), Vector3(0.65, 0.15, 0.125),
		Vector3(0.65, 2.55, 0.125), Vector3(-0.65, 2.55, 0.125), Vector3.BACK)
	mb.quad("glass_lit", Vector3(-0.5, 1.2, 0.13), Vector3(0.5, 1.2, 0.13),
		Vector3(0.5, 2.35, 0.13), Vector3(-0.5, 2.35, 0.13), Vector3.BACK)
	mb.box("aluminium", Vector3(0.45, 1.05, 0.16), Vector3(0.05, 0.25, 0.05))
	mb.collide = true
	mb.box("concrete_raw", Vector3(0, 3.1, 0.45), Vector3(2.3, 0.12, 0.9))
	mb.box("limestone_old", Vector3(0, 0.075, 0.35), Vector3(2.3, 0.15, 0.7))
	mb.collide = false
	mb.box("sign_light", Vector3(0.75, 2.75, 0.14), Vector3(0.22, 0.16, 0.03))


static func _shopfront(mb: MeshBuilder) -> void:
	var w := 2.9
	mb.quad("glass_lit", Vector3(-w * 0.5, 0.05, 0.015), Vector3(w * 0.5, 0.05, 0.015),
		Vector3(w * 0.5, 2.6, 0.015), Vector3(-w * 0.5, 2.6, 0.015), Vector3.BACK)
	# Half-raised rolling shutter and its housing.
	mb.box("shutter", Vector3(0, 2.15, 0.05), Vector3(w, 0.9, 0.04))
	for i in 9:
		mb.box("metal_dark", Vector3(0, 1.72 + i * 0.1, 0.075), Vector3(w, 0.012, 0.012))
	mb.box("shutter", Vector3(0, 2.78, 0.16), Vector3(w + 0.1, 0.36, 0.32))
	mb.box("metal_dark", Vector3(-w * 0.5 - 0.06, 1.35, 0.06), Vector3(0.12, 2.7, 0.12))
	mb.box("metal_dark", Vector3(w * 0.5 + 0.06, 1.35, 0.06), Vector3(0.12, 2.7, 0.12))
	# Sign board (colour comes from the instance) + light strip.
	mb.box("sign_board", Vector3(0, 3.35, 0.1), Vector3(w + 0.1, 0.75, 0.14))
	mb.box("sign_light", Vector3(0, 2.98, 0.2), Vector3(w, 0.04, 0.04))


static func _ac_unit(mb: MeshBuilder) -> void:
	mb.box("appliance", Vector3(0, 0.3, 0.2), Vector3(0.8, 0.56, 0.3))
	mb.cylinder("metal_dark", Vector3(0.1, 0.3, 0.351), 0.2, 0.01, 10, Vector3.BACK)
	mb.box("metal_dark", Vector3(-0.3, 0.0, 0.2), Vector3(0.04, 0.04, 0.4))
	mb.box("metal_dark", Vector3(0.3, 0.0, 0.2), Vector3(0.04, 0.04, 0.4))


static func _water_tank(mb: MeshBuilder) -> void:
	for p in [Vector3(-0.4, 0, -0.4), Vector3(0.4, 0, -0.4), Vector3(-0.4, 0, 0.4), Vector3(0.4, 0, 0.4)]:
		mb.box("metal_dark", p + Vector3(0, 0.2, 0), Vector3(0.05, 0.4, 0.05))
	mb.box("metal_dark", Vector3(0, 0.42, 0), Vector3(0.95, 0.05, 0.95))
	mb.cylinder("tank", Vector3(0, 0.45, 0), 0.55, 1.1, 12)
	mb.cylinder("tank", Vector3(0, 1.55, 0), 0.2, 0.08, 8)


static func _dish(mb: MeshBuilder) -> void:
	mb.cylinder("metal_dark", Vector3(0, 0, 0), 0.03, 0.85, 6)
	# Shallow dish facing +Z, tilted up ~35 degrees.
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(-35.0))
	var c := Vector3(0, 0.85, 0.05)
	var segs := 12
	var r := 0.45
	var depth := 0.12
	var apex := c + tilt * Vector3(0, 0, -depth)
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var p0 := c + tilt * Vector3(cos(a0) * r, sin(a0) * r, 0)
		var p1 := c + tilt * Vector3(cos(a1) * r, sin(a1) * r, 0)
		mb.tri("dish", apex, p0, p1, tilt * Vector3.BACK)
		mb.tri("dish", apex, p1, p0, tilt * Vector3.FORWARD)
	mb.beam("metal_dark", c + tilt * Vector3(0, -r * 0.8, 0), c + tilt * Vector3(0, 0, 0.45), 0.02)
	mb.box("metal_dark", c + tilt * Vector3(0, 0, 0.47), Vector3(0.06, 0.06, 0.1), tilt)


static func _solar(mb: MeshBuilder) -> void:
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(-32.0))
	mb.box("solar_panel", Vector3(0, 0.75, 0.0), Vector3(2.0, 0.05, 1.1), tilt)
	mb.cylinder("tank", Vector3(-0.95, 1.25, -0.5), 0.25, 1.9, 10, Vector3.RIGHT)
	for x in [-0.9, 0.9]:
		mb.box("metal_dark", Vector3(x, 0.45, 0.4), Vector3(0.04, 0.9, 0.04))
		mb.box("metal_dark", Vector3(x, 0.75, -0.45), Vector3(0.04, 1.5, 0.04))


static func _rebar(mb: MeshBuilder) -> void:
	mb.box("concrete_raw", Vector3(0, 0.3, 0), Vector3(0.32, 0.6, 0.32))
	for p in [Vector2(-0.1, -0.1), Vector2(0.1, -0.1), Vector2(-0.1, 0.1), Vector2(0.1, 0.1)]:
		var bend := Vector3(p.x * 0.6, 0, p.y * 0.6)
		mb.beam("rebar", Vector3(p.x, 0.55, p.y), Vector3(p.x, 1.3, p.y) + bend, 0.024)
		mb.beam("rebar", Vector3(p.x, 1.3, p.y) + bend, Vector3(p.x, 1.55, p.y) + bend * 2.5, 0.024)


static func _lamp(mb: MeshBuilder) -> void:
	mb.cylinder("metal_dark", Vector3.ZERO, 0.1, 8.0, 8, Vector3.UP, true, 0.06)
	mb.beam("metal_dark", Vector3(0, 7.8, 0), Vector3(0, 8.1, 1.6), 0.06)
	mb.box("metal_dark", Vector3(0, 8.05, 1.75), Vector3(0.3, 0.12, 0.6))
	mb.box("lamp", Vector3(0, 7.97, 1.75), Vector3(0.24, 0.04, 0.5))


static func _olive(mb: MeshBuilder) -> void:
	mb.cylinder("bark", Vector3.ZERO, 0.16, 1.3, 7, Vector3.UP, false, 0.11)
	mb.beam("bark", Vector3(0, 1.2, 0), Vector3(0.5, 1.9, 0.2), 0.1)
	mb.beam("bark", Vector3(0, 1.2, 0), Vector3(-0.4, 1.8, -0.3), 0.1)
	mb.sphere("foliage_olive", Vector3(0.2, 2.3, 0.1), Vector3(1.4, 0.8, 1.3), 4, 7)
	mb.sphere("foliage_olive", Vector3(-0.5, 2.0, -0.3), Vector3(0.9, 0.6, 0.9), 4, 7)
	mb.sphere("foliage_olive", Vector3(0.7, 1.95, 0.5), Vector3(0.8, 0.55, 0.8), 4, 7)


static func _palm(mb: MeshBuilder) -> void:
	mb.cylinder("bark", Vector3.ZERO, 0.22, 6.5, 7, Vector3.UP, false, 0.16)
	var top := Vector3(0, 6.5, 0)
	for i in 9:
		var a := TAU * i / 9.0
		var dir := Vector3(cos(a), 0, sin(a))
		var mid := top + dir * 1.4 + Vector3(0, 0.35, 0)
		var tip := top + dir * 2.7 - Vector3(0, 0.9, 0)
		var side := dir.cross(Vector3.UP) * 0.35
		mb.quad("foliage_palm", top, mid + side, tip, mid - side, Vector3.UP)
		mb.quad("foliage_palm", top, mid - side, tip, mid + side, Vector3.DOWN)


## Simple sedan body; forward = -Z. Shared by parked cars and drivable cars.
static func car_body(mb: MeshBuilder) -> void:
	mb.box("car_paint", Vector3(0, 0.62, 0), Vector3(1.76, 0.62, 4.4))
	mb.box("car_paint", Vector3(0, 1.12, 0.25), Vector3(1.6, 0.46, 2.3))
	mb.box("car_glass", Vector3(0, 1.12, -0.9), Vector3(1.5, 0.4, 0.04), Basis(Vector3.RIGHT, deg_to_rad(-35)))
	mb.box("car_glass", Vector3(0, 1.12, 1.4), Vector3(1.5, 0.38, 0.04), Basis(Vector3.RIGHT, deg_to_rad(30)))
	mb.box("car_glass", Vector3(0.805, 1.14, 0.25), Vector3(0.02, 0.34, 2.1))
	mb.box("car_glass", Vector3(-0.805, 1.14, 0.25), Vector3(0.02, 0.34, 2.1))
	for w in [Vector3(0.8, 0.34, -1.35), Vector3(-0.8, 0.34, -1.35), Vector3(0.8, 0.34, 1.35), Vector3(-0.8, 0.34, 1.35)]:
		mb.cylinder("tyre", w - Vector3(signf(w.x) * 0.11, 0, 0), 0.34, 0.22, 10, Vector3.RIGHT)
	mb.box("headlight", Vector3(0.6, 0.72, -2.2), Vector3(0.36, 0.14, 0.03))
	mb.box("headlight", Vector3(-0.6, 0.72, -2.2), Vector3(0.36, 0.14, 0.03))
	mb.box("taillight", Vector3(0.62, 0.76, 2.2), Vector3(0.3, 0.12, 0.03))
	mb.box("taillight", Vector3(-0.62, 0.76, 2.2), Vector3(0.3, 0.12, 0.03))
	mb.box("metal_dark", Vector3(0, 0.42, -2.21), Vector3(1.7, 0.16, 0.06))
	mb.box("metal_dark", Vector3(0, 0.42, 2.21), Vector3(1.7, 0.16, 0.06))


## What the passenger sees from inside: hood, dashboard, pillars, roof frame,
## door tops and seats — no glass, so the view out stays clear.
static func car_interior(mb: MeshBuilder) -> void:
	mb.box("car_paint", Vector3(0, 0.78, -1.45), Vector3(1.76, 0.3, 1.5))
	mb.box("metal_dark", Vector3(0, 0.98, -0.72), Vector3(1.6, 0.2, 0.45))
	mb.box("metal_dark", Vector3(-0.42, 1.12, -0.62), Vector3(0.36, 0.36, 0.06), Basis(Vector3.RIGHT, deg_to_rad(-20)))
	for sx in [-1.0, 1.0]:
		mb.beam("car_paint", Vector3(0.79 * sx, 0.95, -0.95), Vector3(0.72 * sx, 1.4, -0.35), 0.07)
		mb.beam("car_paint", Vector3(0.72 * sx, 1.4, -0.35), Vector3(0.72 * sx, 1.4, 1.3), 0.06)
		mb.beam("car_paint", Vector3(0.8 * sx, 0.95, 0.35), Vector3(0.74 * sx, 1.4, 0.3), 0.08)
		mb.box("car_paint", Vector3(0.82 * sx, 0.9, 0.2), Vector3(0.06, 0.12, 2.2))
	mb.box("car_paint", Vector3(0, 1.42, 0.5), Vector3(1.48, 0.04, 1.7))
	mb.beam("car_paint", Vector3(-0.72, 1.4, -0.35), Vector3(0.72, 1.4, -0.35), 0.06)
	mb.box("fabric_sofa", Vector3(0.42, 0.6, 0.35), Vector3(0.55, 0.15, 0.55))
	mb.box("fabric_sofa", Vector3(-0.42, 0.6, 0.35), Vector3(0.55, 0.15, 0.55))
	mb.box("fabric_sofa", Vector3(-0.42, 0.95, 0.62), Vector3(0.55, 0.65, 0.12))
	mb.box("fabric_sofa", Vector3(0, 0.75, 1.3), Vector3(1.5, 0.45, 0.5))
	mb.box("fabric_red", Vector3(0.1, 1.33, -0.42), Vector3(0.08, 0.08, 0.02))
	mb.beam("fabric_red", Vector3(0.1, 1.38, -0.42), Vector3(0.1, 1.28, -0.42), 0.01)


static func _billboard(mb: MeshBuilder) -> void:
	mb.cylinder("metal_dark", Vector3.ZERO, 0.25, 7.0, 8)
	mb.box("metal_dark", Vector3(0, 8.6, 0), Vector3(6.2, 3.2, 0.3))
	mb.box("sign_board", Vector3(0, 8.6, 0.17), Vector3(6.0, 3.0, 0.04))
	mb.box("sign_board", Vector3(0, 8.6, -0.17), Vector3(6.0, 3.0, 0.04))


## Boxy 1980s German saloon (the long-hood, upright-grille kind every uncle in
## Amman drove, and half the old taxis). No badges. Forward = -Z.
static func classic_body(mb: MeshBuilder) -> void:
	var paint := mb.color
	# Lower body, hood and boot (three-box silhouette).
	mb.box("car_paint", Vector3(0, 0.6, 0), Vector3(1.78, 0.5, 4.7))
	mb.box("car_paint", Vector3(0, 0.88, -1.55), Vector3(1.74, 0.08, 1.55))
	mb.box("car_paint", Vector3(0, 0.88, 1.85), Vector3(1.74, 0.08, 0.95))
	# Greenhouse: thin pillars, big glass.
	mb.box("car_paint", Vector3(0, 1.38, 0.3), Vector3(1.58, 0.06, 1.75))
	for sx in [-0.77, 0.77]:
		mb.beam("car_paint", Vector3(sx, 0.92, -0.75), Vector3(sx * 0.98, 1.36, -0.5), 0.07)
		mb.beam("car_paint", Vector3(sx, 0.92, 0.25), Vector3(sx * 0.98, 1.36, 0.25), 0.07)
		mb.beam("car_paint", Vector3(sx, 0.92, 1.35), Vector3(sx * 0.98, 1.36, 1.15), 0.09)
	mb.box("car_glass", Vector3(0, 1.13, -0.63), Vector3(1.5, 0.5, 0.04), Basis(Vector3.RIGHT, deg_to_rad(-28)))
	mb.box("car_glass", Vector3(0, 1.13, 1.27), Vector3(1.5, 0.46, 0.04), Basis(Vector3.RIGHT, deg_to_rad(28)))
	mb.box("car_glass", Vector3(0.79, 1.14, 0.32), Vector3(0.02, 0.4, 1.75))
	mb.box("car_glass", Vector3(-0.79, 1.14, 0.32), Vector3(0.02, 0.4, 1.75))
	# Chrome: upright grille with slats, bumpers, side strips, window trim.
	mb.color = Color.WHITE
	mb.box("chrome", Vector3(0, 0.72, -2.36), Vector3(0.5, 0.36, 0.04))
	mb.color = Color(0.12, 0.12, 0.12)
	for i in 7:
		mb.box("metal_dark", Vector3(-0.2 + i * 0.067, 0.72, -2.38), Vector3(0.02, 0.3, 0.02))
	mb.color = Color.WHITE
	mb.box("chrome", Vector3(0, 0.45, -2.4), Vector3(1.8, 0.12, 0.1))
	mb.box("chrome", Vector3(0, 0.45, 2.4), Vector3(1.8, 0.12, 0.1))
	mb.box("chrome", Vector3(0.895, 0.62, 0), Vector3(0.015, 0.035, 4.2))
	mb.box("chrome", Vector3(-0.895, 0.62, 0), Vector3(0.015, 0.035, 4.2))
	mb.box("chrome", Vector3(0, 0.935, -0.72), Vector3(1.52, 0.025, 0.03))
	# Big rectangular headlamps, amber indicators, ribbed tail lamps.
	mb.box("headlight", Vector3(0.6, 0.72, -2.36), Vector3(0.42, 0.22, 0.04))
	mb.box("headlight", Vector3(-0.6, 0.72, -2.36), Vector3(0.42, 0.22, 0.04))
	mb.box("lamp_amber", Vector3(0.84, 0.55, -2.34), Vector3(0.1, 0.08, 0.04))
	mb.box("lamp_amber", Vector3(-0.84, 0.55, -2.34), Vector3(0.1, 0.08, 0.04))
	mb.box("taillight", Vector3(0.62, 0.72, 2.36), Vector3(0.42, 0.2, 0.03))
	mb.box("taillight", Vector3(-0.62, 0.72, 2.36), Vector3(0.42, 0.2, 0.03))
	# Wheels with chrome hubcaps.
	for w in [Vector3(0.8, 0.34, -1.45), Vector3(-0.8, 0.34, -1.45), Vector3(0.8, 0.34, 1.4), Vector3(-0.8, 0.34, 1.4)]:
		mb.color = Color.WHITE
		mb.cylinder("tyre", w - Vector3(signf(w.x) * 0.11, 0, 0), 0.34, 0.22, 12, Vector3.RIGHT)
		mb.cylinder("chrome", w + Vector3(signf(w.x) * 0.115, 0, 0), 0.18, 0.012, 10, Vector3.RIGHT)
	mb.color = paint


## What the passenger sees in the classic: wood dash, thin pillars, no glass.
static func classic_interior(mb: MeshBuilder) -> void:
	mb.box("car_paint", Vector3(0, 0.82, -1.6), Vector3(1.74, 0.1, 1.55))
	mb.color = Color.WHITE
	mb.box("wood", Vector3(0, 0.98, -0.78), Vector3(1.56, 0.12, 0.3))
	mb.box("metal_dark", Vector3(0, 0.9, -0.7), Vector3(1.56, 0.12, 0.42))
	mb.cylinder("metal_dark", Vector3(-0.42, 1.08, -0.6), 0.2, 0.025, 14, Vector3(0, 0.45, 1).normalized())
	mb.box("chrome", Vector3(0.0, 1.06, -0.82), Vector3(0.14, 0.04, 0.02))
	for sx in [-1.0, 1.0]:
		mb.beam("car_paint", Vector3(0.77 * sx, 0.92, -0.75), Vector3(0.75 * sx, 1.36, -0.5), 0.06)
		mb.beam("car_paint", Vector3(0.75 * sx, 1.37, -0.5), Vector3(0.75 * sx, 1.37, 1.2), 0.05)
		mb.beam("car_paint", Vector3(0.77 * sx, 0.92, 0.25), Vector3(0.75 * sx, 1.36, 0.25), 0.06)
		mb.box("fabric_sofa", Vector3(0.79 * sx, 0.86, 0.3), Vector3(0.06, 0.14, 2.2))
	mb.box("car_paint", Vector3(0, 1.4, 0.35), Vector3(1.5, 0.03, 1.75))
	mb.beam("car_paint", Vector3(-0.75, 1.37, -0.5), Vector3(0.75, 1.37, -0.5), 0.05)
	mb.box("fabric_red", Vector3(0.42, 0.6, 0.35), Vector3(0.55, 0.15, 0.55))
	mb.box("fabric_red", Vector3(-0.42, 0.6, 0.35), Vector3(0.55, 0.15, 0.55))
	mb.box("fabric_red", Vector3(-0.42, 0.95, 0.62), Vector3(0.55, 0.65, 0.12))
	mb.box("fabric_red", Vector3(0, 0.75, 1.4), Vector3(1.5, 0.45, 0.5))
	# Prayer beads (masbaha) hanging from the mirror.
	mb.box("metal_dark", Vector3(0.05, 1.3, -0.45), Vector3(0.22, 0.07, 0.03))
	mb.color = Color("2a7a5a")
	for i in 8:
		mb.sphere("paint", Vector3(0.05, 1.24 - i * 0.022, -0.45), Vector3(0.012, 0.012, 0.012), 2, 4)


static func _taxi_sign(mb: MeshBuilder) -> void:
	mb.box("sign_light", Vector3(0, 1.52, 0.2), Vector3(0.55, 0.16, 0.22))
	mb.color = Color(0.1, 0.1, 0.1)
	mb.box("paint", Vector3(0, 1.47, 0.2), Vector3(0.56, 0.04, 0.23))
	mb.color = Color.WHITE


static func _traffic_light(mb: MeshBuilder) -> void:
	mb.cylinder("metal_dark", Vector3.ZERO, 0.09, 4.2, 8)
	mb.box("metal_dark", Vector3(0, 3.6, -0.05), Vector3(0.36, 1.1, 0.3))
	mb.box("lamp_red", Vector3(0, 3.95, -0.21), Vector3(0.2, 0.2, 0.04))
	mb.box("lamp_off", Vector3(0, 3.6, -0.21), Vector3(0.2, 0.2, 0.04))
	mb.box("lamp_off", Vector3(0, 3.25, -0.21), Vector3(0.2, 0.2, 0.04))
	mb.box("signage_yellow", Vector3(0, 1.2, -0.1), Vector3(0.24, 0.3, 0.03))


static func _dumpster(mb: MeshBuilder) -> void:
	mb.box("dumpster", Vector3(0, 0.62, 0), Vector3(1.7, 1.0, 1.05))
	mb.box("dumpster", Vector3(0, 1.16, 0.05), Vector3(1.75, 0.08, 1.15), Basis(Vector3.RIGHT, -0.08))
	for x in [-0.7, 0.7]:
		for z in [-0.4, 0.4]:
			mb.cylinder("tyre", Vector3(x, 0.06, z), 0.06, 0.08, 6, Vector3.RIGHT)
	mb.box("metal_dark", Vector3(0, 0.15, 0), Vector3(1.6, 0.1, 0.95))


static func _street_sign(mb: MeshBuilder) -> void:
	mb.cylinder("metal_dark", Vector3.ZERO, 0.04, 2.6, 6)
	mb.box("street_sign", Vector3(0, 2.45, 0), Vector3(1.1, 0.34, 0.03))
	mb.color = Color(0.92, 0.92, 0.9)
	mb.box("paint", Vector3(0, 2.45, -0.017), Vector3(1.06, 0.3, 0.004))
	mb.box("paint", Vector3(0, 2.45, 0.017), Vector3(1.06, 0.3, 0.004))
	mb.color = Color.WHITE


## Two plastic chairs and a little table with tea glasses: the shopkeeper's office.
static func _chairs_tea(mb: MeshBuilder) -> void:
	for x in [-0.55, 0.55]:
		mb.color = Color(0.95, 0.95, 0.93)
		mb.box("paint", Vector3(x, 0.42, 0), Vector3(0.44, 0.04, 0.42))
		mb.box("paint", Vector3(x, 0.68, 0.2), Vector3(0.44, 0.5, 0.04))
		for lx in [-0.18, 0.18]:
			for lz in [-0.17, 0.17]:
				mb.box("paint", Vector3(x + lx, 0.2, lz), Vector3(0.03, 0.42, 0.03))
	mb.color = Color(0.5, 0.35, 0.22)
	mb.cylinder("wood", Vector3(0, 0, -0.45), 0.2, 0.5, 8)
	mb.color = Color(0.85, 0.55, 0.3)
	mb.cylinder("water_bottle", Vector3(-0.06, 0.5, -0.45), 0.025, 0.08, 6)
	mb.cylinder("water_bottle", Vector3(0.06, 0.5, -0.45), 0.025, 0.08, 6)
	mb.color = Color.WHITE


static func _planter(mb: MeshBuilder) -> void:
	mb.box("limestone_old", Vector3(0, 0.3, 0), Vector3(1.1, 0.6, 1.1))
	mb.box("terrain", Vector3(0, 0.58, 0), Vector3(0.95, 0.04, 0.95))
	mb.sphere("foliage_olive", Vector3(0, 0.95, 0), Vector3(0.5, 0.45, 0.5), 4, 7)


static func _awning(mb: MeshBuilder) -> void:
	var w := 2.9
	mb.quad("awning", Vector3(-w * 0.5, 3.0, 0.05), Vector3(w * 0.5, 3.0, 0.05), Vector3(w * 0.5, 2.6, 1.1), Vector3(-w * 0.5, 2.6, 1.1), Vector3(0, 0.94, 0.34))
	mb.quad("awning", Vector3(w * 0.5, 3.0, 0.05), Vector3(-w * 0.5, 3.0, 0.05), Vector3(-w * 0.5, 2.6, 1.1), Vector3(w * 0.5, 2.6, 1.1), Vector3(0, -0.94, -0.34))
	mb.quad("awning", Vector3(-w * 0.5, 2.6, 1.1), Vector3(w * 0.5, 2.6, 1.1), Vector3(w * 0.5, 2.38, 1.1), Vector3(-w * 0.5, 2.38, 1.1), Vector3.BACK)
	mb.beam("metal_dark", Vector3(-w * 0.5, 3.0, 0.05), Vector3(-w * 0.5, 2.6, 1.1), 0.03)
	mb.beam("metal_dark", Vector3(w * 0.5, 3.0, 0.05), Vector3(w * 0.5, 2.6, 1.1), 0.03)


## Washing hung out on the balcony rail.
static func _laundry(mb: MeshBuilder) -> void:
	mb.beam("metal_dark", Vector3(-1.2, 1.45, 0.95), Vector3(1.2, 1.45, 0.95), 0.012)
	var cols := [Color("d9d4c8"), Color("3b5a7a"), Color("b8402e"), Color("f2f0ea"), Color("6a8a5a"), Color("e6c21a")]
	for i in 6:
		mb.color = cols[i]
		var x := -1.0 + i * 0.4
		var h := 0.35 + (i % 3) * 0.12
		mb.quad("cloth", Vector3(x - 0.15, 1.45, 0.96), Vector3(x + 0.15, 1.45, 0.96), Vector3(x + 0.15, 1.45 - h, 0.97), Vector3(x - 0.15, 1.45 - h, 0.97), Vector3.BACK)
		mb.quad("cloth", Vector3(x + 0.15, 1.45, 0.96), Vector3(x - 0.15, 1.45, 0.96), Vector3(x - 0.15, 1.45 - h, 0.97), Vector3(x + 0.15, 1.45 - h, 0.97), Vector3.FORWARD)
	mb.color = Color.WHITE


## Window with a half-lowered roll shutter (the summer-afternoon look).
static func _window_shutter(mb: MeshBuilder) -> void:
	_window_rect(mb, 1.3, 1.4, false)
	mb.box("aluminium", Vector3(0, 2.47, 0.1), Vector3(1.4, 0.18, 0.18))
	mb.box("shutter", Vector3(0, 2.0, 0.05), Vector3(1.32, 0.8, 0.03))
	for i in 7:
		mb.box("metal_dark", Vector3(0, 1.66 + i * 0.1, 0.067), Vector3(1.32, 0.01, 0.01))


## Rooftop stair room (ghurfa) with a metal door and a small window.
static func _roof_room(mb: MeshBuilder) -> void:
	mb.collide = true
	mb.box("limestone", Vector3(0, 1.35, 0), Vector3(3.6, 2.7, 3.0))
	mb.collide = false
	mb.box("limestone_old", Vector3(0, 2.75, 0), Vector3(3.8, 0.12, 3.2))
	mb.box("metal_dark", Vector3(0.6, 1.05, -1.52), Vector3(0.9, 2.05, 0.04))
	mb.quad("glass_lit", Vector3(-1.2, 1.5, -1.515), Vector3(-0.4, 1.5, -1.515), Vector3(-0.4, 2.1, -1.515), Vector3(-1.2, 2.1, -1.515), Vector3.FORWARD)
	mb.cylinder("tank", Vector3(-0.8, 2.81, 0.5), 0.5, 0.9, 10)


## Old rooftop TV aerial.
static func _antenna(mb: MeshBuilder) -> void:
	mb.cylinder("metal_dark", Vector3.ZERO, 0.025, 2.4, 6)
	for i in 5:
		var y := 1.6 + i * 0.16
		mb.beam("metal_dark", Vector3(-0.5 + i * 0.05, y, 0), Vector3(0.5 - i * 0.05, y, 0), 0.015)
	mb.beam("metal_dark", Vector3(0, 2.3, -0.4), Vector3(0, 2.3, 0.4), 0.015)


## Crate of water bottles the water seller carries.
static func _water_crate(mb: MeshBuilder) -> void:
	mb.color = Color("2a6aa8")
	mb.box("paint", Vector3(0, 0.08, 0), Vector3(0.36, 0.14, 0.26))
	mb.color = Color.WHITE
	for i in 3:
		for j in 2:
			mb.cylinder("water_bottle", Vector3(-0.11 + i * 0.11, 0.08, -0.06 + j * 0.12), 0.035, 0.24, 6)
			mb.cylinder("signage_green", Vector3(-0.11 + i * 0.11, 0.32, -0.06 + j * 0.12), 0.015, 0.025, 6)



## Awassi sheep, the breed you see along Airport Road: cream fleece, a brown
## head and legs, and the fat tail. Faces -Z. `graze` puts the head down.
static func _sheep(mb: MeshBuilder, graze: bool) -> void:
	mb.color = Color("efe6d2")
	mb.sphere("wool", Vector3(0, 0.66, 0.02), Vector3(0.33, 0.3, 0.56), 5, 9)
	mb.sphere("wool", Vector3(0, 0.6, 0.5), Vector3(0.22, 0.2, 0.17), 4, 7)    # fat tail
	mb.sphere("wool", Vector3(0, 0.8, -0.32), Vector3(0.24, 0.2, 0.22), 4, 7)  # shoulders
	mb.color = Color("6b4a32")
	for x: float in [-0.15, 0.15]:
		for z: float in [-0.32, 0.34]:
			mb.cylinder("hair", Vector3(x, 0.0, z), 0.045, 0.46, 5, Vector3.UP, true, 0.04)
	var head_c := Vector3(0, 0.36, -0.74) if graze else Vector3(0, 0.88, -0.66)
	var tilt := Basis(Vector3.RIGHT, 0.9 if graze else -0.25)
	mb.color = Color("efe6d2")
	mb.cylinder("wool", Vector3(0, 0.74, -0.48), 0.13, (head_c - Vector3(0, 0.74, -0.48)).length(), 6, head_c - Vector3(0, 0.74, -0.48), true, 0.1)
	mb.color = Color("5a3b26")
	mb.box("hair", head_c, Vector3(0.16, 0.18, 0.28), tilt)
	for x: float in [-1.0, 1.0]:
		mb.box("hair", head_c + tilt * Vector3(0.12 * x, 0.04, 0.06), Vector3(0.14, 0.04, 0.07), tilt * Basis(Vector3.FORWARD, 0.5 * x))
	mb.color = Color.WHITE


## A shepherd's dog: lean, sandy, ears up. Faces -Z.
static func _dog(mb: MeshBuilder) -> void:
	mb.color = Color("c9a46a")
	mb.box("hair", Vector3(0, 0.5, 0), Vector3(0.24, 0.24, 0.72))
	mb.box("hair", Vector3(0, 0.66, -0.42), Vector3(0.2, 0.2, 0.22))
	mb.box("hair", Vector3(0, 0.61, -0.58), Vector3(0.11, 0.1, 0.16))
	for x: float in [-0.06, 0.06]:
		mb.box("hair", Vector3(x, 0.8, -0.4), Vector3(0.05, 0.1, 0.03))
	mb.box("hair", Vector3(0, 0.6, 0.42), Vector3(0.05, 0.05, 0.28), Basis(Vector3.RIGHT, -0.6))
	for x: float in [-0.08, 0.08]:
		for z: float in [-0.25, 0.27]:
			mb.box("hair", Vector3(x, 0.19, z), Vector3(0.06, 0.38, 0.06))
	mb.color = Color.WHITE
