class_name StreetCrowd
extends Node
## People on the streets of the open world: walkers on the sidewalks of the
## imported road network (crossing at junctions), little groups talking on
## corners, and men on plastic chairs with tea outside the shops.
##
## A plain Node on purpose: walkers keep their paths in GLOBAL coordinates
## and place themselves through WorldStreamer.to_local() every frame, so the
## floating origin never drags them off the pavement.
##
## Walkers are pooled: anyone who drifts beyond DESPAWN of the player is
## re-seeded on a sidewalk 30-110 m away, so the street always feels busy
## without simulating the whole city. Density follows the clock: busy
## evenings, quiet small hours.

const DESPAWN := 150.0
const SPAWN_MIN := 30.0
const SPAWN_MAX := 110.0
const BASE_WALKERS := 26
const SIDEWALK := {
	"primary": 3.0, "secondary": 2.6, "tertiary": 2.4, "residential": 1.8,
	"unclassified": 1.5, "living_street": 1.2, "primary_link": 1.5, "secondary_link": 1.5, "tertiary_link": 1.5,
}
const FOOT := ["pedestrian", "footway", "steps", "path"]
const STREET_OUTFITS := ["casual_m", "casual_m", "casual_f", "hijab", "hijab", "traditional", "elder", "thobe",
	"abaya", "suit", "kid", "casual_m", "traditional", "casual_f", "vendor"]

var segments: Array = []     # {pts: PackedVector3Array (global), cum: PackedFloat32Array}
var _ends: Dictionary = {}   # Vector2i cell -> Array of [segment index, at_start: bool]
var walkers: Array = []
var _fixtures: Array = []    # groups and tea sitters: {node, global}
var _seeded := false
var _rng := RandomNumberGenerator.new()
var _density_timer := 0.0


func _ready() -> void:
	_rng.seed = 7071
	_load_networks()


func _load_networks() -> void:
	var dir := DirAccess.open("res://world/districts")
	if dir == null:
		return
	for f in dir.get_files():
		f = f.trim_suffix(".remap")
		if not f.ends_with("_roads.res"):
			continue
		var net: RoadNetwork = load("res://world/districts/" + f)
		if net:
			_add_network(net)
	print("StreetCrowd: %d sidewalk segments" % segments.size())


func _add_network(net: RoadNetwork) -> void:
	for e in net.edge_count():
		var cls: String = net.edge_class[e]
		var pts: PackedVector3Array = net.edge_points[e]
		if pts.size() < 2:
			continue
		if cls in FOOT:
			_add_segment(pts, 0.0, 0.0)
			continue
		if not SIDEWALK.has(cls):
			continue
		var w: float = net.edge_width[e]
		var hw := (w if w > 0.0 else 6.5) * 0.5
		var sw: float = SIDEWALK[cls]
		for side: float in [-1.0, 1.0]:
			_add_segment(pts, (hw + 0.2 + sw * 0.42) * side, hw + sw + 0.5)
	for i in segments.size():
		var pts: PackedVector3Array = segments[i].pts
		for at_start: bool in [true, false]:
			var p := pts[0] if at_start else pts[pts.size() - 1]
			var c := Vector2i(floori(p.x / 16.0), floori(p.z / 16.0))
			if not _ends.has(c):
				_ends[c] = []
			_ends[c].append([i, at_start])


## Offsets a centreline sideways (+ = left of travel) and trims both ends so
## walkers stop at the corner instead of strolling through the junction.
func _add_segment(center: PackedVector3Array, offset: float, trim: float) -> void:
	var out := PackedVector3Array()
	for i in center.size():
		var a := center[maxi(i - 1, 0)]
		var b := center[mini(i + 1, center.size() - 1)]
		var d := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
		var left := Vector3(-d.z, 0, d.x)
		out.append(center[i] + left * offset + Vector3(0, 0.15 if offset != 0.0 else 0.0, 0))
	var cum := _cum(out)
	var total := cum[cum.size() - 1]
	if total < trim * 2.0 + 6.0:
		return
	var trimmed := PackedVector3Array()
	trimmed.append(_at(out, cum, trim))
	for i in out.size():
		if cum[i] > trim and cum[i] < total - trim:
			trimmed.append(out[i])
	trimmed.append(_at(out, cum, total - trim))
	segments.append({"pts": trimmed, "cum": _cum(trimmed), "side": signf(offset)})


