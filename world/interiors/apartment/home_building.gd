class_name HomeBuilding
extends Node3D
## The building with Sami's flat, standing in the streamed city at the
## address in data/world/locations.json ("amman" > "home_building").
##
## Four storeys of Amman limestone from the same kit as every other building,
## with the third level left open for the flat (world/interiors/apartment/
## apartment.gd), which brings its own walls, windows and balcony. Because the
## flat is *in* the city, the balcony looks out over the real street: the
## same parked cars, neighbours and people you walked past downstairs.
##
## Local frame: the street is on the -X side (the balcony side of the flat).
## Built once the ground tile under it has loaded, so it sits on the real
## terrain; `built` fires then and the spawn markers become valid.

signal built

const FLAT_FLOOR := 2          ## storey index of the flat (0 = ground)
const HALF_X := 7.2
const HALF_Z := 5.2
const FLAT_SCRIPT := preload("res://world/interiors/apartment/apartment.gd")

static var instance: HomeBuilding

var is_built := false
var flat: Node3D
var flat_y := 0.0
var ground_y := 0.0
var _markers: Dictionary = {}   # name -> Node3D


static func definition() -> Dictionary:
	return Locations.get_def("amman").get("home_building", {})


static func global_center() -> Vector3:
	var d := definition()
	return GeoProjection.to_world(float(d.get("lat", 31.944)), float(d.get("lon", 35.884)))


## Yaw that turns the local -X (street side) toward the street.
static func facing_yaw() -> float:
	var sd: Array = definition().get("street_dir", [1.0, 0.0])
	return atan2(float(sd[1]), -float(sd[0]))


func _enter_tree() -> void:
	instance = self


func _exit_tree() -> void:
	if instance == self:
		instance = null


func _ready() -> void:
	name = "HomeBuilding"
	global_position = WorldStreamer.to_local(global_center())
	rotation.y = facing_yaw()
	WorldStreamer.tile_loaded.connect(_on_tile_loaded)
	_try_build.call_deferred()


func _on_tile_loaded(_c: Vector2i) -> void:
	_try_build()


func _try_build() -> void:
	if is_built or not is_inside_tree():
		return
	var tile := WorldStreamer.tile_of(global_center())
	if WorldStreamer.has_tile(tile) and not WorldStreamer.is_tile_loaded(tile):
		return   # wait for the ground
	is_built = true   # claim it before the awaits below
	await get_tree().physics_frame
	await get_tree().physics_frame
	_build()


func _ground_at(local: Vector3) -> float:
	var g := to_global(local)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(g + Vector3(0, 60, 0), g - Vector3(0, 60, 0))
	q.collision_mask = 1
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return WorldStreamer.ground_height(WorldStreamer.to_global(g)) - global_position.y
	return to_local(hit.position).y


func _build() -> void:
	var corners := [Vector3(-HALF_X, 0, -HALF_Z), Vector3(HALF_X, 0, -HALF_Z), Vector3(HALF_X, 0, HALF_Z), Vector3(-HALF_X, 0, HALF_Z)]
	var gmin := INF
	var gmax := -INF
	for c: Vector3 in corners:
		var h := _ground_at(c)
		gmin = minf(gmin, h)
		gmax = maxf(gmax, h)
	ground_y = gmax
	var out := KitOutput.new()
	var style: BuildingStyle = load("res://world/kit/styles/abdoun.tres")
	var pts := PackedVector2Array([Vector2(-HALF_X, -HALF_Z), Vector2(HALF_X, -HALF_Z), Vector2(HALF_X, HALF_Z), Vector2(-HALF_X, HALF_Z)])
	# Edge 3 runs along x = -HALF_X: the street facade with the entrance.
	var res := BuildingAssembler.assemble(out, pts, gmin, gmax, style, 1984, {
		"levels": 4, "frontage_edges": [3], "entrance_edge": 3, "shop_edges": [], "skip_floor": FLAT_FLOOR, "finished": true})
	var holder := Node3D.new()
	holder.name = "Exterior"
	add_child(holder)
	out.build(holder)
	var floor_y: Callable = res.floor_y
	flat_y = floor_y.call(FLAT_FLOOR)
	var floor0: float = res.floor0
	var tint: Color = res.tint
	_stair_tower(float(res.top), gmin, tint)
	_entrance(floor0)

	flat = FLAT_SCRIPT.new()
	flat.name = "Flat"
	flat.set("stone_tint", tint)
	flat.set("band_height", style.floor_height)
	flat.position = Vector3(0, flat_y, 0)
	add_child(flat)

	_marker("flat_door", Vector3(-2.0, flat_y + 0.1, 2.9), 0.0)
	_marker("flat_balcony", Vector3(-8.3, flat_y + 0.1, 0.5), PI * 0.5)
	_marker("street_door", Vector3(-HALF_X - 2.4, floor0 + 0.1, 0.0), -PI * 0.5)
	built.emit()


