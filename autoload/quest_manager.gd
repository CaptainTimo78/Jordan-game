extends Node
## Data-driven quests (data/quests/**/*.json).
##
## A quest is a set of named stages. A stage advances when its `complete_when`
## expression becomes true, through branching `outcomes`, through a timer, or
## when a director script / effect calls goto_stage(). Prerequisites are
## expressions too, so side quests unlock from flags, affinity, time, Ramadan...
## Optional "director" scripts (Node) run cutscene-y logic for a quest.
## Schema: docs/DATA_FORMATS.md

const QUEST_DIR := "res://data/quests"

var defs: Dictionary = {}
var states: Dictionary = {}
var _directors: Dictionary = {}
var _eval_queued := false
var _evaluating := false


func _ready() -> void:
	defs = DataUtil.load_json_dir(QUEST_DIR)
	EventBus.state_changed.connect(func(_r): _queue_eval())
	EventBus.location_entered.connect(func(_l): _queue_eval())
	EventBus.dialogue_finished.connect(func(_d): _queue_eval())
	WorldClock.minute_tick.connect(_on_minute)


func reset() -> void:
	for id in _directors:
		if is_instance_valid(_directors[id]):
			_directors[id].queue_free()
	_directors.clear()
	states.clear()


# --- queries -------------------------------------------------------------------------

func get_state(id: String) -> Dictionary:
	return states.get(id, {})


func is_active(id: String) -> bool:
	return get_state(id).get("status", "") == "active"


func is_completed(id: String) -> bool:
	return get_state(id).get("status", "") == "completed"


func get_outcome(id: String) -> String:
	return str(get_state(id).get("outcome", ""))


func get_stage(id: String) -> String:
	return str(get_state(id).get("stage", ""))


func active_quests() -> Array:
	var out: Array = []
	for id in states:
		if is_active(id):
			out.append(id)
	return out


func available_quests() -> Array:
	var out: Array = []
	for id in defs:
		if states.has(id):
			continue
		var q: Dictionary = defs[id]
		if q.get("implemented", true) and ScriptContext.check(q.get("prerequisites")):
			out.append(id)
	return out


func stage_def(id: String, stage_id := "") -> Dictionary:
	if stage_id == "":
		stage_id = get_stage(id)
	return defs.get(id, {}).get("stages", {}).get(stage_id, {})


## Localized objective text of the most relevant active quest.
func current_objective(lang := "en") -> String:
	var best := ""
	for id in active_quests():
		var stage := stage_def(id)
		var obj: Variant = stage.get("objective")
		if obj == null:
			continue
		var text := DataUtil.resolve(obj.get(lang, obj.get("en", "")) if obj is Dictionary else obj, GameState.gender())
		if defs[id].get("type", "side") == "main":
			return text
		if best == "":
			best = text
	return best


func current_marker() -> String:
	for id in active_quests():
		var m: String = stage_def(id).get("marker", "")
		if m != "":
			return m
	return ""


# --- control -------------------------------------------------------------------------

func start(id: String) -> bool:
	if not defs.has(id):
		push_error("QuestManager: unknown quest %s" % id)
		return false
	if is_active(id) or is_completed(id):
		return false
	var q: Dictionary = defs[id]
	states[id] = {"status": "active", "stage": "", "stage_minute": WorldClock.total_minutes,
		"started_minute": WorldClock.total_minutes, "outcome": ""}
	_spawn_director(id)
	EventBus.quest_started.emit(id)
	if q.get("type", "side") != "main":
		EventBus.notify.emit("New: %s" % _title(id))
	ScriptContext.run(q.get("on_start"))
	var first: String = q.get("start_stage", "")
	if first == "":
		var stages: Dictionary = q.get("stages", {})
		first = stages.keys()[0] if not stages.is_empty() else ""
	if first != "":
		enter_stage(id, first)
	return true


func enter_stage(id: String, stage_id: String) -> void:
	if not is_active(id):
		return
	var q: Dictionary = defs[id]
	if not q.get("stages", {}).has(stage_id):
		push_error("QuestManager: %s has no stage %s" % [id, stage_id])
		return
	var st: Dictionary = states[id]
	st.stage = stage_id
	st.stage_minute = WorldClock.total_minutes
	var stage: Dictionary = q.stages[stage_id]
	ScriptContext.run(stage.get("on_enter"))
	EventBus.quest_stage_entered.emit(id, stage_id)
	var director: Node = _directors.get(id)
	if is_instance_valid(director) and director.has_method("on_stage_entered"):
		director.call_deferred("on_stage_entered", stage_id)
	EventBus.objective_changed.emit(current_objective())
	_queue_eval()


