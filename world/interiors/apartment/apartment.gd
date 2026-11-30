extends Node3D
## The flat in Abdoun: home base. Mohammed's cousin's place (he's in Dubai).
## Lives inside HomeBuilding on the third level of a real building in the
## streamed city, so its windows and balcony look onto the actual street.
##
## Fridge: Um Mohammed's maqluba (a Meals.eat). Wardrobe: outfits. Bed: save +
## sleep. Gas canister: nearly empty (side-quest hook). Balcony: the street,
## the neighbours' laundry, the next jebel, and a memory beat.
##
## Local frame: floor at y = 0, rooms x -7..7, z -5..5; the street and the
## balcony are on the -X side, the front door on +Z.

const OUTFITS := ["traditional", "casual", "smart", "travel", "elder"]
const OUTFIT_NAMES := {"traditional": "Dishdasha, red shmagh and agal", "casual": "Jeans and a t-shirt", "smart": "Suit for weddings and aunts", "travel": "Travel clothes", "elder": "Jacket over the dishdasha, like your grandfather"}
const H := 2.9            ## ceiling height
const OUT := 7.2          ## outer face, x
const OUTZ := 5.2         ## outer face, z

## Set by HomeBuilding so the outside matches the rest of the building.
var stone_tint := Color(0.97, 0.93, 0.84)
var band_height := 3.2

var _mb: MeshBuilder
var _glass: MeshBuilder


func _ready() -> void:
	_mb = MeshBuilder.new()
	_mb.collide = true
	_glass = MeshBuilder.new()
	_lights()
	_shell()
	_living()
	_kitchen()
	_bedroom()
	_balcony()
	_commit()
	_interactions()
	WorldClock.prayer_called.connect(_on_prayer)


# --- light ---------------------------------------------------------------------------------

func _lights() -> void:
	for p in [Vector3(-3.2, H - 0.25, -0.6), Vector3(4.0, H - 0.25, -2.6), Vector3(4.0, H - 0.25, 2.6), Vector3(1.5, H - 0.25, 0.0)]:
		var o := OmniLight3D.new()
		o.position = p - Vector3(0, 0.45, 0)   # a little below the fitting, so the ceiling catches light too
		o.light_energy = 0.75
		o.omni_range = 6.5
		o.light_color = Color(1.0, 0.87, 0.68)
		add_child(o)
		_mb.collide = false
		_mb.cylinder("sign_light", p + Vector3(0, 0.2, 0), 0.24, 0.04, 12)
		_mb.cylinder("aluminium", p + Vector3(0, 0.235, 0), 0.27, 0.015, 12)
		_mb.collide = true


# --- shell ---------------------------------------------------------------------------------

## Outer wall from a to b (XZ) with openings [t0, t1, y0, y1] measured along
## the wall from a. Painted plaster inside, the building's limestone outside
## up to the next floor line, frames and a pane in every window.
func _outer_wall(a: Vector2, b: Vector2, openings: Array) -> void:
	var length := a.distance_to(b)
	var dir := (b - a) / length
	var out_n := Vector2(dir.y, -dir.x)
	if out_n.dot(a + b) < 0.0:
		out_n = -out_n
	var cuts := [0.0, length]
	for o in openings:
		cuts.append(o[0])
		cuts.append(o[1])
	cuts.sort()
	for i in cuts.size() - 1:
		var u0: float = cuts[i]
		var u1: float = cuts[i + 1]
		if u1 - u0 < 0.01:
			continue
		var gaps: Array = []
		for o in openings:
			if o[0] <= u0 + 0.001 and o[1] >= u1 - 0.001:
				gaps.append(o)
		var spans: Array = [[0.0, band_height]]
		for g in gaps:
			spans = [[0.0, g[2]], [g[3], band_height]]
		for sp in spans:
			if sp[1] - sp[0] < 0.01:
				continue
			_wall_piece(a, dir, out_n, u0, u1, sp[0], sp[1])
	for o in openings:
		_window_dressing(a, dir, out_n, o)


