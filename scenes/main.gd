extends Node
## Game entry point. Builds the persistent frame every location lives in:
##   ModeViewport (world at native res or ~240p) > SubViewport > World > Player
##   + HUD, subtitles, phone, title screen and pause menu (crisp, outside the viewport).
##
## Command line (after `--`):
##   --new-game          skip the title and start the opening
##   --stage=<id>        start mq01 at a stage (debug), e.g. --stage=drive
##   --location=<id>     just load a location (e.g. apartment, amman, airport)
##   --spawn=<name>      spawn point for --location (e.g. balcony)
##   --time=HH:MM        set the clock after loading

var mode_viewport: ModeViewport
var world: Node3D
var player: Player
var hud: HUD
var dialogue_ui: DialogueUI
var phone_ui: PhoneUI

var _debug_spawn := ""
var _debug_time := ""
var _title: CanvasLayer
var _title_cam: Camera3D
var _title_center := Vector3.ZERO
var _title_t := 0.0
var _pause: CanvasLayer
var _continue_btn: Button


func _ready() -> void:
	# Block gameplay input (and mouse capture) before the player exists; the
	# title screen owns the cursor.
	InputRouter.push_block("title")
	mode_viewport = load("res://render/mode_viewport.tscn").instantiate()
	add_child(mode_viewport)
	world = Node3D.new()
	world.name = "World"
	mode_viewport.get_node("SubViewport").add_child(world)
	player = Player.new()
	player.name = "Player"
	world.add_child(player)
	player.process_mode = Node.PROCESS_MODE_DISABLED
	Locations.register_world(world, player)

	hud = HUD.new()
	hud.add_to_group("hud")
	add_child(hud)
	if InputRouter.wants_touch():
		_enable_touch()
	dialogue_ui = DialogueUI.new()
	add_child(dialogue_ui)
	phone_ui = PhoneUI.new()
	add_child(phone_ui)
	_build_title()
	_build_pause()

	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--spawn="):
			_debug_spawn = a.substr(8)
		elif a.begins_with("--time="):
			_debug_time = a.substr(7)
	var debug := false
	for a in args:
		if a == "--new-game" or a.begins_with("--stage=") or a.begins_with("--location="):
			debug = true
	if not debug:
		_title_backdrop.call_deferred()
	_title.visibility_changed.connect(func():
		hud.visible = not _title.visible
		if not _title.visible:
			_end_backdrop())
	hud.visible = _title.visible == false
	for a in args:
		if a == "--new-game":
			new_game.call_deferred()
		elif a.begins_with("--stage="):
			debug_start_stage.call_deferred(a.substr(8))
		elif a.begins_with("--location="):
			debug_location.call_deferred(a.substr(11))


func _unhandled_input(event: InputEvent) -> void:
	if _title.visible:
		return
	if event.is_action_pressed("pause") and not phone_ui.is_open():
		_set_paused(not _pause.visible)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("quick_save"):
		GameState.save_game("quick")
	elif event.is_action_pressed("quick_load") and GameState.has_save("quick"):
		_load("quick")
	elif event.is_action_pressed("debug_skip"):
		var d := QuestManager.get_director("mq01_homecoming")
		if d and d.has_method("debug_skip"):
			d.debug_skip()


# --- flow ------------------------------------------------------------------------------

func _reset_systems() -> void:
	GameState.reset()
	WorldClock.reset()
	Relationships.reset()
	QuestManager.reset()
	Phone.reset()
	Meals.reset()
	RenderMode.set_mode(RenderMode.Mode.MODERN, true)


func new_game() -> void:
	_title.visible = false
	while Locations.busy:
		await get_tree().process_frame
	_reset_systems()
	player.process_mode = Node.PROCESS_MODE_INHERIT
	QuestManager.start("mq01_homecoming")


