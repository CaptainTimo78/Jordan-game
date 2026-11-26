extends SceneTree
## Headless unit tests. Each tests/unit/test_*.gd has test_* methods that use
## the assert helpers in tests/unit/test_base.gd.
##
##   godot --headless --path . --script res://tests/run_tests.gd
##
## Tests are loaded at runtime (not preloaded) so game classes compile after
## the autoloads exist.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var dir := DirAccess.open("res://tests/unit")
	var files := Array(dir.get_files()).filter(func(f): return f.begins_with("test_") and f.ends_with(".gd") and f != "test_base.gd")
	files.sort()
	var passed := 0
	var failed := 0
	for f in files:
		var script: GDScript = load("res://tests/unit/" + f)
		if script == null or not script.can_instantiate():
			failed += 1
			print("  FAIL  %s (does not compile)" % f)
			continue
		var inst: Object = script.new()
		inst.set("tree", self)
		for m in script.get_script_method_list():
			var name: String = m.name
			if not name.begins_with("test_"):
				continue
			inst.set("failures", [])
			var r: Variant = inst.call(name)
			if r is Object and r.has_signal("completed"):
				await r.completed
			var fails: Array = inst.get("failures")
			if fails.is_empty():
				passed += 1
				print("  ok    %s::%s" % [f.get_basename(), name])
			else:
				failed += 1
				print("  FAIL  %s::%s" % [f.get_basename(), name])
				for msg in fails:
					print("          ", msg)
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
