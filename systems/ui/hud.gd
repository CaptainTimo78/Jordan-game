class_name HUD
extends CanvasLayer
## Objective card (quest title + task), quest start/complete banners, a
## waypoint marker toward the current objective, clock + next prayer, cash,
## interaction prompt, toasts, memory/now badge.

var _objective: Label
var _quest_title: Label
var _card: PanelContainer
var _money: Label
var _banner: VBoxContainer
var _banner_kicker: Label
var _banner_title: Label
var _banner_ar: Label
var _waypoint: Waypoint
var _clock: Label
var _prompt: Label
var _toasts: VBoxContainer
var _mode: Label
var _hint: Label


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_card = PanelContainer.new()
	var card_style := UIStyle.panel(10, Color(0.06, 0.055, 0.05, 0.62))
	card_style.border_width_left = 4
	card_style.border_color = UIStyle.ACCENT
	_card.add_theme_stylebox_override("panel", card_style)
	_card.position = Vector2(20, 18)
	_card.custom_minimum_size = Vector2(420, 0)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_card)
	var card_box := VBoxContainer.new()
	card_box.add_theme_constant_override("separation", 2)
	_card.add_child(card_box)
	_quest_title = UIStyle.label("", 13, UIStyle.ACCENT, true)
	card_box.add_child(_quest_title)
	_objective = UIStyle.label("", 18, UIStyle.INK, true)
	_objective.custom_minimum_size = Vector2(400, 0)
	_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_box.add_child(_objective)
	_card.visible = false

	_waypoint = Waypoint.new()
	_waypoint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_waypoint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_waypoint)

	_banner = VBoxContainer.new()
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.position = Vector2(-400, 120)
	_banner.custom_minimum_size = Vector2(800, 0)
	_banner.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.modulate.a = 0.0
	root.add_child(_banner)
	_banner_kicker = UIStyle.label("", 15, UIStyle.ACCENT, true)
	_banner_title = UIStyle.label("", 40, UIStyle.INK, true)
	_banner_ar = UIStyle.arabic_label("", 30, UIStyle.INK)
	for l: Label in [_banner_kicker, _banner_title, _banner_ar]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size = Vector2(800, 0)
		_banner.add_child(l)

	_money = UIStyle.label("", 16, UIStyle.ACCENT, true)
	_money.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_money.position = Vector2(-300, 104)
	_money.custom_minimum_size = Vector2(280, 0)
	_money.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(_money)

	_clock = UIStyle.label("", 16, UIStyle.MUTED)
	_clock.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_clock.position = Vector2(-300, 20)
	_clock.custom_minimum_size = Vector2(280, 0)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(_clock)

	_prompt = UIStyle.label("", 20, UIStyle.INK, true)
	DialogueUI._anchor_bottom_center(_prompt, 320.0, 300.0)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_prompt)

	_toasts = VBoxContainer.new()
	_toasts.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toasts.position = Vector2(-260, 70)
	_toasts.custom_minimum_size = Vector2(520, 0)
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_toasts)

	_mode = UIStyle.label("", 14, UIStyle.MUTED)
	_mode.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_mode.position = Vector2(-260, -34)
	_mode.custom_minimum_size = Vector2(240, 0)
	_mode.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(_mode)

	_hint = UIStyle.label("", 22, UIStyle.ACCENT, true)
	_hint.set_anchors_preset(Control.PRESET_CENTER)
	_hint.position = Vector2(-350, -160)
	_hint.custom_minimum_size = Vector2(700, 0)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.modulate.a = 0.0
	root.add_child(_hint)

	EventBus.objective_changed.connect(_on_objective)
	EventBus.quest_started.connect(func(id): _show_banner(id, "NEW QUEST  ·  مهمة جديدة" if QuestManager.defs.get(id, {}).get("type", "side") != "main" else "CHAPTER %d  ·  الفصل" % int(QuestManager.defs[id].get("chapter", 1))))
	EventBus.quest_completed.connect(func(id, _o): _show_banner(id, "QUEST COMPLETE  ·  تمّت"); AudioDirector.play_sfx("chime", -6.0))
	EventBus.state_changed.connect(func(r): if r == "money": _refresh_money())
	_refresh_money()
	EventBus.interaction_prompt.connect(func(t): _prompt.text = t)
	EventBus.notify.connect(toast)
	RenderMode.mode_changed.connect(func(_m): _refresh_mode())
	_refresh_mode()


func _process(_d: float) -> void:
	var t := WorldClock.prayer_times()
	var m := WorldClock.minute_of_day()
	var next := ""
	for p in ["fajr", "dhuhr", "asr", "maghrib", "isha"]:
		if t[p] > m:
			next = "%s %s" % [p.capitalize(), DataUtil.format_clock(t[p])]
			break
	if next == "":
		next = "Fajr %s" % DataUtil.format_clock(t.fajr)
	_clock.text = "%s  %s\n%s" % [WorldClock.weekday_name().capitalize(), WorldClock.clock_string(), next]


## Keyboard names -> on-screen button names for phone play.
static func touch_text(text: String) -> String:
	return text.replace("(Tab)", "(PHONE)").replace("Tab to", "PHONE to").replace("(mouse)", "(drag the right side)") \
		.replace("F2 —", "THEN —").replace("(F2)", "(THEN)").replace("F2 switches", "THEN switches")


func _on_objective(text: String) -> void:
	if InputRouter.touch_mode:
		text = touch_text(text)
	_objective.text = text
	_card.visible = text != ""
	var qid := _current_quest()
	var title: Dictionary = QuestManager.defs.get(qid, {}).get("title", {})
	_quest_title.text = ("%s   ·   %s" % [str(title.get("en", "")).to_upper(), title.get("ar", "")]) if qid != "" else ""
	_quest_title.visible = qid != ""
	# A small pulse so a new task registers without a popup.
	_card.modulate = Color(1.4, 1.25, 1.0)
	create_tween().tween_property(_card, "modulate", Color.WHITE, 0.8)


