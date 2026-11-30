extends Node
## Moves the player between locations (data/world/locations.json):
## hand-built interiors (airport terminal, apartment) and the streamed open
## world (WorldStreamer). Owns the black fade used for every cut.

signal location_changed(location_id: String)

var defs: Dictionary = {}
var current_id := ""
var current_node: Node = null
var world_root: Node3D
var player: Node3D
var busy := false

var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
var _title_label: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var data: Variant = DataUtil.load_json("res://data/world/locations.json")
	if data is Dictionary:
		defs = data.get("locations", {})
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 110
	add_child(_fade_layer)
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0, 0, 0, 0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_layer.add_child(_fade_rect)
	_title_label = Label.new()
	_title_label.set_anchors_preset(Control.PRESET_CENTER)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_title_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	_title_label.add_theme_font_size_override("font_size", 34)
	_title_label.modulate.a = 0.0
	_fade_layer.add_child(_title_label)


## Main scene calls this once with the 3D root and the persistent player.
func register_world(root: Node3D, p: Node3D) -> void:
	world_root = root
	player = p


func get_def(location_id: String) -> Dictionary:
	return defs.get(location_id, {})


## The world a location lives in: itself, or the "world" it names (the flat
## is a place *inside* the "amman" open world).
func world_of(location_id: String) -> String:
	return str(defs.get(location_id, {}).get("world", location_id))


func go_to(location_id: String, spawn := "default", fade := true) -> void:
	if not defs.has(location_id):
		push_error("Locations: unknown location %s" % location_id)
		return
	busy = true
	if fade:
		await fade_out(0.5)
	if current_id != "":
		EventBus.location_exited.emit(current_id)
	var def: Dictionary = defs[location_id]
	var world_id := world_of(location_id)
	var same_world := current_id != "" and world_of(current_id) == world_id and is_instance_valid(current_node)
	if not same_world:
		if is_instance_valid(current_node):
			current_node.queue_free()
			current_node = null
		WorldStreamer.deactivate()
		await get_tree().process_frame
		var wdef: Dictionary = defs[world_id]
		if wdef.has("scene"):
			var ps: PackedScene = load(wdef.scene)
			current_node = ps.instantiate()
			world_root.add_child(current_node)
		if wdef.get("open_world", false):
			WorldStreamer.activate(world_root)
			WorldStreamer.set_target(player)
	current_id = location_id
	GameState.current_location = location_id
	await get_tree().process_frame
	await place_player(spawn)
	AudioDirector.set_ambience(str(def.get("ambience", defs[world_id].get("ambience", ""))))
	location_changed.emit(location_id)
	EventBus.location_entered.emit(location_id)
	if fade:
		await fade_in(0.6)
	busy = false


## Puts the player at a spawn: a Marker3D under "Spawns" in an interior scene,
## or a named global position for the open world.
func place_player(spawn: String) -> void:
	if player == null:
		return
	var def := get_def(current_id)
	var wdef := get_def(world_of(current_id))
	if wdef.get("open_world", false):
		var spawns: Dictionary = def.get("spawns", wdef.get("spawns", {}))
		var s: Variant = spawns.get(spawn, spawns.get("default"))
		var global_pos := Vector3.ZERO
		var yaw := 0.0
		if s is Dictionary and s.has("home"):
			# A marker in the home building (inside the flat, or at its door).
			var center := HomeBuilding.global_center()
			if WorldStreamer.origin.distance_to(Vector3(center.x, 0, center.z)) > WorldStreamer.REBASE_DISTANCE * 0.5:
				WorldStreamer.recenter_on(center)
			await WorldStreamer.wait_for_area(center)
			var t0 := Time.get_ticks_msec()
			while (HomeBuilding.instance == null or HomeBuilding.instance.marker_global(str(s.home)).is_empty()) and Time.get_ticks_msec() - t0 < 15000:
				await get_tree().process_frame
			var m: Dictionary = HomeBuilding.instance.marker_global(str(s.home)) if HomeBuilding.instance else {}
			if not m.is_empty():
				_teleport(WorldStreamer.to_local(m.pos), m.yaw)
				return
		if s is Dictionary:
			if s.has("lat"):
				global_pos = GeoProjection.to_world(float(s.lat), float(s.lon))
			else:
				global_pos = Vector3(float(s.get("x", 0)), 0, float(s.get("z", 0)))
			yaw = deg_to_rad(float(s.get("yaw", 0)))
		WorldStreamer.recenter_on(global_pos)
		await WorldStreamer.wait_for_area(global_pos)
		global_pos.y = WorldStreamer.surface_height(global_pos) + 0.2
		_teleport(WorldStreamer.to_local(global_pos), yaw)
		return
	if current_node:
		var marker := current_node.get_node_or_null("Spawns/" + spawn) as Node3D
		if marker == null:
			marker = current_node.get_node_or_null("Spawns/default") as Node3D
		if marker:
			_teleport(marker.global_position, marker.global_rotation.y)


func _teleport(pos: Vector3, yaw: float) -> void:
	if player.has_method("teleport"):
		player.teleport(pos, yaw)
	else:
		player.global_position = pos
		player.rotation.y = yaw


# --- fades & titles -------------------------------------------------------------------------

func fade_out(time := 0.5) -> void:
	var t := create_tween()
	t.tween_property(_fade_rect, "color:a", 1.0, time)
	await t.finished


func fade_in(time := 0.6) -> void:
	var t := create_tween()
	t.tween_property(_fade_rect, "color:a", 0.0, time)
	await t.finished


func set_black(on: bool) -> void:
	_fade_rect.color.a = 1.0 if on else 0.0


## Card shown over black (chapter titles, "Later…" jump-cut captions).
func show_title(text: String, hold := 2.0) -> void:
	_title_label.text = text
	var t := create_tween()
	t.tween_property(_title_label, "modulate:a", 1.0, 0.5)
	t.tween_interval(hold)
	t.tween_property(_title_label, "modulate:a", 0.0, 0.5)
	await t.finished


# --- persistence ----------------------------------------------------------------------------

func serialize() -> Dictionary:
	var out := {"id": current_id}
	if player:
		var g := player.global_position
		if get_def(current_id).get("open_world", false):
			g = WorldStreamer.to_global(g)
		out["pos"] = [g.x, g.y, g.z]
		out["yaw"] = player.rotation.y
	return out


func restore(data: Dictionary) -> void:
	var id: String = data.get("id", "")
	if id == "" or not defs.has(id):
		return
	await go_to(id, "default")
	if data.has("pos") and player:
		var p: Array = data.pos
		var g := Vector3(p[0], p[1], p[2])
		if get_def(id).get("open_world", false):
			WorldStreamer.recenter_on(g)
			await WorldStreamer.wait_for_area(g)
			g = WorldStreamer.to_local(g)
		_teleport(g, float(data.get("yaw", 0.0)))
