class_name FlyCamera
extends Camera3D
## Free-fly debug camera: WASD + mouse (click to capture), Q/E down/up, Shift fast.

@export var speed := 12.0


func _ready() -> void:
	add_to_group("capture_camera")
	InputRouter.set_gameplay_capture(true)


func _process(delta: float) -> void:
	var look := InputRouter.consume_look()
	rotation.y -= look.x
	rotation.x = clampf(rotation.x - look.y, -1.45, 1.45)
	var mv := InputRouter.move_vector()
	var up := 0.0
	if Input.is_key_pressed(KEY_E):
		up += 1.0
	if Input.is_key_pressed(KEY_Q):
		up -= 1.0
	var dir := (global_basis * Vector3(mv.x, 0, mv.y)) + Vector3.UP * up
	var s := speed * (4.0 if Input.is_action_pressed("run") else 1.0)
	global_position += dir * s * delta
