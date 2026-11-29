extends Node
## Flags, world-state variables, player profile, inventory and save/load.
##
## Saves are versioned JSON in user://saves/. Each system serializes itself;
## GameState just collects and distributes the pieces.

const SAVE_VERSION := 1
const SAVE_DIR := "user://saves"

var flags: Dictionary = {}
## World-state variables that content can branch on.
var vars: Dictionary = {}
var player_profile: Dictionary = {}
var inventory: Dictionary = {}
## Jordanian dinars ("lira" in everyday speech).
var money := 35.0
var outfit := "traditional"
var current_location := ""
## Filled by load_game(); Locations consumes it to place the player.
var pending_spawn: Dictionary = {}
## Player settings (not part of a save slot).
var settings: Dictionary = {
	"voice": "blips",                  # blips | tts | silent
	"subtitles": {"ar": true, "tr": true, "en": true},
	"mouse_sensitivity": 0.0025,
}


func _ready() -> void:
	reset()


func reset() -> void:
	flags = {}
	vars = {
		"ramadan": false,
		"memory_reach": 45.0,   # metres of memory visible in Nostalgic mode (story progression)
	}
	var player: Variant = DataUtil.load_json("res://data/characters/player.json")
	player_profile = player if player is Dictionary else {"id": "player", "name": {"en": "Sami", "ar": "سامي", "tr": "Sami"}, "gender": "m"}
	inventory = {}
	money = 35.0
	outfit = "traditional"
	current_location = ""
	pending_spawn = {}


# --- flags & vars ----------------------------------------------------------------

func set_flag(flag_name: String, value: Variant = true) -> void:
	if flags.get(flag_name) == value:
		return
	flags[flag_name] = value
	EventBus.flag_changed.emit(flag_name, value)
	EventBus.state_changed.emit("flag:" + flag_name)


func get_flag(flag_name: String) -> Variant:
	return flags.get(flag_name, false)


func set_var(var_name: String, value: Variant) -> void:
	vars[var_name] = value
	EventBus.state_changed.emit("var:" + var_name)


func get_var(var_name: String) -> Variant:
	return vars.get(var_name)


func gender() -> String:
	return str(player_profile.get("gender", "m"))


func player_name(lang := "en") -> String:
	var n: Variant = player_profile.get("name", {})
	if n is Dictionary:
		return str(n.get(lang, n.get("en", "")))
	return str(n)


func player_names() -> Dictionary:
	return {"ar": player_name("ar"), "tr": player_name("tr"), "en": player_name("en")}


# --- inventory -------------------------------------------------------------------

func give_item(item_id: String, count := 1) -> void:
	inventory[item_id] = int(inventory.get(item_id, 0)) + count
	EventBus.state_changed.emit("item:" + item_id)


func take_item(item_id: String, count := 1) -> bool:
	var have := int(inventory.get(item_id, 0))
	if have < count:
		return false
	if have == count:
		inventory.erase(item_id)
	else:
		inventory[item_id] = have - count
	EventBus.state_changed.emit("item:" + item_id)
	return true


func pay(amount: float) -> bool:
	if money < amount:
		EventBus.notify.emit("Not enough cash.")
		return false
	money -= amount
	EventBus.state_changed.emit("money")
	return true


# --- save / load -----------------------------------------------------------------

func save_path(slot: String) -> String:
	return SAVE_DIR.path_join(slot + ".json")


func has_save(slot := "slot1") -> bool:
	return FileAccess.file_exists(save_path(slot))


func save_game(slot := "slot1") -> Error:
	var data := {
		"version": SAVE_VERSION,
		"saved_at": Time.get_datetime_string_from_system(),
		"state": {
			"flags": flags, "vars": vars, "player_profile": player_profile,
			"inventory": inventory, "outfit": outfit, "money": money,
		},
		"location": Locations.serialize(),
		"clock": WorldClock.serialize(),
		"relationships": Relationships.serialize(),
		"quests": QuestManager.serialize(),
		"phone": Phone.serialize(),
		"meals": Meals.serialize(),
		"render_mode": RenderMode.current_mode,
	}
	var err := DataUtil.save_json(save_path(slot), data)
	if err == OK:
		EventBus.notify.emit("Saved.")
	return err


func load_game(slot := "slot1") -> Error:
	var data: Variant = DataUtil.load_json(save_path(slot))
	if not data is Dictionary:
		return ERR_FILE_CORRUPT
	data = _migrate(data)
	var st: Dictionary = data.get("state", {})
	flags = st.get("flags", {})
	vars = st.get("vars", {})
	player_profile = st.get("player_profile", player_profile)
	inventory = st.get("inventory", {})
	outfit = st.get("outfit", "traditional")
	money = float(st.get("money", 35.0))
	WorldClock.deserialize(data.get("clock", {}))
	Relationships.deserialize(data.get("relationships", {}))
	QuestManager.deserialize(data.get("quests", {}))
	Phone.deserialize(data.get("phone", {}))
	Meals.deserialize(data.get("meals", {}))
	RenderMode.set_mode(int(data.get("render_mode", 0)), true)
	pending_spawn = data.get("location", {})
	EventBus.state_changed.emit("load")
	Locations.restore(pending_spawn)
	return OK


## Upgrades old save dictionaries in place. Add a step per version bump.
func _migrate(data: Dictionary) -> Dictionary:
	var v := int(data.get("version", 0))
	if v < 1:
		data["version"] = 1
	return data
