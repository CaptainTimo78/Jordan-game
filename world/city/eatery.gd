class_name Eatery
extends Node3D
## A neighbourhood eatery on its own lot in the streamed city: a little
## limestone kiosk with a striped awning and a lit bilingual sign, the
## owner behind the counter, plastic tables out front with people eating,
## and an "Order" prompt that runs data/dialogue/eat_<kind>.json (choices,
## paying, Meals.eat). Placed from data/world/locations.json (amman >
## eateries) once the ground tile under it has loaded.
##
## Local frame: the street is toward -Z.

const AWNING := {"shawarma": Color(0.1, 0.45, 0.25), "falafel": Color(0.75, 0.12, 0.1), "knafeh": Color(0.85, 0.55, 0.1)}

var kind := "shawarma"
var title := {"en": "Shawarma", "ar": "شاورما"}
var global_pos := Vector3.ZERO
var street_dir := Vector2(-1, 0)
var _built := false


static func spawn_all(parent: Node) -> void:
	for e in Locations.get_def("amman").get("eateries", []):
		var n := Eatery.new()
		n.kind = str(e.get("kind", "shawarma"))
		n.title = e.get("name", n.title)
		n.global_pos = GeoProjection.to_world(float(e.lat), float(e.lon))
		var sd: Array = e.get("street_dir", [-1, 0])
		n.street_dir = Vector2(float(sd[0]), float(sd[1])).normalized()
		parent.add_child(n)


func _ready() -> void:
	name = "Eatery_" + kind
	global_position = WorldStreamer.to_local(global_pos)
	rotation.y = atan2(-street_dir.x, -street_dir.y)
	WorldStreamer.tile_loaded.connect(func(_c): _try_build())
	_try_build.call_deferred()


func _try_build() -> void:
	if _built or not is_inside_tree():
		return
	var tile := WorldStreamer.tile_of(global_pos)
	if WorldStreamer.has_tile(tile) and not WorldStreamer.is_tile_loaded(tile):
		return
	_built = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var g := global_position
	var q := PhysicsRayQueryParameters3D.create(Vector3(g.x, g.y + 2000.0, g.z), Vector3(g.x, g.y - 2000.0, g.z))
	q.collision_mask = 1
	var hit := space.intersect_ray(q)
	var y: float = hit.position.y if not hit.is_empty() else WorldStreamer.ground_height(WorldStreamer.to_global(g))
	global_position.y = y
	_build()