func _marker(id: String, pos: Vector3, yaw: float) -> void:
	var m := Marker3D.new()
	m.name = id
	m.position = pos
	m.rotation.y = yaw
	add_child(m)
	_markers[id] = m


## {pos: global (GeoProjection) position, yaw: world yaw} of a spawn marker,
## or {} if the building isn't built yet.
func marker_global(id: String) -> Dictionary:
	var m: Node3D = _markers.get(id)
	if m == null:
		return {}
	return {"pos": WorldStreamer.to_global(m.global_position), "yaw": m.global_rotation.y}


## Stairwell tower on the back (+Z) side, up to a stair room on the roof.
func _stair_tower(top: float, gmin: float, tint: Color) -> void:
	var mb := MeshBuilder.new()
	mb.collide = true
	mb.color = tint
	var x0 := -3.6
	var x1 := -0.4
	var z0 := HALF_Z
	var z1 := HALF_Z + 2.6
	var y0 := gmin - 0.6
	var y1 := top + 2.6
	var c := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	mb.box("limestone", c, Vector3(x1 - x0, y1 - y0, z1 - z0))
	mb.color = Color.WHITE
	mb.box("roof_slab", Vector3(c.x, y1 + 0.08, c.z), Vector3(x1 - x0 + 0.3, 0.16, z1 - z0 + 0.3))
	mb.collide = false
	# Narrow stair windows, one per landing.
	var y := gmin + 2.4
	while y < top - 1.0:
		mb.box("glass", Vector3(c.x, y, z1 + 0.02), Vector3(0.5, 1.1, 0.04))
		mb.box("limestone_old", Vector3(c.x, y - 0.6, z1 + 0.06), Vector3(0.7, 0.08, 0.12))
		y += 3.2
	var mi := MeshInstance3D.new()
	mi.name = "StairTower"
	mi.mesh = mb.commit()
	add_child(mi)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = mb.collision_shape()
	sb.add_child(cs)
	add_child(sb)


## The street door: jasmine climbing beside it, a bilingual building plate,
## and the Interactable that takes you up to the flat.
func _entrance(floor0: float) -> void:
	var mb := MeshBuilder.new()
	var x := -HALF_X - 0.05
	# Jasmine: a dark-green climber with white flowers up one side of the door.
	for k in 9:
		var p := Vector3(x - 0.18, floor0 + 0.4 + k * 0.42, -1.55 + sin(k * 1.7) * 0.18)
		mb.sphere("foliage_olive", p, Vector3(0.22, 0.26, 0.3), 3, 6)
		mb.color = Color(1, 1, 0.96)
		for f in 4:
			mb.sphere("plaster", p + Vector3(-0.2, sin(f * 2.1) * 0.15, cos(f * 1.3) * 0.2), Vector3(0.035, 0.035, 0.035), 2, 4)
		mb.color = Color.WHITE
	mb.cylinder("terrain", Vector3(x - 0.3, floor0, -1.55), 0.28, 0.45, 8)
	mb.box("signage_green", Vector3(x - 0.02, floor0 + 2.75, 1.25), Vector3(0.04, 0.32, 0.62))
	var mi := MeshInstance3D.new()
	mi.name = "Entrance"
	mi.mesh = mb.commit()
	add_child(mi)
	var plate := Label3D.new()
	plate.text = "عمارة ١٢\nBuilding 12"
	plate.font = load("res://assets/ui/font_sign.tres")
	plate.font_size = 22
	plate.pixel_size = 0.004
	plate.position = Vector3(x - 0.05, floor0 + 2.75, 1.25)
	plate.rotation.y = -PI * 0.5
	add_child(plate)
	var door := Node3D.new()
	door.name = "StreetDoor"
	door.position = Vector3(-HALF_X - 0.6, floor0 + 1.1, 0.0)
	add_child(door)
	var it := Interactable.attach(door, "apartment_door", "Go up to the flat", "اطلع عالشقة", 3.0)
	it.interacted.connect(func(_b): Locations.go_to("apartment", "default"))
