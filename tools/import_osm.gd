extends SceneTree
## godot --headless --path . --script res://tools/import_osm.gd -- --config=res://data/geo/import/abdoun.json


func _initialize() -> void:
	var cfg := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--config="):
			cfg = a.substr(9)
	if cfg == "":
		push_error("usage: -- --config=res://data/geo/import/<district>.json")
		quit(2)
		return
	var result := OsmImporter.new().run(cfg)
	if not result.ok:
		push_error("import failed: %s" % result.error)
		quit(1)
		return
	quit(0)
