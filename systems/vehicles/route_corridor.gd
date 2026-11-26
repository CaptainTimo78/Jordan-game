class_name RouteCorridor
extends Node3D
## Procedural Airport Road used while the real corridor isn't imported:
## divided highway with a palm-and-lamp median, painted lanes, real-DEM
## terrain on both sides, roadside wedding halls / car showrooms / furniture
## stores with bilingual signs, and billboards. Generated in 200 m chunks
## around the car and freed behind it.

const CHUNK := 200.0
const STEP := 10.0
const HALF_ROAD := 12.0
const ROADSIDE := [
	"صالة أفراح\nWEDDING HALL", "معرض سيارات\nCAR SHOWROOM", "مفروشات\nFURNITURE", "مطعم مشاوي\nGRILL HOUSE",
	"محطة وقود\nFUEL", "مشتل\nPLANT NURSERY", "رخام وحجر\nMARBLE & STONE", "مستودع\nWAREHOUSE", "حلويات\nSWEETS",
]
const BILLBOARDS := [
	"أهلاً وسهلاً في عمّان\nWELCOME TO AMMAN", "شقق للبيع — عبدون\nAPARTMENTS FOR SALE", "عروض الصيف\nSUMMER OFFERS",
	"البحر الميت ٤٥ دقيقة\nDEAD SEA 45 MIN", "مدرسة دولية\nINTERNATIONAL SCHOOL", "انترنت أسرع\nFASTER INTERNET",
]

var route := PackedVector3Array()
var cum := PackedFloat32Array()
var stop_at := INF
var focus_distance := 0.0
var _chunks: Dictionary = {}
var _style: BuildingStyle
var _dem: DemGrid


func setup(points: PackedVector3Array, stop_distance: float) -> void:
	route = points
	cum = PackedFloat32Array()
	var acc := 0.0
	for i in points.size():
		if i > 0:
			acc += points[i].distance_to(points[i - 1])
		cum.append(acc)
	stop_at = stop_distance if stop_distance > 0.0 else -1.0
	_style = load("res://world/kit/styles/airport_road.tres")
	_dem = WorldStreamer.dem


func set_focus(distance: float) -> void:
	focus_distance = distance
	if stop_at <= 0.0:
		return
	var c := int(focus_distance / CHUNK)
	for i in range(c - 1, c + 4):
		if i >= 0 and not _chunks.has(i) and i * CHUNK < stop_at:
			_chunks[i] = _build_chunk(i)
	for k in _chunks.keys():
		if k < c - 2 or k > c + 5:
			if is_instance_valid(_chunks[k]):
				_chunks[k].queue_free()
			_chunks.erase(k)


func _index_at(d: float) -> int:
	var lo := 0
	var hi := cum.size() - 1
	while lo < hi - 1:
		var mid := (lo + hi) / 2
		if cum[mid] <= d:
			lo = mid
		else:
			hi = mid
	return lo


func _sample(d: float) -> Dictionary:
	d = clampf(d, 0.0, cum[cum.size() - 1])
	var i := _index_at(d)
	var j := mini(i + 1, route.size() - 1)
	var t := (d - cum[i]) / maxf(cum[j] - cum[i], 1e-4)
	var p := route[i].lerp(route[j], clampf(t, 0.0, 1.0))
	var fwd := route[j] - route[i]
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 1e-4 else Vector3.FORWARD
	return {"pos": p, "fwd": fwd, "right": fwd.cross(Vector3.UP).normalized()}


func _ground(p: Vector3, road_y: float, offset: float) -> float:
	var dem_h := _dem.sample(p.x, p.z) if _dem else road_y
	var k := smoothstep(HALF_ROAD + 2.0, 70.0, absf(offset))
	return lerpf(road_y - 0.6, dem_h, k)


