class_name ScriptContext
extends RefCounted
## Evaluates the small expression language used in quest/dialogue/schedule data.
##
## Data files contain strings like:
##   "if": "affinity('mohammed') >= 20 and not is_friday()"
##   "do": ["add_affinity('mohammed', 5)", "set_flag('ate_mansaf')"]
## Every public method below is callable from those strings. Keep them small,
## side-effect free for queries, and documented in docs/DATA_FORMATS.md.

static var _instance: ScriptContext
static var _cache: Dictionary = {}


static func get_instance() -> ScriptContext:
	if _instance == null:
		_instance = ScriptContext.new()
	return _instance


## Evaluates a condition string. Empty / null means "true".
static func check(expr: Variant) -> bool:
	if expr == null:
		return true
	if expr is bool:
		return expr
	var s := str(expr).strip_edges()
	if s.is_empty():
		return true
	return bool(evaluate(s, false))


## Runs one effect string or an array of them.
static func run(effects: Variant) -> void:
	if effects == null:
		return
	if effects is String:
		if not effects.strip_edges().is_empty():
			evaluate(effects, null)
		return
	for e in effects:
		run(e)


static func evaluate(source: String, fallback: Variant = null) -> Variant:
	var expr: Expression = _cache.get(source)
	if expr == null:
		expr = Expression.new()
		var err := expr.parse(source)
		if err != OK:
			push_error("ScriptContext: cannot parse '%s': %s" % [source, expr.get_error_text()])
			return fallback
		_cache[source] = expr
	var result: Variant = expr.execute([], get_instance(), true)
	if expr.has_execute_failed():
		push_error("ScriptContext: failed to run '%s': %s" % [source, expr.get_error_text()])
		return fallback
	return result


# --- helpers -------------------------------------------------------------------

func _autoload(autoload_name: String) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.root.get_node_or_null(autoload_name)


# --- queries -------------------------------------------------------------------

func flag(flag_name: String) -> Variant:
	return _autoload("GameState").get_flag(flag_name)


func get_var(var_name: String) -> Variant:
	return _autoload("GameState").get_var(var_name)


func gender() -> String:
	return _autoload("GameState").gender()


func affinity(character_id: String) -> float:
	return _autoload("Relationships").get_affinity(character_id)


func mood(character_id: String) -> float:
	return _autoload("Relationships").get_mood(character_id)


func available(character_id: String) -> bool:
	return _autoload("Relationships").is_available(character_id).available


func hour() -> int:
	return _autoload("WorldClock").hour()


func minute_of_day() -> int:
	return int(_autoload("WorldClock").minute_of_day())


## True when the clock is in [from_hour, to_hour). Wraps past midnight (22 -> 3).
func time_between(from_hour: float, to_hour: float) -> bool:
	var h: float = _autoload("WorldClock").minute_of_day() / 60.0
	if from_hour <= to_hour:
		return h >= from_hour and h < to_hour
	return h >= from_hour or h < to_hour


func weekday() -> String:
	return _autoload("WorldClock").weekday_name()


func is_friday() -> bool:
	return _autoload("WorldClock").weekday_name() == "fri"


func is_weekend() -> bool:
	var d: String = _autoload("WorldClock").weekday_name()
	return d == "fri" or d == "sat"


func ramadan() -> bool:
	return bool(_autoload("GameState").get_var("ramadan"))


func prayer_now() -> String:
	return _autoload("WorldClock").current_prayer_window()


func day() -> int:
	return _autoload("WorldClock").day_index()


func quest_active(quest_id: String) -> bool:
	return _autoload("QuestManager").is_active(quest_id)


func quest_done(quest_id: String) -> bool:
	return _autoload("QuestManager").is_completed(quest_id)


func quest_outcome(quest_id: String) -> String:
	return _autoload("QuestManager").get_outcome(quest_id)


func quest_stage(quest_id: String) -> String:
	return _autoload("QuestManager").get_stage(quest_id)


func location() -> String:
	return _autoload("GameState").current_location


func has_item(item_id: String, count: int = 1) -> bool:
	return int(_autoload("GameState").inventory.get(item_id, 0)) >= count


func ate_with(character_id: String) -> int:
	return int(_autoload("Meals").times_eaten_with(character_id))


func money() -> float:
	return float(_autoload("GameState").money)


func nostalgic() -> bool:
	return _autoload("RenderMode").is_nostalgic()


# --- effects -------------------------------------------------------------------

func set_flag(flag_name: String, value: Variant = true) -> bool:
	_autoload("GameState").set_flag(flag_name, value)
	return true


func set_var(var_name: String, value: Variant) -> bool:
	_autoload("GameState").set_var(var_name, value)
	return true


func add_affinity(character_id: String, delta: float) -> bool:
	_autoload("Relationships").add_affinity(character_id, delta)
	return true


func add_mood(character_id: String, delta: float) -> bool:
	_autoload("Relationships").add_mood(character_id, delta)
	return true


func meet(character_id: String) -> bool:
	_autoload("Relationships").mark_met(character_id)
	return true


func unlock_contact(character_id: String) -> bool:
	_autoload("Relationships").unlock_contact(character_id)
	return true


func start_quest(quest_id: String) -> bool:
	return _autoload("QuestManager").start(quest_id)


func goto_stage(quest_id: String, stage_id: String) -> bool:
	_autoload("QuestManager").enter_stage(quest_id, stage_id)
	return true


func complete_quest(quest_id: String, outcome: String = "done") -> bool:
	_autoload("QuestManager").complete(quest_id, outcome)
	return true


func fail_quest(quest_id: String) -> bool:
	_autoload("QuestManager").fail(quest_id)
	return true


func give(item_id: String, count: int = 1) -> bool:
	_autoload("GameState").give_item(item_id, count)
	return true


func take(item_id: String, count: int = 1) -> bool:
	return _autoload("GameState").take_item(item_id, count)


func pay(amount: float) -> bool:
	var ok: bool = _autoload("GameState").pay(amount)
	if ok:
		_autoload("AudioDirector").play_sfx("coin", -4.0)
		_autoload("EventBus").notify.emit("-%s JD" % str(snappedf(amount, 0.01)))
	return ok


## Eat a dish here and now (Meals: clock advances, "Sahtein" toast).
func eat(dish_id: String) -> bool:
	_autoload("Meals").eat(dish_id, [], str(_autoload("Locations").current_id))
	return true


func notify(text: String) -> bool:
	_autoload("EventBus").notify.emit(text)
	return true


func grow_memory(meters: float) -> bool:
	_autoload("RenderMode").grow_memory_reach(meters)
	return true


func send_text(character_id: String, arabizi: String, english: String) -> bool:
	_autoload("Phone").receive_message(character_id, arabizi, english)
	return true
