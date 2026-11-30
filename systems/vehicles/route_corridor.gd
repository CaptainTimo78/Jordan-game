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
## Route distance of the signalised junction (cross road); -1 = none.
var junction_s := -1.0
var focus_distance := 0.0
var _chunks: Dictionary = {}
## Buildings are assembled a few per frame (they are the expensive part):
## [chunk index, Callable] jobs, and each chunk's KitOutput for them.
var _jobs: Array = []
var _lots: Dictionary = {}
var _cur_chunk := 0
var _style: BuildingStyle
var _dem: DemGrid


## Half-width of the carriageways at route distance d: the divided highway,
## narrowing over the last few hundred metres into a two-lane city street
## that meets the first street of the imported block.
var end_s := INF


func half_road(d: float) -> float:
	if end_s == INF:
		return HALF_ROAD
	return lerpf(HALF_ROAD, 3.8, smoothstep(end_s - 360.0, end_s - 80.0, d))


## True where an imported city tile already provides ground (so the corridor
## must not lay its own terrain on top of it).
func _city_ground(p: Vector3) -> bool:
	return WorldStreamer.has_tile(WorldStreamer.tile_of(p))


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


func _process(_delta: float) -> void:
	if _jobs.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var budget := 2500 if InputRouter.touch_mode else 4500
	while not _jobs.is_empty() and Time.get_ticks_usec() - t0 < budget:
		var j: Array = _jobs.pop_front()
		var ci: int = j[0]
		if _chunks.has(ci) and is_instance_valid(_chunks[ci]):
			(j[1] as Callable).call()
		var more := false
		for k in _jobs:
			if k[0] == ci:
				more = true
				break
		if not more:
			_finish_lots(ci)


func _finish_lots(ci: int) -> void:
	var lots: KitOutput = _lots.get(ci)
	_lots.erase(ci)
	if lots and _chunks.has(ci) and is_instance_valid(_chunks[ci]):
		lots.build(_chunks[ci], null, "Lots")


func set_focus(distance: float) -> void:
	focus_distance = distance
	if stop_at <= 0.0:
		return
	var c := int(focus_distance / CHUNK)
	# One chunk per call, nearest first: building a town is not free, and
	# spreading it over frames keeps the drive smooth.
	for i in [c, c + 1, c - 1, c + 2, c + 3]:
		if i >= 0 and not _chunks.has(i) and i * CHUNK < stop_at:
			_chunks[i] = _build_chunk(i)
			break
	for k in _chunks.keys():
		if k < c - 2 or k > c + 5:
			if is_instance_valid(_chunks[k]):
				_chunks[k].queue_free()
			_chunks.erase(k)
			_lots.erase(k)
			_jobs = _jobs.filter(func(j): return j[0] != k)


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


func _ground(p: Vector3, road_y: float, offset: float, hw := HALF_ROAD) -> float:
	var dem_h := _dem.sample(p.x, p.z) if _dem else road_y
	var k := smoothstep(hw + 2.0, 70.0, absf(offset))
	return lerpf(road_y - 0.6, dem_h, k)


## Highest DEM point across the road at a route sample (+ a little), for
## laying the road over city-tile terrain.
func _city_lift(center: Vector3, right: Vector3, hw: float) -> float:
	if _dem == null:
		return -INF
	var h := -INF
	for o: float in [-hw - 1.5, 0.0, hw + 1.5]:
		var p := center + right * o
		if _city_ground(p):
			h = maxf(h, _dem.sample(p.x, p.z) + 0.06)
	return h


## Road surface for one step: the divided highway (median kerb, three lanes
## each way), tapering into a two-lane street with kerbs and pavements.
func _carriageway(mb: MeshBuilder, d: float, pa: Vector3, pb: Vector3, ra: Vector3, rb: Vector3, ha: float, hb: float, y: Vector3) -> void:
	var med_a := 1.6 * clampf((ha - 6.0) / 6.0, 0.0, 1.0)
	var med_b := 1.6 * clampf((hb - 6.0) / 6.0, 0.0, 1.0)
	var at_junction := junction_s > 0.0 and d + STEP > junction_s - 7.0 and d < junction_s + 7.0
	var up := Vector3(0, 0.2, 0)
	for side: float in [-1.0, 1.0]:
		mb.quad("asphalt_highway", pa + ra * med_a * side + y, pb + rb * med_b * side + y, pb + rb * hb * side + y, pa + ra * ha * side + y, Vector3.UP)
		mb.quad("concrete_raw", pa + ra * ha * side, pb + rb * hb * side, pb + rb * hb * side - Vector3(0, 3, 0), pa + ra * ha * side - Vector3(0, 3, 0), ra * side)
		if ha > 8.0:
			var w := (ha - med_a) / 3.0
			for lane: float in [med_a + w, med_a + 2.0 * w]:
				if int(d / 6.0) % 2 == 0:
					_line(mb, pa + ra * lane * side, pb + rb * lane * side, ra, rb)
		_line(mb, pa + ra * (ha - 0.6) * side, pb + rb * (hb - 0.6) * side, ra, rb)
		if ha < 7.0:
			# City street: kerb and a pavement on each side.
			var kh := Vector3(0, 0.15, 0)
			mb.quad("kerb_stripes", pa + ra * ha * side + y, pb + rb * hb * side + y, pb + rb * hb * side + kh, pa + ra * ha * side + kh, -ra * side)
			mb.quad("sidewalk", pa + ra * ha * side + kh, pb + rb * hb * side + kh, pb + rb * (hb + 2.2) * side + kh, pa + ra * (ha + 2.2) * side + kh, Vector3.UP)
	if med_a > 0.3:
		if at_junction:
			mb.quad("asphalt_highway", pa - ra * med_a + y, pb - rb * med_b + y, pb + rb * med_b + y, pa + ra * med_a + y, Vector3.UP)
		else:
			mb.quad("kerb_yellow", pa - ra * med_a + up, pb - rb * med_b + up, pb + rb * med_b + up, pa + ra * med_a + up, Vector3.UP)
			mb.quad("kerb_yellow", pa - ra * med_a, pb - rb * med_b, pb - rb * med_b + up, pa - ra * med_a + up, -ra)
			mb.quad("kerb_yellow", pa + ra * med_a, pb + rb * med_b, pb + rb * med_b + up, pa + ra * med_a + up, ra)
	elif int(d / 5.0) % 2 == 0:
		_line(mb, pa, pb, ra, rb)   # dashed centre line


