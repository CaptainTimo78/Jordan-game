extends Node
## Streams 256 m world tiles around a target and keeps coordinates small.
##
## Coordinates: the *global* frame is GeoProjection metres (airport ≈ z +25 km).
## The scene only ever holds positions near (0,0,0): `origin` is the global
## position of the scene origin, and when the target strays more than
## REBASE_DISTANCE away, every top-level node under the world root is shifted
## back (floating origin). Tiles are positioned as coord*size - origin
## directly, so they never accumulate float error.
##
## Tiles load on background threads (ResourceLoader.load_threaded_request) in a
## square ring of `load_radius` tiles; tiles beyond `unload_radius` are freed.
## Unbuilt (STUB) districts appear as labelled placeholder volumes.

signal tile_loaded(coord: Vector2i)
signal tile_unloaded(coord: Vector2i)
signal origin_shifted(shift: Vector3)

const TILE_SIZE := 256.0
const REBASE_DISTANCE := 2048.0
const DISTRICT_DIR := "res://world/districts"
const DEM_PATH := "res://data/geo/amman_dem.res"

var load_radius := 2
var unload_radius := 3
var origin := Vector3.ZERO
var active := false
var world_root: Node3D
var target: Node3D
var dem: DemGrid

var districts: Dictionary = {}     # id -> DistrictDef
var _tile_index: Dictionary = {}   # Vector2i -> path
var _loaded: Dictionary = {}       # Vector2i -> Node3D
var _pending: Dictionary = {}      # Vector2i -> path
var _pinned: Dictionary = {}       # Vector2i -> true: kept loaded regardless of distance
var _tiles_node: Node3D
var _stubs_node: Node3D
var _check_timer := 0.0


func _ready() -> void:
	if ResourceLoader.exists(DEM_PATH):
		dem = load(DEM_PATH)
	_load_district_defs()


func _load_district_defs() -> void:
	var dir := DirAccess.open(DISTRICT_DIR)
	if dir == null:
		return
	for f in dir.get_files():
		# Exported builds list converted resources as "<name>.remap".
		f = f.trim_suffix(".remap")
		if f.ends_with(".tres") or f.ends_with(".res"):
			var d: Resource = load(DISTRICT_DIR.path_join(f))
			if d is DistrictDef:
				districts[d.id] = d


## Starts streaming under `root`. All districts are indexed; BUILT ones stream
## tiles, STUB ones show placeholder volumes.
func activate(root: Node3D) -> void:
	deactivate()
	world_root = root
	_tiles_node = Node3D.new()
	_tiles_node.name = "StreamedTiles"
	root.add_child(_tiles_node)
	_stubs_node = Node3D.new()
	_stubs_node.name = "DistrictStubs"
	root.add_child(_stubs_node)
	_tile_index.clear()
	for id in districts:
		var d: DistrictDef = districts[id]
		if d.status == DistrictDef.Status.BUILT:
			for c in d.tiles:
				var p := d.tile_path(c)
				if ResourceLoader.exists(p):
					_tile_index[c] = p
		else:
			_build_stub(d)
	active = true
	_push_origin_uniform()


func deactivate() -> void:
	active = false
	_pinned.clear()
	for c in _loaded.keys():
		_unload(c)
	_pending.clear()
	if is_instance_valid(_tiles_node):
		_tiles_node.queue_free()
	if is_instance_valid(_stubs_node):
		_stubs_node.queue_free()
	_tiles_node = null
	_stubs_node = null


func set_target(node: Node3D) -> void:
	target = node


# --- coordinates -----------------------------------------------------------------------------

func to_local(global_pos: Vector3) -> Vector3:
	return global_pos - origin


func to_global(local_pos: Vector3) -> Vector3:
	return local_pos + origin


func tile_of(global_pos: Vector3) -> Vector2i:
	return Vector2i(floori(global_pos.x / TILE_SIZE), floori(global_pos.z / TILE_SIZE))


## Elevation from the DEM at a global position (no buildings / roads).
func ground_height(global_pos: Vector3) -> float:
	if dem and dem.is_valid():
		return dem.sample(global_pos.x, global_pos.z)
	return 0.0


## Moves the scene origin so that `global_pos` ends up near (0, y, 0).
func recenter_on(global_pos: Vector3) -> void:
	var new_origin := Vector3(snappedf(global_pos.x, TILE_SIZE), 0.0, snappedf(global_pos.z, TILE_SIZE))
	_shift(new_origin - origin)


func _shift(shift: Vector3) -> void:
	shift.y = 0.0
	if shift == Vector3.ZERO:
		return
	origin += shift
	if world_root:
		for child in world_root.get_children():
			if child == _tiles_node or child == _stubs_node:
				continue
			if child is Node3D:
				child.position -= shift
	for c in _loaded:
		_loaded[c].position = _tile_position(c)
	if _stubs_node:
		for s in _stubs_node.get_children():
			s.position = s.get_meta("global_pos") - origin
	_push_origin_uniform()
	origin_shifted.emit(shift)


