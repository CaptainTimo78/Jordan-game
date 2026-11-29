extends Node
## Director for main quest 1, "Homecoming" (data/quests/main/mq01_homecoming.json).
## The quest JSON owns the stages and their completion conditions; this node
## does the staging: loading locations, ringing the phone, spawning Mohammed,
## running the drive, handing over the flat.
##
## F8 (debug) skips the current stage.

var quest_id := "mq01_homecoming"
var _airport: Node = null
var _hud: HUD = null
var _apartment_door: Node3D = null


func _ready() -> void:
	EventBus.flag_changed.connect(_on_flag)


func _player() -> Player:
	return Locations.player as Player


func _find_hud() -> HUD:
	if _hud == null:
		var n := get_tree().get_first_node_in_group("hud")
		_hud = n as HUD
	return _hud


func _hint(text: String, hold := 4.0) -> void:
	var h := _find_hud()
	if h:
		h.hint(text, hold)


func on_restored(stage: String) -> void:
	on_stage_entered(stage)


func on_stage_entered(stage: String) -> void:
	match stage:
		"landing":
			await _stage_landing()
		"baggage":
			_with_airport(func(a): a.start_bag_timer())
		"phone_call":
			await get_tree().create_timer(1.5).timeout
			_ring_mohammed()
		"drive":
			await _stage_drive()
		"keys":
			await _stage_keys()
		"home":
			_hint("Home base.  Bed = save  ·  Fridge = food  ·  Balcony = the view", 5.0)


func _stage_landing() -> void:
	if Locations.current_id != "airport":
		WorldClock.reset()
		WorldClock.set_time_of_day("17:20")
		Locations.set_black(true)
		await Locations.go_to("airport", "default", false)
		await Locations.show_title("مطار الملكة علياء الدولي\nQueen Alia International Airport\n\nThursday, 11 June 2026  ·  17:20", 2.6)
		await Locations.fade_in(1.2)
	_airport = Locations.current_node
	DialogueManager.play("mq01_landing", "ambient")
	await get_tree().create_timer(16.0).timeout
	if QuestManager.get_stage(quest_id) in ["landing", "passport"]:
		_hint("F2 — remember how it looked\nذاكرة", 5.0)


func _with_airport(fn: Callable) -> void:
	var a := Locations.current_node
	if a and a.has_method("start_bag_timer"):
		fn.call(a)


func _ring_mohammed() -> void:
	if GameState.get_flag("mohammed_called"):
		return
	Phone.ring("mohammed", "mq01_call")
	_hint("Your phone is ringing — Tab to answer", 3.0)
	# If ignored/declined, he calls again. He always calls again.
	await get_tree().create_timer(14.0).timeout
	if not GameState.get_flag("mohammed_called") and QuestManager.get_stage(quest_id) == "phone_call":
		if Phone.has_incoming():
			Phone.decline()
		Relationships.add_affinity("mohammed", -1.0)
		_ring_mohammed()


func _on_flag(flag_name: String, _value: Variant) -> void:
	match flag_name:
		"passed_passport":
			_with_airport(func(a): a.open_passport_gate())
		"mohammed_called":
			_with_airport(func(a): a.spawn_mohammed())
		"greeted_mohammed":
			Relationships.mark_met("mohammed")
			RenderMode.grow_memory_reach(25.0)


func _stage_drive() -> void:
	var player := _player()
	await Locations.fade_out(0.6)
	WorldClock.set_time_of_day("18:48")
	await Locations.go_to("amman", "airport_curb", false)
	var drive := DriveSequence.new()
	drive.name = "DriveSequence"
	add_child(drive)
	var run := drive.run.bind(player, Locations.world_root)
	run.call()
	await get_tree().process_frame
	await Locations.fade_in(0.8)
	await drive.finished
	DialogueManager.stop_ambient()
	set_meta("drive", drive)
	GameState.set_flag("arrived_abdoun")


func _stage_keys() -> void:
	var drive: DriveSequence = get_meta("drive") if has_meta("drive") else null
	await DialogueManager.play("mq01_keys", "conversation")
	RenderMode.grow_memory_reach(30.0)
	var player := _player()
	var car: Car = drive.car if drive else null
	if car:
		var out := car.global_position + car.global_basis.x * 2.1 + Vector3(0, 0.4, 0)
		car.set_interior_view(false)
		player.exit_vehicle(out, car.global_rotation.y + PI * 0.5)
		WorldStreamer.set_target(player)
		_drive_off(car)
	if drive:
		drive.set_process(false)
		for t in drive.traffic:
			if is_instance_valid(t.car):
				t.car.queue_free()
		drive.traffic.clear()
		if is_instance_valid(drive.corridor):
			drive.corridor.queue_free()
		drive.corridor = null
	_spawn_apartment_door()
	AudioDirector.set_ambience("city")
	_hint("Go up to the flat — third floor, the door with the jasmine", 4.0)


func _drive_off(car: Car) -> void:
	await get_tree().create_timer(2.0).timeout
	if not is_instance_valid(car):
		return
	AudioDirector.play_at("horn_short", car, 0.0)
	var start := WorldStreamer.to_global(car.global_position)
	var fwd := -car.global_basis.z
	var pts := PackedVector3Array()
	for i in 30:
		pts.append(start + fwd * i * 8.0)
	car.set_route(pts)
	car.max_speed_kmh = 40.0
	car.driving = true
	await car.arrived
	if is_instance_valid(car):
		car.queue_free()


func _spawn_apartment_door() -> void:
	var s: Dictionary = Locations.get_def("amman").get("spawns", {}).get("apartment_door", {})
	if s.is_empty():
		return
	var g := GeoProjection.to_world(float(s.lat), float(s.lon))
	g.y = WorldStreamer.surface_height(g)
	_apartment_door = Node3D.new()
	_apartment_door.name = "ApartmentDoor"
	Locations.world_root.add_child(_apartment_door)
	_apartment_door.global_position = WorldStreamer.to_local(g) + Vector3(0, 1.0, 0)
	var it := Interactable.attach(_apartment_door, "apartment_door", "Go up to the flat", "اطلع عالشقة", 3.5)
	it.interacted.connect(func(_b): Locations.go_to("apartment", "default"))
	var marker := Label3D.new()
	marker.text = "باب\nDOOR"
	marker.font = load("res://assets/ui/font_sign.tres")
	marker.font_size = 64
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.position.y = 2.2
	marker.modulate = Color(1, 0.8, 0.4)
	_apartment_door.add_child(marker)


## Debug: jump past the current stage (F8).
func debug_skip() -> void:
	var stage := QuestManager.get_stage(quest_id)
	match stage:
		"landing":
			GameState.set_flag("reached_passport")
		"passport":
			GameState.set_flag("passed_passport")
		"baggage":
			GameState.set_flag("got_bag")
		"arrivals":
			GameState.set_flag("reached_curb")
		"phone_call":
			if Phone.has_incoming():
				Phone.decline()
			GameState.set_flag("mohammed_called")
		"meet":
			GameState.set_flag("greeted_mohammed")
			GameState.set_flag("in_mohammed_car")
		"drive":
			var drive: DriveSequence = get_node_or_null("DriveSequence")
			if drive and drive.car:
				drive.car.jump_to(drive.car.total_length() - 1.0)
		"keys":
			Locations.go_to("apartment", "default")
		"home":
			GameState.set_flag("balcony_view")
