class_name Car
extends Node3D
## A car that drives along a route given in GLOBAL coordinates (so it is immune
## to floating-origin shifts), with a passenger seat free-look camera.
##
## Driving "style" is deliberately Amman: it brakes late, drifts within the
## lane, closes gaps, and honks — at taxis, at friends, at nothing.

signal arrived
signal progress(distance: float, total: float)

@export var paint := Color(0.95, 0.95, 0.93)
@export var max_speed_kmh := 80.0
@export var honk_chance_per_min := 2.0
@export var lane_offset := 0.0
## "modern" (generic saloon), "classic" (boxy 1980s saloon with chrome),
## "pickup", "pickup_sheep" (with three passengers in the back), "minibus".
@export var model := "modern"
## Bumper-to-bumper length; queues keep (own + leader) / 2 + a gap.
var length := 4.5
var lead_gap := FOLLOW_GAP

var route := PackedVector3Array()
var route_speed := PackedFloat32Array()   ## m/s cap per route point (0 = use max)
var route_lane := PackedFloat32Array()    ## lateral offset from the road centre per route point (right = +)
var cum := PackedFloat32Array()
var s := 0.0
var speed := 0.0
var driving := false
var passenger_cam: Camera3D
var driver: NPC
var door: Interactable
var _body: MeshInstance3D
var _interior: MeshInstance3D

var _stop_s := -1.0
## Route distance of the vehicle ahead in this lane (INF = clear road). Set
## every frame by whoever runs the traffic (DriveSequence); cars keep
## FOLLOW_GAP centre-to-centre behind it and never drive through it.
var lead_s := INF
const FOLLOW_GAP := 6.4
var _ground_y := INF
var _pitch := 0.0
var _look_yaw := 0.0
var _look_pitch := -0.05
var _look_target := Vector3.INF   ## global point the passenger camera eases toward (INF = free look)
var _wobble := randf() * 100.0
var _honk_timer := 0.0

static var _mesh_cache: Dictionary = {}


func _ready() -> void:
	_body = MeshInstance3D.new()
	_body.name = "Body"
	_body.mesh = _body_mesh(paint, model)
	add_child(_body)
	var sb := StaticBody3D.new()
	# Vehicles live on layer 3 so ground raycasts (layer 1) never hit them,
	# while the player (mask 1 + 4) still bumps into them.
	sb.collision_layer = 4
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	length = {"pickup": 5.2, "pickup_sheep": 5.2, "minibus": 6.9, "classic": 4.7}.get(model, 4.4)
	var tall: float = {"pickup": 1.8, "pickup_sheep": 1.8, "minibus": 2.5}.get(model, 1.4)
	box.size = Vector3(2.0 if model == "minibus" else 1.8, tall, length)
	cs.shape = box
	cs.position.y = tall * 0.55
	sb.add_child(cs)
	add_child(sb)
	passenger_cam = Camera3D.new()
	passenger_cam.position = Vector3(0.42, 1.22, 0.1)
	passenger_cam.fov = 74.0
	passenger_cam.near = 0.05
	add_child(passenger_cam)
	_honk_timer = randf_range(5.0, 20.0)


static func _body_mesh(c: Color, kind: String) -> ArrayMesh:
	var key := c.to_html() + kind
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var mb := MeshBuilder.new()
	mb.color = c
	match kind:
		"classic":
			KitMeshFactory.classic_body(mb)
		"pickup":
			KitMeshFactory.pickup_body(mb, false)
		"pickup_sheep":
			KitMeshFactory.pickup_body(mb, true)
		"minibus":
			KitMeshFactory.minibus_body(mb)
		_:
			KitMeshFactory.car_body(mb)
	var m := mb.commit()
	_mesh_cache[key] = m
	return m


## Seats an NPC (e.g. Mohammed) behind the wheel. Jordan drives on the right,
## so the driver sits on the left (-X).
func seat_driver(look: String, char_id := "") -> NPC:
	driver = NPC.new()
	driver.look = look
	driver.character_id = char_id
	driver.seated = true
	driver.show_name = false
	driver.position = Vector3(-0.42, 0.25, 0.15)
	add_child(driver)
	return driver


