extends SceneTree
## End-to-end bot for the opening (mq01): plays it from landing to the
## balcony, auto-advancing dialogue and picking first choices, and fails if
## the quest doesn't complete. With a renderer it also screenshots each stage.
## (Untyped on purpose: --script files compile before autoloads exist, so they
## must not reference game classes that use autoload names.)
##
##   godot --headless --path . --script res://tests/e2e_opening.gd -- --new-game
##   xvfb-run -a godot --path . --resolution 1280x720 --script res://tests/e2e_opening.gd -- --new-game --shots

const QUEST := "mq01_homecoming"
const TIMEOUT := 900.0

var _t := 0.0
var _stage := ""
var _stage_t := 0.0
var _shots := false
var _shot_taken: Dictionary = {}
var _did: Dictionary = {}
var _log: PackedStringArray = []
var _errors := 0


func _initialize() -> void:
	_shots = OS.get_cmdline_user_args().has("--shots")
	change_scene_to_file("res://scenes/main.tscn")


func _al(n: String) -> Node:
	return root.get_node(n)


func _process(delta: float) -> bool:
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	_t += real_delta
	_stage_t += real_delta
	if _t > TIMEOUT:
		return _finish(false, "timeout in stage '%s'" % _stage)
	var qm := _al("QuestManager")
	if qm.is_completed(QUEST):
		if _shots and not _shot_taken.has("done"):
			_shot_taken["done"] = true
			_snap("99_done")
		return _finish(true, "quest completed with outcome '%s'" % qm.get_outcome(QUEST))
	var stage: String = qm.get_stage(QUEST)
	if stage != _stage:
		_log.append("%6.1fs  stage -> %s" % [_t, stage])
		print("[e2e] %6.1fs stage -> %s" % [_t, stage])
		_stage = stage
		_stage_t = 0.0
	_auto_dialogue()
	if _stage_t > 2.5 and _shots and not _shot_taken.has(stage) and not _al("Locations").busy:
		_shot_taken[stage] = true
		_snap("%02d_%s" % [_shot_taken.size(), stage])
	_drive_stage(stage)
	return false


func _auto_dialogue() -> void:
	var dm := _al("DialogueManager")
	if dm._waiting_choice:
		dm.choose(0)
	elif dm._waiting_advance and Time.get_ticks_msec() / 1000.0 - dm._line_shown_at > 0.4:
		dm.advance()


func _player() -> Node3D:
	return _al("Locations").player


func _once(key: String) -> bool:
	if _did.has(key):
		return false
	_did[key] = true
	return true


func _drive_stage(stage: String) -> void:
	var loc := _al("Locations")
	if loc.busy or _stage_t < 1.0:
		return
	var p := _player()
	var scene: Node = loc.current_node
	match stage:
		"landing":
			if loc.current_id == "airport" and _once("to_passport"):
				p.teleport(Vector3(0, 0.3, 80), PI)
		"passport":
			if _once("talk_officer"):
				p.teleport(Vector3(0, 0.3, 91.5), PI)
				var officer := _find_interactable("npc_")
				if officer:
					officer.interact(p)
		"baggage":
			if _once("to_belt"):
				p.teleport(Vector3(6.5, 0.3, 122), PI * 0.5)
			if scene and scene.get("player_bag") and is_instance_valid(scene.player_bag) and _once("grab"):
				var it: Node = scene.player_bag.get_node_or_null("Interactable_player_bag")
				if it:
					it.interact(p)
		"arrivals":
			if _once("to_curb"):
				p.teleport(Vector3(0, 0.3, 194), PI)
		"phone_call":
			if _al("Phone").has_incoming() and _once("answer"):
				_al("Phone").answer()
		"meet":
			if scene and scene.get("mohammed") and is_instance_valid(scene.mohammed):
				if not _al("GameState").get_flag("greeted_mohammed") and _once("greet"):
					p.teleport(scene.mohammed.global_position + Vector3(1.2, 0.2, 0), 0)
					scene.mohammed.interactable.interact(p)
				elif _al("GameState").get_flag("greeted_mohammed") and _once("door"):
					scene.mohammed_car.door.interact(p)
		"drive":
			Engine.time_scale = 1.0 if _shots and _stage_t < 8.0 else 8.0
			var ds := root.find_child("DriveSequence", true, false)
			if ds and ds.get("red_phase") != null:
				var ph: String = ds.red_phase
				if _once("red_" + ph):
					_log.append("%6.1fs  red light -> %s" % [_t, ph if ph != "" else "waiting"])
					print("[e2e] %6.1fs red light -> %s" % [_t, ph])
					if _shots and ph == "talk":
						Engine.time_scale = 1.0
						_snap("redlight_talk")
				if ph in ["approach", "stopped", "talk"]:
					Engine.time_scale = 1.0 if _shots else 4.0
				if ds.car and _once("car_y_%d" % int(_stage_t / 10.0)):
					var c: Node3D = ds.car
					var hit := _ground_gap(c)
					print("[e2e] %6.1fs car s=%.0f ground gap=%.2f m" % [_t, c.s, hit])
		"keys":
			Engine.time_scale = 1.0
			if _stage_t > 3.0 and not _al("DialogueManager").is_in_conversation():
				var door := _find_interactable("apartment_door")
				if door and _once("door_flat"):
					door.interact(p)
		"home":
			if loc.current_id == "apartment" and _stage_t > 1.5:
				if _once("fridge"):
					var f := _find_interactable("fridge")
					if f:
						f.interact(p)
				elif _stage_t > 4.0 and not _al("DialogueManager").is_in_conversation() and _once("balcony"):
					var v := _find_interactable("balcony_view")
					if v:
						# Step out onto the balcony (it's in the real building now).
						p.teleport(v.global_position + Vector3(0.6, -0.9, 0), PI * 0.5)
						v.interact(p)


## Height of the car above the surface under it (should stay ~0).
func _ground_gap(c: Node3D) -> float:
	var space: PhysicsDirectSpaceState3D = c.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(c.global_position + Vector3(0, 6, 0), c.global_position + Vector3(0, -30, 0))
	q.collision_mask = 1
	var hit := space.intersect_ray(q)
	return INF if hit.is_empty() else c.global_position.y - hit.position.y


func _find_interactable(id_prefix: String) -> Node:
	for n in get_nodes_in_group("interactable"):
		if str(n.get("id")).begins_with(id_prefix) and n.can_interact():
			return n
	return null


func _snap(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("res://tests/output/e2e_%s.png" % name)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if not FileAccess.file_exists(path.get_base_dir().path_join(".gdignore")):
		FileAccess.open(path.get_base_dir().path_join(".gdignore"), FileAccess.WRITE)
	img.save_png(path)
	print("[e2e] screenshot ", path.get_file())


func _finish(ok: bool, msg: String) -> bool:
	Engine.time_scale = 1.0
	print("[e2e] %s — %s (%.1fs)" % ["PASS" if ok else "FAIL", msg, _t])
	quit(0 if ok else 1)
	return true