func _wall_piece(a: Vector2, dir: Vector2, out_n: Vector2, u0: float, u1: float, y0: float, y1: float) -> void:
	var mid := a + dir * (u0 + u1) * 0.5
	var along := u1 - u0
	var d3 := Vector3(dir.x, 0, dir.y)
	var n3 := Vector3(out_n.x, 0, out_n.y)
	var basis := Basis(d3, Vector3.UP, d3.cross(Vector3.UP).normalized())
	# Inside: plaster up to the ceiling.
	var iy1 := minf(y1, H)
	if iy1 > y0:
		_mb.box("wall_paint", Vector3(mid.x, (y0 + iy1) * 0.5, mid.y) - n3 * 0.16, Vector3(along, iy1 - y0, 0.12), basis)
	# Outside: stone, carried up to the next floor line.
	_mb.color = stone_tint
	_mb.box("limestone", Vector3(mid.x, (y0 + y1) * 0.5, mid.y) - n3 * 0.05, Vector3(along, y1 - y0, 0.1), basis)
	_mb.color = Color.WHITE


func _window_dressing(a: Vector2, dir: Vector2, out_n: Vector2, o: Array) -> void:
	var t0: float = o[0]
	var t1: float = o[1]
	var y0: float = o[2]
	var y1: float = o[3]
	var d3 := Vector3(dir.x, 0, dir.y)
	var n3 := Vector3(out_n.x, 0, out_n.y)
	var p0 := Vector3(a.x, 0, a.y) + d3 * t0
	var p1 := Vector3(a.x, 0, a.y) + d3 * t1
	var mid := (p0 + p1) * 0.5
	var w := t1 - t0
	var basis := Basis(d3, Vector3.UP, d3.cross(Vector3.UP).normalized())
	var door := y0 < 0.05
	_mb.collide = false
	# Aluminium frame and a centre mullion.
	for y in ([y1] if door else [y0, y1]):
		_mb.box("aluminium", mid + Vector3(0, y, 0) - n3 * 0.1, Vector3(w, 0.06, 0.08), basis)
	for p in [p0, p1, mid]:
		_mb.box("aluminium", p + Vector3(0, (y0 + y1) * 0.5, 0) - n3 * 0.1, Vector3(0.05, y1 - y0, 0.06), basis)
	if not door:
		# Stone sill outside, marble one inside.
		_mb.color = stone_tint
		_mb.box("limestone_old", mid + Vector3(0, y0 - 0.04, 0) + n3 * 0.06, Vector3(w + 0.2, 0.08, 0.16), basis)
		_mb.color = Color.WHITE
		_mb.box("floor_home", mid + Vector3(0, y0 - 0.02, 0) - n3 * 0.26, Vector3(w + 0.1, 0.04, 0.12), basis)
		# Light curtains, drawn to the sides.
		_mb.color = Color(0.93, 0.88, 0.78)
		for side: float in [-1.0, 1.0]:
			var cp := mid + d3 * side * (w * 0.5 + 0.12) - n3 * 0.32 + Vector3(0, (y0 + y1) * 0.5 + 0.1, 0)
			_mb.box("cloth", cp, Vector3(0.32, y1 - y0 + 0.5, 0.05), basis)
		_mb.color = Color.WHITE
	_mb.collide = true
	# A pane you can see through (sliding door gets two).
	_glass.quad("glass", p0 + Vector3(0, y0, 0) - n3 * 0.1, p1 + Vector3(0, y0, 0) - n3 * 0.1, p1 + Vector3(0, y1, 0) - n3 * 0.1, p0 + Vector3(0, y1, 0) - n3 * 0.1, n3)