func _build_chunk(i: int) -> Node3D:
	var s0 := i * CHUNK
	var s1 := minf(s0 + CHUNK + STEP, stop_at)
	var origin: Vector3 = _sample(s0).pos
	var mb := MeshBuilder.new()
	var deck := MeshBuilder.new()   # collision only: carriageways + verges
	deck.collide = true
	var props := KitOutput.new()
	var node_extras: Array = []   # [Node3D, local position] added to the chunk node
	var rng := RandomNumberGenerator.new()
	rng.seed = i * 7919 + 17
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
		var ha := half_road(d)
		var hb := half_road(d1)
		var city := d > end_s - 420.0
		if city:
			# Inside the imported block's tiles the ground is theirs: keep the
			# road on top of it (DEM) so it never sinks under their terrain.
			pa.y = maxf(pa.y, _city_lift(a.pos, ra, ha) - origin.y)
			pb.y = maxf(pb.y, _city_lift(b.pos, rb, hb) - origin.y)
		if d < end_s - 4.0:
			deck.quad("asphalt_highway", pa - ra * (ha + 2.0) + y, pb - rb * (hb + 2.0) + y, pb + rb * (hb + 2.0) + y, pa + ra * (ha + 2.0) + y, Vector3.UP)
			_carriageway(mb, d, pa, pb, ra, rb, ha, hb, y)
		# Terrain bands from the road edge out to 220 m on both sides, except
		# where a city tile already has ground.
		var offsets := [-220.0, -140.0, -80.0, -40.0, -20.0, -ha - 1.0, ha + 1.0, 20.0, 40.0, 80.0, 140.0, 220.0]
		for k in offsets.size() - 1:
			var o0: float = offsets[k]
			var o1: float = offsets[k + 1]
			if o0 < 0.0 and o1 > 0.0:
				continue
			var q0: Vector3 = a.pos + ra * o0
			var q1: Vector3 = b.pos + rb * o0
			var q2: Vector3 = b.pos + rb * o1
			var q3: Vector3 = a.pos + ra * o1
			if city and (_city_ground(q0) or _city_ground(q1) or _city_ground(q2) or _city_ground(q3)):
				continue
			var g0 := Vector3(q0.x, _ground(q0, a.pos.y, o0, ha), q0.z) - origin
			var g1 := Vector3(q1.x, _ground(q1, b.pos.y, o0, hb), q1.z) - origin
			var g2 := Vector3(q2.x, _ground(q2, b.pos.y, o1, hb), q2.z) - origin
			var g3 := Vector3(q3.x, _ground(q3, a.pos.y, o1, ha), q3.z) - origin
			mb.quad("terrain", g0, g1, g2, g3, Vector3.UP)
		var up := Vector3(0, 0.2, 0)
		# Median palms and lamps.
		if int(d) % 40 == 0 and ha > 9.0 and not (junction_s > 0.0 and absf(d - junction_s) < 16.0):
			var lamp := int(d / 40.0) % 2 == 1
			var mxf := Transform3D(Basis(Vector3.UP, atan2(a.fwd.x, a.fwd.z)), pa + up)
			props.add_instance("street_lamp" if lamp else "tree_palm", mxf)
			if lamp and _zone(d, 1.0) == "town":
				props.add_instance("lamp_flag", mxf)
		d = d1
	# What lines the road: towns, farms, open ground with flocks.
	var lots := KitOutput.new()
	lots.make_colliders = false
	props.make_colliders = false
	_lots[i] = lots
	_cur_chunk = i
	_dress_roadside(props, lots, mb, node_extras, s0, s1, origin, rng)
	# Billboard.
	if i % 2 == 1 and s0 + 90.0 < end_s - 450.0:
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
	var shape := deck.collision_shape()
	if shape:
		var body := StaticBody3D.new()
		body.name = "Deck"
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		node.add_child(body)
	props.build(node)
	for e in node_extras:
		var n: Node3D = e[0]
		n.position = e[1]
		node.add_child(n)
	return node


