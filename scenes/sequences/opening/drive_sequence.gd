class_name DriveSequence
extends Node
## Airport -> Abdoun ride with Mohammed at golden hour.
##
## The car drives the whole real-length route; the dialogue file
## (data/dialogue/mq01_drive.json) fires "jump_cut_1" / "jump_cut_2" events
## that fade to black, skip the car ahead along the route and advance the
## clock — film-style cuts so the ride is ~4-5 minutes, not 25.
##
## Not a Node3D on purpose: the floating origin only shifts Node3D children of
## the world root; the car and corridor are added there and handle it.

signal finished

var car: Car
var corridor: RouteCorridor
var traffic: Array = []
var route_info: Dictionary = {}
var junction: Dictionary = {}
var seller: NPC
var _cut_busy := false
## "" -> "approach" -> "stopped" -> "talk" -> "go" -> "done"
var red_phase := ""
var _cross_timer := 0.0
var _world: Node3D


func run(player: Player, world_root: Node3D) -> void:
	_world = world_root
	route_info = RouteBuilder.build_opening_route()
	var pts: PackedVector3Array = route_info.points
	print("DriveSequence: %s route, %.1f km" % [route_info.source, _length(pts) / 1000.0])

	car = Car.new()
	car.name = "MohammedsCar"
	car.paint = Color(0.95, 0.94, 0.9)
	car.model = "classic"   # his late father's Mercedes-style saloon
	car.max_speed_kmh = 88.0
	car.honk_chance_per_min = 3.0
	world_root.add_child(car)
	car.seat_driver("mohammed", "mohammed")
	car.set_route(pts, route_info.speeds, 0.0, route_info.get("lanes", PackedFloat32Array()))

	var stop: float = route_info.corridor_stop
	if stop > 0.0:
		corridor = RouteCorridor.new()
		corridor.name = "AirportRoadPlaceholder"
		world_root.add_child(corridor)
		corridor.setup(pts, stop)
		# Lay road all the way to the first city street (narrowing into it).
		var end_s: float = route_info.get("corridor_end", -1.0)
		if end_s > 0.0:
			corridor.end_s = end_s
			corridor.stop_at = end_s
		var rl: float = route_info.get("red_light", -1.0)
		if rl > 0.0:
			junction = corridor.build_junction(rl)
			for l: TrafficLight in junction.lights:
				l.set_state("green")
		corridor.set_focus(0.0)
		_spawn_traffic(world_root, pts.slice(0, _index_at_distance(pts, stop - 20.0)))
	GameState.set_flag("mq01_redlight_done", junction.is_empty())

	player.enter_vehicle(car)
	car.make_passenger_camera_current()
	# Hold golden hour: the clock crawls during the ride (the jump cuts add
	# their own minutes), so you arrive as the sun goes down, not at midnight.
	WorldClock.scene_scale = 0.12
	finished.connect(func(): WorldClock.scene_scale = -1.0, CONNECT_ONE_SHOT)
	tree_exiting.connect(func(): WorldClock.scene_scale = -1.0, CONNECT_ONE_SHOT)
	WorldStreamer.set_target(car)
	car.driving = true
	AudioDirector.set_ambience("car", -10.0)
	EventBus.dialogue_event.connect(_on_event)
	DialogueManager.play("mq01_drive", "ambient")
	await car.arrived
	EventBus.dialogue_event.disconnect(_on_event)
	WorldStreamer.unpin_all()
	finished.emit()


static func _index_at_distance(pts: PackedVector3Array, d: float) -> int:
	var acc := 0.0
	for i in range(1, pts.size()):
		acc += pts[i].distance_to(pts[i - 1])
		if acc >= d:
			return i
	return pts.size()


func _process(delta: float) -> void:
	if not is_instance_valid(car):
		return
	if is_instance_valid(corridor):
		corridor.set_focus(car.s)
	_red_light(delta)
	for t in traffic:
		if not is_instance_valid(t.car):
			continue
		var c: Car = t.car
		var rel: float = (c.s if not t.oncoming else c.total_length() - c.s) - car.s
		if absf(rel) > 700.0 or not c.driving:
			_reposition(t, randf_range(150.0, 500.0) * (1.0 if randf() < 0.7 else -0.4))
	_follow()