func debug_start_stage(stage: String) -> void:
	_title.visible = false
	_reset_systems()
	player.process_mode = Node.PROCESS_MODE_INHERIT
	var flags_by_stage := {
		"passport": ["reached_passport"],
		"baggage": ["reached_passport", "passed_passport"],
		"arrivals": ["reached_passport", "passed_passport", "got_bag"],
		"phone_call": ["reached_passport", "passed_passport", "got_bag", "reached_curb"],
		"meet": ["reached_passport", "passed_passport", "got_bag", "reached_curb"],
		"drive": ["reached_passport", "passed_passport", "got_bag", "reached_curb", "mohammed_called", "greeted_mohammed"],
	}
	QuestManager.states["mq01_homecoming"] = {"status": "active", "stage": "", "stage_minute": 0.0, "started_minute": 0.0, "outcome": ""}
	QuestManager._spawn_director("mq01_homecoming")
	for f in flags_by_stage.get(stage, []):
		GameState.flags[f] = true
	if stage in ["passport", "baggage", "arrivals", "phone_call", "meet"]:
		await Locations.go_to("airport", "default" if stage != "meet" and stage != "phone_call" else "curb", false)
		if stage == "baggage":
			player.teleport(Vector3(6.5, 0.3, 118), PI * 0.7)
	if _debug_time != "":
		WorldClock.set_time_of_day(_debug_time)
	QuestManager.enter_stage("mq01_homecoming", stage)
	if stage == "meet" and Locations.current_node.has_method("spawn_mohammed"):
		GameState.flags["mohammed_called"] = true
		Locations.current_node.spawn_mohammed()


func debug_location(location_id: String) -> void:
	_title.visible = false
	player.process_mode = Node.PROCESS_MODE_INHERIT
	GameState.set_flag("free_roam")
	var spawn := "apartment_street" if location_id == "amman" else "default"
	if _debug_spawn != "":
		spawn = _debug_spawn
	await Locations.go_to(location_id, spawn, false)
	if _debug_time != "":
		WorldClock.set_time_of_day(_debug_time)


func _load(slot: String) -> void:
	_title.visible = false
	_set_paused(false)
	player.process_mode = Node.PROCESS_MODE_INHERIT
	GameState.load_game(slot)


# --- phones -------------------------------------------------------------------------------

## Phone play: on-screen controls, UI scaled to the screen height (the world
## also renders at that logical size, which keeps phones cool), lighter crowds.
func _enable_touch() -> void:
	InputRouter.touch_mode = true
	var tc := TouchControls.new()
	tc.name = "TouchControls"
	add_child(tc)
	get_tree().root.size_changed.connect(_scale_ui_for_touch)
	_scale_ui_for_touch()


func _scale_ui_for_touch() -> void:
	var win := get_tree().root
	var h := float(win.size.y)
	if h > 0.0:
		win.content_scale_factor = clampf(h / 640.0, 0.5, 4.0)


# --- title screen ----------------------------------------------------------------------

## Behind the menu: the Abdoun block at golden hour, a slow orbit, people
## walking, the call to prayer about to start. Same world the game uses.
func _title_backdrop() -> void:
	WorldClock.set_time_of_day("18:32")
	WorldClock.paused = true
	await Locations.go_to("amman", "default", false)
	if not _title.visible:
		return
	_title_center = player.global_position
	_title_cam = Camera3D.new()
	_title_cam.name = "TitleCamera"
	_title_cam.fov = 58.0
	world.add_child(_title_cam)
	_title_cam.current = true
	_title_t = 0.0
	_orbit(0.0)


func _orbit(delta: float) -> void:
	if not is_instance_valid(_title_cam):
		return
	_title_t += delta
	var a := 0.6 + _title_t * 0.035
	_title_cam.global_position = _title_center + Vector3(cos(a) * 52.0, 24.0 + sin(_title_t * 0.05) * 3.0, sin(a) * 52.0)
	_title_cam.look_at(_title_center + Vector3(0, 7.0, 0), Vector3.UP)


func _process(delta: float) -> void:
	if _title.visible:
		_orbit(delta)


func _end_backdrop() -> void:
	WorldClock.paused = false
	if is_instance_valid(_title_cam):
		_title_cam.queue_free()
		_title_cam = null
		player.make_camera_current()