## 10-30 Awassi sheep scattered on a slope 25-90 m off the road, most with
## their heads down, a shepherd in a dishdasha and shmagh with his stick,
## and a dog keeping an eye on the road.
func _flock(out: KitOutput, extras: Array, s: Dictionary, origin: Vector3, rng: RandomNumberGenerator, side_pref := 0.0, near_road := false) -> void:
	var fwd: Vector3 = s.fwd
	var right: Vector3 = s.right
	var spos: Vector3 = s.pos
	var side := side_pref if side_pref != 0.0 else (1.0 if rng.randf() < 0.5 else -1.0)
	var hw := half_road(0.0)
	var off := rng.randf_range(hw + 9.0, hw + 22.0) if near_road else rng.randf_range(hw + 14.0, hw + 70.0)
	var center: Vector3 = spos + right * off * side
	var drift := fwd.rotated(Vector3.UP, rng.randf_range(-0.8, 0.8))   # flock heading
	var count := rng.randi_range(10, 30)
	for k in count:
		var p := center + Vector3(rng.randfn(0.0, 6.5), 0, rng.randfn(0.0, 4.5))
		var o: float = (p - spos).dot(right) * side
		if o < hw + 6.0:
			continue
		p.y = _ground(p, spos.y, o)
		var yaw := atan2(drift.x, drift.z) + rng.randf_range(-0.9, 0.9) + PI
		var tint := Color(1, 1, 1).lerp(Color(0.82, 0.74, 0.62), rng.randf() * 0.7)
		out.add_instance("sheep_graze" if rng.randf() < 0.65 else "sheep", Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * rng.randf_range(0.85, 1.1)), p - origin), tint)
	# Shepherd, slightly downhill of the flock, facing it.
	var sp := center - drift * 9.0 + right * side * rng.randf_range(-4.0, 4.0)
	sp.y = _ground(sp, spos.y, (sp - spos).dot(right) * side)
	var rig := HumanRig.make("elder" if rng.randf() < 0.5 else "traditional", rng.randi() % 10000)
	rig.rotation.y = atan2(-(center - sp).x, -(center - sp).z)
	var stick := MeshInstance3D.new()
	var smb := MeshBuilder.new()
	smb.cylinder("wood", Vector3(0, -0.9, 0), 0.02, 1.6, 5)
	stick.mesh = smb.commit()
	extras.append([rig, sp - origin])
	rig.ready.connect(func(): rig.hold(stick), CONNECT_ONE_SHOT)
	var dp := sp + right * side * -3.0 + drift * 2.0
	dp.y = _ground(dp, spos.y, (dp - spos).dot(right) * side)
	out.add_instance("dog", Transform3D(Basis(Vector3.UP, atan2(-right.x * side, -right.z * side)), dp - origin))


func _line(mb: MeshBuilder, a: Vector3, b: Vector3, ra: Vector3, rb: Vector3) -> void:
	var w := 0.08
	var y := Vector3(0, 0.035, 0)
	mb.quad("road_marking", a - ra * w + y, b - rb * w + y, b + rb * w + y, a + ra * w + y, Vector3.UP)


