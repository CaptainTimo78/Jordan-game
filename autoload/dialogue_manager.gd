extends Node
## Runs dialogue files from data/dialogue/*.json.
##
## Modes:
##   "conversation" – blocking; player advances lines, picks choices with cursor/1-4.
##   "phone"        – like conversation, shown in the phone call UI.
##   "ambient"      – non-blocking subtitles that auto-advance (Mohammed talking
##                    while driving). Choices time out to a default.
##
## Lines carry Arabic (ar), transliteration (tr) and English (en). Any of them
## may be {"m": ..., "f": ...} for the player's grammatical gender.
## See docs/DATA_FORMATS.md for the full schema.

signal line_started(line: Dictionary)
signal choices_presented(choices: Array, timeout: float)
signal line_cleared(mode: String)
signal conversation_started(dialogue_id: String, mode: String)
signal conversation_ended(dialogue_id: String, mode: String)

const DIALOGUE_DIR := "res://data/dialogue"

var _dialogues: Dictionary = {}
var _blocking_id := ""
var _blocking_mode := ""
var _ambient_id := ""
var _ambient_token := 0
var _waiting_advance := false
var _waiting_choice := false
var _choice_result := -1
var _choice_options: Array = []
var _line_shown_at := 0.0

signal _advanced
signal _chosen


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_dialogues = DataUtil.load_json_dir(DIALOGUE_DIR)


func has_dialogue(dialogue_id: String) -> bool:
	return _dialogues.has(dialogue_id)


func get_dialogue(dialogue_id: String) -> Dictionary:
	return _dialogues.get(dialogue_id, {})


func is_in_conversation() -> bool:
	return _blocking_id != ""


func is_ambient_playing() -> bool:
	return _ambient_id != ""


func _process(_delta: float) -> void:
	if _waiting_choice:
		for i in 4:
			if Input.is_action_just_pressed("choice_%d" % (i + 1)):
				choose(i)
				return
	if _waiting_advance and Time.get_ticks_msec() / 1000.0 - _line_shown_at > 0.2:
		if Input.is_action_just_pressed("advance_dialogue"):
			advance()


func advance() -> void:
	if _waiting_advance:
		_waiting_advance = false
		_advanced.emit()


## Index into the list given by choices_presented.
func choose(index: int) -> void:
	if not _waiting_choice or index < 0 or index >= _choice_options.size():
		return
	if _choice_options[index].get("locked", false):
		AudioDirector.play_sfx("ui", -6.0, 0.6)
		return
	_waiting_choice = false
	_choice_result = index
	_chosen.emit()


func stop_ambient() -> void:
	_ambient_token += 1
	if _ambient_id != "":
		_ambient_id = ""
		line_cleared.emit("ambient")


## Plays a dialogue to the end. `await` it to continue after it finishes.
func play(dialogue_id: String, mode := "conversation", entry := "") -> void:
	var d := get_dialogue(dialogue_id)
	if d.is_empty():
		push_error("DialogueManager: unknown dialogue '%s'" % dialogue_id)
		return
	var ambient := mode == "ambient"
	var token := 0
	if ambient:
		stop_ambient()
		_ambient_token += 1
		token = _ambient_token
		_ambient_id = dialogue_id
	else:
		while _blocking_id != "":
			await conversation_ended
		_blocking_id = dialogue_id
		_blocking_mode = mode
	conversation_started.emit(dialogue_id, mode)
	EventBus.dialogue_started.emit(dialogue_id)

	var lines: Array = d.get("lines", [])
	var ids := _index_ids(lines)
	var i := 0
	if entry != "" and ids.has(entry):
		i = ids[entry]
	var guard := 0
	while i >= 0 and i < lines.size() and guard < 2000:
		guard += 1
		if ambient and token != _ambient_token:
			return
		# Ambient chatter pauses while a blocking conversation (e.g. a phone call) runs.
		while ambient and _blocking_id != "":
			await conversation_ended
			if token != _ambient_token:
				return
		var line: Dictionary = lines[i]
		var next_i := i + 1

		if line.has("if") and not ScriptContext.check(line["if"]):
			i = next_i
			continue
		if line.has("branch"):
			for b in line["branch"]:
				if ScriptContext.check(b.get("if")):
					next_i = _target(b.get("goto", ""), ids, next_i)
					break
			i = next_i
			continue

		if _has_text(line):
			var resolved := _resolve(d, line, mode)
			_show_line(resolved)
			ScriptContext.run(line.get("do"))
			if line.has("event"):
				EventBus.dialogue_event.emit(str(line["event"]), line)
			if ambient or mode == "auto":
				await get_tree().create_timer(resolved.duration).timeout
			else:
				_waiting_advance = true
				await _advanced
		else:
			ScriptContext.run(line.get("do"))
			if line.has("event"):
				EventBus.dialogue_event.emit(str(line["event"]), line)

		if ambient and token != _ambient_token:
			return
		# Hold until gameplay sets a flag (e.g. the red light is over), max 3 min.
		if line.has("await_flag"):
			var until := Time.get_ticks_msec() + 180000
			while not GameState.get_flag(str(line["await_flag"])) and Time.get_ticks_msec() < until:
				await get_tree().process_frame
				if ambient and token != _ambient_token:
					return
		if line.has("wait"):
			line_cleared.emit(mode)
			await get_tree().create_timer(float(line["wait"])).timeout

		if line.has("choices"):
			var picked := await _run_choices(d, line, mode)
			if ambient and token != _ambient_token:
				return
			if not picked.is_empty():
				ScriptContext.run(picked.get("do"))
				if picked.has("goto"):
					next_i = _target(picked["goto"], ids, next_i)
		if line.has("goto"):
			next_i = _target(line["goto"], ids, next_i)
		i = next_i

	line_cleared.emit(mode)
	if ambient:
		if token == _ambient_token:
			_ambient_id = ""
	else:
		_blocking_id = ""
		_blocking_mode = ""
	AudioDirector.stop_voice()
	conversation_ended.emit(dialogue_id, mode)
	EventBus.dialogue_finished.emit(dialogue_id)


