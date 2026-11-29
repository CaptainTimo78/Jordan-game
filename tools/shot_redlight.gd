extends SceneTree
## Screenshot of the red-light scene: starts chapter 1 at the drive, fast-
## forwards to the water seller at the window, waits for the passenger's head
## to turn, saves tests/output/redlight.png. (Untyped: compiles before autoloads.)
##   xvfb-run -a godot --path . --resolution 1280x720 --script res://tools/shot_redlight.gd -- --stage=drive

var _t_talk := -1.0
var _inside_done := false
var _outside: Camera3D
var _t_out := 0.0
var _t := 0.0
var _last := -100.0


func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")


func _process(delta: float) -> bool:
	_t += delta / maxf(Engine.time_scale, 0.01)
	var ds := root.find_child("DriveSequence", true, false)
	if ds == null:
		return _t > 2400.0
	var dm := root.get_node("DialogueManager")
	if _t - _last > 10.0 and ds.car:
		_last = _t
		print("redlight: t=%.0f phase=%s s=%.0f fps=%.1f" % [_t, ds.red_phase, ds.car.s, Engine.get_frames_per_second()])
	if ds.red_phase == "" and ds.car and not ds.junction.is_empty() and ds.car.s < ds.junction.stop_s - 260.0:
		# Skip the 27 km of software-rendered driving: cut to just before the light.
		ds.car.jump_to(ds.junction.stop_s - 220.0)
		ds.car.speed = 14.0
	if ds.red_phase in ["", "approach"]:
		Engine.time_scale = 2.0
	elif ds.red_phase == "stopped":
		Engine.time_scale = 1.0
	elif ds.red_phase == "talk":
		Engine.time_scale = 1.0
		if _t_talk < 0.0:
			_t_talk = _t
		if dm._waiting_advance and _t - _t_talk < 6.0:
			pass   # hold on the seller's lines
		if _t - _t_talk > 3.5 and not _inside_done:
			_inside_done = true
			var img := root.get_texture().get_image()
			img.save_png(ProjectSettings.globalize_path("res://tests/output/redlight.png"))
			print("shot: saved tests/output/redlight.png")
			# Second view from outside: the car, the seller, his corner.
			var car: Node3D = ds.car
			_outside = Camera3D.new()
			car.get_parent().add_child(_outside)
			var right: Vector3 = car.global_basis.x
			_outside.global_position = car.global_position + right * 7.5 + car.global_basis.z * 4.0 + Vector3(0, 2.4, 0)
			_outside.look_at(car.global_position + right * 1.6 + Vector3(0, 1.0, 0), Vector3.UP)
			_outside.current = true
			_t_out = _t
		if _inside_done and _t - _t_out > 1.5:
			var img2 := root.get_texture().get_image()
			img2.save_png(ProjectSettings.globalize_path("res://tests/output/redlight_outside.png"))
			print("shot: saved tests/output/redlight_outside.png")
			return true
	return _t > 2400.0
