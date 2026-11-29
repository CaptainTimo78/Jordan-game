class_name PathWalker
extends Node3D
## A background person who walks a fixed path of local points: travellers
## pushing trolleys out of customs, a cleaner sweeping the baggage hall,
## porters. No AI, no navmesh — it just reads as a busy place.
##
## mode: "loop" (back to the first point), "pingpong", or "respawn" (vanish at
## the end, wait `respawn_delay`, then start again with a fresh look).

@export var outfit := "casual_m"
@export var seed_value := 0
@export var speed := 1.25
@export var mode := "respawn"
@export var respawn_delay := 6.0
@export var trolley := false
@export var cart := false
@export var pause_chance := 0.0    ## chance per waypoint to stop for a few seconds
var path := PackedVector3Array()
var outfits: Array = []            ## if set, "respawn" picks a new outfit from here each time

var rig: HumanRig
var _i := 0
var _dir := 1
var _wait := 0.0
var _rng := RandomNumberGenerator.new()
var _prop: Node3D
var _body: StaticBody3D

static var _trolley_mesh: ArrayMesh
static var _cart_mesh: ArrayMesh


func _ready() -> void:
	_rng.seed = seed_value
	_dress()
	if path.size() > 0:
		position = path[0]
	var body := StaticBody3D.new()
	_body = body
	body.collision_layer = 4
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.24
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	body.add_child(cs)
	add_child(body)


func _dress() -> void:
	if is_instance_valid(rig):
		rig.queue_free()
	if not outfits.is_empty():
		outfit = outfits[_rng.randi() % outfits.size()]
	rig = HumanRig.make(outfit, _rng.randi() % 10000)
	add_child(rig)
	if is_instance_valid(_prop):
		_prop.queue_free()
	if trolley or cart:
		_prop = MeshInstance3D.new()
		(_prop as MeshInstance3D).mesh = _trolley() if trolley else _cleaning_cart()
		_prop.position = Vector3(0, 0, -0.75)
		add_child(_prop)
		rig.set_pose("carry")


static func _trolley() -> ArrayMesh:
	if _trolley_mesh:
		return _trolley_mesh
	var mb := MeshBuilder.new()
	mb.box("aluminium", Vector3(0, 0.32, 0), Vector3(0.6, 0.04, 0.95))
	mb.box("aluminium", Vector3(0, 0.75, 0.46), Vector3(0.6, 0.05, 0.05))
	for x: float in [-0.28, 0.28]:
		mb.box("aluminium", Vector3(x, 0.55, 0.44), Vector3(0.04, 0.5, 0.04))
		for z: float in [-0.4, 0.4]:
			mb.cylinder("tyre", Vector3(x, 0.07, z), 0.07, 0.05, 6, Vector3.RIGHT)
	mb.color = Color(0.16, 0.18, 0.22)
	mb.box("car_paint", Vector3(0, 0.58, -0.05), Vector3(0.5, 0.48, 0.7))
	mb.color = Color(0.55, 0.28, 0.18)
	mb.box("car_paint", Vector3(0, 0.92, -0.05), Vector3(0.42, 0.2, 0.55))
	mb.color = Color(0.2, 0.32, 0.55)
	mb.box("car_paint", Vector3(0.05, 1.08, -0.1), Vector3(0.32, 0.14, 0.38))
	mb.color = Color.WHITE
	_trolley_mesh = mb.commit()
	return _trolley_mesh


static func _cleaning_cart() -> ArrayMesh:
	if _cart_mesh:
		return _cart_mesh
	var mb := MeshBuilder.new()
	mb.color = Color(0.85, 0.7, 0.15)
	mb.box("paint", Vector3(0, 0.45, 0), Vector3(0.5, 0.7, 0.7))
	mb.color = Color(0.2, 0.35, 0.7)
	mb.cylinder("paint", Vector3(0, 0.8, -0.1), 0.18, 0.3, 8)
	mb.color = Color.WHITE
	mb.cylinder("wood", Vector3(0.18, 0.8, 0.2), 0.02, 0.9, 5)
	mb.box("metal_dark", Vector3(0, 0.9, 0.36), Vector3(0.5, 0.04, 0.04))
	_cart_mesh = mb.commit()
	return _cart_mesh


## Hidden for `t` seconds, then appears at the start of the path.
func delay_start(t: float) -> void:
	visible = false
	if _body:
		_body.collision_layer = 0
	_wait = t


func _process(delta: float) -> void:
	if path.size() < 2:
		rig.set_speed(0.0)
		return
	if _wait > 0.0:
		_wait -= delta
		rig.set_speed(0.0)
		if _wait <= 0.0 and not visible:
			visible = true
			_body.collision_layer = 4
			_i = 0
			_dir = 1
			position = path[0]
		return
	var target := path[_i]
	var to := target - position
	to.y = 0.0
	var step := speed * delta
	if to.length() <= step:
		position = Vector3(target.x, target.y, target.z)
		_advance()
		return
	var dir := to.normalized()
	position += dir * step
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), minf(1.0, 7.0 * delta))
	rig.set_speed(speed)


func _advance() -> void:
	if pause_chance > 0.0 and _rng.randf() < pause_chance:
		_wait = _rng.randf_range(1.5, 5.0)
	match mode:
		"pingpong":
			if _i + _dir >= path.size() or _i + _dir < 0:
				_dir = -_dir
			_i += _dir
		"loop":
			_i = (_i + 1) % path.size()
		_:
			if _i + 1 >= path.size():
				visible = false
				_body.collision_layer = 0
				_wait = respawn_delay * _rng.randf_range(0.6, 1.4)
				if not outfits.is_empty():
					_dress()
				return
			_i += 1
