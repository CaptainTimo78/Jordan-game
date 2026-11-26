class_name HUD
extends CanvasLayer
## Objective, clock + next prayer, interaction prompt, toasts, memory/now badge.

var _objective: Label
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

	_objective = UIStyle.label("", 19, UIStyle.INK, true)
	_objective.position = Vector2(24, 20)
	_objective.custom_minimum_size = Vector2(620, 0)
	_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_objective)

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

	EventBus.objective_changed.connect(func(t): _objective.text = t)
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
	_hint.text = text
	var tw := create_tween()
	tw.tween_property(_hint, "modulate:a", 1.0, 0.4)
	tw.tween_interval(hold)
	tw.tween_property(_hint, "modulate:a", 0.0, 0.8)


func _refresh_mode() -> void:
	_mode.text = "F2  ·  %s" % ("THEN — memory  ذاكرة" if RenderMode.is_nostalgic() else "NOW  الآن")
