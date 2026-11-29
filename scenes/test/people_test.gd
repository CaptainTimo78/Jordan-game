extends Node3D
## Lineup of every outfit (some walking in place) for checking the people.

func _ready() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, -30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var we := WorldEnvironment.new()
	we.environment = load("res://render/environments/outdoor.tres")
	add_child(we)
	var floor := MeshBuilder.new()
	floor.quad("sidewalk", Vector3(-12, 0, -4), Vector3(12, 0, -4), Vector3(12, 0, 4), Vector3(-12, 0, 4), Vector3.UP)
	var mi := MeshInstance3D.new()
	mi.mesh = floor.commit()
	add_child(mi)
	var names := HumanRig.OUTFITS.keys()
	for i in names.size():
		var r := HumanRig.make(names[i], i)
		r.position = Vector3(-9.0 + i * 1.12, 0, 0)
		r.rotation.y = PI + 0.35
		add_child(r)
		if i % 3 == 1:
			r.set_speed(1.3)
		elif names[i] == "vendor":
			r.set_pose("offer")
	var cam := Camera3D.new()
	cam.position = Vector3(-1.2, 1.3, 9.5)
	cam.rotation_degrees = Vector3(-6, 0, 0)
	cam.fov = 64
	add_child(cam)
	cam.current = true
