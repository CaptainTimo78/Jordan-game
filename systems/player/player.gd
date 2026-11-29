class_name Player
extends CharacterBody3D
## Third-person on-foot controller (V toggles first person). Mouse look is
## polled from InputRouter so it works inside the low-res SubViewport.
## Scans Interactables, shows their prompt, uses them with E.

@export var walk_speed := 2.0
@export var run_speed := 5.4
@export var jump_velocity := 3.6

var controls_enabled := true
var in_vehicle: Node3D = null
var first_person := false
var pivot: Node3D
var arm: SpringArm3D
var cam: Camera3D
var body_mesh: Node3D
var rig: HumanRig
var _outfit_worn := ""

var _yaw := 0.0
var _pitch := -0.12
var _focus: Interactable
var _gravity := 9.8


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1 | 4
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(50)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	add_child(cs)
	_dress()
	pivot = Node3D.new()
	pivot.position.y = 1.55
	add_child(pivot)
	arm = SpringArm3D.new()
	arm.spring_length = 3.2
	arm.collision_mask = 1
	arm.margin = 0.2
	arm.position = Vector3(0.45, 0.1, 0)
	pivot.add_child(arm)
	cam = Camera3D.new()
	cam.fov = 72.0
	cam.near = 0.08
	arm.add_child(cam)
	cam.current = true
	InputRouter.set_gameplay_capture(true)


## Builds the player's body from the current wardrobe choice
## (traditional = white dishdasha, red shmagh and black agal).
func _dress() -> void:
	_outfit_worn = GameState.outfit
	if is_instance_valid(rig):
		rig.queue_free()
	rig = HumanRig.make(HumanRig.outfit_for(GameState.outfit, 3), 3)
	rig.name = "Body"
	add_child(rig)
	body_mesh = rig


func can_control() -> bool:
	return controls_enabled and in_vehicle == null and not InputRouter.is_blocked() \
		and not DialogueManager.is_in_conversation() and not Locations.busy


func teleport(pos: Vector3, yaw: float) -> void:
	global_position = pos
	_yaw = yaw
	rotation.y = yaw
	velocity = Vector3.ZERO
	_apply_camera()


func make_camera_current() -> void:
	cam.current = true


func _physics_process(delta: float) -> void:
	if in_vehicle:
		return
	if not is_on_floor():
		velocity.y -= _gravity * delta
	var input := InputRouter.move_vector() if can_control() else Vector2.ZERO
	var basis_yaw := Basis(Vector3.UP, _yaw)
	var dir := basis_yaw * Vector3(input.x, 0, input.y)
	var speed := run_speed if Input.is_action_pressed("run") else walk_speed
	velocity.x = move_toward(velocity.x, dir.x * speed, 20.0 * delta)
	velocity.z = move_toward(velocity.z, dir.z * speed, 20.0 * delta)
	if can_control() and is_on_floor() and Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity
	move_and_slide()
	if dir.length() > 0.1 and not first_person:
		var target := atan2(-dir.x, -dir.z)
		rotation.y = lerp_angle(rotation.y, target, minf(1.0, 10.0 * delta))
	elif first_person:
		rotation.y = _yaw
	# Safety net if streaming ever drops us through the world.
	if global_position.y < -1000.0:
		velocity = Vector3.ZERO


func _process(_delta: float) -> void:
	if GameState.outfit != _outfit_worn:
		_dress()
	if rig:
		rig.set_speed(Vector2(velocity.x, velocity.z).length())
	if in_vehicle:
		_set_focus(null)
		return
	if can_control():
		var look := InputRouter.consume_look()
		_yaw -= look.x
		_pitch = clampf(_pitch - look.y, -1.3, 0.9)
		if Input.is_action_just_pressed("camera_toggle"):
			first_person = not first_person
	else:
		InputRouter.consume_look()
	_apply_camera()
	_scan_interactables()
	if _focus and can_control() and Input.is_action_just_pressed("interact"):
		var f := _focus
		_set_focus(null)
		f.interact(self)


func _apply_camera() -> void:
	if pivot == null:
		return
	pivot.global_rotation = Vector3(_pitch, _yaw, 0)
	arm.spring_length = 0.0 if first_person else 3.2
	arm.position = Vector3.ZERO if first_person else Vector3(0.45, 0.1, 0)
	pivot.position.y = 1.62 if first_person else 1.55
	body_mesh.visible = not first_person


func _scan_interactables() -> void:
	var best: Interactable = null
	var best_d := INF
	if can_control():
		var fwd := -cam.global_basis.z
		fwd.y = 0
		fwd = fwd.normalized()
		for n in get_tree().get_nodes_in_group("interactable"):
			var it := n as Interactable
			if it == null or not it.can_interact():
				continue
			var to := it.global_position - global_position
			var d := Vector2(to.x, to.z).length()
			if d > it.radius or absf(to.y) > 3.0:
				continue
			var facing := Vector3(to.x, 0, to.z).normalized().dot(fwd)
			if d > 1.0 and facing < 0.2:
				continue
			if d < best_d:
				best_d = d
				best = it
	_set_focus(best)


func _set_focus(it: Interactable) -> void:
	if it == _focus:
		return
	_focus = it
	EventBus.interaction_prompt.emit(it.prompt_text() if it else "")


func enter_vehicle(v: Node3D) -> void:
	in_vehicle = v
	visible = false
	collision_layer = 0
	velocity = Vector3.ZERO


func exit_vehicle(pos: Vector3, yaw: float) -> void:
	in_vehicle = null
	visible = true
	collision_layer = 2
	teleport(pos, yaw)
	cam.current = true