func _roadside_building(out: KitOutput, s: Dictionary, origin: Vector3, side: float, seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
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


## The signalised junction on the approach to the city: cross road, median
## gap, stop lines, zebra crossings and working lights. Returns
## {node, lights: Array[TrafficLight], stop_s, stash: Vector3 (global)}.
func build_junction(at_s: float) -> Dictionary:
	junction_s = at_s
	var c: Dictionary = _sample(at_s)
	var origin: Vector3 = c.pos
	var f: Vector3 = c.fwd
	var r: Vector3 = c.right
	var mb := MeshBuilder.new()
	var props := KitOutput.new()
	var cross_hw := 6.0
	# The highway climbs and falls: anything placed along it must follow the
	# deck height at its own distance, not the junction centre's.
	var lift := func(p: Vector3) -> Vector3:
		return p + Vector3(0, (_sample(at_s + p.dot(f)).pos as Vector3).y - origin.y, 0)
	# Cross road, flush with the highway and easing onto the terrain.
	var offs := [-110.0, -70.0, -45.0, -30.0, -22.0, -HALF_ROAD - 0.5, HALF_ROAD + 0.5, 22.0, 30.0, 45.0, 70.0, 110.0]
	for k in offs.size() - 1:
		var o0: float = offs[k]
		var o1: float = offs[k + 1]
		if o0 < 0.0 and o1 > 0.0:
			continue
		var q := []
		for o: float in [o0, o1]:
			for side: float in [-1.0, 1.0]:
				var g := origin + r * o + f * cross_hw * side
				var k2 := smoothstep(HALF_ROAD, 30.0, absf(o))
				var deck_y: float = (_sample(at_s + cross_hw * side).pos as Vector3).y
				var y := lerpf(deck_y + 0.03, _ground(g, deck_y, o) + 0.12, k2)
				q.append(Vector3(g.x, y, g.z) - origin)
		mb.quad("asphalt", q[0], q[1], q[3], q[2], Vector3.UP)
		# Kerbs along the cross road.
		for side: int in [0, 1]:
			var a: Vector3 = q[side]
			var b: Vector3 = q[2 + side]
			var out := f * (1.0 if side == 1 else -1.0)
			mb.quad("kerb_yellow", a, b, b + Vector3(0, 0.15, 0), a + Vector3(0, 0.15, 0), out)
	var mark_y := Vector3(0, 0.045, 0)
	# Stop lines (ours: right carriageway before the junction; oncoming: mirrored).
	for side: float in [1.0, -1.0]:
		var sl := -f * (cross_hw + 5.6) * side
		mb.quad("road_marking", lift.call(sl + r * 1.7 * side - f * 0.25) + mark_y, lift.call(sl + r * 11.3 * side - f * 0.25) + mark_y,
			lift.call(sl + r * 11.3 * side + f * 0.25) + mark_y, lift.call(sl + r * 1.7 * side + f * 0.25) + mark_y, Vector3.UP)
		# Zebra stripes between stop line and junction.
		var z0 := -f * (cross_hw + 4.6) * side
		var o := -11.0
		while o < 11.0:
			if absf(o) > 1.8:
				var p0 := z0 + r * o
				mb.quad("road_marking", lift.call(p0) + mark_y, lift.call(p0 + r * 0.5) + mark_y, lift.call(p0 + r * 0.5 + f * 3.4 * side) + mark_y, lift.call(p0 + f * 3.4 * side) + mark_y, Vector3.UP)
			o += 1.1
	var node := Node3D.new()
	node.name = "SignalJunction"
	add_child(node)
	node.global_position = WorldStreamer.to_local(origin)
	var mi := MeshInstance3D.new()
	mi.mesh = mb.commit()
	node.add_child(mi)
	# Corner furniture: lamps, a bilingual street sign, palms.
	for side: float in [-1.0, 1.0]:
		for fs: float in [-1.0, 1.0]:
			var p: Vector3 = lift.call(r * (HALF_ROAD + 2.4) * side + f * (cross_hw + 2.5) * fs)
			props.add_instance("street_lamp", Transform3D(Basis(Vector3.UP, atan2(-r.x * side, -r.z * side)), p))
	var sign_p: Vector3 = lift.call(r * (HALF_ROAD + 3.2) - f * (cross_hw + 3.5))
	var sign_xf := Transform3D(Basis.looking_at(-f, Vector3.UP), sign_p)
	props.add_instance("street_sign", sign_xf)
	props.add_label("شارع الياسمين\nAl-Yasmeen St.", sign_xf.translated_local(Vector3(0, 2.38, -0.04)), Color(1, 1, 1), 26)
	# The water seller's corner: stacked shrink-wrapped packs, a plastic stool
	# and a faded beach umbrella against the sun.
	var stash: Vector3 = lift.call(r * (HALF_ROAD + 1.4) - f * (cross_hw + 12.0))
	var yaw := atan2(f.x, f.z)
	for k in 5:
		var off := Vector3([-0.2, 0.2, -0.2, 0.2, 0.0][k], [0.0, 0.0, 0.26, 0.26, 0.52][k], 0.0)
		props.add_instance("water_crate", Transform3D(Basis(Vector3.UP, yaw + 0.1 * k), stash + Basis(Vector3.UP, yaw) * off + r * 0.6))
	var um := MeshBuilder.new()
	um.cylinder("aluminium", Vector3.ZERO, 0.025, 2.3, 6)
	um.color = Color(0.85, 0.35, 0.25)
	for k in 8:
		var a0 := TAU * k / 8.0
		var a1 := TAU * (k + 1) / 8.0
		um.color = Color(0.86, 0.36, 0.24) if k % 2 == 0 else Color(0.95, 0.9, 0.75)
		um.tri("awning", Vector3(0, 2.35, 0), Vector3(cos(a0) * 1.1, 2.0, sin(a0) * 1.1), Vector3(cos(a1) * 1.1, 2.0, sin(a1) * 1.1), Vector3.UP)
		um.tri("awning", Vector3(0, 2.34, 0), Vector3(cos(a1) * 1.1, 1.99, sin(a1) * 1.1), Vector3(cos(a0) * 1.1, 1.99, sin(a0) * 1.1), Vector3.DOWN)
	um.color = Color(0.2, 0.45, 0.75)
	um.box("paint", Vector3(0.5, 0.22, 0.3), Vector3(0.36, 0.04, 0.36))
	for lx: float in [0.36, 0.64]:
		for lz: float in [0.16, 0.44]:
			um.box("paint", Vector3(lx, 0.1, lz), Vector3(0.03, 0.2, 0.03))
	var umi := MeshInstance3D.new()
	umi.mesh = um.commit()
	umi.position = stash + r * 0.3
	umi.rotation.y = yaw
	node.add_child(umi)
	props.build(node)
	# Working lights: ours (right verge with mast arm + median), oncoming mirrored.
	var lights: Array = []
	var placements := [
		[r * (HALF_ROAD + 1.2) - f * (cross_hw + 3.0), -f, 9.5],
		[r * 0.9 - f * (cross_hw + 3.0), -f, 0.0],
		[-r * (HALF_ROAD + 1.2) + f * (cross_hw + 3.0), f, 9.5],
		[-r * 0.9 + f * (cross_hw + 3.0), f, 0.0],
	]
	for pl in placements:
		var tl := TrafficLight.new()
		tl.arm = pl[2]
		tl.position = lift.call(pl[0])
		tl.basis = Basis.looking_at(pl[1], Vector3.UP)
		node.add_child(tl)
		lights.append(tl)
	return {
		"node": node, "lights": lights, "ours": [lights[0], lights[1]],
		"stop_s": at_s - cross_hw - 5.6 - 2.6,
		# Same line for the other carriageway, as a forward route distance.
		"oncoming_stop_s": at_s + cross_hw + 5.6 + 2.6,
		"stash": origin + stash,
		"right": r, "fwd": f,
	}


## Global points for a car crossing the junction on the cross road
## (`dir` = +1 left-to-right as seen from the highway, -1 the other way).
func cross_route(dir: float) -> PackedVector3Array:
	var c: Dictionary = _sample(junction_s)
	var origin: Vector3 = c.pos
	var f: Vector3 = c.fwd
	var r: Vector3 = c.right
	var pts := PackedVector3Array()
	var o := -110.0
	while o <= 110.0:
		var g: Vector3 = origin + r * o * dir + f * 2.2 * dir
		var k2 := smoothstep(HALF_ROAD, 30.0, absf(o))
		pts.append(Vector3(g.x, lerpf(origin.y + 0.03, _ground(g, origin.y, o) + 0.12, k2), g.z))
		o += 5.0
	return pts


# --- what lines the road ---------------------------------------------------------------------
# Airport Road isn't empty desert: it runs through towns with restaurants,
# sweets shops, mosques and houses climbing the hills; past olive groves and
# greenhouses; and over open ground where shepherds graze their flocks right
# up to the verge and a Bedouin tent sits back from the road.

const EATERIES := [
	["fast_food", "شاورما أبو أحمد\nABU AHMAD SHAWARMA"], ["restaurant", "مشاوي الريف\nAL-REEF GRILL"],
	["fast_food", "فلافل الأصدقاء\nFRIENDS FALAFEL"], ["confectionery", "كنافة أم سليم\nUM SALIM KNAFEH"],
	["restaurant", "مطعم المنسف\nMANSAF HOUSE"], ["cafe", "قهوة الطريق\nROADSIDE COFFEE"],
	["bakery", "مخبز الطابون\nTABOON BAKERY"], ["restaurant", "مطعم السلطان\nAL-SULTAN RESTAURANT"],
]
const SHOP_KINDS := ["supermarket", "pharmacy", "butcher", "nuts", "mobile_phone", "hairdresser", "generic", "convenience"]


## "town", "farm" or "open" for a stretch of road (each side can differ).
func _zone(d: float, side: float) -> String:
	if d > end_s - 1600.0:
		return "town"
	if junction_s > 0.0 and absf(d - junction_s) < 420.0:
		return "town"
	var x := d + side * 137.0
	var v := sin(x / 830.0) * 0.6 + sin(x / 310.0 + 1.3) * 0.4
	if v > 0.0:
		return "town"
	if v < -0.45:
		return "farm"
	return "open"


func _dress_roadside(out: KitOutput, lots: KitOutput, mb: MeshBuilder, extras: Array, s0: float, s1: float, origin: Vector3, rng: RandomNumberGenerator) -> void:
	var light := InputRouter.touch_mode
	for side: float in [-1.0, 1.0]:
		if s0 + 60.0 > end_s - 420.0:
			continue
		match _zone(s0 + 100.0, side):
			"town":
				_town_side(out, lots, mb, extras, s0, s1, origin, side, rng, light)
			"farm":
				_farm_side(out, lots, mb, extras, s0, s1, origin, side, rng)
			_:
				_open_side(out, lots, mb, extras, s0, s1, origin, side, rng)


## A town strip: service road with parked cars, a pavement, a row of shops and
## restaurants (tables outside, a shawarma spit turning, people eating),
## houses on the slope behind, sometimes a mosque.
func _town_side(out: KitOutput, lots: KitOutput, mb: MeshBuilder, extras: Array, s0: float, s1: float, origin: Vector3, side: float, rng: RandomNumberGenerator, light: bool) -> void:
	var hw := HALF_ROAD
	var near := junction_s > 0.0 and s1 > junction_s - 40.0 and s0 < junction_s + 40.0
	# Service road + pavement.
	var d := s0
	while d < s1 - 0.01:
		var d1 := minf(d + STEP, s1)
		var a := _sample(d)
		var b := _sample(d1)
		if near and absf((d + d1) * 0.5 - junction_s) < 40.0:
			d = d1
			continue
		for strip in [[hw + 5.0, hw + 12.0, "asphalt", 0.03], [hw + 12.0, hw + 16.0, "sidewalk", 0.15]]:
			var o0: float = strip[0]
			var o1: float = strip[1]
			var y := Vector3(0, strip[3], 0)
			var q0: Vector3 = a.pos + a.right * o0 * side - origin + y
			var q1: Vector3 = b.pos + b.right * o0 * side - origin + y
			var q2: Vector3 = b.pos + b.right * o1 * side - origin + y
			var q3: Vector3 = a.pos + a.right * o1 * side - origin + y
			mb.quad(strip[2], q0, q1, q2, q3, Vector3.UP)
		var k0: Vector3 = a.pos + a.right * (hw + 12.0) * side - origin
		var k1: Vector3 = b.pos + b.right * (hw + 12.0) * side - origin
		mb.quad("kerb_stripes", k0 + Vector3(0, 0.03, 0), k1 + Vector3(0, 0.03, 0), k1 + Vector3(0, 0.15, 0), k0 + Vector3(0, 0.15, 0), -(a.right as Vector3) * side)
		d = d1
	# Shops and restaurants.
	var x := s0 + rng.randf_range(4.0, 10.0)
	var people := 0
	var max_people := 2 if light else 5
	while x < s1 - 14.0:
		var w := rng.randf_range(16.0, 26.0) if not light else rng.randf_range(20.0, 30.0)
		var mid := x + w * 0.5
		if near and absf(mid - junction_s) < 45.0:
			x += w + 3.0
			continue
		var s := _sample(mid)
		if rng.randf() < 0.12:
			# An empty lot: a few sheep picking at the weeds between shops.
			for k in rng.randi_range(3, 6):
				var p: Vector3 = s.pos + (s.right as Vector3) * (hw + rng.randf_range(18.0, 26.0)) * side + (s.fwd as Vector3) * rng.randf_range(-w * 0.4, w * 0.4)
				p.y = _ground(p, s.pos.y, hw + 20.0)
				out.add_instance("sheep_graze" if rng.randf() < 0.7 else "sheep", Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p - origin))
		else:
			var eat := rng.randf() < 0.45
			var e: Array = EATERIES[rng.randi() % EATERIES.size()]
			var kind: String = e[0] if eat else SHOP_KINDS[rng.randi() % SHOP_KINDS.size()]
			var sign_text: String = e[1] if eat else ""
			_defer(_lot_building.bind(lots, s, origin, side, rng.randi(), hw + 17.0, w, rng.randf_range(12.0, 16.0), rng.randi_range(1, 3), kind, sign_text))
			if eat:
				var f: Vector3 = s.fwd
				var r: Vector3 = (s.right as Vector3) * side
				var face := atan2(-r.x, -r.z)   # toward the road
				if kind == "fast_food" or kind == "restaurant":
					var gp: Vector3 = s.pos + r * (hw + 16.4) + f * (w * 0.25) + Vector3(0, 0.15, 0)
					out.add_instance("grill_stand", Transform3D(Basis(Vector3.UP, face), gp - origin))
					if people < max_people:
						var cook := HumanRig.make("vendor", rng.randi() % 10000)
						cook.rotation.y = face
						extras.append([cook, gp + r * 0.6 - origin])
						people += 1
				for t in rng.randi_range(1, 3):
					var tp: Vector3 = s.pos + r * (hw + 14.0) + f * (-w * 0.3 + t * 2.4) + Vector3(0, 0.15, 0)
					out.add_instance("chairs_tea", Transform3D(Basis(Vector3.UP, face + PI * 0.5), tp - origin))
					if people < max_people and rng.randf() < 0.75:
						for cx: float in [-0.55, 0.55]:
							if people >= max_people:
								break
							var rig := HumanRig.make(["traditional", "casual_m", "elder", "thobe", "casual_m"][rng.randi() % 5], rng.randi() % 10000)
							rig.rotation.y = face + PI * 0.5
							extras.append([rig, tp + Basis(Vector3.UP, face + PI * 0.5) * Vector3(cx, 0, 0.02) - origin])
							rig.set_pose("sit")
							people += 1
		x += w + rng.randf_range(1.0, 4.0)
	# Cars parked along the service road: saloons, taxis, pickups (some with sheep).
	var pd := s0 + 4.0
	while pd < s1 - 4.0:
		if rng.randf() < 0.55 and not (near and absf(pd - junction_s) < 40.0):
			var s := _sample(pd)
			var p: Vector3 = s.pos + (s.right as Vector3) * (hw + 10.6) * side + Vector3(0, 0.03, 0)
			var yaw := atan2(-(s.fwd as Vector3).x, -(s.fwd as Vector3).z) + (0.0 if side > 0 else PI)
			var kind := rng.randf()
			var xf := Transform3D(Basis(Vector3.UP, yaw), p - origin)
			if kind < 0.18:
				out.add_instance("pickup_sheep", xf, Color(0.96, 0.96, 0.94))
			elif kind < 0.3:
				out.add_instance("pickup", xf, [Color(0.95, 0.95, 0.93), Color(0.25, 0.4, 0.62), Color(0.6, 0.62, 0.64)][rng.randi() % 3])
			elif kind < 0.48:
				out.add_instance("car_classic", xf, [Color(0.94, 0.93, 0.9), Color(0.72, 0.7, 0.66), Color(0.55, 0.12, 0.1)][rng.randi() % 3])
			elif kind < 0.6:
				out.add_instance("car_parked", xf, Color(0.96, 0.78, 0.12))
				out.add_instance("taxi_sign", xf)
			else:
				out.add_instance("car_parked", xf, [Color(0.95, 0.95, 0.93), Color(0.2, 0.22, 0.26), Color(0.6, 0.62, 0.64), Color(0.5, 0.1, 0.1)][rng.randi() % 4])
		pd += 6.5
	if light:
		return
	# Houses up the slope behind the shops.
	var hd := s0 + rng.randf_range(10.0, 30.0)
	while hd < s1 - 10.0:
		if rng.randf() < 0.5:
			_defer(_lot_building.bind(lots, _sample(hd), origin, side, rng.randi(), hw + rng.randf_range(45.0, 105.0), rng.randf_range(12.0, 18.0), rng.randf_range(11.0, 15.0), rng.randi_range(2, 4), "none", ""))
		hd += rng.randf_range(28.0, 40.0)
	if rng.randf() < 0.16:
		_mosque(mb, out, _sample(s0 + 100.0), origin, side, rng)