func _shell() -> void:
	# Floor (cream tiles) and a white ceiling.
	var x := -7.0
	while x < 7.0:
		var z := -5.0
		while z < 5.0:
			_mb.color = Color(1.0, 0.95, 0.86)
			_mb.quad("floor_home", Vector3(x, 0, z), Vector3(x + 2, 0, z), Vector3(x + 2, 0, z + 2), Vector3(x, 0, z + 2), Vector3.UP)
			_mb.color = Color(1.25, 1.24, 1.2)
			_mb.quad("plaster", Vector3(x, H, z), Vector3(x + 2, H, z), Vector3(x + 2, H, z + 2), Vector3(x, H, z + 2), Vector3.DOWN)
			z += 2.0
		x += 2.0
	_mb.color = Color.WHITE
	# Outer walls (corner to corner on the outer faces).
	# Street side (-X): living-room window and the balcony's sliding door.
	_outer_wall(Vector2(-OUT, OUTZ), Vector2(-OUT, -OUTZ), [[1.4, 5.4, 0.0, 2.35], [6.4, 8.6, 0.9, 2.3]])
	# North: living-room window, kitchen window over the counter.
	_outer_wall(Vector2(-OUT, -OUTZ), Vector2(OUT, -OUTZ), [[1.6, 3.6, 0.9, 2.3], [10.2, 12.2, 1.15, 2.3]])
	# East: bedroom window.
	_outer_wall(Vector2(OUT, -OUTZ), Vector2(OUT, OUTZ), [[7.4, 9.2, 0.9, 2.3]])
	# South: front door to the stairwell, bedroom window.
	_outer_wall(Vector2(OUT, OUTZ), Vector2(-OUT, OUTZ), [[2.0, 3.8, 0.9, 2.3], [8.7, 9.7, 0.0, 2.2]])
	# The front door itself (closed; it's an Interactable).
	_mb.box("wood", Vector3(-2.0, 1.1, 5.1), Vector3(1.0, 2.2, 0.06))
	_mb.collide = false
	_mb.box("metal_dark", Vector3(-1.62, 1.05, 5.05), Vector3(0.05, 0.05, 0.12))
	_mb.collide = true
	# Interior walls: living | kitchen+bedroom at x = 1 (open doorway in the
	# middle), kitchen | bedroom at z = 0 (doorway by the hall).
	_mb.box("wall_paint", Vector3(1.0, H * 0.5, -3.2), Vector3(0.12, H, 3.6))
	_mb.box("wall_paint", Vector3(1.0, H * 0.5, 3.2), Vector3(0.12, H, 3.6))
	_mb.box("wall_paint", Vector3(1.0, H - 0.25, 0.0), Vector3(0.12, 0.5, 2.8))
	_mb.box("wall_paint", Vector3(4.6, H * 0.5, 0.0), Vector3(4.8, H, 0.12))
	# Skirting boards.
	_mb.collide = false
	_mb.color = Color(0.55, 0.42, 0.3)
	for seg in [[Vector3(-3.0, 0.05, -4.92), Vector3(7.8, 0.1, 0.03)], [Vector3(-3.0, 0.05, 4.92), Vector3(7.8, 0.1, 0.03)], [Vector3(-6.92, 0.05, 0), Vector3(0.03, 0.1, 9.8)]]:
		_mb.box("wood", seg[0], seg[1])
	_mb.color = Color.WHITE
	_mb.collide = true


# --- rooms ---------------------------------------------------------------------------------

func _living() -> void:
	# Majlis-style L of low sofas: wooden base, seat cushion, back cushions.
	_sofa(Vector3(-6.45, 0, -2.9), 3.4, PI * 0.5)
	_sofa(Vector3(-3.6, 0, -4.45), 4.6, 0.0)
	_mb.collide = false
	# Rug with an embroidered border.
	_mb.color = Color(0.62, 0.16, 0.14)
	_mb.box("embroidery", Vector3(-3.6, 0.012, -1.6), Vector3(3.8, 0.02, 2.8))
	_mb.color = Color(0.86, 0.78, 0.6)
	_mb.box("cloth", Vector3(-3.6, 0.018, -1.6), Vector3(3.2, 0.02, 2.2))
	_mb.color = Color.WHITE
	_mb.collide = true
	# Coffee table with a tea tray, glasses and a dallah.
	_mb.box("wood", Vector3(-3.6, 0.2, -1.8), Vector3(1.3, 0.04, 0.75))
	for cx: float in [-4.15, -3.05]:
		for cz: float in [-2.1, -1.5]:
			_mb.box("wood", Vector3(cx, 0.1, cz), Vector3(0.05, 0.2, 0.05))
	_mb.collide = false
	_mb.cylinder("aluminium", Vector3(-3.6, 0.22, -1.8), 0.28, 0.02, 14)
	_mb.color = Color(0.85, 0.5, 0.25)
	for k in 4:
		_mb.cylinder("water_bottle", Vector3(-3.75 + (k % 2) * 0.3, 0.24, -1.92 + (k / 2) * 0.24), 0.03, 0.09, 6)
	_mb.color = Color(0.83, 0.68, 0.3)
	_mb.cylinder("chrome", Vector3(-3.45, 0.24, -1.62), 0.07, 0.16, 8, Vector3.UP, true, 0.03)
	_mb.color = Color.WHITE
	_mb.collide = true
	# TV on a low console, against the hall wall.
	_mb.box("wood", Vector3(0.6, 0.25, -2.4), Vector3(0.45, 0.5, 1.8))
	_mb.box("metal_dark", Vector3(0.55, 1.05, -2.4), Vector3(0.06, 0.62, 1.1))
	# A framed calligraphy of the city's name, and a wall clock.
	_mb.collide = false
	_mb.box("wood", Vector3(0.92, 2.1, -2.4), Vector3(0.04, 0.6, 1.2))
	_mb.box("plaster", Vector3(0.9, 2.1, -2.4), Vector3(0.02, 0.5, 1.1))
	_mb.cylinder("plaster", Vector3(-1.4, 2.2, -4.96), 0.18, 0.03, 16, Vector3.BACK)
	_mb.cylinder("metal_dark", Vector3(-1.4, 2.2, -4.98), 0.2, 0.02, 16, Vector3.BACK)
	_mb.collide = true
	var cal := Label3D.new()
	cal.text = "عمّان"
	cal.font = load("res://assets/ui/font_sign.tres")
	cal.font_size = 120
	cal.pixel_size = 0.0028
	cal.modulate = Color(0.2, 0.15, 0.12)
	cal.position = Vector3(0.88, 2.1, -2.4)
	cal.rotation.y = -PI * 0.5
	add_child(cal)
	# Shoe rack by the front door.
	_mb.box("wood", Vector3(-0.9, 0.25, 4.7), Vector3(0.9, 0.5, 0.35))


