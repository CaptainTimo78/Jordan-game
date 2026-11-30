class_name DialogueUI
extends CanvasLayer
## Subtitles in three registers: Arabic (RTL), transliteration, English —
## each can be switched off in settings. Shows choices (1-4 / click), locked
## relationship-gated options, and a timeout bar for in-car ambient choices.

var _panel: PanelContainer
var _speaker: Label
var _ar: Label
var _tr: Label
var _en: Label
var _choices: VBoxContainer
var _timer_bar: ProgressBar
var _advance_hint: Label
var _timeout := 0.0
var _timeout_left := 0.0
var _current_mode := ""


func _ready() -> void:
	layer = 20
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UIStyle.panel(12))
	_anchor_bottom_center(_panel, 460.0, 26.0)
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	_panel.add_child(v)
	_speaker = UIStyle.label("", 15, UIStyle.ACCENT, true)
	v.add_child(_speaker)
	_ar = UIStyle.arabic_label("", 25)
	_ar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ar.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_ar)
	_tr = UIStyle.label("", 16, UIStyle.MUTED)
	_tr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_tr)
	_en = UIStyle.label("", 20)
	_en.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_en.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_en)
	_advance_hint = UIStyle.label("NEXT  ›" if InputRouter.touch_mode else "E  ›", 13, UIStyle.MUTED)
	_advance_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(_advance_hint)

	_choices = VBoxContainer.new()
	_anchor_bottom_center(_choices, 340.0, 250.0)
	_choices.add_theme_constant_override("separation", 6)
	root.add_child(_choices)
	_timer_bar = ProgressBar.new()
	_timer_bar.show_percentage = false
	_timer_bar.custom_minimum_size = Vector2(660, 5)
	_timer_bar.visible = false

	DialogueManager.line_started.connect(_on_line)
	DialogueManager.choices_presented.connect(_on_choices)
	DialogueManager.line_cleared.connect(_on_cleared)


## Pins a control to the bottom centre: `half_width` each side, `bottom` px
## above the screen edge, growing upwards as content is added.
static func _anchor_bottom_center(c: Control, half_width: float, bottom: float) -> void:
	c.anchor_left = 0.5
	c.anchor_right = 0.5
	c.anchor_top = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = -half_width
	c.offset_right = half_width
	c.offset_top = -bottom
	c.offset_bottom = -bottom
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _process(delta: float) -> void:
	if _timeout > 0.0 and _timer_bar.visible:
		_timeout_left = maxf(0.0, _timeout_left - delta)
		_timer_bar.value = _timeout_left / _timeout * 100.0


func _on_line(line: Dictionary) -> void:
	_clear_choices()
	_current_mode = line.mode
	var subs: Dictionary = GameState.settings.get("subtitles", {})
	var names: Dictionary = line.speaker_name
	var icon := "Phone  ·  " if line.mode == "phone" else ""
	var name_en: String = names.get("en", "")
	var name_ar: String = names.get("ar", "")
	_speaker.text = icon + (name_en + ("  ·  " + name_ar if name_ar != "" and name_ar != name_en else "")) if name_en != "" else ""
	_ar.text = line.text.ar
	_tr.text = line.text.tr
	_en.text = line.text.en
	_ar.visible = subs.get("ar", true) and _ar.text != ""
	_tr.visible = subs.get("tr", true) and _tr.text != ""
	_en.visible = subs.get("en", true) and _en.text != ""
	_advance_hint.visible = line.mode == "conversation" or line.mode == "phone"
	_panel.visible = true
	_panel.modulate.a = 0.0
	create_tween().tween_property(_panel, "modulate:a", 1.0, 0.15)


func _on_choices(choices: Array, timeout: float) -> void:
	_clear_choices()
	_advance_hint.visible = false
	for i in choices.size():
		var c: Dictionary = choices[i]
		var text := "%d.  %s" % [i + 1, c.text.en]
		if c.text.tr != "":
			text += "   —  %s" % c.text.tr
		if c.locked:
			text = "[locked]  " + text + "   (%s)" % c.lock_reason
		var b := UIStyle.button(text, 17)
		b.disabled = c.locked
		b.pressed.connect(DialogueManager.choose.bind(i))
		_choices.add_child(b)
	_timeout = timeout
	_timeout_left = timeout
	if timeout > 0.0:
		_timer_bar.visible = true
		_timer_bar.value = 100.0
		_choices.add_child(_timer_bar)


func _on_cleared(mode: String) -> void:
	if mode != _current_mode and mode != "":
		return
	_panel.visible = false
	_clear_choices()


func _clear_choices() -> void:
	for c in _choices.get_children():
		if c == _timer_bar:
			_choices.remove_child(c)
			continue
		c.queue_free()
	_timer_bar.visible = false