func complete(id: String, outcome := "done") -> void:
	if not is_active(id):
		return
	var st: Dictionary = states[id]
	st.status = "completed"
	st.outcome = outcome
	var q: Dictionary = defs[id]
	ScriptContext.run(q.get("on_complete"))
	var per_outcome: Dictionary = q.get("outcome_effects", {})
	ScriptContext.run(per_outcome.get(outcome))
	_free_director(id)
	EventBus.quest_completed.emit(id, outcome)
	if q.get("type", "side") != "main":
		EventBus.notify.emit("Done: %s" % _title(id))
	EventBus.objective_changed.emit(current_objective())
	_queue_eval()


func fail(id: String) -> void:
	if not is_active(id):
		return
	states[id].status = "failed"
	ScriptContext.run(defs[id].get("on_fail"))
	_free_director(id)
	EventBus.quest_failed.emit(id)
	EventBus.objective_changed.emit(current_objective())
	_queue_eval()


## Runs auto-start checks. Call after a new game / load.
func evaluate_now() -> void:
	_eval_queued = false
	_evaluate()


# --- evaluation ----------------------------------------------------------------------

func _queue_eval() -> void:
	if _eval_queued:
		return
	_eval_queued = true
	call_deferred("_deferred_eval")


func _deferred_eval() -> void:
	if _eval_queued:
		_eval_queued = false
		_evaluate()


func _evaluate() -> void:
	if _evaluating:
		_queue_eval()
		return
	_evaluating = true
	for _pass in 8:
		var changed := false
		for id in active_quests():
			if _evaluate_stage(id):
				changed = true
		for id in defs:
			if states.has(id):
				continue
			var q: Dictionary = defs[id]
			if q.get("start", "offer") == "auto" and q.get("implemented", true) \
					and ScriptContext.check(q.get("prerequisites")):
				start(id)
				changed = true
		if not changed:
			break
	_evaluating = false


func _evaluate_stage(id: String) -> bool:
	var stage := stage_def(id)
	if stage.is_empty():
		return false
	if stage.has("outcomes"):
		for o in stage["outcomes"]:
			if ScriptContext.check(o.get("if")):
				_apply_outcome(id, o)
				return true
		return false
	if stage.has("complete_when") and ScriptContext.check(stage["complete_when"]):
		_apply_outcome(id, stage)
		return true
	return false


func _apply_outcome(id: String, o: Dictionary) -> void:
	ScriptContext.run(o.get("do"))
	if o.has("next"):
		enter_stage(id, str(o["next"]))
	elif o.has("complete"):
		complete(id, str(o["complete"]))
	elif o.has("fail"):
		fail(id)
	else:
		complete(id)


func _on_minute(_m: float) -> void:
	for id in active_quests():
		var stage := stage_def(id)
		var timer: Dictionary = stage.get("timer", {})
		if timer.is_empty():
			continue
		var elapsed := WorldClock.total_minutes - float(states[id].stage_minute)
		if elapsed >= float(timer.get("minutes", 60)):
			_apply_outcome(id, timer.get("on_expire", {"fail": true}))


# --- directors -------------------------------------------------------------------------

func _spawn_director(id: String) -> void:
	var path: String = defs[id].get("director", "")
	if path == "" or not ResourceLoader.exists(path):
		return
	var script: Script = load(path)
	var node: Node = script.new()
	node.name = "Director_" + id
	if "quest_id" in node:
		node.quest_id = id
	add_child(node)
	_directors[id] = node


func _free_director(id: String) -> void:
	var d: Node = _directors.get(id)
	if is_instance_valid(d):
		d.queue_free()
	_directors.erase(id)


func get_director(id: String) -> Node:
	return _directors.get(id)


func _title(id: String) -> String:
	var t: Variant = defs.get(id, {}).get("title", id)
	return str(t.get("en", id)) if t is Dictionary else str(t)


# --- persistence -------------------------------------------------------------------------

func serialize() -> Dictionary:
	return states.duplicate(true)


func deserialize(data: Dictionary) -> void:
	reset()
	states = data.duplicate(true)
	for id in active_quests():
		_spawn_director(id)
		var d: Node = _directors.get(id)
		if is_instance_valid(d) and d.has_method("on_restored"):
			d.call_deferred("on_restored", get_stage(id))
	EventBus.objective_changed.emit(current_objective())
