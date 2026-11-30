extends Node3D
## Lineup of every vehicle model, three-quarter view, for checking the kit.

func _ready() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -50, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var we := WorldEnvironment.new()
	we.environment = load("res://render/environments/outdoor.tres")
	add_child(we)
	var floor := MeshBuilder.new()
	floor.quad("asphalt", Vector3(-20, 0, -8), Vector3(20, 0, -8), Vector3(20, 0, 8), Vector3(-20, 0, 8), Vector3.UP)
	var mi := MeshInstance3D.new()
	mi.mesh = floor.commit()
	add_child(mi)
	var out := KitOutput.new()
	var line := [["car_parked", Color(0.6, 0.62, 0.64)], ["car_classic", Color(0.94, 0.93, 0.9)], ["car_parked", Color(0.96, 0.78, 0.12)],
		["pickup", Color(0.95, 0.95, 0.93)], ["pickup_sheep", Color(0.25, 0.4, 0.62)], ["minibus", Color(0.95, 0.95, 0.93)]]
	for i in line.size():
		out.add_instance(line[i][0], Transform3D(Basis(Vector3.UP, 0.5), Vector3(-12.5 + i * 5.0, 0, 0)), line[i][1])
	out.add_instance("taxi_sign", Transform3D(Basis(Vector3.UP, 0.5), Vector3(-2.5, 0, 0)))
	out.build(self)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 4.5, 15)
	cam.rotation_degrees = Vector3(-14, 0, 0)
	cam.fov = 58
	add_child(cam)
	cam.current = true