static func _cum(pts: PackedVector3Array) -> PackedFloat32Array:
	var cum := PackedFloat32Array()
	var acc := 0.0
	for i in pts.size():
		if i > 0:
			acc += pts[i].distance_to(pts[i - 1])
		cum.append(acc)
	return cum


static func _at(pts: PackedVector3Array, cum: PackedFloat32Array, d: float) -> Vector3:
	d = clampf(d, 0.0, cum[cum.size() - 1])
	for i in range(1, pts.size()):
		if cum[i] >= d:
			var t := (d - cum[i - 1]) / maxf(cum[i] - cum[i - 1], 1e-4)
			return pts[i - 1].lerp(pts[i], t)
	return pts[pts.size() - 1]


func _focus() -> Vector3:
	var t: Node3D = WorldStreamer.target
	if not is_instance_valid(t):
		t = get_tree().get_first_node_in_group("player")
	if not is_instance_valid(t):
		return Vector3.INF
	return WorldStreamer.to_global(t.global_position)


func _desired_count() -> int:
	var h := WorldClock.hour()
	var k := 1.0
	if h >= 1 and h < 6:
		k = 0.25
	elif h < 9:
		k = 0.7
	elif h >= 17 and h < 23:
		k = 1.25
	if InputRouter.touch_mode:
		k *= 0.45   # phones: a lighter crowd
	return int(BASE_WALKERS * k)


func _process(delta: float) -> void:
	if segments.is_empty() or not WorldStreamer.active:
		return
	var focus := _focus()
	if focus == Vector3.INF:
		return
	if not _seeded:
		_seeded = true
		_seed_fixtures(focus)
	_density_timer -= delta
	if _density_timer <= 0.0:
		_density_timer = 2.0
		var want := _desired_count()
		while walkers.size() < want:
			var w := Walker.new()
			w.crowd = self
			w.outfit = STREET_OUTFITS[_rng.randi() % STREET_OUTFITS.size()]
			w.seed_value = _rng.randi() % 10000
			add_child(w)
			walkers.append(w)
			_respawn(w, focus, walkers.size() < 8)
		while walkers.size() > want + 4:
			var w: Walker = walkers.pop_back()
			w.queue_free()
	for w: Walker in walkers:
		if Vector2(w.gpos.x - focus.x, w.gpos.z - focus.z).length() > DESPAWN:
			_respawn(w, focus, false)
	for fx in _fixtures:
		var n: Node3D = fx.node
		var g: Vector3 = fx.global
		n.visible = Vector2(g.x - focus.x, g.z - focus.z).length() < DESPAWN
		n.position = WorldStreamer.to_local(g)


## Seeds a walker on a random sidewalk segment within the spawn ring.
func _respawn(w: Walker, focus: Vector3, near_ok: bool) -> void:
	for attempt in 40:
		var si := _rng.randi() % segments.size()
		var seg: Dictionary = segments[si]
		var total: float = seg.cum[seg.cum.size() - 1]
		var d := _rng.randf() * total
		var p := _at(seg.pts, seg.cum, d)
		var dist := Vector2(p.x - focus.x, p.z - focus.z).length()
		if dist < SPAWN_MAX and (dist > SPAWN_MIN or near_ok or attempt > 30):
			w.start(si, d, 1.0 if _rng.randf() < 0.5 else -1.0)
			return