func _build_title() -> void:
	_title = CanvasLayer.new()
	_title.layer = 90
	add_child(_title)
	# Dark, slightly warm vignette over the live backdrop (opaque until the
	# world has loaded, so there is never a flash of nothing).
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.04, 0.035)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title.add_child(bg)
	Locations.location_changed.connect(func(_id):
		if _title.visible:
			create_tween().tween_property(bg, "color", Color(0.04, 0.03, 0.02, 0.5), 1.6), CONNECT_ONE_SHOT)
	var shade := TextureRect.new()
	var grad := GradientTexture2D.new()
	grad.gradient = Gradient.new()
	grad.gradient.set_color(0, Color(0, 0, 0, 0.0))
	grad.gradient.set_color(1, Color(0, 0, 0, 0.65))
	grad.fill = GradientTexture2D.FILL_RADIAL
	grad.fill_from = Vector2(0.5, 0.45)
	grad.fill_to = Vector2(1.1, 1.1)
	shade.texture = grad
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.offset_bottom = -60
	_title.add_child(center)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(520, 0)
	v.add_theme_constant_override("separation", 8)
	center.add_child(v)
	var ar := UIStyle.arabic_label("يلّا", 72, UIStyle.ACCENT)
	ar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(ar)
	var en := UIStyle.label("YALLA", 44, UIStyle.INK, true)
	en.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(en)
	var sub := UIStyle.label("Chapter 1 — Homecoming   ·   ذاكرة", 18, UIStyle.MUTED)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 12)
	v.add_child(gap)
	var b1 := UIStyle.button("New game   ·   لعبة جديدة", 20)
	b1.pressed.connect(new_game)
	v.add_child(b1)
	_continue_btn = UIStyle.button("Continue   ·   كمّل", 20)
	_continue_btn.pressed.connect(func(): _load("slot1"))
	_continue_btn.visible = GameState.has_save("slot1")
	v.add_child(_continue_btn)
	var b3 := UIStyle.button("Render-mode test scene", 20)
	b3.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/test/render_mode_test.tscn"))
	v.add_child(b3)
	var b4 := UIStyle.button("Quit", 20)
	b4.pressed.connect(func(): get_tree().quit())
	v.add_child(b4)
	var foot := UIStyle.label(("THEN button" if InputRouter.touch_mode else "F2") + " switches Modern / Nostalgic anywhere.   Map data © OpenStreetMap contributors (ODbL).", 13, UIStyle.MUTED)
	foot.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	foot.position = Vector2(-430, -40)
	foot.custom_minimum_size = Vector2(860, 0)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_child(foot)
	InputRouter.push_block("title")
	_title.visibility_changed.connect(func():
		if _title.visible:
			InputRouter.push_block("title")
		else:
			InputRouter.pop_block("title"))


# --- pause -------------------------------------------------------------------------------

func _build_pause() -> void:
	_pause = CanvasLayer.new()
	_pause.layer = 80
	_pause.process_mode = Node.PROCESS_MODE_ALWAYS
	_pause.visible = false
	add_child(_pause)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause.add_child(dim)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.position = Vector2(-180, -150)
	v.custom_minimum_size = Vector2(360, 0)
	v.add_theme_constant_override("separation", 8)
	_pause.add_child(v)
	var t := UIStyle.label("Paused  ·  استراحة", 28, UIStyle.INK, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var items := [
		["Resume", func(): _set_paused(false)],
		["Save", func(): GameState.save_game("slot1")],
		["Load", func(): if GameState.has_save("slot1"): _load("slot1")],
		["Switch graphics (%s)" % ("THEN" if InputRouter.touch_mode else "F2"), func(): RenderMode.toggle()],
		["Quit to title", func(): _set_paused(false); get_tree().reload_current_scene()],
	]
	for it in items:
		var b := UIStyle.button(it[0], 18)
		b.pressed.connect(it[1])
		v.add_child(b)


func _set_paused(on: bool) -> void:
	_pause.visible = on
	get_tree().paused = on
	if on:
		InputRouter.push_block("pause")
	else:
		InputRouter.pop_block("pause")