func _push_origin_uniform() -> void:
	RenderingServer.global_shader_parameter_set("yalla_origin", origin.posmod(1024.0))


func _tile_position(c: Vector2i) -> Vector3:
	return Vector3(c.x * TILE_SIZE, 0.0, c.y * TILE_SIZE) - origin


# --- streaming --------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not active or not is_instance_valid(target):
		return
	_poll_pending()
	_check_timer -= delta
	if _check_timer > 0.0:
		return
	_check_timer = 0.25
	var local := target.global_position
	if Vector2(local.x, local.z).length() > REBASE_DISTANCE:
		recenter_on(to_global(local))
	_update_rings(tile_of(to_global(target.global_position)))


func _update_rings(center: Vector2i) -> void:
	for dz in range(-load_radius, load_radius + 1):
		for dx in range(-load_radius, load_radius + 1):
			request_tile(center + Vector2i(dx, dz))
	for c in _loaded.keys():
		if _pinned.has(c):
			continue
		if absi(c.x - center.x) > unload_radius or absi(c.y - center.y) > unload_radius:
			_unload(c)


## Starts loading the tiles around a global position now and keeps them
## loaded until unpin_all() (e.g. the city at the end of a drive, so it's
## there before the car arrives instead of popping in).
func pin_area(global_pos: Vector3, radius := 2) -> void:
	var center := tile_of(global_pos)
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var c := center + Vector2i(dx, dz)
			if _tile_index.has(c):
				_pinned[c] = true
				request_tile(c)


func unpin_all() -> void:
	_pinned.clear()


func request_tile(c: Vector2i) -> void:
	if _loaded.has(c) or _pending.has(c) or not _tile_index.has(c):
		return
	var path: String = _tile_index[c]
	var err := ResourceLoader.load_threaded_request(path, "PackedScene", true)
	if err == OK:
		_pending[c] = path


func _poll_pending() -> void:
	for c in _pending.keys():
		var path: String = _pending[c]
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_pending.erase(c)
			var ps: PackedScene = ResourceLoader.load_threaded_get(path)
			_instantiate(c, ps)
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			push_error("WorldStreamer: failed to load %s" % path)
			_pending.erase(c)


func _instantiate(c: Vector2i, ps: PackedScene) -> void:
	if ps == null or not active or _loaded.has(c):
		return
	var node: Node3D = ps.instantiate()
	node.name = "Tile_%d_%d" % [c.x, c.y]
	node.position = _tile_position(c)
	_tiles_node.add_child(node)
	_loaded[c] = node
	tile_loaded.emit(c)


func _unload(c: Vector2i) -> void:
	var n: Node = _loaded.get(c)
	_loaded.erase(c)
	if is_instance_valid(n):
		n.queue_free()
	tile_unloaded.emit(c)


func is_tile_loaded(c: Vector2i) -> bool:
	return _loaded.has(c)


func has_tile(c: Vector2i) -> bool:
	return _tile_index.has(c)


func loaded_count() -> int:
	return _loaded.size()


## Loads the tiles around a global position synchronously enough to spawn on:
## requests the ring, then waits until every existing tile in it is in.
func wait_for_area(global_pos: Vector3, radius := 1) -> void:
	var center := tile_of(global_pos)
	var needed: Array = []
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var c := center + Vector2i(dx, dz)
			if _tile_index.has(c):
				request_tile(c)
				needed.append(c)
	var guard := 0
	while guard < 600:
		_poll_pending()
		var all_in := true
		for c in needed:
			if not _loaded.has(c):
				all_in = false
				break
		if all_in:
			break
		guard += 1
		await get_tree().process_frame
	# Let physics register the new collision shapes.
	await get_tree().physics_frame
	await get_tree().physics_frame


## Physics raycast for the surface height under a global xz position
## (roads/buildings/terrain). Falls back to the DEM.
func surface_height(global_pos: Vector3) -> float:
	if world_root and world_root.is_inside_tree():
		var local := to_local(global_pos)
		var space := world_root.get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(Vector3(local.x, 3000.0, local.z), Vector3(local.x, -500.0, local.z))
		q.collision_mask = 1
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			return hit.position.y
	return ground_height(global_pos)


# --- stubs ----------------------------------------------------------------------------------

func _build_stub(d: DistrictDef) -> void:
	var center := d.center_world()
	center.y = ground_height(center) + d.stub_size.y * 0.5
	var root := Node3D.new()
	root.name = "Stub_" + d.id
	root.set_meta("global_pos", center)
	root.position = center - origin
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = d.stub_size
	mi.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = d.stub_color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var label := Label3D.new()
	label.text = "%s\n%s\n(not built yet)" % [d.name_ar, d.name_en]
	label.font_size = 512
	label.pixel_size = 0.05
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0, d.stub_size.y * 0.5 + 30.0, 0)
	label.no_depth_test = false
	label.font = load("res://assets/ui/font_sign.tres")
	root.add_child(label)
	_stubs_node.add_child(root)
