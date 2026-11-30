class_name CityTraffic
extends Node
## Moving traffic in the streamed city: saloons, classic Mercedes-style
## taxis, pickups (some with sheep in the back), now and then a minibus,
## driving the imported road network from junction to junction. They keep
## their distance from the car in front, stop for you if you step out in
## front of them — and lean on the horn while they wait.
##
## A plain Node: cars live under the world root and drive routes given in
## global coordinates (Car handles the floating origin).

const RADIUS := 260.0
const MODELS := ["modern", "classic", "modern", "pickup", "classic", "pickup_sheep", "modern", "minibus"]
const PAINTS := [Color(0.95, 0.95, 0.93), Color(0.2, 0.22, 0.26), Color(0.6, 0.62, 0.64), Color(0.5, 0.1, 0.1), Color(0.25, 0.4, 0.62), Color(0.94, 0.93, 0.9)]

var net: RoadNetwork
var cars: Array = []        # {car: Car, end_node: int, honk: float}
var _rng := RandomNumberGenerator.new()
var _drivable: Array = []   # node indices that have a drivable edge
var _started := false


func _ready() -> void:
	_rng.seed = 2402
	net = RoadNetwork.new()
	var dir := DirAccess.open("res://world/districts")
	if dir:
		for f in dir.get_files():
			f = f.trim_suffix(".remap")
			if f.ends_with("_roads.res"):
				var n: RoadNetwork = load("res://world/districts/" + f)
				if n:
					net.merge(n)
	for e in net.edge_count():
		if net.edge_class[e] in ["pedestrian", "footway", "steps", "path"]:
			continue
		for nd in [net.edge_a[e], net.edge_b[e]]:
			if not nd in _drivable:
				_drivable.append(nd)


func _focus() -> Vector3:
	var t: Node3D = WorldStreamer.target
	if not is_instance_valid(t) or (t is Car):
		t = get_tree().get_first_node_in_group("player")
	return WorldStreamer.to_global(t.global_position) if is_instance_valid(t) else Vector3.INF


func _process(delta: float) -> void:
	if _drivable.size() < 2 or not WorldStreamer.active:
		return
	var focus := _focus()
	if focus == Vector3.INF:
		return
	var want := 4 if InputRouter.touch_mode else 9
	if not _started or cars.size() < want:
		_started = true
		while cars.size() < want:
			_spawn(focus)
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var ppos := WorldStreamer.to_global(player.global_position) if player and player.visible else Vector3.INF
	for c in cars:
		var car: Car = c.car
		if not is_instance_valid(car):
			continue
		if WorldStreamer.to_global(car.global_position).distance_to(focus) > RADIUS + 60.0:
			_route(c, focus, true)
	_follow(ppos, delta)


func _spawn(focus: Vector3) -> void:
	var car := Car.new()
	car.name = "CityCar"
	car.model = MODELS[_rng.randi() % MODELS.size()]
	var taxi := car.model == "modern" and _rng.randf() < 0.35
	car.paint = Color(0.96, 0.78, 0.12) if taxi else (Color(0.95, 0.95, 0.93) if car.model in ["minibus", "pickup_sheep"] else PAINTS[_rng.randi() % PAINTS.size()])
	car.max_speed_kmh = _rng.randf_range(28.0, 42.0)
	car.honk_chance_per_min = 0.6
	add_child(car)   # under a plain Node: Car places itself from global coords every frame
	var c := {"car": car, "end_node": -1, "honk": 0.0}
	cars.append(c)
	car.arrived.connect(func(): _route(c, _focus(), false))
	_route(c, focus, true)


## A new trip: from the car's last junction (or a random one near the
## player when respawning) to another junction a few hundred metres away.
func _route(c: Dictionary, focus: Vector3, respawn: bool) -> void:
	var car: Car = c.car
	if not is_instance_valid(car) or focus == Vector3.INF:
		return
	var start: int = c.end_node
	if respawn or start < 0:
		start = _near_node(focus, 40.0, RADIUS)
		for retry in 10:
			var clear := true
			for o in cars:
				if o != c and is_instance_valid(o.car) and WorldStreamer.to_global(o.car.global_position).distance_to(net.node_pos[start]) < 30.0:
					clear = false
			if clear:
				break
			start = _near_node(focus, 40.0, RADIUS)
	for attempt in 8:
		var goal: int = _drivable[_rng.randi() % _drivable.size()]
		if goal == start:
			continue
		var steps := net.find_route(start, goal)
		if steps.is_empty():
			continue
		var pts := net.route_points(steps)
		if pts.size() < 2:
			continue
		var speeds := PackedFloat32Array()
		speeds.resize(pts.size())
		speeds.fill(car.max_speed_kmh / 3.6)
		car.set_route(pts, speeds, 0.0, RouteBuilder._lanes(net, steps, pts.size()))
		car.speed = 0.0 if respawn else car.speed
		car.driving = true
		car.release_stop()
		c.end_node = goal
		return
	car.driving = false


func _near_node(focus: Vector3, rmin: float, rmax: float) -> int:
	for attempt in 30:
		var n: int = _drivable[_rng.randi() % _drivable.size()]
		var d := Vector2(net.node_pos[n].x - focus.x, net.node_pos[n].z - focus.z).length()
		if d > rmin and d < rmax:
			return n
	return _drivable[_rng.randi() % _drivable.size()]


## Keep a gap to whatever is ahead in roughly the same direction — another
## car, or the player standing in the road (who also gets honked at).
func _follow(ppos: Vector3, delta: float) -> void:
	for c in cars:
		var car: Car = c.car
		if not is_instance_valid(car) or not car.driving:
			continue
		var me := WorldStreamer.to_global(car.global_position)
		var fwd := -car.global_basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var best := INF
		var best_len := 4.5
		for o in cars:
			if o == c or not is_instance_valid(o.car):
				continue
			var other: Car = o.car
			var rel := WorldStreamer.to_global(other.global_position) - me
			rel.y = 0.0
			var ahead := rel.dot(fwd)
			if ahead > 0.0 and ahead < 18.0 and absf(rel.cross(fwd).y) < 1.6:
				var ofwd := -other.global_basis.z
				if ofwd.dot(fwd) > 0.3 and ahead < best:
					best = ahead
					best_len = other.length
		var blocked_by_player := false
		if ppos != Vector3.INF:
			var relp := ppos - me
			relp.y = 0.0
			var ap := relp.dot(fwd)
			if ap > 0.0 and ap < 9.0 and absf(relp.cross(fwd).y) < 1.5 and ap < best:
				best = ap
				best_len = 0.6
				blocked_by_player = true
		if best < INF:
			car.lead_s = car.s + best
			car.lead_gap = car.length * 0.5 + best_len * 0.5 + (2.2 if blocked_by_player else 1.6)
		else:
			car.lead_s = INF
		c.honk -= delta
		if blocked_by_player and car.speed < 0.3 and c.honk <= 0.0:
			c.honk = _rng.randf_range(2.5, 5.0)
			AudioDirector.play_at("horn_short" if _rng.randf() < 0.7 else "horn", car, -3.0, _rng.randf_range(0.9, 1.1))
