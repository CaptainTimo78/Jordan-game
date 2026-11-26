extends SceneTree
## Renders a scene for N frames and saves a screenshot. Needs a real renderer
## (on a headless Linux box: xvfb-run + Mesa lavapipe works).
##
##   xvfb-run -a godot --path . --resolution 1280x720 --script res://tools/capture.gd -- \
##       --scene=res://scenes/test/render_mode_test.tscn --out=tests/output/modern.png \
##       --mode=modern --frames=40 [--cam=x,y,z,yaw_deg,pitch_deg] [--minute=1135] [--call=method]
##       [--toggle_at=frame]  (start a render-mode toggle at that frame, to capture the CRT transition)

var args: Dictionary = {}
var frames := 0
var target_frames := 40
var _setup_done := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1]
	target_frames = int(args.get("frames", "40"))
	var scene: String = args.get("scene", "res://scenes/test/render_mode_test.tscn")
	change_scene_to_file(scene)


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 3 and not _setup_done:
		_setup_done = true
		_setup()
	if args.has("toggle_at") and frames == int(args.toggle_at):
		if args.has("transition"):
			root.get_node("RenderMode").transition_time = float(args.transition)
		root.get_node("RenderMode").toggle()
	if frames >= target_frames:
		var out: String = args.get("out", "tests/output/capture.png")
		var out_dir := ProjectSettings.globalize_path("res://").path_join(out.get_base_dir())
		DirAccess.make_dir_recursive_absolute(out_dir)
		if not FileAccess.file_exists(out_dir.path_join(".gdignore")):
			FileAccess.open(out_dir.path_join(".gdignore"), FileAccess.WRITE)
		var img := root.get_texture().get_image()
		var err := img.save_png(ProjectSettings.globalize_path("res://").path_join(out))
		print("capture: saved %s (%dx%d) err=%d" % [out, img.get_width(), img.get_height(), err])
		quit()
	return false


func _setup() -> void:
	if args.has("reach"):
		root.get_node("GameState").set_var("memory_reach", float(args.reach))
	var mode := 1 if args.get("mode", "modern") == "nostalgic" else 0
	root.get_node("RenderMode").set_mode(mode, true)
	if args.has("minute"):
		for n in root.find_children("*", "SkyController", true, false):
			n.fixed_minute = float(args.minute)
	if args.has("cam"):
		var c: PackedStringArray = args.cam.split(",")
		var cams := get_nodes_in_group("capture_camera")
		if not cams.is_empty():
			var cam: Node3D = cams[0]
			cam.set_process(false)
			cam.global_position = Vector3(float(c[0]), float(c[1]), float(c[2]))
			cam.rotation = Vector3(deg_to_rad(float(c[4])), deg_to_rad(float(c[3])), 0)
	if args.has("call"):
		var scene_root := current_scene
		if scene_root and scene_root.has_method(args.call):
			scene_root.call(args.call)
	root.get_node("RenderMode")._apply()
