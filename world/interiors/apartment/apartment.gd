extends Node3D
## The flat in Abdoun — home base. Mohammed's cousin's place (he's in Dubai).
##
## Fridge: Um Mohammed's maqluba (a Meals.eat). Wardrobe: outfits. Bed: save +
## sleep. Gas canister: nearly empty (side quest hook). Balcony: the view over
## the wadi to the next jebel — and a memory beat for the main story.

const OUTFITS := ["traditional", "casual", "smart", "travel", "elder"]
const OUTFIT_NAMES := {"traditional": "Dishdasha, red shmagh and agal", "casual": "Jeans and a t-shirt", "smart": "Suit for weddings and aunts", "travel": "Travel clothes", "elder": "Jacket over the dishdasha, like your grandfather"}

var _mb: MeshBuilder


func _ready() -> void:
	_mb = MeshBuilder.new()
	_mb.collide = true
	_lighting()
	_shell()
	_furniture()
	_balcony()
	_commit()
	_interactions()
	Backdrop.jebel(self, Vector3(-520, -40, -120), 300.0, 70.0, 480, 21)
	Backdrop.jebel(self, Vector3(-300, -90, 420), 200.0, 40.0, 220, 33)
	AudioDirector.set_ambience("apartment")
	WorldClock.prayer_called.connect(_on_prayer)


func _lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	add_child(sun)
	var we := ModeEnvironment.new()
	we.modern_environment = load("res://render/environments/interior.tres")
	we.environment = we.modern_environment
	we.sun = sun
	add_child(we)
	var sky := SkyController.new()
	sky.sun = sun
	sky.environment_node = we
	sky.interior = true
	add_child(sky)
	for p in [Vector3(-3, 2.6, 0), Vector3(4, 2.6, -2.5), Vector3(4, 2.6, 2.5)]:
		var o := OmniLight3D.new()
		o.position = p
		o.light_energy = 0.9
		o.omni_range = 7.0
		o.light_color = Color(1.0, 0.88, 0.7)
		add_child(o)


func _shell() -> void:
	var h := 2.9
	# Floor and ceiling.
	var x := -7.0
	while x < 7.0:
		var z := -5.0
		while z < 5.0:
			_mb.quad("floor_home", Vector3(x, 0, z), Vector3(x + 2, 0, z), Vector3(x + 2, 0, z + 2), Vector3(x, 0, z + 2), Vector3.UP)
			_mb.quad("plaster", Vector3(x, h, z), Vector3(x + 2, h, z), Vector3(x + 2, h, z + 2), Vector3(x, h, z + 2), Vector3.DOWN)
			z += 2.0
		x += 2.0
	# Outer walls: north, east, south (with front door gap), west (balcony door gap).
	_mb.box("wall_paint", Vector3(0, h * 0.5, -5.1), Vector3(14.4, h, 0.2))
	_mb.box("wall_paint", Vector3(7.1, h * 0.5, 0), Vector3(0.2, h, 10.2))
	_mb.box("wall_paint", Vector3(-4.75, h * 0.5, 5.1), Vector3(4.5, h, 0.2))
	_mb.box("wall_paint", Vector3(2.75, h * 0.5, 5.1), Vector3(8.5, h, 0.2))
	_mb.box("wall_paint", Vector3(-2.0, 2.55, 5.1), Vector3(1.1, 0.7, 0.2))
	_mb.box("wall_paint", Vector3(-7.1, h * 0.5, -3.25), Vector3(0.2, h, 3.5))
	_mb.box("wall_paint", Vector3(-7.1, h * 0.5, 3.75), Vector3(0.2, h, 2.5))
	_mb.box("wall_paint", Vector3(-7.1, 2.6, 1.0), Vector3(0.2, 0.6, 3.0))
	# Front door (closed panel inside the gap, interactable below).
	_mb.collide = false
	_mb.box("wood", Vector3(-2.0, 1.1, 5.18), Vector3(1.0, 2.2, 0.06))
	_mb.collide = true
	# Interior walls: living | kitchen/bedroom at x = 1, kitchen | bedroom at z = 0.
	_mb.box("wall_paint", Vector3(1.0, h * 0.5, -3.2), Vector3(0.15, h, 3.6))
	_mb.box("wall_paint", Vector3(1.0, h * 0.5, 3.2), Vector3(0.15, h, 3.6))
	_mb.box("wall_paint", Vector3(4.5, h * 0.5, 0.0), Vector3(5.0, h, 0.15))
	# Window on the north wall of the kitchen.
	_mb.collide = false
	_mb.quad("glass_lit", Vector3(3.2, 1.1, -4.98), Vector3(5.2, 1.1, -4.98), Vector3(5.2, 2.3, -4.98), Vector3(3.2, 2.3, -4.98), Vector3.BACK)
	_mb.collide = true