## Car-following: each car learns where the next car ahead in its lane is.
## Two groups share an s-axis each: our direction (Mohammed + traffic) and
## the oncoming carriageway.
func _follow() -> void:
	var ours: Array = [[car, car._lane_at(car.s) + car.lane_offset]]
	var theirs: Array = []
	for t in traffic:
		if is_instance_valid(t.car):
			(theirs if t.oncoming else ours).append([t.car, t.car.lane_offset])
	for group in [ours, theirs]:
		for a in group:
			var c: Car = a[0]
			var best := INF
			var lead_len := 4.5
			for b in group:
				if b[0] == c or absf(float(b[1]) - float(a[1])) > 1.6:
					continue
				var bs: float = (b[0] as Car).s
				if bs > c.s and bs < best:
					best = bs
					lead_len = (b[0] as Car).length
			c.lead_s = best
			c.lead_gap = (c.length + lead_len) * 0.5 + 1.9


func _spawn_traffic(world_root: Node3D, pts: PackedVector3Array) -> void:
	var rev := pts.duplicate()
	rev.reverse()
	var colors := [Color(0.95, 0.8, 0.15), Color(0.95, 0.95, 0.93), Color(0.15, 0.15, 0.16), Color(0.6, 0.62, 0.64), Color(0.5, 0.1, 0.1), Color(0.25, 0.4, 0.62)]
	# Airport Road traffic: saloons, classic Mercedes-style taxis, pickups
	# with sheep in the back heading for the market, white minibuses.
	var models := ["pickup_sheep", "modern", "minibus", "classic", "modern", "pickup_sheep", "classic", "pickup", "modern", "minibus"]
	var lanes := [9.9, 3.3, 9.9, 6.6, 3.3, 9.9, 3.3, 6.6, 9.9, 3.3]
	for i in 10:
		var oncoming := i >= 6
		var c := Car.new()
		c.name = "Traffic_%d" % i
		c.model = models[i]
		c.paint = Color(0.95, 0.95, 0.93) if c.model == "minibus" else colors[(i * 7 + 1) % colors.size()]
		c.max_speed_kmh = randf_range(60.0, 80.0) if c.model in ["pickup_sheep", "minibus"] else randf_range(75.0, 105.0)
		c.lane_offset = lanes[i]
		c.honk_chance_per_min = 1.0
		world_root.add_child(c)
		c.set_route(rev if oncoming else pts)
		c.driving = true
		var t := {"car": c, "oncoming": oncoming}
		traffic.append(t)
		_reposition(t, 120.0 + i * 140.0)


func _reposition(t: Dictionary, ahead: float) -> void:
	var c: Car = t.car
	var target := car.s + ahead
	var stop: float = route_info.corridor_stop
	# Never drop a car into the queue at the light or onto Mohammed.
	if not junction.is_empty() and red_phase not in ["", "done"]:
		var zone_a: float = car.s - 220.0
		var zone_b: float = junction.stop_s + 60.0
		if target > zone_a and target < zone_b:
			target = zone_b + randf_range(20.0, 200.0) if not t.oncoming else zone_a - randf_range(20.0, 200.0)
	var hi := maxf(stop - 50.0, 0.0)
	# Keep clear of any car already in that lane: try spots further out on
	# either side until one is free.
	var picked := clampf(target, 0.0, hi)
	for k in 16:
		var cand := clampf(target + (30.0 * ((k + 1) / 2)) * (1.0 if k % 2 == 1 else -1.0) if k > 0 else target, 0.0, hi)
		if _lane_free(t, cand):
			picked = cand
			break
	target = picked
	c.jump_to(c.total_length() - target if t.oncoming else target)
	c.speed = c.max_speed_kmh / 3.6 * 0.8
	c.driving = true


