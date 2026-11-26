extends Node
## Friends and NPCs: affinity (long-term), mood (short-term), availability.
##
## Character definitions live in data/characters/*.json. Availability combines
## the character's weekly schedule, prayer windows (scaled by how devout they
## are), Ramadan, and their current mood toward the player.

var characters: Dictionary = {}   # id -> definition (read-only data)
var state: Dictionary = {}        # id -> {affinity, mood, met, contact, last_call_minute, calls_this_hour}


func _ready() -> void:
	characters = DataUtil.load_json_dir("res://data/characters")
	characters.erase("player")
	reset()
	WorldClock.hour_changed.connect(_on_hour)


func reset() -> void:
	state = {}
	for id in characters:
		var c: Dictionary = characters[id]
		state[id] = {
			"affinity": float(c.get("affinity_start", 0.0)),
			"mood": float(c.get("mood_baseline", 0.3)),
			"met": bool(c.get("met_at_start", false)),
			"contact": bool(c.get("contact_at_start", false)),
			"calls_recent": 0,
		}


func has_character(id: String) -> bool:
	return characters.has(id)


func get_def(id: String) -> Dictionary:
	return characters.get(id, {})


func display_name(id: String, lang := "en") -> String:
	if id == "player":
		return GameState.player_name(lang)
	var n: Variant = get_def(id).get("name", id)
	if n is Dictionary:
		return str(n.get(lang, n.get("en", id)))
	return str(n)


func get_affinity(id: String) -> float:
	return float(state.get(id, {}).get("affinity", 0.0))


func get_mood(id: String) -> float:
	return float(state.get(id, {}).get("mood", 0.0))


## Affinity is clamped to [-100, 100]. Mood moves a little with it.
func add_affinity(id: String, delta: float) -> void:
	if not state.has(id):
		push_warning("Relationships: unknown character %s" % id)
		return
	var s: Dictionary = state[id]
	s.affinity = clampf(float(s.affinity) + delta, -100.0, 100.0)
	s.mood = clampf(float(s.mood) + delta * 0.02, -1.0, 1.0)
	EventBus.affinity_changed.emit(id, s.affinity, delta)
	EventBus.state_changed.emit("affinity:" + id)


func add_mood(id: String, delta: float) -> void:
	if not state.has(id):
		return
	state[id].mood = clampf(float(state[id].mood) + delta, -1.0, 1.0)
	EventBus.state_changed.emit("mood:" + id)


func mark_met(id: String) -> void:
	if state.has(id):
		state[id].met = true
		EventBus.state_changed.emit("met:" + id)


func unlock_contact(id: String) -> void:
	if state.has(id) and not state[id].contact:
		state[id].contact = true
		EventBus.notify.emit("New contact: %s" % display_name(id))
		EventBus.state_changed.emit("contact:" + id)


func is_contact(id: String) -> bool:
	return bool(state.get(id, {}).get("contact", false))


func contacts() -> Array:
	var out: Array = []
	for id in characters:
		if is_contact(id):
			out.append(id)
	out.sort_custom(func(a, b): return get_affinity(a) > get_affinity(b))
	return out


## Returns {available: bool, status: String, reason: String}.
## status is a machine-readable key, reason is player-facing text.
func is_available(id: String) -> Dictionary:
	var c := get_def(id)
	if c.is_empty():
		return {"available": false, "status": "unknown", "reason": "Unknown number."}
	var mood := get_mood(id)
	if mood < -0.6:
		return {"available": false, "status": "upset", "reason": "%s isn't picking up. Give them some space." % display_name(id)}

	var prayer := WorldClock.current_prayer_window()
	var devout := float(c.get("devout", 0.5))
	if prayer == "jumuah" and devout >= 0.3:
		return {"available": false, "status": "jumuah", "reason": "It's Friday prayer. Try after Jumu'ah."}
	if prayer != "" and prayer != "jumuah" and devout >= 0.75:
		return {"available": false, "status": "praying", "reason": "%s is praying. Try again in a bit." % display_name(id)}

	if GameState.get_var("ramadan"):
		var t := WorldClock.prayer_times()
		var m := WorldClock.minute_of_day()
		if m > t.maghrib - 30.0 and m < t.maghrib + 25.0:
			return {"available": false, "status": "iftar", "reason": "It's iftar time — everyone's at the table."}

	var block := _current_schedule_block(c)
	if not block.is_empty() and not bool(block.get("answers_phone", true)):
		return {"available": false, "status": str(block.get("status", "busy")),
			"reason": str(block.get("reason", "%s is busy." % display_name(id)))}
	return {"available": true, "status": str(block.get("status", "free")), "reason": ""}


func _current_schedule_block(c: Dictionary) -> Dictionary:
	var day := WorldClock.weekday_name()
	var m := WorldClock.minute_of_day()
	for block in c.get("schedule", []):
		if not _day_matches(str(block.get("days", "*")), day):
			continue
		var from := DataUtil.parse_clock(str(block.get("from", "00:00")))
		var to := DataUtil.parse_clock(str(block.get("to", "24:00")))
		var inside := (m >= from and m < to) if from <= to else (m >= from or m < to)
		if inside and ScriptContext.check(block.get("if")):
			return block
	return {}


static func _day_matches(spec: String, day: String) -> bool:
	if spec == "*" or spec == "":
		return true
	var order := ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]
	for part in spec.split(","):
		part = part.strip_edges()
		if part.contains("-"):
			var ends := part.split("-")
			var a := order.find(ends[0])
			var b := order.find(ends[1])
			var i := order.find(day)
			if a <= b and i >= a and i <= b:
				return true
			if a > b and (i >= a or i <= b):
				return true
		elif part == day:
			return true
	return false


## Called whenever the player phones someone; calling too often annoys people.
func register_call(id: String) -> void:
	if not state.has(id):
		return
	state[id].calls_recent = int(state[id].calls_recent) + 1
	if state[id].calls_recent > 3:
		add_mood(id, -0.15)


func _on_hour(_h: int) -> void:
	# Mood relaxes toward each character's baseline; call spam is forgotten.
	for id in state:
		var base := float(get_def(id).get("mood_baseline", 0.3))
		state[id].mood = lerpf(float(state[id].mood), base, 0.15)
		state[id].calls_recent = 0


func serialize() -> Dictionary:
	return state.duplicate(true)


func deserialize(data: Dictionary) -> void:
	reset()
	for id in data:
		if state.has(id):
			state[id].merge(data[id], true)
