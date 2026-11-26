@tool
class_name KitBuilding
extends Node3D
## A hand-placed building assembled from the kit (the OSM importer does the
## same thing in bulk). Edit the footprint/levels in the inspector; the
## greybox regenerates in the editor.

@export var footprint := PackedVector2Array([Vector2(-6, -5), Vector2(6, -5), Vector2(6, 5), Vector2(-6, 5)]):
	set(v):
		footprint = v
		_queue_rebuild()
@export var style: BuildingStyle:
	set(v):
		style = v
		_queue_rebuild()
@export var building_seed := 1:
	set(v):
		building_seed = v
		_queue_rebuild()
@export var levels := 0:
	set(v):
		levels = v
		_queue_rebuild()
## Terrain drop under the footprint (exposed plinth on the downhill side).
@export var ground_drop := 0.0:
	set(v):
		ground_drop = v
		_queue_rebuild()
@export var frontage_edges: Array[int] = [0]:
	set(v):
		frontage_edges = v
		_queue_rebuild()
@export var shop_edges: Array[int] = []:
	set(v):
		shop_edges = v
		_queue_rebuild()
@export var shop_kind := "generic"

var result: Dictionary = {}
var _queued := false
var _generated: Node3D


func _ready() -> void:
	rebuild()


func _queue_rebuild() -> void:
	if not is_inside_tree() or _queued:
		return
	_queued = true
	call_deferred("rebuild")


func rebuild() -> void:
	_queued = false
	if is_instance_valid(_generated):
		_generated.queue_free()
	_generated = Node3D.new()
	_generated.name = "_Generated"
	add_child(_generated)
	var s := style if style else load("res://world/kit/styles/generic.tres") as BuildingStyle
	var out := KitOutput.new()
	result = BuildingAssembler.assemble(out, footprint, -ground_drop, 0.0, s, building_seed, {
		"levels": levels, "frontage_edges": frontage_edges, "shop_edges": shop_edges, "shop_kind": shop_kind})
	out.build(_generated)
