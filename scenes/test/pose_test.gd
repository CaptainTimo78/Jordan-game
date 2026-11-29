extends Node3D
## Side view of every pose (sit on a plastic chair, drive, offer, wave,
## phone, carry) for checking joint directions. Rig front is -Z; here they
## face screen-left.

func _ready() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -60, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var we := WorldEnvironment.new()
	we.environment = load("res://render/environments/outdoor.tres")
	add_child(we)
	var floor := MeshBuilder.new()
	floor.quad("sidewalk", Vector3(-8, 0, -4), Vector3(8, 0, -4), Vector3(8, 0, 4), Vector3(-8, 0, 4), Vector3.UP)
	var mi := MeshInstance3D.new()
	mi.mesh = floor.commit()
	add_child(mi)
	var poses := ["stand", "sit", "drive", "offer", "wave", "phone", "carry"]
	for i in poses.size():
		var x := -6.0 + i * 2.0
		if poses[i] == "sit":
			var chairs := MeshInstance3D.new()
			chairs.mesh = Kit.mesh("chairs_tea")
			chairs.position = Vector3(x, 0, -0.55)
			chairs.rotation.y = PI * 0.5   # chair front (-Z) turned to face -X
			add_child(chairs)
		var r := HumanRig.make("vendor" if poses[i] == "offer" else "traditional", i)
		r.position = Vector3(x, 0, 0)
		r.rotation.y = PI * 0.5   # face -X (screen-left)
		add_child(r)
		r.set_pose(poses[i])
		var l := Label3D.new()
		l.text = poses[i]
		l.position = Vector3(x, 2.2, 0)
		l.font_size = 48
		add_child(l)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.2, 8.5)
	cam.rotation_degrees = Vector3(-4, 0, 0)
	cam.fov = 60
	add_child(cam)
	cam.current = true