## Olive groves in rows, or greenhouse tunnels; a dry-stone wall along the
## field; a farmhouse; and often a flock.
func _farm_side(out: KitOutput, lots: KitOutput, mb: MeshBuilder, extras: Array, s0: float, s1: float, origin: Vector3, side: float, rng: RandomNumberGenerator) -> void:
	var hw := HALF_ROAD
	if rng.randf() < 0.6:
		var row := hw + 26.0
		while row < hw + 120.0:
			var d := s0 + 6.0
			while d < s1 - 6.0:
				if rng.randf() < 0.85:
					var s := _sample(d)
					var p: Vector3 = s.pos + (s.right as Vector3) * (row + rng.randf_range(-0.6, 0.6)) * side
					p.y = _ground(p, s.pos.y, row)
					out.add_instance("tree_olive", Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.15)), p - origin))
				d += 7.0
			row += 7.5
	else:
		var s := _sample(s0 + 100.0)
		var yaw := atan2((s.fwd as Vector3).x, (s.fwd as Vector3).z)
		for k in rng.randi_range(3, 6):
			for j in 2:
				var off := hw + 30.0 + k * 9.0
				var sj := _sample(s0 + 50.0 + j * 100.0)
				var p: Vector3 = sj.pos + (sj.right as Vector3) * off * side
				p.y = _ground(p, sj.pos.y, off)
				out.add_instance("greenhouse", Transform3D(Basis(Vector3.UP, yaw), p - origin))
	# Dry-stone wall along the field edge.
	var d2 := s0
	while d2 < s1 - 0.01:
		var d3 := minf(d2 + STEP, s1)
		var a := _sample(d2)
		var b := _sample(d3)
		var pa: Vector3 = a.pos + (a.right as Vector3) * (hw + 21.0) * side
		var pb: Vector3 = b.pos + (b.right as Vector3) * (hw + 21.0) * side
		pa.y = _ground(pa, a.pos.y, hw + 21.0)
		pb.y = _ground(pb, b.pos.y, hw + 21.0)
		mb.color = Color(0.86, 0.8, 0.7)
		mb.beam("limestone_old", pa - origin + Vector3(0, 0.35, 0), pb - origin + Vector3(0, 0.35, 0), 0.6)
		mb.color = Color.WHITE
		d2 = d3
	if rng.randf() < 0.5:
		_defer(_lot_building.bind(lots, _sample(s0 + rng.randf_range(40.0, 160.0)), origin, side, rng.randi(), hw + rng.randf_range(60.0, 110.0), 12.0, 10.0, rng.randi_range(1, 2), "none", ""))
	if rng.randf() < 0.55:
		_flock(out, extras, _sample(s0 + rng.randf_range(40.0, 160.0)), origin, rng, side)


