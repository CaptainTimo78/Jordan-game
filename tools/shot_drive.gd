extends SceneTree
## Chase-camera screenshot at a point on the opening drive, counted back from
## where Airport Road meets the city:
##   xvfb-run -a godot --path . --resolution 1280x720 --script res://tools/shot_drive.gd -- --stage=drive --back=150 --out=tests/output/drive_end.png
## (Untyped: compiles before autoloads.)

var args: Dictionary = {}
var _t := 0.0
var _jumped := false
var _t_jump := 0.0
var _cam: Camera3D


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1]
	change_scene_to_file("res://scenes/main.tscn")


func _process(delta: float) -> bool:
	_t += delta
	var ds := root.find_child("DriveSequence", true, false)
	if ds == null or ds.car == null:
		return _t > 600.0
	var car: Node3D = ds.car
	var dm := root.get_node("DialogueManager")
	if dm._waiting_choice:
		dm.choose(0)
	if not _jumped and _t > 2.0:
		_jumped = true
		ds.junction = {}   # no red light for this shot
		var end_s: float = ds.route_info.get("corridor_end", car.total_length())
		car.jump_to(float(args.at) if args.has("at") else end_s - float(args.get("back", "150")))
		car.speed = 8.0
		ds._pin_city()
		_t_jump = _t
		_cam = Camera3D.new()
		_cam.fov = 62.0
		car.get_parent().add_child(_cam)
	if _jumped and is_instance_valid(_cam):
		var back: Vector3 = car.global_basis.z
		var hi := float(args.get("height", "5.5"))
		var side_off: Vector3 = car.global_basis.x * float(args.get("side", "0"))
		_cam.global_position = car.global_position + back * float(args.get("behind", "11")) + Vector3(0, hi, 0) + side_off
		_cam.look_at(car.global_position - back * 20.0 + Vector3(0, 1.0, 0) + side_off * 1.5, Vector3.UP)
		if args.get("look", "") == "sheep":
			# Frame the nearest flock from the roadside.
			var best: Node3D = null
			for n in root.find_children("*sheep*", "Node3D", true, false):
				if best == null or n.global_position.distance_to(car.global_position) < best.global_position.distance_to(car.global_position):
					best = n
			var rig: Node3D = null
			for n in root.find_children("*", "HumanRig", true, false):
				if n.get_parent() and str(n.get_parent().name).begins_with("CorridorChunk"):
					if rig == null or n.global_position.distance_to(car.global_position) < rig.global_position.distance_to(car.global_position):
						rig = n
			if rig:
				var to_road := (car.global_position - rig.global_position)
				to_road.y = 0
				_cam.global_position = rig.global_position + to_road.normalized() * 14.0 + Vector3(0, 3.0, 0)
				_cam.look_at(rig.global_position + Vector3(0, 0.8, 0) - to_road.normalized() * 8.0, Vector3.UP)
		_cam.current = true
		if args.has("no-ui") or true:
			for n in root.find_children("*", "CanvasLayer", true, false):
				if n.get_class() == "CanvasLayer" and n.layer < 50 and n.layer > 0:
					n.visible = false
		if _t - _t_jump > float(args.get("wait", "6")):
			var img := root.get_texture().get_image()
			var out: String = args.get("out", "tests/output/drive_shot.png")
			img.save_png(ProjectSettings.globalize_path("res://" + out))
			print("shot: saved ", out)
			return true
	return _t > 900.0
