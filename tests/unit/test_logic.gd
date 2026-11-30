extends "res://tests/unit/test_base.gd"


func test_expressions_and_effects() -> void:
	var gs := al("GameState")
	gs.reset()
	check(ScriptContext.check(""), "empty condition is true")
	check(not ScriptContext.check("flag('x')"), "unset flag is false")
	ScriptContext.run(["set_flag('x')", "add_affinity('mohammed', 5)"])
	check(ScriptContext.check("flag('x') and affinity('mohammed') > 0"), "effects applied")
	check(ScriptContext.check("not flag('nope') or false"), "not/or")
	al("Relationships").reset()


func test_gendered_text() -> void:
	var line := {"ar": {"m": "إنت", "f": "إنتِ"}, "tr": "x", "en": {"m": "brother", "f": "sister"}}
	var m := DataUtil.resolve_line(line, "m", {})
	var f := DataUtil.resolve_line(line, "f", {})
	eq(m.en, "brother")
	eq(f.en, "sister")
	eq(f.ar, "إنتِ")
	eq(DataUtil.resolve("Hi {player}", "m", "Sami"), "Hi Sami")


func test_quest_branching_and_timer() -> void:
	var qm := al("QuestManager")
	var gs := al("GameState")
	gs.reset()
	qm.reset()
	qm.defs["t_quest"] = {"id": "t_quest", "type": "side", "start": "script", "stages": {
		"a": {"complete_when": "flag('go')", "next": "b"},
		"b": {"outcomes": [{"if": "flag('good')", "complete": "good"}, {"if": "flag('bad')", "fail": true}],
			"timer": {"minutes": 30, "on_expire": {"complete": "late"}}},
	}}
	check(qm.start("t_quest"), "starts")
	eq(qm.get_stage("t_quest"), "a")
	gs.set_flag("go")
	qm.evaluate_now()
	eq(qm.get_stage("t_quest"), "b", "advanced on flag")
	al("WorldClock").advance(31.0)
	check(qm.is_completed("t_quest"), "timer expiry completes")
	eq(qm.get_outcome("t_quest"), "late")
	qm.defs.erase("t_quest")
	qm.reset()


func test_side_quests_are_data_only() -> void:
	var qm := al("QuestManager")
	var sides := 0
	for id in qm.defs:
		if qm.defs[id].get("type") == "side":
			sides += 1
			check(qm.defs[id].has("design"), "%s has a design block" % id)
	check(sides >= 15, "15 side quest concepts (got %d)" % sides)
	check(qm.defs.has("mq01_homecoming"), "main quest present")


func test_dialogues_reference_valid_gotos() -> void:
	var dm := al("DialogueManager")
	for id in dm._dialogues:
		var lines: Array = dm._dialogues[id].lines
		var ids := {}
		for l in lines:
			if l.has("id"):
				ids[l.id] = true
		for l in lines:
			for g in _gotos(l):
				check(g == "end" or ids.has(g), "%s: goto '%s' exists" % [id, g])
			for k in ["ar", "tr", "en"]:
				if l.has("en"):
					check(l.has(k), "%s: line has %s" % [id, k])


func _gotos(l: Dictionary) -> Array:
	var out := []
	if l.has("goto"):
		out.append(l.goto)
	for c in l.get("choices", []):
		if c.has("goto"):
			out.append(c.goto)
	for b in l.get("branch", []):
		if b.has("goto"):
			out.append(b.goto)
	return out


func test_availability_respects_schedule_and_prayer() -> void:
	var rel := al("Relationships")
	var clock := al("WorldClock")
	rel.reset()
	clock.reset()
	clock.set_time_of_day("03:00")
	check(not rel.is_available("mohammed").available, "Mohammed asleep at 3am")
	# Friday Jumu'ah window.
	clock.advance(24 * 60)
	var t: Dictionary = clock.prayer_times()
	clock.set_time_of_day(DataUtil.format_clock(t.dhuhr))
	eq(rel.is_available("mohammed").status, "jumuah", "Friday prayer")
	clock.reset()


func test_meals_raise_affinity() -> void:
	var rel := al("Relationships")
	rel.reset()
	var before: float = rel.get_affinity("mohammed")
	al("Meals").eat("mansaf", ["mohammed"])
	check(rel.get_affinity("mohammed") > before + 10.0, "mansaf together is a big affinity boost (loved dish, communal)")
	check(al("GameState").get_flag("ate_mansaf_with_mohammed"), "flag set")
	rel.reset()
	al("Meals").reset()
	al("WorldClock").reset()


func test_save_load_round_trip() -> void:
	var gs := al("GameState")
	gs.reset()
	gs.set_flag("roundtrip", 42)
	al("Relationships").add_affinity("layla", 7)
	check(gs.save_game("unit_test") == OK, "saved")
	gs.reset()
	al("Relationships").reset()
	var data: Variant = DataUtil.load_json(gs.save_path("unit_test"))
	check(data is Dictionary and data.version == 1, "versioned save")
	eq(int(data.state.flags.roundtrip), 42, "flag persisted")
	near(float(data.relationships.layla.affinity), 12.0, 0.01, "affinity persisted")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(gs.save_path("unit_test")))
	al("Relationships").reset()


func test_red_light_choices_cost_money() -> void:
	var gs := al("GameState")
	gs.money = 10.0
	ScriptContext.run(["pay(1)", "give('water_bottle')"])
	near(gs.money, 9.0, 0.001, "1 JD for the water")
	check(gs.inventory.get("water_bottle", 0) >= 1, "got the bottle")
	check(not ScriptContext.get_instance().pay(50.0), "can't pay what you don't have")
	near(gs.money, 9.0, 0.001, "money unchanged after a failed payment")
	var d: Dictionary = al("DialogueManager").get_dialogue("mq01_redlight")
	check(not d.is_empty(), "red light dialogue loads")
	var choice_line: Dictionary = {}
	for l in d.lines:
		if l.has("choices"):
			choice_line = l
	eq(choice_line.choices.size(), 5, "five ways to answer the water seller")


func test_eateries_sell_and_feed() -> void:
	var gs := al("GameState")
	gs.money = 5.0
	gs.flags.erase("ate_shawarma")
	ScriptContext.run(["pay(1.25)", "eat('shawarma')"])
	near(gs.money, 3.75, 0.001, "paid for the sandwich")
	check(gs.get_flag("ate_shawarma"), "ate it")
	var dm := al("DialogueManager")
	for id in ["eat_shawarma", "eat_falafel", "eat_knafeh", "city_shepherd"]:
		check(dm.has_dialogue(id), "%s dialogue exists" % id)
	var eats: Array = al("Locations").get_def("amman").get("eateries", [])
	check(eats.size() >= 3, "three eateries in the city")