func _sofa(origin: Vector3, length: float, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	_mb.box("wood", origin + b * Vector3(0, 0.12, 0), Vector3(length, 0.24, 0.85), b)
	_mb.color = Color(0.78, 0.66, 0.5)
	_mb.box("fabric_sofa", origin + b * Vector3(0, 0.33, 0.02), Vector3(length - 0.05, 0.18, 0.8), b)
	_mb.collide = false
	_mb.color = Color(0.55, 0.2, 0.18)
	var n := int(length / 0.9)
	for k in n:
		var x := -length * 0.5 + (k + 0.5) * length / n
		_mb.box("embroidery", origin + b * Vector3(x, 0.62, -0.32), Vector3(length / n - 0.08, 0.42, 0.16), b * Basis(Vector3.RIGHT, -0.12))
	_mb.color = Color.WHITE
	_mb.collide = true


func _kitchen() -> void:
	# Lower cabinets + counter along the north wall, uppers above.
	_mb.color = Color(0.93, 0.9, 0.84)
	_mb.box("wood", Vector3(3.9, 0.43, -4.62), Vector3(5.4, 0.86, 0.6))
	_mb.color = Color(0.32, 0.3, 0.28)
	_mb.box("floor_home", Vector3(3.9, 0.89, -4.6), Vector3(5.5, 0.05, 0.66))
	_mb.color = Color(0.93, 0.9, 0.84)
	_mb.box("wood", Vector3(2.6, 2.15, -4.75), Vector3(2.6, 0.7, 0.35))
	_mb.box("wood", Vector3(6.2, 2.15, -4.75), Vector3(1.4, 0.7, 0.35))
	_mb.color = Color.WHITE
	_mb.collide = false
	for k in 6:
		_mb.box("aluminium", Vector3(1.6 + k * 0.85, 0.75, -4.31), Vector3(0.22, 0.03, 0.03))
	# Sink and tap.
	_mb.box("aluminium", Vector3(4.2, 0.9, -4.6), Vector3(0.7, 0.02, 0.45))
	_mb.cylinder("chrome", Vector3(4.2, 0.9, -4.82), 0.02, 0.3, 6)
	# Stove: four burners, and the gas canister beside it.
	_mb.box("appliance", Vector3(2.3, 0.92, -4.6), Vector3(0.62, 0.04, 0.55))
	for bx: float in [2.15, 2.45]:
		for bz: float in [-4.72, -4.48]:
			_mb.cylinder("metal_dark", Vector3(bx, 0.94, bz), 0.08, 0.02, 10)
	_mb.collide = true
	_mb.color = Color(0.2, 0.38, 0.7)
	_mb.cylinder("paint", Vector3(1.55, 0, -4.45), 0.17, 0.6, 12)
	_mb.color = Color.WHITE
	_mb.cylinder("metal_dark", Vector3(1.55, 0.6, -4.45), 0.06, 0.08, 8)
	# Fridge.
	_mb.box("appliance", Vector3(6.45, 0.95, -4.4), Vector3(0.8, 1.9, 0.72))
	_mb.collide = false
	_mb.box("chrome", Vector3(6.12, 1.2, -4.03), Vector3(0.03, 0.5, 0.03))
	_mb.collide = true
	# Small kitchen table with two chairs.
	_mb.box("wood", Vector3(4.0, 0.74, -2.2), Vector3(1.0, 0.04, 0.7))
	_mb.box("wood", Vector3(4.0, 0.37, -2.2), Vector3(0.08, 0.72, 0.08))
	for cx: float in [3.3, 4.7]:
		_mb.box("wood", Vector3(cx, 0.45, -2.2), Vector3(0.42, 0.04, 0.42))
		_mb.box("wood", Vector3(cx + (0.2 if cx > 4.0 else -0.2), 0.7, -2.2), Vector3(0.04, 0.5, 0.42))


func _bedroom() -> void:
	# Bed: frame, headboard, white sheets, blanket, two pillows.
	_mb.box("wood", Vector3(4.5, 0.2, 3.5), Vector3(1.7, 0.4, 2.1))
	_mb.box("wood", Vector3(4.5, 0.65, 4.62), Vector3(1.8, 1.1, 0.08))
	_mb.box("plaster", Vector3(4.5, 0.48, 3.45), Vector3(1.6, 0.16, 2.0))
	_mb.collide = false
	_mb.color = Color(0.25, 0.36, 0.5)
	_mb.box("cloth", Vector3(4.5, 0.58, 3.05), Vector3(1.66, 0.06, 1.2))
	_mb.color = Color.WHITE
	for px: float in [4.1, 4.9]:
		_mb.box("cloth", Vector3(px, 0.62, 4.25), Vector3(0.6, 0.12, 0.35))
	_mb.collide = true
	# Bedside table with a lamp.
	_mb.box("wood", Vector3(3.3, 0.28, 4.5), Vector3(0.45, 0.56, 0.4))
	_mb.collide = false
	_mb.cylinder("lamp", Vector3(3.3, 0.56, 4.5), 0.1, 0.32, 8, Vector3.UP, true, 0.06)
	_mb.collide = true
	# Wardrobe with two doors.
	_mb.box("wood", Vector3(6.65, 1.1, 1.3), Vector3(0.6, 2.2, 1.7))
	_mb.collide = false
	_mb.box("metal_dark", Vector3(6.34, 1.1, 1.3), Vector3(0.02, 2.1, 0.02))
	for hz: float in [1.22, 1.38]:
		_mb.box("chrome", Vector3(6.33, 1.15, hz), Vector3(0.03, 0.22, 0.03))
	# A prayer mat folded by the bed.
	_mb.color = Color(0.15, 0.4, 0.3)
	_mb.box("embroidery", Vector3(5.85, 0.012, 2.6), Vector3(0.7, 0.02, 1.15))
	_mb.color = Color.WHITE
	_mb.collide = true


func _balcony() -> void:
	# Slab out over the street, terracotta tiles, a stone edge.
	var bx0 := -OUT - 2.5
	var bx1 := -OUT
	var bz0 := -0.9
	var bz1 := 4.2
	_mb.color = stone_tint
	_mb.box("limestone_old", Vector3((bx0 + bx1) * 0.5, -0.12, (bz0 + bz1) * 0.5), Vector3(bx1 - bx0, 0.24, bz1 - bz0))
	_mb.color = Color(0.78, 0.48, 0.34)
	var x := bx0 + 0.05
	while x < bx1 - 0.05:
		var z := bz0 + 0.05
		while z < bz1 - 0.05:
			_mb.quad("floor_home", Vector3(x, 0.005, z), Vector3(x + 0.5, 0.005, z), Vector3(x + 0.5, 0.005, z + 0.5), Vector3(x, 0.005, z + 0.5), Vector3.UP)
			z += 0.5
		x += 0.5
	_mb.color = Color.WHITE
	# Railing: a low stone kerb, square balusters and a handrail.
	_mb.color = stone_tint
	for edge in [[Vector3(bx0 + 0.06, 0.12, (bz0 + bz1) * 0.5), Vector3(0.12, 0.24, bz1 - bz0)],
			[Vector3((bx0 + bx1) * 0.5, 0.12, bz0 + 0.06), Vector3(bx1 - bx0, 0.24, 0.12)],
			[Vector3((bx0 + bx1) * 0.5, 0.12, bz1 - 0.06), Vector3(bx1 - bx0, 0.24, 0.12)]]:
		_mb.box("limestone_old", edge[0], edge[1])
	_mb.color = Color.WHITE
	_mb.collide = false
	var rail := Color(0.16, 0.16, 0.17)
	_mb.color = rail
	_mb.box("metal_dark", Vector3(bx0 + 0.06, 1.05, (bz0 + bz1) * 0.5), Vector3(0.07, 0.06, bz1 - bz0))
	_mb.box("metal_dark", Vector3((bx0 + bx1) * 0.5, 1.05, bz0 + 0.06), Vector3(bx1 - bx0, 0.06, 0.07))
	_mb.box("metal_dark", Vector3((bx0 + bx1) * 0.5, 1.05, bz1 - 0.06), Vector3(bx1 - bx0, 0.06, 0.07))
	var z2 := bz0 + 0.2
	while z2 < bz1 - 0.1:
		_mb.box("metal_dark", Vector3(bx0 + 0.06, 0.64, z2), Vector3(0.025, 0.8, 0.025))
		z2 += 0.14
	var x2 := bx0 + 0.2
	while x2 < bx1 - 0.05:
		for zz: float in [bz0 + 0.06, bz1 - 0.06]:
			_mb.box("metal_dark", Vector3(x2, 0.64, zz), Vector3(0.025, 0.8, 0.025))
		x2 += 0.14
	_mb.color = Color.WHITE
	# Two white plastic chairs, a little table with tea, pots of basil and
	# geraniums, and jasmine climbing the corner.
	var props := KitOutput.new()
	props.add_instance("chairs_tea", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(bx0 + 1.2, 0, 1.4)))
	var ph := Node3D.new()
	ph.name = "BalconyProps"
	add_child(ph)
	props.build(ph)
	for p in [[Vector3(bx0 + 0.35, 0, bz0 + 0.35), "foliage_olive", Color(1, 1, 1)], [Vector3(bx0 + 0.35, 0, 3.0), "foliage_palm", Color(1, 1, 1)], [Vector3(bx1 - 0.4, 0, bz1 - 0.4), "foliage_olive", Color(1, 1, 1)]]:
		var pp: Vector3 = p[0]
		_mb.color = Color(0.7, 0.36, 0.22)
		_mb.cylinder("paint", pp, 0.17, 0.32, 10, Vector3.UP, true, 0.21)
		_mb.color = Color.WHITE
		_mb.sphere(p[1], pp + Vector3(0, 0.5, 0), Vector3(0.24, 0.26, 0.24), 3, 7)
	_mb.color = Color(0.85, 0.15, 0.2)
	for k in 6:
		_mb.sphere("paint", Vector3(bx0 + 0.35, 0.7, 3.0) + Vector3(sin(k) * 0.16, cos(k * 1.7) * 0.06, cos(k) * 0.16), Vector3(0.04, 0.04, 0.04), 2, 4)
	_mb.color = Color.WHITE
	for k in 7:
		var jp := Vector3(bx1 - 0.25, 0.4 + k * 0.32, bz1 - 0.3)
		_mb.sphere("foliage_olive", jp, Vector3(0.18, 0.22, 0.18), 3, 6)
		_mb.color = Color(1, 1, 0.96)
		_mb.sphere("plaster", jp + Vector3(0.12, 0.05, -0.1), Vector3(0.03, 0.03, 0.03), 2, 4)
		_mb.color = Color.WHITE
	_mb.collide = true
	# Invisible railing collision so nobody steps off the third floor.
	_mb.box("glass", Vector3(bx0 + 0.03, 0.7, (bz0 + bz1) * 0.5), Vector3(0.05, 1.4, bz1 - bz0))
	_mb.box("glass", Vector3((bx0 + bx1) * 0.5, 0.7, bz0 + 0.03), Vector3(bx1 - bx0, 1.4, 0.05))
	_mb.box("glass", Vector3((bx0 + bx1) * 0.5, 0.7, bz1 - 0.03), Vector3(bx1 - bx0, 1.4, 0.05))


