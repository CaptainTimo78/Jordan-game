extends Node
## Food as a mechanic. Dishes live in data/food/dishes.json.
##
## Eating with friends raises affinity (more if it's a dish they love, more
## for communal meals like mansaf), lifts mood, sets flags that unlock
## dialogue ("ate_mansaf_with_mohammed"), and respects when food is actually
## served — falafel in the morning, shawarma at 2am, mansaf at Friday lunch.

var dishes: Dictionary = {}
var history: Array = []   # [{dish, companions, day, minute, place}]


func _ready() -> void:
	var data: Variant = DataUtil.load_json("res://data/food/dishes.json")
	if data is Dictionary:
		for d in data.get("dishes", []):
			dishes[d.id] = d


func reset() -> void:
	history.clear()


func get_dish(dish_id: String) -> Dictionary:
	return dishes.get(dish_id, {})


func dish_name(dish_id: String, lang := "en") -> String:
	var n: Variant = get_dish(dish_id).get("name", dish_id)
	return str(n.get(lang, n.get("en", dish_id))) if n is Dictionary else str(n)


## Is this dish normally eaten right now? (Ramadan shifts meals to iftar/suhoor.)
func is_served_now(dish_id: String) -> bool:
	var d := get_dish(dish_id)
	if d.is_empty():
		return false
	if GameState.get_var("ramadan") and d.get("fasting_hours_closed", true):
		var t := WorldClock.prayer_times()
		var m := WorldClock.minute_of_day()
		if m > t.fajr and m < t.maghrib:
			return false
	for w in d.get("served", [{"from": "00:00", "to": "24:00"}]):
		if not Relationships._day_matches(str(w.get("days", "*")), WorldClock.weekday_name()):
			continue
		var from := DataUtil.parse_clock(str(w.from))
		var to := DataUtil.parse_clock(str(w.to))
		var m2 := WorldClock.minute_of_day()
		if (from <= to and m2 >= from and m2 < to) or (from > to and (m2 >= from or m2 < to)):
			return true
	return false


## Eat a dish, optionally with companions. Returns a summary for UI.
func eat(dish_id: String, companions: Array = [], place := "") -> Dictionary:
	var d := get_dish(dish_id)
	if d.is_empty():
		push_error("Meals: unknown dish %s" % dish_id)
		return {}
	var gains := {}
	var communal := float(d.get("communal_bonus", 1.0)) if companions.size() > 0 else 1.0
	for c in companions:
		var cdef := Relationships.get_def(c)
		var bonus := float(d.get("affinity", 2.0)) * communal
		if cdef.get("loves_food", []).has(dish_id):
			bonus *= 1.6
		Relationships.add_affinity(c, bonus)
		Relationships.add_mood(c, 0.15)
		GameState.set_flag("ate_%s_with_%s" % [dish_id, c])
		gains[c] = bonus
	GameState.set_flag("ate_" + dish_id)
	history.append({"dish": dish_id, "companions": companions.duplicate(), "day": WorldClock.day_index(),
		"minute": WorldClock.total_minutes, "place": place})
	WorldClock.advance(float(d.get("minutes", 20)))
	AudioDirector.play_sfx("eat")
	EventBus.meal_eaten.emit(dish_id, companions)
	EventBus.notify.emit("Sahtein — %s" % dish_name(dish_id))
	return {"dish": dish_id, "gains": gains}


func times_eaten_with(character_id: String) -> int:
	var n := 0
	for h in history:
		if h.companions.has(character_id):
			n += 1
	return n


func serialize() -> Dictionary:
	return {"history": history.duplicate(true)}


func deserialize(data: Dictionary) -> void:
	history = data.get("history", []).duplicate(true)