## Open ground: sheep grazing right up to the verge, a Bedouin tent with the
## family pickup outside, a lone house, and the power line marching along.
func _open_side(out: KitOutput, lots: KitOutput, mb: MeshBuilder, extras: Array, s0: float, s1: float, origin: Vector3, side: float, rng: RandomNumberGenerator) -> void:
	var hw := HALF_ROAD
	if rng.randf() < 0.6:
		_flock(out, extras, _sample(s0 + rng.randf_range(30.0, 170.0)), origin, rng, side, rng.randf() < 0.5)
	if rng.randf() < 0.25:
		var s := _sample(s0 + rng.randf_range(50.0, 150.0))
		var off := hw + rng.randf_range(45.0, 90.0)
		var p: Vector3 = s.pos + (s.right as Vector3) * off * side
		p.y = _ground(p, s.pos.y, off)
		var face := atan2(-(s.right as Vector3).x * side, -(s.right as Vector3).z * side)
		out.add_instance("bedouin_tent", Transform3D(Basis(Vector3.UP, face), p - origin))
		var cp: Vector3 = p + (s.fwd as Vector3) * 8.0
		cp.y = _ground(cp, s.pos.y, off)
		out.add_instance("pickup", Transform3D(Basis(Vector3.UP, face + 1.2), cp - origin), Color(0.95, 0.95, 0.93))
	elif rng.randf() < 0.45:
		_defer(_roadside_building.bind(lots, _sample(s0 + rng.randf_range(40.0, 160.0)), origin, side, rng.randi()))
	if side > 0.0:
		var pdist := ceilf(s0 / 70.0) * 70.0
		while pdist < s1:
			var s := _sample(pdist)
			var p: Vector3 = s.pos + (s.right as Vector3) * (hw + 34.0)
			p.y = _ground(p, s.pos.y, hw + 34.0)
			out.add_instance("pylon", Transform3D(Basis(Vector3.UP, atan2((s.fwd as Vector3).x, (s.fwd as Vector3).z) + PI * 0.5), p - origin))
			pdist += 70.0