static func _current_quest() -> String:
	var best := ""
	for id in QuestManager.active_quests():
		if QuestManager.stage_def(id).get("objective") == null:
			continue
		if QuestManager.defs[id].get("type", "side") == "main":
			return id
		if best == "":
			best = id
	return best


func _show_banner(id: String, kicker: String) -> void:
	var title: Dictionary = QuestManager.defs.get(id, {}).get("title", {})
	_banner_kicker.text = kicker
	_banner_title.text = str(title.get("en", id))
	_banner_ar.text = str(title.get("ar", ""))
	var tw := create_tween()
	_banner.modulate.a = 0.0
	tw.tween_property(_banner, "modulate:a", 1.0, 0.5)
	tw.tween_interval(3.2)
	tw.tween_property(_banner, "modulate:a", 0.0, 1.0)


func _refresh_money() -> void:
	_money.text = "%.2f JD" % GameState.money


func toast(text: String) -> void:
	var l := UIStyle.label(text, 16)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIStyle.panel(8))
	p.add_child(l)
	_toasts.add_child(p)
	var tw := create_tween()
	tw.tween_interval(3.5)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)


## Big centred tutorial / story hint that fades by itself.
func hint(text: String, hold := 4.0) -> void:
	if InputRouter.touch_mode:
		text = touch_text(text)
	_hint.text = text
	var tw := create_tween()
	tw.tween_property(_hint, "modulate:a", 1.0, 0.4)
	tw.tween_interval(hold)
	tw.tween_property(_hint, "modulate:a", 0.0, 0.8)


func _refresh_mode() -> void:
	_mode.text = ("" if InputRouter.touch_mode else "F2  ·  ") + ("THEN — memory  ذاكرة" if RenderMode.is_nostalgic() else "NOW  الآن")



## Diamond marker + distance toward QuestManager.current_marker(). Looks for a
## node in group "quest_marker" whose meta "marker_id" matches, then an NPC
## with that character id, then an Interactable with that id. Off-screen
## targets pin to the screen edge as an arrow.
class Waypoint extends Control:
	var _target: Node3D
	var _id := ""
	var _scan := 0.0
	var _pos := Vector2.ZERO
	var _on_screen := true
	var _dist := 0.0
	var _visible_now := false
	var _font: Font

	func _ready() -> void:
		_font = load(UIStyle.FONT_BOLD)

	func _process(delta: float) -> void:
		_scan -= delta
		var id := QuestManager.current_marker()
		if id != _id or (_scan <= 0.0 and not is_instance_valid(_target)):
			_id = id
			_scan = 1.0
			_target = _find(id) if id != "" else null
		_visible_now = false
		if is_instance_valid(_target) and _target.is_visible_in_tree() and not DialogueManager.is_in_conversation():
			var vp := _target.get_viewport()
			var cam := vp.get_camera_3d() if vp else null
			if cam:
				var shrink := 1.0
				var container := vp.get_parent()
				if container is SubViewportContainer:
					shrink = float((container as SubViewportContainer).stretch_shrink)
				var world := _target.global_position + Vector3(0, 2.3, 0)
				var behind := cam.is_position_behind(world)
				var sp := cam.unproject_position(world) * shrink
				var rect := get_viewport_rect().size
				_dist = cam.global_position.distance_to(world)
				_on_screen = not behind and sp.x > 30 and sp.y > 30 and sp.x < rect.x - 30 and sp.y < rect.y - 30
				if behind:
					sp = rect - sp
				if not _on_screen:
					var c := rect * 0.5
					var d := (sp - c)
					if d.length() < 1.0:
						d = Vector2(0, 1)
					var k := minf((c.x - 50.0) / maxf(absf(d.x), 0.001), (c.y - 50.0) / maxf(absf(d.y), 0.001))
					sp = c + d * k
				_pos = sp
				_visible_now = _dist > 2.5
		queue_redraw()

	func _find(id: String) -> Node3D:
		for n in get_tree().get_nodes_in_group("quest_marker"):
			if n.get_meta("marker_id", "") == id:
				return n
		for n in get_tree().get_nodes_in_group("npc"):
			if n.get("character_id") == id:
				return n
		for n in get_tree().get_nodes_in_group("interactable"):
			if str(n.get("id")) == id:
				return n
		return null

	func _draw() -> void:
		if not _visible_now:
			return
		var col := UIStyle.ACCENT
		var r := 9.0
		var pts := PackedVector2Array([_pos + Vector2(0, -r), _pos + Vector2(r, 0), _pos + Vector2(0, r), _pos + Vector2(-r, 0)])
		draw_colored_polygon(pts, Color(0, 0, 0, 0.45), PackedVector2Array(), null)
		var inner := PackedVector2Array()
		for p in pts:
			inner.append(_pos + (p - _pos) * 0.72)
		draw_colored_polygon(inner, col)
		var label := "%d m" % int(_dist)
		draw_string(_font, _pos + Vector2(-30, r + 18), label, HORIZONTAL_ALIGNMENT_CENTER, 60, 14, Color(1, 1, 1, 0.9))
		if not _on_screen:
			var c := get_viewport_rect().size * 0.5
			var d := (_pos - c).normalized()
			var tip := _pos + d * 18.0
			var side := Vector2(-d.y, d.x) * 6.0
			draw_colored_polygon(PackedVector2Array([tip, _pos + d * 10.0 + side, _pos + d * 10.0 - side]), col)