func _build_chunk(i: int) -> Node3D:
	var s0 := i * CHUNK
	var s1 := minf(s0 + CHUNK + STEP, stop_at)
	var origin: Vector3 = _sample(s0).pos
	var mb := MeshBuilder.new()
	var props := KitOutput.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = i * 7919 + 17
	var offsets := [-220.0, -140.0, -80.0, -40.0, -20.0, -HALF_ROAD - 1.0, HALF_ROAD + 1.0, 20.0, 40.0, 80.0, 140.0, 220.0]
	var d := s0
	while d < s1 - 0.01:
		var d1 := minf(d + STEP, s1)
		var a := _sample(d)
		var b := _sample(d1)
		var pa: Vector3 = a.pos - origin
		var pb: Vector3 = b.pos - origin
		var ra: Vector3 = a.right
		var rb: Vector3 = b.right
		var y := Vector3(0, 0.02, 0)
		# Two carriageways + raised median.
		for side: float in [-1.0, 1.0]:
			mb.quad("asphalt_highway", pa + ra * 1.6 * side + y, pb + rb * 1.6 * side + y, pb + rb * HALF_ROAD * side + y, pa + ra * HALF_ROAD * side + y, Vector3.UP)
			mb.quad("concrete_raw", pa + ra * HALF_ROAD * side, pb + rb * HALF_ROAD * side, pb + rb * HALF_ROAD * side - Vector3(0, 3, 0), pa + ra * HALF_ROAD * side - Vector3(0, 3, 0), ra * side)
			# Lane lines (dashed) and edge lines (solid).
			for lane: float in [4.9, 8.4]:
				if int(d / 6.0) % 2 == 0:
					_line(mb, pa + ra * lane * side, pb + rb * lane * side, ra, rb)
			_line(mb, pa + ra * 11.4 * side, pb + rb * 11.4 * side, ra, rb)
		var up := Vector3(0, 0.2, 0)
		mb.quad("kerb_yellow", pa - ra * 1.6 + up, pb - rb * 1.6 + up, pb + rb * 1.6 + up, pa + ra * 1.6 + up, Vector3.UP)
		mb.quad("kerb_yellow", pa - ra * 1.6, pb - rb * 1.6, pb - rb * 1.6 + up, pa - ra * 1.6 + up, -ra)
		mb.quad("kerb_yellow", pa + ra * 1.6, pb + rb * 1.6, pb + rb * 1.6 + up, pa + ra * 1.6 + up, ra)
		# Terrain bands from the road edge out to 220 m on both sides.
		for k in offsets.size() - 1:
			var o0: float = offsets[k]
			var o1: float = offsets[k + 1]
			if o0 < 0.0 and o1 > 0.0:
				continue
			var q0: Vector3 = a.pos + ra * o0
			var q1: Vector3 = b.pos + rb * o0
			var q2: Vector3 = b.pos + rb * o1
			var q3: Vector3 = a.pos + ra * o1
			var g0 := Vector3(q0.x, _ground(q0, a.pos.y, o0), q0.z) - origin
			var g1 := Vector3(q1.x, _ground(q1, b.pos.y, o0), q1.z) - origin
			var g2 := Vector3(q2.x, _ground(q2, b.pos.y, o1), q2.z) - origin
			var g3 := Vector3(q3.x, _ground(q3, a.pos.y, o1), q3.z) - origin
			mb.quad("terrain", g0, g1, g2, g3, Vector3.UP)
		# Median palms and lamps.
		if int(d) % 40 == 0:
			props.add_instance("tree_palm" if int(d / 40.0) % 2 == 0 else "street_lamp",
				Transform3D(Basis(Vector3.UP, atan2(a.fwd.x, a.fwd.z)), pa + up))
		d = d1
	# Roadside buildings with signs facing the road.
	var bd := s0 + 30.0
	while bd < s1 - 30.0:
		for side: float in [-1.0, 1.0]:
			if rng.randf() < 0.42:
				_roadside_building(props, _sample(bd), origin, side, rng)
		bd += 75.0
	# Billboard.
	if i % 2 == 1:
		var sb := _sample(s0 + 90.0)
		var side := 1.0 if i % 4 == 1 else -1.0
		var p: Vector3 = sb.pos + sb.right * 26.0 * side
		p.y = _ground(p, sb.pos.y, 26.0)
		var face: Vector3 = -sb.fwd
		var xf := Transform3D(Basis(Vector3.UP, atan2(face.x, face.z)), p - origin)
		props.add_instance("billboard", xf, Color(0.75, 0.2, 0.1).lerp(Color(0.1, 0.3, 0.6), rng.randf()))
		props.add_label(BILLBOARDS[rng.randi() % BILLBOARDS.size()], xf.translated_local(Vector3(0, 8.6, 0.21)), Color(1, 0.98, 0.92), 150)
	var node := Node3D.new()
	node.name = "CorridorChunk_%d" % i
	add_child(node)
	node.global_position = WorldStreamer.to_local(origin)
	var mi := MeshInstance3D.new()
	mi.mesh = mb.commit()
	node.add_child(mi)
	props.build(node)
	return node


func _line(mb: MeshBuilder, a: Vector3, b: Vector3, ra: Vector3, rb: Vector3) -> void:
	var w := 0.08
	var y := Vector3(0, 0.035, 0)
	mb.quad("road_marking", a - ra * w + y, b - rb * w + y, b + rb * w + y, a + ra * w + y, Vector3.UP)


func _roadside_building(out: KitOutput, s: Dictionary, origin: Vector3, side: float, rng: RandomNumberGenerator) -> void:
	var off := rng.randf_range(38.0, 62.0)
	var w := rng.randf_range(16.0, 28.0)
	var depth := rng.randf_range(12.0, 18.0)
	var c: Vector3 = s.pos + s.right * off * side
	var f: Vector3 = s.fwd
	var r: Vector3 = s.right * side
	var near_a := c - f * w * 0.5
	var near_b := c + f * w * 0.5
	var far_b := near_b + r * depth
	var far_a := near_a + r * depth
	var pts := PackedVector2Array()
	for p in [near_a, near_b, far_b, far_a]:
		pts.append(Vector2(p.x - origin.x, p.z - origin.z))
	var gmin := INF
	var gmax := -INF
	for p in [near_a, near_b, far_b, far_a]:
		var g := _ground(p, s.pos.y, off)
		gmin = minf(gmin, g)
		gmax = maxf(gmax, g)
	var res := BuildingAssembler.assemble(out, pts, gmin - origin.y, gmax - origin.y, _style, rng.randi(), {
		"levels": rng.randi_range(1, 3), "frontage_edges": [0], "shop_edges": [0], "shop_kind": "none"})
	if res.is_empty():
		return
	# Big rooftop sign facing the road.
	var top: float = res.top
	var face := -r
	var xf := Transform3D(Basis(Vector3.UP, atan2(face.x, face.z)), Vector3(c.x - origin.x, top + 1.6, c.z - origin.z) - r * 0.3)
	out.add_label(ROADSIDE[rng.randi() % ROADSIDE.size()], xf, Color(1, 0.96, 0.88), 220)