func _furniture() -> void:
	# Majlis-style living room: L of low sofas, rug, coffee table, TV unit.
	_mb.box("fabric_sofa", Vector3(-5.6, 0.25, -1.0), Vector3(0.9, 0.5, 6.0))
	_mb.box("fabric_sofa", Vector3(-5.95, 0.7, -1.0), Vector3(0.2, 0.6, 6.0))
	_mb.box("fabric_sofa", Vector3(-3.0, 0.25, -4.4), Vector3(5.0, 0.5, 0.9))
	_mb.box("fabric_sofa", Vector3(-3.0, 0.7, -4.75), Vector3(5.0, 0.6, 0.2))
	_mb.collide = false
	_mb.box("fabric_red", Vector3(-3.0, 0.01, -1.2), Vector3(3.6, 0.02, 2.6))
	_mb.collide = true
	_mb.box("wood", Vector3(-3.0, 0.22, -1.4), Vector3(1.4, 0.44, 0.8))
	_mb.box("wood", Vector3(-0.2, 0.3, 0.0), Vector3(0.5, 0.6, 2.4))
	_mb.box("metal_dark", Vector3(-0.2, 1.1, 0.0), Vector3(0.08, 0.7, 1.3))
	# Kitchen: counter, stove, gas canister, fridge.
	_mb.box("wood", Vector3(4.0, 0.45, -4.6), Vector3(5.6, 0.9, 0.7))
	_mb.box("appliance", Vector3(2.4, 0.47, -4.6), Vector3(0.7, 0.94, 0.68))
	_mb.cylinder("tank", Vector3(1.6, 0, -4.5), 0.18, 0.62, 10)
	_mb.box("appliance", Vector3(6.4, 0.95, -4.4), Vector3(0.8, 1.9, 0.75))
	# Bedroom: bed, wardrobe.
	_mb.box("wood", Vector3(4.5, 0.25, 3.4), Vector3(1.8, 0.5, 2.2))
	_mb.box("fabric_sofa", Vector3(4.5, 0.55, 3.4), Vector3(1.7, 0.12, 2.1))
	_mb.box("wood", Vector3(6.6, 1.1, 1.2), Vector3(0.7, 2.2, 1.6))


func _balcony() -> void:
	_mb.box("concrete_raw", Vector3(-8.4, -0.08, 0.5), Vector3(2.6, 0.16, 5.2))
	_mb.collide = false
	_mb.box("metal_dark", Vector3(-9.65, 1.0, 0.5), Vector3(0.06, 0.06, 5.2))
	for k in 27:
		_mb.box("metal_dark", Vector3(-9.65, 0.5, -2.05 + k * 0.2), Vector3(0.025, 1.0, 0.025))
	_mb.box("metal_dark", Vector3(-8.4, 1.0, -2.08), Vector3(2.6, 0.06, 0.06))
	_mb.box("metal_dark", Vector3(-8.4, 1.0, 3.08), Vector3(2.6, 0.06, 0.06))
	# Plastic chairs + table + potted olive.
	_mb.box("appliance", Vector3(-8.8, 0.25, -0.8), Vector3(0.5, 0.5, 0.5))
	_mb.box("appliance", Vector3(-8.8, 0.25, 1.4), Vector3(0.5, 0.5, 0.5))
	_mb.cylinder("appliance", Vector3(-8.9, 0, 0.3), 0.32, 0.6, 10)
	_mb.cylinder("terrain", Vector3(-7.6, 0, 2.6), 0.25, 0.4, 8)
	_mb.sphere("foliage_olive", Vector3(-7.6, 0.85, 2.6), Vector3(0.4, 0.45, 0.4), 4, 7)
	_mb.collide = true
	# Invisible railing collision.
	_mb.box("metal_dark", Vector3(-9.7, 0.6, 0.5), Vector3(0.05, 1.2, 5.2))
	# Building below/around the balcony so the view reads as "third floor".
	_mb.collide = false
	_mb.color = Color(0.98, 0.95, 0.88)
	_mb.box("limestone", Vector3(0, -6.0, 0), Vector3(14.6, 12.0, 10.6), Basis.IDENTITY, true)
	_mb.color = Color.WHITE
	_mb.quad("terrain", Vector3(-200, -12, -200), Vector3(60, -12, -200), Vector3(60, -12, 200), Vector3(-200, -12, 200), Vector3.UP)
	_mb.collide = true


