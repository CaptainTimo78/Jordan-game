extends Control
## Streams the imported districts around a fly camera.
## Run with -- --lat=31.9440 --lon=35.8845 to start somewhere specific.

@export var start_lat := 31.9447
@export var start_lon := 35.8832
@export var start_height := 35.0
@export var start_yaw := -35.0
@export var start_pitch := -28.0

@onready var world: Node3D = $ModeViewport/SubViewport/World
@onready var cam: Camera3D = $ModeViewport/SubViewport/World/Camera
@onready var info: Label = $HUD/Info


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lat="):
			start_lat = float(a.substr(6))
		elif a.begins_with("--lon="):
			start_lon = float(a.substr(6))
		elif a.begins_with("--height="):
			start_height = float(a.substr(9))
		elif a.begins_with("--yaw="):
			start_yaw = float(a.substr(6))
		elif a.begins_with("--pitch="):
			start_pitch = float(a.substr(8))
	var g := GeoProjection.to_world(start_lat, start_lon)
	WorldStreamer.activate(world)
	WorldStreamer.set_target(cam)
	WorldStreamer.recenter_on(g)
	g.y = WorldStreamer.ground_height(g) + start_height
	cam.global_position = WorldStreamer.to_local(g)
	cam.rotation = Vector3(deg_to_rad(start_pitch), deg_to_rad(start_yaw), 0)
	await WorldStreamer.wait_for_area(g, 2)


func _process(_d: float) -> void:
	var gp := WorldStreamer.to_global(cam.global_position)
	var ll := GeoProjection.world_to_latlon(gp)
	info.text = "%s  |  %.5f, %.5f  |  tiles %d  |  F2 switch" % [RenderMode.profile().display_name, ll.x, ll.y, WorldStreamer.loaded_count()]