func _run_choices(d: Dictionary, line: Dictionary, mode: String) -> Dictionary:
	var options: Array = []
	var sources: Array = []
	for c in line["choices"]:
		if c.has("if") and not ScriptContext.check(c["if"]) and not c.get("show_locked", false):
			continue
		var locked: bool = c.has("if") and not ScriptContext.check(c["if"])
		var text := DataUtil.resolve_line(c, GameState.gender(), GameState.player_names())
		options.append({"text": text, "locked": locked, "lock_reason": str(c.get("lock_reason", "You're not close enough yet."))})
		sources.append(c)
	if options.is_empty():
		return {}
	var timeout := float(line.get("timeout", 9.0 if mode == "ambient" else 0.0))
	var default_index := clampi(int(line.get("default", 0)), 0, options.size() - 1)
	_choice_options = options
	_choice_result = -1
	_waiting_choice = true
	if mode != "ambient":
		InputRouter.push_block("dialogue_choice")
	choices_presented.emit(options, timeout)
	if timeout > 0.0:
		get_tree().create_timer(timeout).timeout.connect(_on_choice_timeout.bind(options, default_index))
	await _chosen
	if mode != "ambient":
		InputRouter.pop_block("dialogue_choice")
	var picked: Dictionary = sources[_choice_result]
	# The player says the chosen line out loud.
	if picked.get("say", true):
		var said := _resolve(d, picked.merged({"speaker": "player"}), mode)
		_show_line(said)
		await get_tree().create_timer(minf(said.duration, 2.6)).timeout
	return picked


func _on_choice_timeout(options: Array, default_index: int) -> void:
	if _waiting_choice and _choice_options == options:
		choose(default_index)


func _show_line(resolved: Dictionary) -> void:
	_line_shown_at = Time.get_ticks_msec() / 1000.0
	line_started.emit(resolved)
	var pitch := 1.0
	if resolved.speaker == "player":
		pitch = 0.95
	elif Relationships.has_character(resolved.speaker):
		pitch = float(Relationships.get_def(resolved.speaker).get("voice_pitch", 1.0))
	AudioDirector.speak(resolved.speaker, resolved.text.en, pitch)


func _resolve(d: Dictionary, line: Dictionary, mode: String) -> Dictionary:
	var speaker := str(line.get("speaker", "narrator"))
	var text := DataUtil.resolve_line(line, GameState.gender(), GameState.player_names())
	var dur := float(line.get("duration", clampf(text.en.length() * 0.06, 1.8, 7.0) + 0.4))
	return {
		"speaker": speaker,
		"speaker_name": _speaker_names(d, speaker),
		"text": text,
		"mode": mode,
		"duration": dur,
		"emote": str(line.get("emote", "")),
	}


func _speaker_names(d: Dictionary, speaker: String) -> Dictionary:
	var custom: Dictionary = d.get("speakers", {})
	if custom.has(speaker):
		return DataUtil.resolve_line(custom[speaker], GameState.gender(), GameState.player_names())
	if speaker == "player":
		return GameState.player_names()
	if Relationships.has_character(speaker):
		return {"ar": Relationships.display_name(speaker, "ar"), "tr": Relationships.display_name(speaker, "tr"), "en": Relationships.display_name(speaker, "en")}
	return {"ar": "", "tr": "", "en": ""}


static func _has_text(line: Dictionary) -> bool:
	return line.has("en") or line.has("ar")


static func _index_ids(lines: Array) -> Dictionary:
	var ids := {}
	for idx in lines.size():
		if lines[idx].has("id"):
			ids[lines[idx]["id"]] = idx
	return ids


static func _target(goto: Variant, ids: Dictionary, fallback: int) -> int:
	var g := str(goto)
	if g == "end":
		return -1
	if ids.has(g):
		return ids[g]
	if g != "":
		push_warning("DialogueManager: unknown goto '%s'" % g)
	return fallback