func _commit() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Flat"
	mi.mesh = _mb.commit()
	add_child(mi)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = _mb.collision_shape()
	sb.add_child(cs)
	add_child(sb)
	# Neighbouring buildings across the street, from the kit.
	var out := KitOutput.new()
	var style: BuildingStyle = load("res://world/kit/styles/abdoun.tres")
	var specs := [[-40.0, -30.0, 3], [-45.0, 10.0, 4], [-42.0, 45.0, 3], [-80.0, -10.0, 5]]
	for s in specs:
		var cx: float = s[0]
		var cz: float = s[1]
		var pts := PackedVector2Array([Vector2(cx - 8, cz - 7), Vector2(cx + 8, cz - 7), Vector2(cx + 8, cz + 7), Vector2(cx - 8, cz + 7)])
		BuildingAssembler.assemble(out, pts, -16.0, -12.0, style, int(cx * 13 + cz), {"levels": s[2], "frontage_edges": [1]})
	var holder := Node3D.new()
	holder.name = "Neighbours"
	add_child(holder)
	out.build(holder)


func _interactions() -> void:
	var spawns := Node3D.new()
	spawns.name = "Spawns"
	add_child(spawns)
	var m := Marker3D.new()
	m.name = "default"
	m.position = Vector3(-2.0, 0.1, 4.2)
	m.rotation.y = 0.0
	spawns.add_child(m)
	var mb := Marker3D.new()
	mb.name = "balcony"
	mb.position = Vector3(-8.2, 0.1, 0.5)
	mb.rotation.y = PI * 0.5
	spawns.add_child(mb)

	var fridge := _point("fridge", Vector3(6.0, 1.0, -3.9), "Open the fridge", "الثلاجة")
	fridge.interacted.connect(_on_fridge)
	var wardrobe := _point("wardrobe", Vector3(6.1, 1.1, 1.2), "Wardrobe", "الخزانة")
	wardrobe.interacted.connect(_on_wardrobe)
	var bed := _point("bed", Vector3(4.5, 0.8, 2.2), "Bed — save / sleep", "السرير")
	bed.interacted.connect(_on_bed)
	var gas := _point("gas", Vector3(1.6, 0.6, -4.1), "Check the gas canister", "جرة الغاز")
	gas.interacted.connect(_on_gas)
	var view := _point("balcony_view", Vector3(-9.2, 1.1, 0.5), "Look out over the wadi", "المنظر", 2.0)
	view.interacted.connect(_on_view)
	var door := _point("front_door", Vector3(-2.0, 1.1, 4.8), "Go out", "اطلع", 1.8)
	door.interacted.connect(_on_door)


func _point(id: String, pos: Vector3, en: String, ar: String, r := 1.8) -> Interactable:
	var holder := Node3D.new()
	holder.position = pos
	add_child(holder)
	return Interactable.attach(holder, id, en, ar, r)


func _on_fridge(_by: Node3D) -> void:
	if GameState.get_flag("ate_maqluba"):
		EventBus.notify.emit("Labneh, olives, three kinds of cheese, and a sticky note in Arabic: «كُل يا حبيبي» — eat, habibi.")
		return
	await DialogueManager.play("apartment_fridge", "conversation")
	Meals.eat("maqluba", [], "apartment")


func _on_wardrobe(_by: Node3D) -> void:
	var i := (OUTFITS.find(GameState.outfit) + 1) % OUTFITS.size()
	GameState.outfit = OUTFITS[i]
	AudioDirector.play_sfx("door", -10.0, 1.4)
	EventBus.notify.emit("Wearing: %s" % OUTFIT_NAMES[GameState.outfit])


func _on_bed(_by: Node3D) -> void:
	GameState.save_game()
	if WorldClock.hour() >= 21 or WorldClock.hour() < 5:
		await Locations.fade_out(0.8)
		WorldClock.set_time_of_day("07:30", false)
		await Locations.show_title("صباح الخير\nGood morning", 1.5)
		await Locations.fade_in(0.8)


func _on_gas(_by: Node3D) -> void:
	GameState.set_flag("noticed_gas_low")
	EventBus.notify.emit("The gas canister is nearly empty. In the morning you'll hear the gas truck's tune — flag it down.")


func _on_view(_by: Node3D) -> void:
	GameState.set_flag("balcony_view")
	await DialogueManager.play("apartment_balcony", "conversation")


func _on_door(_by: Node3D) -> void:
	if QuestManager.is_active("mq01_homecoming"):
		EventBus.notify.emit("Settle in first — you've been travelling for fourteen hours. (The balcony, the fridge…)")
		return
	Locations.go_to("amman", "apartment_street")


func _on_prayer(prayer: String) -> void:
	if prayer == "maghrib" or prayer == "isha" or prayer == "fajr":
		EventBus.notify.emit("The adhan rises from the mosques across the wadi — one, then another, then all of them.")