func _commit() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Flat"
	mi.mesh = _mb.commit()
	add_child(mi)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = _mb.collision_shape()
	sb.add_child(cs)
	add_child(sb)
	# Window panes: clear, faintly blue, a soft reflection.
	var pane := StandardMaterial3D.new()
	pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pane.albedo_color = Color(0.75, 0.85, 0.9, 0.12)
	pane.roughness = 0.05
	pane.metallic_specular = 0.8
	pane.cull_mode = BaseMaterial3D.CULL_DISABLED
	var gm := MeshInstance3D.new()
	gm.name = "Panes"
	gm.mesh = _glass.commit()
	gm.material_override = pane
	gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(gm)


# --- interactions --------------------------------------------------------------------------

func _interactions() -> void:
	var fridge := _point("fridge", Vector3(6.0, 1.0, -3.9), "Open the fridge", "الثلاجة")
	fridge.interacted.connect(_on_fridge)
	var wardrobe := _point("wardrobe", Vector3(6.1, 1.1, 1.3), "Wardrobe", "الخزانة")
	wardrobe.interacted.connect(_on_wardrobe)
	var bed := _point("bed", Vector3(4.5, 0.8, 2.3), "Bed — save / sleep", "السرير")
	bed.interacted.connect(_on_bed)
	var gas := _point("gas", Vector3(1.6, 0.6, -4.0), "Check the gas canister", "جرة الغاز")
	gas.interacted.connect(_on_gas)
	var view := _point("balcony_view", Vector3(-OUT - 1.8, 1.1, 1.6), "Look out over the street", "المنظر", 2.0)
	view.interacted.connect(_on_view)
	var door := _point("front_door", Vector3(-2.0, 1.1, 4.7), "Go out", "اطلع", 1.8)
	door.interacted.connect(_on_door)