## One building on a lot facing the road (edge 0 is the frontage).
func _defer(job: Callable) -> void:
	_jobs.append([_cur_chunk, job])


func _lot_building(out: KitOutput, s: Dictionary, origin: Vector3, side: float, seed: int, off: float, w: float, depth: float, levels: int, shop_kind: String, roof_sign: String) -> void:
	var c: Vector3 = s.pos + (s.right as Vector3) * off * side
	var f: Vector3 = s.fwd
	var r: Vector3 = (s.right as Vector3) * side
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
	if shop_kind != "none":
		gmax = maxf(gmax, s.pos.y + 0.12)   # shop floors meet the pavement
	var res := BuildingAssembler.assemble(out, pts, gmin - origin.y, gmax - origin.y, _style, seed, {
		"levels": levels, "frontage_edges": [0], "shop_edges": [0] if shop_kind != "none" else [], "shop_kind": shop_kind if shop_kind != "none" else "generic"})
	if res.is_empty() or roof_sign == "":
		return
	var top: float = res.top
	var face := -r
	var xf := Transform3D(Basis(Vector3.UP, atan2(face.x, face.z)), Vector3(c.x - origin.x, top + 1.3, c.z - origin.z) - r * 0.3)
	out.add_label(roof_sign, xf, Color(1, 0.95, 0.82), 170)