func _build() -> void:
	var mb := MeshBuilder.new()
	mb.collide = true
	var tint := Color(0.98, 0.93, 0.84)
	# Kiosk: three stone walls, a slab roof, open front with a counter.
	mb.color = tint
	mb.box("limestone", Vector3(-3.0, 1.7, 2.4), Vector3(0.25, 3.4, 4.8))
	mb.box("limestone", Vector3(3.0, 1.7, 2.4), Vector3(0.25, 3.4, 4.8))
	mb.box("limestone", Vector3(0, 1.7, 4.7), Vector3(6.25, 3.4, 0.25))
	mb.box("plinth_stone", Vector3(0, 0.08, 2.4), Vector3(6.4, 0.16, 5.0))
	mb.color = Color.WHITE
	mb.box("roof_slab", Vector3(0, 3.5, 2.3), Vector3(6.6, 0.2, 5.2))
	mb.box("aluminium", Vector3(0, 0.55, 0.6), Vector3(5.6, 1.1, 0.6))
	mb.collide = false
	mb.box("floor_home", Vector3(0, 0.17, 2.4), Vector3(5.7, 0.02, 4.4))
	mb.box("wall_paint", Vector3(0, 1.9, 4.55), Vector3(5.6, 2.6, 0.04))
	# Striped awning.
	var stripe: Color = AWNING.get(kind, Color(0.1, 0.45, 0.25))
	for k in 8:
		mb.color = stripe if k % 2 == 0 else Color(0.97, 0.95, 0.9)
		var x0 := -3.2 + k * 0.8
		mb.quad("awning", Vector3(x0, 3.2, 0.0), Vector3(x0 + 0.8, 3.2, 0.0), Vector3(x0 + 0.8, 2.75, -1.4), Vector3(x0, 2.75, -1.4), Vector3(0, 0.95, -0.3))
	# Sign board over the awning.
	mb.color = Color(0.12, 0.12, 0.13)
	mb.box("metal_dark", Vector3(0, 3.95, -0.05), Vector3(5.4, 0.8, 0.12))
	mb.color = Color.WHITE
	# Menu board and a fridge of drinks inside.
	mb.box("sign_board", Vector3(-1.4, 2.3, 4.5), Vector3(1.6, 1.0, 0.05))
	mb.color = Color(0.85, 0.2, 0.15)
	mb.box("appliance", Vector3(2.4, 1.0, 3.9), Vector3(0.8, 1.9, 0.6))
	mb.color = Color.WHITE
	mb.box("glass_lit", Vector3(2.4, 1.1, 3.59), Vector3(0.7, 1.5, 0.02))
	mb.collide = true
	var mi := MeshInstance3D.new()
	mi.mesh = mb.commit()
	add_child(mi)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = mb.collision_shape()
	sb.add_child(cs)
	add_child(sb)
	# The thing they're famous for, on the counter.
	var props := KitOutput.new()
	match kind:
		"shawarma":
			props.add_instance("grill_stand", Transform3D(Basis.IDENTITY, Vector3(-1.2, 0.0, 1.2)))
		"falafel":
			var f := MeshBuilder.new()
			f.cylinder("metal_dark", Vector3(-1.4, 1.1, 0.9), 0.45, 0.35, 14)
			f.color = Color(0.85, 0.6, 0.15)
			f.cylinder("paint", Vector3(-1.4, 1.42, 0.9), 0.42, 0.02, 14)
			f.color = Color(0.45, 0.3, 0.12)
			for k in 7:
				f.sphere("paint", Vector3(-1.4 + cos(k) * 0.22, 1.47, 0.9 + sin(k) * 0.22), Vector3(0.05, 0.04, 0.05), 2, 5)
			f.color = Color.WHITE
			_add_mesh(f)
		"knafeh":
			var t := MeshBuilder.new()
			t.cylinder("chrome", Vector3(-1.2, 1.1, 0.75), 0.55, 0.05, 20)
			t.color = Color(0.95, 0.45, 0.12)
			t.cylinder("paint", Vector3(-1.2, 1.15, 0.75), 0.5, 0.05, 20)
			t.color = Color(0.35, 0.55, 0.25)
			for k in 12:
				t.sphere("paint", Vector3(-1.2 + cos(k * 0.52) * 0.3, 1.21, 0.75 + sin(k * 0.52) * 0.3), Vector3(0.02, 0.01, 0.02), 2, 4)
			t.color = Color.WHITE
			_add_mesh(t)
	# Tables out front.
	for p in [Vector3(-1.6, 0, -2.6), Vector3(1.8, 0, -2.9), Vector3(0.2, 0, -4.6)]:
		props.add_instance("chairs_tea", Transform3D(Basis(Vector3.UP, PI * 0.5), p))
	props.build(self)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 2.9, 2.0)
	light.light_color = Color(1.0, 0.85, 0.62)
	light.light_energy = 1.1
	light.omni_range = 7.0
	add_child(light)
	var sign := Label3D.new()
	sign.text = "%s\n%s" % [title.get("ar", ""), str(title.get("en", "")).to_upper()]
	sign.font = load("res://assets/ui/font_sign.tres")
	sign.font_size = 46
	sign.pixel_size = 0.0055
	sign.modulate = Color(1, 0.86, 0.5)
	sign.position = Vector3(0, 3.95, -0.13)
	sign.rotation.y = PI
	add_child(sign)
	# The owner and a few customers.
	var owner := HumanRig.make("vendor" if kind != "knafeh" else "hijab", 300 + kind.length())
	owner.position = Vector3(0.6, 0.15, 1.6)
	owner.rotation.y = 0.0
	add_child(owner)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	var seats := [Vector3(-1.6, 0, -2.6), Vector3(1.8, 0, -2.9), Vector3(0.2, 0, -4.6)]
	var n := 2 if InputRouter.touch_mode else 4
	for i in n:
		var t: Vector3 = seats[i % seats.size()]
		var x := -0.55 if i < seats.size() else 0.55
		var rig := HumanRig.make(["traditional", "casual_m", "hijab", "elder", "casual_f", "thobe"][rng.randi() % 6], rng.randi() % 10000)
		rig.position = t + Basis(Vector3.UP, PI * 0.5) * Vector3(x, 0, 0.02)
		rig.rotation.y = PI * 0.5
		add_child(rig)
		rig.set_pose("sit")
	# Order at the counter.
	var counter := Node3D.new()
	counter.position = Vector3(0.0, 1.1, -0.2)
	add_child(counter)
	var it := Interactable.attach(counter, "eatery_" + kind, "Order — " + str(title.get("en", "")), str(title.get("ar", "")), 2.6)
	it.interacted.connect(func(_b): DialogueManager.play("eat_" + kind, "conversation"))


func _add_mesh(mb: MeshBuilder) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mb.commit()
	add_child(mi)