## Next segment from a walker's current corner: any segment end within 14 m
## (it may be across the road — they cross), or turn back.
func next_segment(from_seg: int, at: Vector3) -> Array:
	var c := Vector2i(floori(at.x / 16.0), floori(at.z / 16.0))
	var options: Array = []
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for entry in _ends.get(c + Vector2i(dx, dz), []):
				if entry[0] == from_seg:
					continue
				var pts: PackedVector3Array = segments[entry[0]].pts
				var p := pts[0] if entry[1] else pts[pts.size() - 1]
				if Vector2(p.x - at.x, p.z - at.z).length() < 14.0:
					options.append(entry)
	if options.is_empty():
		return []
	return options[_rng.randi() % options.size()]


# --- fixtures: chatting groups and tea outside shops ---------------------------------------

func _seed_fixtures(focus: Vector3) -> void:
	var made := 0
	for attempt in 200:
		if made >= 9:
			break
		var si := _rng.randi() % segments.size()
		var seg: Dictionary = segments[si]
		var total: float = seg.cum[seg.cum.size() - 1]
		var d := _rng.randf_range(3.0, maxf(total - 3.0, 3.0))
		var p := _at(seg.pts, seg.cum, d)
		if Vector2(p.x - focus.x, p.z - focus.z).length() > 260.0:
			continue
		var ahead := _at(seg.pts, seg.cum, d + 1.0)
		var fwd := Vector3(ahead.x - p.x, 0, ahead.z - p.z).normalized()
		# Toward the road from this sidewalk (segments are offset to the left
		# of their centreline when side > 0).
		var to_road := Vector3(fwd.z, 0, -fwd.x) * float(seg.side)
		if made % 3 == 2:
			if seg.side == 0.0:
				continue
			_tea(p - to_road * 0.35, to_road)
		else:
			_group(p, fwd)
		made += 1


func _ground(local: Vector3) -> float:
	var vp := get_viewport()
	var world := vp.find_world_3d() if vp else null
	if world == null:
		return local.y
	var space := world.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(local + Vector3(0, 1.5, 0), local - Vector3(0, 3.0, 0))
	q.collision_mask = 1
	var hit := space.intersect_ray(q)
	return local.y if hit.is_empty() else hit.position.y


func _holder(global: Vector3) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.position = WorldStreamer.to_local(global)
	_fixtures.append({"node": n, "global": global})
	return n


## Two or three people talking on the pavement.
func _group(p: Vector3, fwd: Vector3) -> void:
	var n := _holder(p)
	var count := 2 + _rng.randi() % 2
	var mix: Array = [["traditional", "elder", "casual_m"], ["hijab", "casual_f", "abaya"], ["casual_m", "suit", "thobe"]][_rng.randi() % 3]
	for k in count:
		var a := TAU * k / count + _rng.randf() * 0.4
		var off := Vector3(cos(a), 0, sin(a)) * 0.65
		var rig := HumanRig.make(mix[k % mix.size()], _rng.randi() % 10000)
		n.add_child(rig)
		rig.position = off
		rig.rotation.y = atan2(off.x, off.z)   # face the middle (rig front is -Z)
		if _rng.randf() < 0.3:
			rig.set_pose("phone")
	_settle(n)


## Plastic chairs and a little table with tea glasses; two men sitting.
func _tea(p: Vector3, to_road: Vector3) -> void:
	var n := _holder(p)
	var chairs := MeshInstance3D.new()
	chairs.mesh = Kit.mesh("chairs_tea")
	n.add_child(chairs)
	n.basis = Basis.looking_at(to_road, Vector3.UP)   # chairs and table face the street
	for x: float in [-0.55, 0.55]:
		var rig := HumanRig.make(["traditional", "elder", "casual_m", "thobe"][_rng.randi() % 4], _rng.randi() % 10000)
		n.add_child(rig)
		rig.position = Vector3(x, 0.0, 0.02)
		rig.set_pose("sit")
	_settle(n)


func _settle(n: Node3D) -> void:
	await get_tree().physics_frame
	if is_instance_valid(n):
		var y := _ground(n.position)
		for fx in _fixtures:
			if fx.node == n:
				fx.global.y = y
		n.position.y = y


# --- a single pedestrian ------------------------------------------------------------------