## A neighbourhood mosque: square prayer hall, a dome on a drum, and a slim
## minaret with a balcony and a crescent.
func _mosque(mb: MeshBuilder, out: KitOutput, s: Dictionary, origin: Vector3, side: float, rng: RandomNumberGenerator) -> void:
	var r: Vector3 = (s.right as Vector3) * side
	var f: Vector3 = s.fwd
	var off := HALF_ROAD + 48.0
	var c: Vector3 = s.pos + r * off
	var g := _ground(c, s.pos.y, off)
	var base := Vector3(c.x, g, c.z) - origin
	var basis := Basis(Vector3.UP, atan2(f.x, f.z))
	var tint := Color(0.98, 0.94, 0.86)
	mb.color = tint
	mb.box("limestone", base + Vector3(0, 3.0, 0), Vector3(16, 7.0, 16), basis)
	mb.box("limestone_old", base + Vector3(0, 6.6, 0), Vector3(16.6, 0.4, 16.6), basis)
	mb.cylinder("limestone", base + Vector3(0, 6.8, 0), 4.2, 1.6, 20)
	mb.color = [Color(0.25, 0.55, 0.5), Color(0.92, 0.9, 0.86), Color(0.8, 0.66, 0.3)][rng.randi() % 3]
	mb.sphere("paint", base + Vector3(0, 8.4, 0), Vector3(4.2, 3.6, 4.2), 6, 18)
	mb.color = tint
	var m := base + basis * Vector3(7.0, 0, 7.0)
	mb.cylinder("limestone", m, 1.1, 22.0, 12, Vector3.UP, true, 0.9)
	mb.cylinder("limestone_old", m + Vector3(0, 18.5, 0), 1.5, 0.5, 12)
	mb.cylinder("limestone", m + Vector3(0, 22.0, 0), 0.9, 2.5, 12, Vector3.UP, true, 0.05)
	mb.color = Color(0.85, 0.72, 0.3)
	mb.cylinder("chrome", base + Vector3(0, 12.0, 0), 0.06, 1.2, 6)
	mb.box("chrome", base + Vector3(0, 13.3, 0), Vector3(0.5, 0.08, 0.08))
	mb.box("chrome", m + Vector3(0, 25.0, 0), Vector3(0.4, 0.07, 0.07))
	mb.color = Color(0.1, 0.1, 0.1)
	for k in 4:
		var a := k * PI * 0.5
		mb.box("metal_dark", base + basis * Vector3(cos(a) * 8.02, 3.0, sin(a) * 8.02), Vector3(0.05 if absf(cos(a)) > 0.5 else 2.2, 2.6, 2.2 if absf(cos(a)) > 0.5 else 0.05), basis)
	mb.color = Color.WHITE
