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

var route := PackedVector3Array()
var route_speed := PackedFloat32Array()   ## m/s cap per route point (0 = use max)
var cum := PackedFloat32Array()
var s := 0.0
var speed := 0.0
var driving := false
var passenger_cam: Camera3D
var driver: NPC
var door: Interactable
var _body: MeshInstance3D
var _interior: MeshInstance3D

var _look_yaw := 0.0
var _look_pitch := -0.05
var _wobble := randf() * 100.0
var _honk_timer := 0.0

static var _mesh_cache: Dictionary = {}


func _ready() -> void:
	_body = MeshInstance3D.new()
	_body.name = "Body"
	_body.mesh = _body_mesh(paint)
	add_child(_body)
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 1.4, 4.4)
	cs.shape = box
	cs.position.y = 0.8
	sb.add_child(cs)
	add_child(sb)
	passenger_cam = Camera3D.new()
	passenger_cam.position = Vector3(0.42, 1.22, 0.1)
	passenger_cam.fov = 74.0
	passenger_cam.near = 0.05
	add_child(passenger_cam)
	_honk_timer = randf_range(5.0, 20.0)


static func _body_mesh(c: Color) -> ArrayMesh:
	var key := c.to_html()
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var mb := MeshBuilder.new()
	mb.color = c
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
		KitMeshFactory.car_interior(mb)
		_interior = MeshInstance3D.new()
		_interior.name = "Interior"
		_interior.mesh = mb.commit()
		add_child(_interior)
	if _interior:
		_interior.visible = on
	_body.visible = not on


func set_route(points: PackedVector3Array, speeds := PackedFloat32Array(), start_s := 0.0) -> void:
	route = points
	route_speed = speeds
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
	return cap


func jump_to(dist: float) -> void:
	s = clampf(dist, 0.0, total_length())
	speed = minf(speed, _speed_cap(s))
	_place()


func _process(delta: float) -> void:
	if passenger_cam.current:
		var look := InputRouter.consume_look()
		_look_yaw = clampf(_look_yaw - look.x, -2.0, 2.0)
		_look_pitch = clampf(_look_pitch - look.y, -0.9, 0.6)
		passenger_cam.rotation = Vector3(_look_pitch, _look_yaw, 0)
	if not driving or route.size() < 2:
		return
	var cap := _speed_cap(s)
	if speed < cap:
		speed = minf(speed + 2.6 * delta, cap)
	else:
		speed = maxf(speed - 5.5 * delta, cap)
	s += speed * delta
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


func _place() -> void:
	if route.size() < 2:
		return
	var p := point_at(s)
	var ahead := point_at(s + 4.0)
	var fwd := ahead - p
	if fwd.length() < 0.01:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var lateral := lane_offset + sin(_wobble * 0.37) * 0.25
	var local := WorldStreamer.to_local(p) if WorldStreamer.active else p
	position = local + right * lateral
	var b := Basis.looking_at(fwd, Vector3.UP)
	basis = b
