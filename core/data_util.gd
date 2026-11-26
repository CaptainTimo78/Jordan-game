class_name DataUtil
extends RefCounted
## JSON loading + localized text helpers shared by all data-driven systems.

const LANGS := ["ar", "tr", "en"]


static func load_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		push_error("DataUtil: missing file %s" % path)
		return null
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK:
		push_error("DataUtil: JSON error in %s line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return null
	return json.data


## Loads every *.json in a directory (recursively) into {id: data}.
static func load_json_dir(dir_path: String, recursive := true) -> Dictionary:
	var out := {}
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		var full := dir_path.path_join(name)
		if dir.current_is_dir():
			if recursive and not name.begins_with("."):
				out.merge(load_json_dir(full, true))
		elif name.ends_with(".json"):
			var data: Variant = load_json(full)
			if data is Dictionary:
				var id: String = data.get("id", name.get_basename())
				data["_path"] = full
				out[id] = data
		name = dir.get_next()
	dir.list_dir_end()
	return out


static func save_json(path: String, data: Variant) -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(data, "  "))
	return OK


## Resolves a localized/gendered field.
## Accepts "text", {"m": "...", "f": "..."}, and substitutes {player}.
static func resolve(value: Variant, gender: String = "m", player_name: String = "") -> String:
	if value == null:
		return ""
	if value is Dictionary:
		if value.has(gender):
			value = value[gender]
		elif value.has("m"):
			value = value["m"]
		else:
			value = ""
	var s := str(value)
	if player_name != "":
		s = s.replace("{player}", player_name)
	return s


## Returns {"ar":..., "tr":..., "en":...} resolved for the current player.
static func resolve_line(src: Dictionary, gender: String, names: Dictionary) -> Dictionary:
	var out := {}
	for lang in LANGS:
		out[lang] = resolve(src.get(lang), gender, names.get(lang, names.get("en", "")))
	return out


## "18:30" -> 1110 minutes.
static func parse_clock(s: String) -> int:
	var parts := s.split(":")
	if parts.size() < 2:
		return int(s) * 60
	return int(parts[0]) * 60 + int(parts[1])


static func format_clock(minutes: float) -> String:
	var m := int(minutes) % 1440
	return "%02d:%02d" % [m / 60, m % 60]
