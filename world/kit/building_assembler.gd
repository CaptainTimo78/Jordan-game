class_name BuildingAssembler
extends RefCounted
## Turns a building footprint into an Amman block: stone plinth stepping down
## the slope, limestone shell, stacked balconies / arched windows, shopfronts
## with bilingual signs on main roads, AC units, a roof forest of water tanks,
## satellite dishes and solar heaters, and sometimes an unfinished top floor
## with rebar sticking out (waiting for the next son to get married).
##
## Deterministic: same footprint + seed + style = same building.

## Generic sign texts by OSM shop/amenity type. No real business names.
const SIGNS := {
	"pharmacy": ["صيدلية الشفاء\nAl-Shifa Pharmacy", "صيدلية\nPharmacy"],
	"bakery": ["مخابز الحي\nNeighbourhood Bakery", "فرن\nBakery"],
	"supermarket": ["سوبرماركت النور\nAl-Noor Supermarket", "ميني ماركت\nMini Market"],
	"convenience": ["بقالة\nGrocery", "ميني ماركت\nMini Market"],
	"confectionery": ["حلويات\nSweets", "كنافة وحلويات\nKnafeh & Sweets"],
	"restaurant": ["مطعم\nRestaurant", "مشاوي\nGrill"],
	"fast_food": ["شاورما\nShawarma", "فلافل وحمص\nFalafel & Hummus"],
	"cafe": ["قهوة\nCoffee", "مقهى\nCafé"],
	"hairdresser": ["صالون حلاقة\nBarber", "صالون\nSalon"],
	"mobile_phone": ["اتصالات\nMobile Phones", "موبايلات\nMobiles"],
	"laundry": ["دراي كلين\nDry Clean"],
	"butcher": ["ملحمة\nButcher"],
	"nuts": ["محمص\nRoastery & Nuts"],
	"generic": ["محمص\nRoastery & Nuts", "بقالة\nGrocery", "صيدلية\nPharmacy", "حلويات\nSweets",
		"شاورما\nShawarma", "صالون حلاقة\nBarber", "اتصالات\nMobile Phones", "مكتب عقارات\nReal Estate",
		"خياط\nTailor", "دراي كلين\nDry Clean", "قهوة\nCoffee", "فلافل\nFalafel"],
}
const SIGN_COLORS := [Color("1a5d3a"), Color("8c1c1c"), Color("1c3f8c"), Color("d9a514"), Color("f2f0e8"), Color("0e7a7a")]
const TANK_COLORS := [Color(0.16, 0.16, 0.16), Color(0.16, 0.16, 0.16), Color(0.85, 0.8, 0.66), Color(0.95, 0.95, 0.93), Color(0.25, 0.45, 0.7)]