func _point(id: String, pos: Vector3, en: String, ar: String, r := 1.8) -> Interactable:
	var holder := Node3D.new()
	holder.position = pos
	add_child(holder)
	return Interactable.attach(holder, id, en, ar, r)


func _on_fridge(_by: Node3D) -> void:
	if GameState.get_flag("ate_maqluba"):
		EventBus.notify.emit("Labneh, olives, three kinds of cheese, and a sticky note in Arabic: «كُل يا حبيبي» — eat, habibi.")
		return
	await DialogueManager.play("apartment_fridge", "conversation")
	Meals.eat("maqluba", [], "apartment")


func _on_wardrobe(_by: Node3D) -> void:
	var i := (OUTFITS.find(GameState.outfit) + 1) % OUTFITS.size()
	GameState.outfit = OUTFITS[i]
	AudioDirector.play_sfx("door", -10.0, 1.4)
	EventBus.notify.emit("Wearing: %s" % OUTFIT_NAMES[GameState.outfit])


func _on_bed(_by: Node3D) -> void:
	GameState.save_game()
	if WorldClock.hour() >= 21 or WorldClock.hour() < 5:
		await Locations.fade_out(0.8)
		WorldClock.set_time_of_day("07:30", false)
		await Locations.show_title("صباح الخير\nGood morning", 1.5)
		await Locations.fade_in(0.8)


func _on_gas(_by: Node3D) -> void:
	GameState.set_flag("noticed_gas_low")
	EventBus.notify.emit("The gas canister is nearly empty. In the morning you'll hear the gas truck's tune — flag it down.")


func _on_view(_by: Node3D) -> void:
	GameState.set_flag("balcony_view")
	await DialogueManager.play("apartment_balcony", "conversation")


func _on_door(_by: Node3D) -> void:
	if QuestManager.is_active("mq01_homecoming"):
		EventBus.notify.emit("Settle in first — you've been travelling for fourteen hours. (The balcony, the fridge…)")
		return
	Locations.go_to("amman", "home_street")


func _on_prayer(prayer: String) -> void:
	if Locations.current_id != "apartment":
		return
	if prayer == "maghrib" or prayer == "isha" or prayer == "fajr":
		EventBus.notify.emit("The adhan rises from the mosques across the street — one, then another, then all of them.")
