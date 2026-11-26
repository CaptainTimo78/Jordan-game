class_name DistrictDef
extends Resource
## A streamable district of the world (world/districts/<id>.tres).
##
## BUILT districts have generated tile scenes in `tile_dir` (written by the OSM
## importer). STUB districts are placeholder volumes until they get imported.

enum Status { STUB, BUILT }

@export var id := ""
@export var name_en := ""
@export var name_ar := ""
@export var status: Status = Status.STUB
@export_multiline var notes := ""

@export_group("Location")
@export var center_lat := 31.95
@export var center_lon := 35.9
## Size of the placeholder volume for stubs (metres).
@export var stub_size := Vector3(600, 40, 600)
@export var stub_color := Color(0.85, 0.78, 0.62, 0.35)

@export_group("Tiles")
@export var tile_dir := ""
@export var tile_size := 256.0
@export var tiles: Array[Vector2i] = []
## Named spawn points in global world coordinates (before floating origin).
@export var spawns: Dictionary = {}
@export var road_network_path := ""

@export_group("Atmosphere")
@export var ambience := "city"


func tile_path(coord: Vector2i) -> String:
	return tile_dir.path_join("tile_%d_%d.scn" % [coord.x, coord.y])


func center_world() -> Vector3:
	return GeoProjection.to_world(center_lat, center_lon)