## footprint: polygon in local XZ (metres). ground_min/max: terrain under it.
## opts: levels:int, frontage_edges:Array[int], shop_edges:Array[int],
##       shop_kind:String, entrance_edge:int, max_levels_cap:int
## Returns {top, roof, levels, area} or {} if the footprint is unusable.
static func assemble(out: KitOutput, footprint: PackedVector2Array, ground_min: float, ground_max: float,
		style: BuildingStyle, seed: int, opts := {}) -> Dictionary:
	var pts := clean_polygon(footprint)
	if pts.size() < 3:
		return {}
	var area := absf(signed_area(pts))
	if area < 12.0:
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = seed

	var levels := int(opts.get("levels", 0))
	if levels <= 0:
		levels = rng.randi_range(style.min_levels, style.max_levels)
		if area < 70.0:
			levels = mini(levels, 2)
	levels = clampi(levels, 1, int(opts.get("max_levels_cap", 30)))

	var tint: Color = style.stone_tints[rng.randi() % style.stone_tints.size()]
	var floor0 := ground_max + 0.15
	var top := floor0 + style.ground_floor_height + (levels - 1) * style.floor_height
	var unfinished: bool = levels >= 2 and rng.randf() < style.unfinished_top_chance and not bool(opts.get("finished", false))
	var ccw := signed_area(pts) > 0.0

	# --- shell -------------------------------------------------------------
	var mb := out.shell
	mb.collide = true
	mb.color = tint
	mb.walls("plinth_stone", pts, ground_min - 0.6, floor0)
	# Grime collects near the street; upper floors stay cleaner.
	var grime := tint.darkened(0.16)
	var g1 := minf(floor0 + style.ground_floor_height, top)
	mb.walls_gradient(style.wall_material, pts, floor0, g1, grime, tint)
	# skip_floor: leave one storey's walls open for a hand-built interior
	# (the game's own flat), which brings its own outer walls.
	var skip := int(opts.get("skip_floor", -1))
	var band0 := INF
	var band1 := -INF
	if skip >= 1 and skip < levels:
		band0 = floor0 + style.ground_floor_height + (skip - 1) * style.floor_height
		band1 = band0 + style.floor_height
	if top > g1:
		if band0 < INF:
			if band0 > g1:
				mb.walls(style.wall_material, pts, g1, band0)
			if top > band1:
				mb.walls(style.wall_material, pts, band1, top)
		else:
			mb.walls(style.wall_material, pts, g1, top)
	mb.color = Color.WHITE
	mb.polygon("roof_slab", pts, top, true)
	if not unfinished:
		mb.color = tint
		mb.walls(style.wall_material, pts, top, top + style.parapet_height)
		var inner := Geometry2D.offset_polygon(pts, -0.2 if ccw else 0.2)
		if inner.size() == 1 and inner[0].size() == pts.size():
			var ring: PackedVector2Array = inner[0]
			mb.walls(style.wall_material, ring, top, top + style.parapet_height, false)
			for i in pts.size():
				var a := pts[i]
				var b := pts[(i + 1) % pts.size()]
				var c := ring[(i + 1) % ring.size()]
				var d := ring[i]
				var y := top + style.parapet_height
				mb.quad("limestone_old", Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y), Vector3(d.x, y, d.y), Vector3.UP)
	mb.color = Color.WHITE
	mb.collide = false
	_stone_details(mb, pts, ccw, floor0, top, levels, style, tint, unfinished)

	# --- facades -------------------------------------------------------------
	var frontage: Array = opts.get("frontage_edges", [])
	var shop_edges: Array = opts.get("shop_edges", [])
	var entrance_edge := int(opts.get("entrance_edge", -1))
	if entrance_edge < 0:
		entrance_edge = frontage[0] if not frontage.is_empty() else longest_edge(pts)
	var shop_kind: String = opts.get("shop_kind", "generic")

	for e in pts.size():
		var a2 := pts[e]
		var b2 := pts[(e + 1) % pts.size()]
		var d2 := b2 - a2
		var length := d2.length()
		if length < 2.2:
			continue
		var dir2 := d2 / length
		var n2 := Vector2(dir2.y, -dir2.x) if ccw else Vector2(-dir2.y, dir2.x)
		var n := Vector3(n2.x, 0, n2.y)
		# Facade space must be right-handed (X = Y × Z) or single-sided pieces
		# (glass) get culled and sign text mirrors. So X runs along the wall in
		# whichever direction keeps it right-handed.
		var dir := Vector3.UP.cross(n).normalized()
		var basis := Basis(dir, Vector3.UP, n)
		var count := maxi(1, floori(length / style.bay_width))
		var bay := length / count
		var entrance_bay := count / 2
		var is_shop_edge := shop_edges.has(e)
		for bi in count:
			var center2 := a2 + dir2 * (bi + 0.5) * bay
			var column := _roll_column(rng, style, bay)
			for f in levels:
				if f == skip:
					continue
				var y := floor0 if f == 0 else floor0 + style.ground_floor_height + (f - 1) * style.floor_height
				var origin := Vector3(center2.x, y, center2.y) + n * 0.01
				var lit := 1.0 if rng.randf() < style.lit_window_chance else 0.0
				if f == 0:
					if e == entrance_edge and bi == entrance_bay:
						out.add_instance("door_entrance", Transform3D(basis, origin), Color.WHITE, lit)
					elif is_shop_edge and rng.randf() < style.shopfront_chance:
						var sx := clampf(bay / 3.0, 0.75, 1.35)
						out.add_instance("shopfront", Transform3D(Basis(dir * sx, Vector3.UP, n), origin),
							SIGN_COLORS[rng.randi() % SIGN_COLORS.size()], lit)
						if rng.randf() < 0.45:
							out.add_instance("awning", Transform3D(Basis(dir * sx, Vector3.UP, n), origin + n * 0.02))
						if rng.randf() < 0.3:
							var cpos := origin + n * 1.5 + dir * rng.randf_range(-0.6, 0.6) - Vector3(0, 0.15, 0)
							out.add_instance("chairs_tea", Transform3D(Basis(Vector3.UP, atan2(n.x, n.z) + PI + rng.randf_range(-0.3, 0.3)), cpos))
						var texts: Array = SIGNS.get(shop_kind, SIGNS.generic)
						var text: String = texts[rng.randi() % texts.size()]
						var sign_xf := Transform3D(basis, origin + Vector3.UP * 3.35 + n * 0.19)
						out.add_label(text, sign_xf, Color(1, 1, 1), 34)
					elif column != "blank":
						var wid := "window_grille" if rng.randf() < style.ground_grille_chance else "window_rect"
						out.add_instance(wid, Transform3D(basis, origin), Color.WHITE, lit)
					continue
				match column:
					"blank":
						pass
					"balcony":
						var sxb := clampf(bay / 3.0, 0.75, 1.3)
						var bid := "balcony_stone" if rng.randf() < style.stone_balcony_chance else "balcony"
						out.add_instance(bid, Transform3D(Basis(dir * sxb, Vector3.UP, n), origin), tint, lit)
						if rng.randf() < 0.22:
							out.add_instance("laundry", Transform3D(Basis(dir * sxb, Vector3.UP, n), origin))
					_:
						out.add_instance(column, Transform3D(basis, origin), Color.WHITE, lit)
						if rng.randf() < style.ac_unit_chance and bay > 2.3:
							var ac_pos := origin + dir * (bay * 0.5 - 0.55) + Vector3.UP * 0.35
							out.add_instance("ac_unit", Transform3D(basis, ac_pos))

	# --- roof ------------------------------------------------------------------
	var roof_y := top
	if unfinished:
		var inset := Geometry2D.offset_polygon(pts, -0.25 if ccw else 0.25)
		var ring2: PackedVector2Array = inset[0] if inset.size() > 0 else pts
		for i in ring2.size():
			var a := ring2[i]
			var b := ring2[(i + 1) % ring2.size()]
			var segs := maxi(1, floori(a.distance_to(b) / 4.0))
			for s in segs:
				var p := a.lerp(b, float(s) / segs)
				out.add_instance("rebar_column", Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(p.x, roof_y, p.y)))
	var roof_ring := Geometry2D.offset_polygon(pts, -1.0 if ccw else 1.0)
	if roof_ring.size() > 0:
		var usable: PackedVector2Array = roof_ring[0]
		var placed: Array[Vector2] = []
		# Stair room (ghurfa) on most finished roofs; tanks keep clear of it.
		if not unfinished and area > 90.0 and rng.randf() < 0.7:
			var before := placed.size()
			_scatter(out, rng, Geometry2D.offset_polygon(pts, -2.2 if ccw else 2.2)[0] if Geometry2D.offset_polygon(pts, -2.2 if ccw else 2.2).size() > 0 else usable,
				placed, 1, roof_y, "roof_room", 4.0, func(): return tint, 0.0)
			if placed.size() > before:
				var c: Vector2 = placed[placed.size() - 1]
				for o in [Vector2(-1.6, -1.3), Vector2(1.6, -1.3), Vector2(-1.6, 1.3), Vector2(1.6, 1.3), Vector2(0, 0)]:
					placed.append(c + o)
		if rng.randf() < 0.3:
			_scatter(out, rng, usable, placed, rng.randi_range(1, 2), roof_y, "antenna", 1.0, func(): return Color.WHITE)
		var tanks := clampi(roundi(area / 100.0 * style.tanks_per_100m2 * (levels / 4.0 + 0.5)), 1, 28)
		_scatter(out, rng, usable, placed, tanks, roof_y, "water_tank", 1.25, func(): return TANK_COLORS[rng.randi() % TANK_COLORS.size()])
		if rng.randf() < style.dish_chance:
			_scatter(out, rng, usable, placed, rng.randi_range(1, maxi(1, levels)), roof_y, "satellite_dish", 0.9,
				func(): return Color.WHITE, deg_to_rad(200.0))
		if rng.randf() < style.solar_chance:
			_scatter(out, rng, usable, placed, rng.randi_range(1, 3), roof_y, "solar_heater", 2.2,
				func(): return Color.WHITE, 0.0)
	return {"top": top, "roof": roof_y, "levels": levels, "area": area, "floor0": floor0, "tint": tint,
		"floor_y": func(f: int) -> float: return floor0 if f == 0 else floor0 + style.ground_floor_height + (f - 1) * style.floor_height}