func add_door(prompt := "Get in", prompt_ar := "اركب") -> Interactable:
	door = Interactable.attach(self, "car_door", prompt, prompt_ar, 2.6)
	door.position = Vector3(1.1, 0.9, 0.0)
	return door


func make_passenger_camera_current() -> void:
	passenger_cam.current = true
	_look_yaw = 0.0
	_look_pitch = -0.05
	set_interior_view(true)


## Inside the car we hide the closed greybox body (its tinted glass would block
## the view) and show an open interior shell instead.
func set_interior_view(on: bool) -> void:
	if on and _interior == null:
		var mb := MeshBuilder.new()
		mb.color = paint
		if model == "classic":
			KitMeshFactory.classic_interior(mb)
		else:
			KitMeshFactory.car_interior(mb)
		_interior = MeshInstance3D.new()
		_interior.name = "Interior"
		_interior.mesh = mb.commit()
		add_child(_interior)
	if _interior:
		_interior.visible = on
	_body.visible = not on


func set_route(points: PackedVector3Array, speeds := PackedFloat32Array(), start_s := 0.0, lanes := PackedFloat32Array()) -> void:
	route = points
	route_speed = speeds
	route_lane = lanes
	_ground_y = INF
	cum = PackedFloat32Array()
	cum.resize(points.size())
	var acc := 0.0
	for i in points.size():
		if i > 0:
			acc += points[i].distance_to(points[i - 1])
		cum[i] = acc
	s = start_s
	_place()


func total_length() -> float:
	return cum[cum.size() - 1] if cum.size() > 0 else 0.0


func _index_at(dist: float) -> int:
	var lo := 0
	var hi := cum.size() - 1
	while lo < hi - 1:
		var mid := (lo + hi) / 2
		if cum[mid] <= dist:
			lo = mid
		else:
			hi = mid
	return lo


func point_at(dist: float) -> Vector3:
	if route.size() < 2:
		return Vector3.ZERO
	dist = clampf(dist, 0.0, total_length())
	var i := _index_at(dist)
	var seg := cum[i + 1] - cum[i] if i + 1 < cum.size() else 1.0
	var t := (dist - cum[i]) / maxf(seg, 1e-4)
	return route[i].lerp(route[mini(i + 1, route.size() - 1)], clampf(t, 0.0, 1.0))


func _speed_cap(dist: float) -> float:
	var cap := max_speed_kmh / 3.6
	if route_speed.size() == route.size() and route.size() > 0:
		var v := route_speed[_index_at(dist)]
		if v > 0.0:
			cap = minf(cap, v)
	# Slow for bends: look at heading change over the next 30 m.
	var a := point_at(dist)
	var b := point_at(dist + 12.0)
	var c := point_at(dist + 30.0)
	var d1 := Vector2(b.x - a.x, b.z - a.z).normalized()
	var d2 := Vector2(c.x - b.x, c.z - b.z).normalized()
	var turn := acos(clampf(d1.dot(d2), -1.0, 1.0))
	if turn > 0.05:
		cap = minf(cap, maxf(4.0, 9.0 / turn))
	# Stopping for a red light: brake smoothly to the stop line.
	if _stop_s >= 0.0 and dist <= _stop_s:
		var left := _stop_s - dist
		cap = minf(cap, 0.0 if left < 0.4 else sqrt(2.0 * 3.2 * left))
	# Queue behind the car in front.
	if lead_s < INF:
		var room := lead_s - lead_gap - dist
		cap = minf(cap, 0.0 if room < 0.4 else sqrt(2.0 * 4.0 * room))
	return cap


## Brake to a halt at route distance `at` (e.g. a stop line) until released.
func stop_at(at: float) -> void:
	_stop_s = at


func release_stop() -> void:
	_stop_s = -1.0


## Turn the passenger's head toward a point (a person at the window); call
## with Vector3.INF to hand the view back to the player.
func look_toward(global_point: Vector3) -> void:
	_look_target = global_point


func is_stopped() -> bool:
	return speed < 0.05


