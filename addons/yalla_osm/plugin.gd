@tool
extends EditorPlugin
## Editor entry points for the OSM pipeline (Project > Tools):
##   Yalla: Build DEM                 -> data/geo/amman_dem.res from the SRTM tile
##   Yalla: Import OSM district...    -> pick a data/geo/import/*.json config

var _dialog: EditorFileDialog


func _enter_tree() -> void:
	add_tool_menu_item("Yalla: Build DEM", _build_dem)
	add_tool_menu_item("Yalla: Import OSM district...", _pick_config)


func _exit_tree() -> void:
	remove_tool_menu_item("Yalla: Build DEM")
	remove_tool_menu_item("Yalla: Import OSM district...")
	if _dialog:
		_dialog.queue_free()


func _build_dem() -> void:
	var g := DemBuild.build_default()
	if g:
		EditorInterface.get_resource_filesystem().scan()


func _pick_config() -> void:
	if _dialog == null:
		_dialog = EditorFileDialog.new()
		_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
		_dialog.access = EditorFileDialog.ACCESS_RESOURCES
		_dialog.current_dir = "res://data/geo/import"
		_dialog.add_filter("*.json", "Import config")
		_dialog.file_selected.connect(_import)
		EditorInterface.get_base_control().add_child(_dialog)
	_dialog.popup_file_dialog()


func _import(path: String) -> void:
	var result := OsmImporter.new().run(path)
	if not result.ok:
		push_error("OSM import failed: %s" % result.error)
	else:
		print("OSM import: ", result.stats)
	EditorInterface.get_resource_filesystem().scan()