## Amman stone detailing: a projecting band at every floor line, darker
## pilasters at the corners, and a cornice under the parapet.
static func _stone_details(mb: MeshBuilder, pts: PackedVector2Array, ccw: bool, floor0: float, top: float,
		levels: int, style: BuildingStyle, tint: Color, unfinished: bool) -> void:
	var band := tint.darkened(0.05)
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var d := b - a
		var length := d.length()
		if length < 1.5:
			continue
		var dir2 := d / length
		var n2 := Vector2(dir2.y, -dir2.x) if ccw else Vector2(-dir2.y, dir2.x)
		var n := Vector3(n2.x, 0, n2.y)
		var dir := Vector3.UP.cross(n).normalized()
		var basis := Basis(dir, Vector3.UP, n)
		var mid := Vector3((a.x + b.x) * 0.5, 0, (a.y + b.y) * 0.5)
		mb.color = band
		for f in range(1, levels):
			var y := floor0 + style.ground_floor_height + (f - 1) * style.floor_height
			mb.box("limestone_old", mid + n * 0.04 + Vector3(0, y - 0.02, 0), Vector3(length + 0.08, 0.16, 0.08), basis)
		if not unfinished:
			mb.box("limestone_old", mid + n * 0.08 + Vector3(0, top - 0.1, 0), Vector3(length + 0.2, 0.22, 0.16), basis)
		# Pilasters at both ends of the face.
		mb.color = tint.darkened(0.1)
		var h := top - floor0
		for end in [a, b]:
			var e3 := Vector3(end.x, 0, end.y)
			var inward := dir if end == a else -dir
			mb.box("limestone_old", e3 + inward * 0.24 + n * 0.03 + Vector3(0, floor0 + h * 0.5, 0), Vector3(0.48, h, 0.06), basis)
	mb.color = Color.WHITE