func jump_to(dist: float) -> void:
	s = clampf(dist, 0.0, total_length())
	speed = minf(speed, _speed_cap(s))
	_ground_y = INF
	_place()


func _process(delta: float) -> void:
	if passenger_cam.current:
		var look := InputRouter.consume_look()
		_look_yaw = clampf(_look_yaw - look.x, -2.0, 2.0)
		_look_pitch = clampf(_look_pitch - look.y, -0.9, 0.6)
		if _look_target != Vector3.INF:
			var d := global_transform.affine_inverse() * _look_target - passenger_cam.position
			_look_yaw = lerp_angle(_look_yaw, clampf(atan2(-d.x, -d.z), -2.0, 2.0), minf(1.0, 3.0 * delta))
			_look_pitch = lerpf(_look_pitch, clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.6, 0.4), minf(1.0, 3.0 * delta))
		passenger_cam.rotation = Vector3(_look_pitch, _look_yaw, 0)
	if not driving or route.size() < 2:
		return
	var cap := _speed_cap(s)
	if speed < cap:
		speed = minf(speed + 2.6 * delta, cap)
	else:
		speed = maxf(speed - 5.5 * delta, cap)
	var next_s := s + speed * delta
	if _stop_s >= 0.0 and s <= _stop_s and next_s > _stop_s:
		# Never roll through a red light, however long the frame was.
		next_s = _stop_s
		speed = 0.0
	if lead_s < INF and next_s > lead_s - lead_gap:
		# ...or through the car in front.
		next_s = maxf(s, lead_s - lead_gap)
		speed = 0.0
	s = next_s
	_wobble += delta
	_place()
	progress.emit(s, total_length())
	_honk_timer -= delta
	if _honk_timer <= 0.0:
		_honk_timer = randf_range(30.0, 90.0) / maxf(honk_chance_per_min, 0.1)
		AudioDirector.play_at("horn_short" if randf() < 0.6 else "horn", self, -4.0, randf_range(0.92, 1.08))
	if s >= total_length() - 0.3:
		driving = false
		speed = 0.0
		arrived.emit()


func _lane_at(dist: float) -> float:
	if route_lane.size() != route.size() or route.size() < 2:
		return 0.0
	var i := _index_at(dist)
	var j := mini(i + 1, route.size() - 1)
	var t := clampf((dist - cum[i]) / maxf(cum[j] - cum[i], 1e-4), 0.0, 1.0)
	return lerpf(route_lane[i], route_lane[j], t)


func _place() -> void:
	if route.size() < 2:
		return
	var p := point_at(s)
	var ahead := point_at(s + 4.0)
	var fwd := ahead - p
	fwd.y = 0.0
	if fwd.length() < 0.01:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var lateral := _lane_at(s) + lane_offset + sin(_wobble * 0.37) * 0.22
	var local := (WorldStreamer.to_local(p) if WorldStreamer.active else p) + right * lateral
	# Sit on whatever is really there (road deck, terrain) so the car never
	# sinks into a hill or floats over a dip, and pitch with the slope.
	var front := _ground_at(local + fwd * 1.5, p.y - (WorldStreamer.origin.y if WorldStreamer.active else 0.0))
	var back := _ground_at(local - fwd * 1.5, p.y - (WorldStreamer.origin.y if WorldStreamer.active else 0.0))
	var target_y := local.y
	if front < INF and back < INF:
		target_y = (front + back) * 0.5
		_pitch = lerpf(_pitch, atan2(front - back, 3.0), 0.25)
	_ground_y = target_y if _ground_y == INF else lerpf(_ground_y, target_y, 0.35)
	position = Vector3(local.x, _ground_y, local.z)
	basis = Basis.looking_at(fwd, Vector3.UP) * Basis(Vector3.RIGHT, _pitch)


## Height of the world surface under `at` (layer 1 only), INF if nothing near
## the expected road height.
func _ground_at(at: Vector3, expected_y: float) -> float:
	if not is_inside_tree():
		return INF
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(at.x, expected_y + 8.0, at.z), Vector3(at.x, expected_y - 6.0, at.z))
	q.collision_mask = 1
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return INF
	return hit.position.y