func _on_event(event_name: String, _line: Dictionary) -> void:
	match event_name:
		"jump_cut_1":
			_cut(0.45, 14.0, "طريق المطار — بعد ربع ساعة\nAirport Road — a quarter of an hour later")
		"jump_cut_2":
			_pin_city()
			var total := car.total_length()
			var stop: float = route_info.corridor_stop
			var target := (stop - 520.0) / total if stop > 0.0 else 0.85
			_cut(target, 11.0, "مدخل عمّان — شوي وبنوصل\nEntering Amman — almost there")
		"honk":
			AudioDirector.play_at("horn", car, 0.0)


## Start loading the city's tiles while we're still on Airport Road, so the
## streets are there when the car arrives instead of popping in.
func _pin_city() -> void:
	var entry: Variant = route_info.get("city_entry")
	if entry is Vector3:
		WorldStreamer.pin_area(entry, 2)
	elif car.route.size() > 0:
		WorldStreamer.pin_area(car.route[car.route.size() - 1], 2)


func _cut(fraction: float, minutes: float, caption: String) -> void:
	if _cut_busy or car == null:
		return
	var target := clampf(fraction, 0.0, 0.98) * car.total_length()
	if target <= car.s:
		return
	_cut_busy = true
	await Locations.fade_out(0.5)
	car.jump_to(target)
	car.speed = 14.0
	WorldClock.advance(minutes)
	if corridor:
		corridor.set_focus(car.s)
	for t in traffic:
		_reposition(t, randf_range(80.0, 400.0))
	await Locations.show_title(caption, 1.4)
	await Locations.fade_in(0.6)
	_cut_busy = false


static func _length(pts: PackedVector3Array) -> float:
	var l := 0.0
	for i in pts.size() - 1:
		l += pts[i].distance_to(pts[i + 1])
	return l


# --- the red light ------------------------------------------------------------------------
# Mohammed stops at the signal before the city. A man selling water from a
# stack of packs on the corner walks up to Sami's window. What Sami does is
# remembered (flags), Mohammed reacts, and sq16 can pick the thread up later.

func _red_light(delta: float) -> void:
	if junction.is_empty() or red_phase == "done":
		return
	var stop_s: float = junction.stop_s
	match red_phase:
		"":
			if car.s > stop_s - 170.0:
				red_phase = "approach"
				_pin_city()
				# Both highway directions go red; the cross road gets green.
				for l: TrafficLight in junction.lights:
					l.cycle_to_red()
				car.stop_at(stop_s)
				_hold_traffic(stop_s)
		"approach":
			_queue_traffic(stop_s)
			if car.is_stopped() and car.s > stop_s - 4.0:
				red_phase = "stopped"
				_seller_approach()
		"stopped", "talk":
			_queue_traffic(stop_s)
			_cross_timer -= delta
			if _cross_timer <= 0.0 and is_instance_valid(corridor):
				_cross_timer = randf_range(5.0, 9.0)
				_cross_car(1.0 if randf() < 0.5 else -1.0)


## Who stops for the red: everyone in our direction still behind the line,
## except cars ahead of Mohammed in his lane (they make the amber). The
## right lane stops one car back so the water seller has room at the window.
## Oncoming traffic stops at its own line. Queues form by car-following.
func _hold_traffic(stop_s: float) -> void:
	_queue_traffic(stop_s)


func _lane_free(t: Dictionary, at: float) -> bool:
	var c: Car = t.car
	for o in traffic:
		if o == t or not is_instance_valid(o.car) or o.oncoming != t.oncoming:
			continue
		if absf(o.car.lane_offset - c.lane_offset) < 1.6:
			var os: float = o.car.s if not o.oncoming else o.car.total_length() - o.car.s
			if absf(os - at) < 25.0:
				return false
	if not t.oncoming and absf(c.lane_offset - 6.6) < 1.6 and absf(car.s - at) < 25.0:
		return false
	if not junction.is_empty() and red_phase not in ["", "done"]:
		if at > car.s - 220.0 and at < junction.stop_s + 60.0:
			return false
	return true


func _lane_line(lane: float, stop_s: float) -> float:
	return stop_s - 7.5 if absf(lane - 9.9) < 1.0 else stop_s


