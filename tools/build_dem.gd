extends SceneTree
## godot --headless --path . --script res://tools/build_dem.gd [-- --spacing=30]


func _initialize() -> void:
	var spacing := 30.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--spacing="):
			spacing = float(a.substr(10))
	var g := DemBuild.build_default(spacing)
	quit(0 if g else 1)
