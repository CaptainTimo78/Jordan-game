class_name Backdrop
extends RefCounted
## Distant scenery for interiors and test scenes: a jebel covered in small
## limestone blocks with lit windows at night, plus mid-distance kit buildings.


## Builds a hill of houses centred at `center` (local coords) under `parent`.
static func jebel(parent: Node3D, center: Vector3, radius := 260.0, height := 60.0, houses := 420, seed := 9) -> void:
	var mb := MeshBuilder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var hill := func(x: float, z: float) -> float:
		var d := Vector2(x - center.x, z - center.z).length()
		return center.y + height * exp(-d * d / (radius * radius)) - 10.0
	var step := 30.0
	var ext := radius * 2.2
	var x := center.x - ext
	while x < center.x + ext:
		var z := center.z - ext
		while z < center.z + ext:
			var p0 := Vector3(x, hill.call(x, z), z)
			var p1 := Vector3(x + step, hill.call(x + step, z), z)
			var p2 := Vector3(x + step, hill.call(x + step, z + step), z + step)
			var p3 := Vector3(x, hill.call(x, z + step), z + step)
			mb.quad("terrain", p0, p1, p2, p3, Vector3.UP)
			z += step
		x += step
	var lights := KitOutput.new()
	for i in houses:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * radius * 1.4
		var p := Vector2(center.x + cos(a) * r, center.z + sin(a) * r)
		var h: float = hill.call(p.x, p.y)
		if h < center.y - 6.0:
			continue
		var size := Vector3(rng.randf_range(8, 16), rng.randf_range(6, 15), rng.randf_range(8, 14))
		var yaw := rng.randf() * PI
		mb.color = Color(1, 1, 1).lerp(Color(0.92, 0.86, 0.74), rng.randf())
		mb.box("limestone", Vector3(p.x, h + size.y * 0.5 - 1.0, p.y), size, Basis(Vector3.UP, yaw), true)
		# A few windows per house that light up after dark.
		var face := Basis(Vector3.UP, yaw)
		for k in 3:
			var off := Vector3(rng.randf_range(-size.x * 0.35, size.x * 0.35), rng.randf_range(1.5, size.y - 2.0), size.z * 0.5 + 0.02)
			lights.add_instance("window_rect", Transform3D(face, Vector3(p.x, h - 1.0, p.y) + face * off - Vector3(0, 0.95, 0)),
				Color.WHITE, 1.0 if rng.randf() < 0.55 else 0.0)
	mb.color = Color.WHITE
	var mi := MeshInstance3D.new()
	mi.name = "Jebel"
	mi.mesh = mb.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var holder := Node3D.new()
	holder.name = "JebelWindows"
	parent.add_child(holder)
	lights.build(holder)
