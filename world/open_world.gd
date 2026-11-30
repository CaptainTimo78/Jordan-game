extends Node3D
## Root of the streamed open world location: sun, sky, environment.
## Tiles themselves are streamed in by WorldStreamer next to this node.

@export var fixed_minute := -1.0


func _ready() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	add_child(sun)
	var we := ModeEnvironment.new()
	we.name = "ModeEnvironment"
	we.modern_environment = load("res://render/environments/outdoor.tres")
	we.environment = we.modern_environment
	we.sun = sun
	add_child(we)
	var sky := SkyController.new()
	sky.name = "SkyController"
	sky.sun = sun
	sky.environment_node = we
	sky.fixed_minute = fixed_minute
	add_child(sky)
	var crowd := StreetCrowd.new()
	crowd.name = "StreetCrowd"
	add_child(crowd)
	if not HomeBuilding.definition().is_empty():
		add_child(HomeBuilding.new())
	Eatery.spawn_all(self)
	CityFlock.spawn_all(self)
	var traffic := CityTraffic.new()
	traffic.name = "CityTraffic"
	add_child(traffic)