static func _roll_column(rng: RandomNumberGenerator, style: BuildingStyle, bay: float) -> String:
	var r := rng.randf()
	if r < style.blank_bay_chance:
		return "blank"
	r = rng.randf()
	if bay >= 2.6 and r < style.balcony_chance:
		return "balcony"
	r = rng.randf()
	if r < style.arch_window_chance:
		return "window_arch"
	if rng.randf() < 0.18:
		return "window_shutter"
	if bay >= 2.6 and rng.randf() < style.pair_window_chance:
		return "window_pair"
	return "window_rect"


## Scatters roof props inside a polygon with a minimum spacing.
## fixed_yaw < 0 = random yaw (tanks); otherwise all face that yaw (dishes face SSW).
static func _scatter(out: KitOutput, rng: RandomNumberGenerator, poly: PackedVector2Array, placed: Array[Vector2],
		count: int, y: float, piece: String, spacing: float, color_fn: Callable, fixed_yaw := -1.0) -> void:
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for p in poly:
		mn = mn.min(p)
		mx = mx.max(p)
	var tries := 0
	var added := 0
	while added < count and tries < count * 25:
		tries += 1
		var p := Vector2(rng.randf_range(mn.x, mx.x), rng.randf_range(mn.y, mx.y))
		if not Geometry2D.is_point_in_polygon(p, poly):
			continue
		var ok := true
		for q in placed:
			if q.distance_to(p) < spacing:
				ok = false
				break
		if not ok:
			continue
		placed.append(p)
		var yaw := rng.randf() * TAU if fixed_yaw < 0.0 else fixed_yaw + rng.randf_range(-0.15, 0.15)
		out.add_instance(piece, Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, y, p.y)), color_fn.call())
		added += 1


# --- polygon helpers -----------------------------------------------------------------

static func signed_area(pts: PackedVector2Array) -> float:
	var s := 0.0
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		s += a.x * b.y - b.x * a.y
	return s * 0.5


## Drops the closing duplicate, repeated points and near-collinear vertices.
static func clean_polygon(src: PackedVector2Array) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for p in src:
		if pts.is_empty() or pts[pts.size() - 1].distance_to(p) > 0.05:
			pts.append(p)
	if pts.size() > 1 and pts[0].distance_to(pts[pts.size() - 1]) < 0.05:
		pts.remove_at(pts.size() - 1)
	var changed := true
	while changed and pts.size() > 3:
		changed = false
		for i in pts.size():
			var a := pts[(i - 1 + pts.size()) % pts.size()]
			var b := pts[i]
			var c := pts[(i + 1) % pts.size()]
			var cross := (b - a).cross(c - b)
			if absf(cross) < 0.02 * (b - a).length() * (c - b).length() + 1e-6:
				pts.remove_at(i)
				changed = true
				break
	return pts


static func longest_edge(pts: PackedVector2Array) -> int:
	var best := 0
	var best_len := 0.0
	for i in pts.size():
		var l := pts[i].distance_to(pts[(i + 1) % pts.size()])
		if l > best_len:
			best_len = l
			best = i
	return best
