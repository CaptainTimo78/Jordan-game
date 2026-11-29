extends SceneTree
## Gameplay screenshot: boots the real game (main.tscn) at a location, puts
## the player somewhere, frames the camera, waits, saves a PNG.
## (Untyped: --script files compile before autoloads exist.)
##
##   xvfb-run -a godot --path . --resolution 1280x720 --script res://tools/shot.gd -- \
##       --location=airport --pos=0,0.2,150 --yaw=180 --pitch=-8 --out=tests/output/airport.png \
##       [--time=18:30] [--frames=150] [--fp] [--mode=nostalgic]

var args: Dictionary = {}
var frames := 0
var _placed := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1]
		elif a.begins_with("--"):
			args[a.substr(2)] = true
	change_scene_to_file("res://scenes/main.tscn")


func _process(_delta: float) -> bool:
	frames += 1
	var loc := root.get_node("Locations")
	if not _placed and frames > 20 and not loc.busy:
		var p := get_first_node_in_group("player")
		if p and args.has("pos"):
			_placed = true
			var c: PackedStringArray = str(args.pos).split(",")
			p.teleport(Vector3(float(c[0]), float(c[1]), float(c[2])), deg_to_rad(float(args.get("yaw", "0"))))
			p._pitch = deg_to_rad(float(args.get("pitch", "-8")))
			if args.has("fp"):
				p.first_person = true
			p._apply_camera()
			if args.get("mode", "") == "nostalgic":
				root.get_node("RenderMode").set_mode(1, true)
		elif p:
			_placed = true
			p.teleport(p.global_position + Vector3(0, 0.2, 0), deg_to_rad(float(args.get("yaw", "0"))) if args.has("yaw") else p.rotation.y)
			p._pitch = deg_to_rad(float(args.get("pitch", "-8")))
			p._apply_camera()
	if frames >= int(args.get("frames", "150")):
		var out: String = args.get("out", "tests/output/shot.png")
		var img := root.get_texture().get_image()
		img.save_png(ProjectSettings.globalize_path("res://").path_join(out))
		print("shot: saved ", out)
		quit()
	return false