func _queue_traffic(stop_s: float) -> void:
	var onc_line: float = junction.get("oncoming_stop_s", -1.0)
	for t in traffic:
		if not is_instance_valid(t.car):
			continue
		var c: Car = t.car
		if c._stop_s >= 0.0:
			continue
		if t.oncoming:
			if onc_line > 0.0:
				var line := c.total_length() - onc_line
				if c.s < line - 1.0:
					c.stop_at(line)
			continue
		if c.s >= stop_s - 1.0:
			continue
		if absf(c.lane_offset - 6.6) < 1.0 and c.s > car.s:
			continue
		c.stop_at(_lane_line(c.lane_offset, stop_s))


func _cross_car(dir: float) -> void:
	var c := Car.new()
	c.name = "CrossTraffic"
	c.paint = [Color(0.95, 0.78, 0.12), Color(0.94, 0.93, 0.9), Color(0.2, 0.22, 0.26), Color(0.55, 0.12, 0.1)][randi() % 4]
	c.model = ["classic", "modern", "pickup_sheep", "modern", "minibus", "pickup"][randi() % 6]
	c.max_speed_kmh = randf_range(35.0, 55.0)
	c.honk_chance_per_min = 0.5
	_world.add_child(c)
	c.set_route(corridor.cross_route(dir))
	c.speed = c.max_speed_kmh / 3.6
	c.driving = true
	c.arrived.connect(c.queue_free)


func _window_pos() -> Vector3:
	return car.global_transform * Vector3(2.2, 0.0, -0.35)


func _seller_approach() -> void:
	var start: Vector3 = WorldStreamer.to_local(junction.stash) if WorldStreamer.active else junction.stash
	start.y = _deck_height(start)
	seller = NPC.spawn(_world, "vendor", start + Vector3(0, 0.15, 0), 0.0, "", "", "Water seller", "بيّاع ميّ", 41)
	seller.show_name = false
	seller.collision_mask = 1   # walks on the road; never shoved along by a car
	await get_tree().process_frame
	if not is_instance_valid(seller):
		return
	var mb := MeshBuilder.new()
	mb.cylinder("water_bottle", Vector3.ZERO, 0.036, 0.24, 8)
	mb.cylinder("signage_green", Vector3(0, 0.24, 0), 0.016, 0.03, 6)
	var bottle := MeshInstance3D.new()
	bottle.mesh = mb.commit()
	bottle.rotation.x = PI
	seller.rig.hold(bottle)
	seller.rig.set_pose("carry")
	await seller.walk_to(_window_pos(), 1.25)
	if not is_instance_valid(seller):
		return
	seller.face(car.global_position)
	seller.rig.set_pose("offer")
	for k in 2:
		AudioDirector.play_at("knock", seller, -2.0, randf_range(0.95, 1.1))
		await get_tree().create_timer(0.18).timeout
	red_phase = "talk"
	car.look_toward(seller.global_position + Vector3(0, 1.4, 0))
	DialogueManager.play("mq01_redlight")
	await DialogueManager.conversation_ended
	car.look_toward(Vector3.INF)
	_seller_leave()
	await get_tree().create_timer(1.6).timeout
	for l: TrafficLight in junction.lights:
		l.set_state("green")
	await get_tree().create_timer(0.6).timeout
	car.release_stop()
	for t in traffic:
		if is_instance_valid(t.car):
			t.car.release_stop()
	red_phase = "done"
	GameState.set_flag("mq01_redlight_done")


## Road/terrain height under a local point (layer 1), searching ±6 m.
func _deck_height(local: Vector3) -> float:
	var space := _world.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(local + Vector3(0, 6, 0), local - Vector3(0, 6, 0))
	q.collision_mask = 1
	var hit := space.intersect_ray(q)
	return local.y if hit.is_empty() else hit.position.y


func _seller_leave() -> void:
	if not is_instance_valid(seller):
		return
	seller.rig.set_pose("carry")
	var back: Vector3 = WorldStreamer.to_local(junction.stash) if WorldStreamer.active else junction.stash
	await seller.walk_to(back + junction.right * 0.2, 1.1)
	if is_instance_valid(seller):
		seller.face(seller.global_position - junction.right)
		seller.rig.set_pose("stand")