class Walker extends Node3D:
	var crowd: StreetCrowd
	var outfit := "casual_m"
	var seed_value := 0
	var rig: HumanRig
	var seg := -1
	var d := 0.0
	var dir := 1.0
	var speed := 1.3
	var gpos := Vector3.ZERO
	var _cross_from := Vector3.INF
	var _cross_to := Vector3.INF
	var _cross_t := 0.0
	var _pause := 0.0
	var _y := INF
	var _ray_skip := 0

	func _ready() -> void:
		rig = HumanRig.make(outfit, seed_value)
		add_child(rig)
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		speed = rng.randf_range(1.05, 1.5) * (0.8 if outfit in ["elder", "kid"] else 1.0)
		if rng.randf() < 0.18:
			rig.set_pose("phone")
		var body := StaticBody3D.new()
		body.collision_layer = 4
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.28
		cap.height = 1.7
		cs.shape = cap
		cs.position.y = 0.85
		body.add_child(cs)
		add_child(body)

	func start(si: int, at: float, direction: float) -> void:
		seg = si
		d = at
		dir = direction
		_cross_to = Vector3.INF
		_y = INF
		_pause = 0.0
		_step(0.0)

	func _process(delta: float) -> void:
		if seg < 0 or crowd == null:
			return
		_step(delta)

	func _step(delta: float) -> void:
		var s: Dictionary = crowd.segments[seg]
		var pts: PackedVector3Array = s.pts
		var cum: PackedFloat32Array = s.cum
		var total := cum[cum.size() - 1]
		var moving := true
		var heading := Vector3.ZERO
		if _pause > 0.0:
			_pause -= delta
			moving = false
		elif _cross_to != Vector3.INF:
			# Crossing over to the next sidewalk at the corner.
			_cross_t += delta * speed / maxf(_cross_from.distance_to(_cross_to), 0.1)
			gpos = _cross_from.lerp(_cross_to, minf(_cross_t, 1.0))
			heading = _cross_to - _cross_from
			if _cross_t >= 1.0:
				_cross_to = Vector3.INF
		else:
			d += dir * speed * delta
			if d >= total or d <= 0.0:
				_corner(pts, total)
				return
			gpos = StreetCrowd._at(pts, cum, d)
			heading = (StreetCrowd._at(pts, cum, d + dir * 0.8) - gpos)
			if delta > 0.0 and crowd._rng.randf() < delta * 0.01:
				_pause = crowd._rng.randf_range(2.0, 6.0)   # stop to look at a shop window
		rig.set_speed(speed if moving and delta > 0.0 else 0.0)
		heading.y = 0.0
		if heading.length() > 0.01:
			var yaw := atan2(-heading.x, -heading.z)
			rotation.y = lerp_angle(rotation.y, yaw, minf(1.0, 8.0 * maxf(delta, 0.016)))
		var local := WorldStreamer.to_local(gpos)
		_ray_skip -= 1
		if _ray_skip <= 0 or _y == INF:
			_ray_skip = 3
			var g := crowd._ground(local)
			_y = g if _y == INF else lerpf(_y, g, 0.6)
		position = Vector3(local.x, _y, local.z)

	func _corner(pts: PackedVector3Array, total: float) -> void:
		var here := pts[pts.size() - 1] if d >= total else pts[0]
		var nxt: Array = crowd.next_segment(seg, here)
		if nxt.is_empty():
			dir = -dir
			d = clampf(d, 0.01, total - 0.01)
			return
		var npts: PackedVector3Array = crowd.segments[nxt[0]].pts
		var ncum: PackedFloat32Array = crowd.segments[nxt[0]].cum
		seg = nxt[0]
		dir = 1.0 if nxt[1] else -1.0
		d = 0.01 if nxt[1] else ncum[ncum.size() - 1] - 0.01
		_cross_from = here
		_cross_to = npts[0] if nxt[1] else npts[npts.size() - 1]
		_cross_t = 0.0
		if crowd._rng.randf() < 0.3:
			_pause = crowd._rng.randf_range(0.6, 2.5)   # wait at the kerb
