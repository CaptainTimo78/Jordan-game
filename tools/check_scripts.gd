extends SceneTree
## Loads every GDScript and shader in the project so parse errors show up in CI
## or on the command line:
##   godot --headless --path . --script res://tools/check_scripts.gd

var _failed := 0


func _initialize() -> void:
	_scan("res://")
	print("check_scripts: %d failure(s)" % _failed)
	quit(1 if _failed > 0 else 0)


func _scan(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		if sub.begins_with("."):
			continue
		_scan(dir_path.path_join(sub))
	for f in dir.get_files():
		var p := dir_path.path_join(f)
		if f.ends_with(".gd") and not p.ends_with("tools/check_scripts.gd"):
			var s: Script = load(p)
			if s == null or not s.can_instantiate() and not _is_static_only(s):
				print("FAIL ", p)
				_failed += 1
		elif f.ends_with(".gdshader"):
			var sh: Shader = load(p)
			if sh == null:
				print("FAIL ", p)
				_failed += 1


func _is_static_only(s: Script) -> bool:
	return s is GDScript and (s as GDScript).get_instance_base_type() != &""
