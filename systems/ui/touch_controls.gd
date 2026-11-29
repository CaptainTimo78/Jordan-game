class_name TouchControls
extends CanvasLayer
## On-screen controls for phones and tablets (enabled by the launcher's
## "Play on phone", or `--touch`).
##
##   left half   floating stick: walk; push to the rim to run
##   right half  drag to look around
##   buttons     USE / NEXT, JUMP, PHONE, NOW-THEN, VIEW, pause
##
## Buttons send the same input actions as the keyboard (via
## Input.parse_input_event), so every system that listens for "interact",
## "phone", "pause"... works unchanged. Dialogue replies, menus and the phone
## are ordinary buttons and are simply tapped.

const STICK_R := 78.0
const RUN_AT := 0.88
const LOOK_GAIN := 1.9

var _pad: Pad
var _stick_id := -1
var _stick_origin := Vector2.ZERO
var _stick_pos := Vector2.ZERO
var _running := false
var _look_id := -1
var _buttons: Array = []   # {key, actions, label, label_ar, pos, r, touch}


func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	_pad = Pad.new()
	_pad.controls = self
	_pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pad)
	_buttons = [
		_btn("use", ["interact", "advance_dialogue"], "USE", "استخدم", 50.0),
		_btn("jump", ["jump"], "JUMP", "اقفز", 36.0),
		_btn("phone", ["phone"], "PHONE", "هاتف", 32.0),
		_btn("mode", ["toggle_render_mode"], "THEN", "ذاكرة", 32.0),
		_btn("view", ["camera_toggle"], "VIEW", "", 27.0),
		_btn("pause", ["pause"], "II", "", 24.0),
	]
	get_viewport().size_changed.connect(_layout)
	_layout()


func _btn(key: String, actions: Array, label: String, label_ar: String, r: float) -> Dictionary:
	return {"key": key, "actions": actions, "label": label, "label_ar": label_ar, "pos": Vector2.ZERO, "r": r, "touch": -1}


func _layout() -> void:
	var s := _pad.get_viewport_rect().size
	var places := {
		"use": Vector2(s.x - 92, s.y - 118),
		"jump": Vector2(s.x - 205, s.y - 70),
		"phone": Vector2(s.x - 62, s.y - 238),
		"mode": Vector2(s.x - 166, s.y - 196),
		"view": Vector2(s.x - 255, s.y - 160),
		"pause": Vector2(s.x - 44, 168),
	}
	for b in _buttons:
		b.pos = places[b.key]


# --- what is usable right now -------------------------------------------------------------

func _blocked_fully() -> bool:
	return InputRouter.is_blocked_by("title") or InputRouter.is_blocked_by("pause") \
		or InputRouter.is_blocked_by("dialogue_choice")


func _in_conversation() -> bool:
	return DialogueManager._blocking_id != ""


func _phone_open() -> bool:
	var ui := get_tree().get_first_node_in_group("phone_ui")
	return ui != null and ui.has_method("is_open") and ui.is_open()


func _in_vehicle() -> bool:
	var p := get_tree().get_first_node_in_group("player")
	return p != null and p.get("in_vehicle") != null


func button_visible(key: String) -> bool:
	if _blocked_fully():
		return false
	if _phone_open():
		return key == "phone"
	if _in_conversation():
		return key == "use"
	if _in_vehicle():
		return key in ["phone", "mode", "pause", "use"]
	return true


func stick_visible() -> bool:
	return not _blocked_fully() and not _phone_open() and not _in_conversation() and not _in_vehicle()


func look_allowed() -> bool:
	return not _blocked_fully() and not _phone_open()


func use_label() -> String:
	return "NEXT" if _in_conversation() else "USE"


# --- touch handling ------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touch_down(t.index, t.position)
		else:
			_touch_up(t.index)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _stick_id:
			_stick_pos = d.position
			_update_stick()
		elif d.index == _look_id:
			InputRouter.add_look(d.relative * LOOK_GAIN)


func _touch_down(index: int, pos: Vector2) -> void:
	for b in _buttons:
		if button_visible(b.key) and pos.distance_to(b.pos) <= b.r + 14.0 and b.touch == -1:
			b.touch = index
			for a in b.actions:
				_fire(a, true)
			_pad.queue_redraw()
			return
	var s := _pad.get_viewport_rect().size
	if pos.x < s.x * 0.45 and stick_visible() and _stick_id == -1:
		_stick_id = index
		_stick_origin = pos
		_stick_pos = pos
		_update_stick()
	elif _look_id == -1 and look_allowed():
		_look_id = index


func _touch_up(index: int) -> void:
	for b in _buttons:
		if b.touch == index:
			b.touch = -1
			for a in b.actions:
				_fire(a, false)
			_pad.queue_redraw()
	if index == _stick_id:
		_stick_id = -1
		InputRouter.touch_move = Vector2.ZERO
		_set_running(false)
	if index == _look_id:
		_look_id = -1


func _update_stick() -> void:
	var v := (_stick_pos - _stick_origin) / STICK_R
	if v.length() > 1.0:
		# Drag the base along so the stick never gets "stuck" at the rim.
		_stick_origin = _stick_pos - v.normalized() * STICK_R
		v = v.normalized()
	InputRouter.touch_move = v
	_set_running(v.length() >= RUN_AT)
	_pad.queue_redraw()


func _set_running(on: bool) -> void:
	if on != _running:
		_running = on
		_fire("run", on)


static func _fire(action: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	ev.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(ev)


func _process(_d: float) -> void:
	if not stick_visible() and _stick_id != -1:
		_touch_up(_stick_id)
	_pad.queue_redraw()


# --- drawing -------------------------------------------------------------------------------

class Pad extends Control:
	var controls: TouchControls
	var _font: Font
	var _font_ar: Font

	func _ready() -> void:
		_font = load(UIStyle.FONT_BOLD)
		_font_ar = load(UIStyle.FONT_AR)

	func _draw() -> void:
		if controls == null:
			return
		var ink := Color(1, 0.97, 0.9, 0.9)
		var fill := Color(0.06, 0.05, 0.05, 0.38)
		var rim := Color(1, 0.85, 0.6, 0.55)
		# Stick: a faint hint where it lives, the real one under the thumb.
		var s := get_viewport_rect().size
		if controls.stick_visible():
			if controls._stick_id == -1:
				var home := Vector2(150, s.y - 140)
				draw_circle(home, TouchControls.STICK_R, Color(0, 0, 0, 0.16))
				draw_arc(home, TouchControls.STICK_R, 0, TAU, 48, Color(1, 1, 1, 0.22), 2.0, true)
				draw_string(_font, home + Vector2(-60, 6), "MOVE", HORIZONTAL_ALIGNMENT_CENTER, 120, 15, Color(1, 1, 1, 0.45))
			else:
				var o := controls._stick_origin
				draw_circle(o, TouchControls.STICK_R, Color(0, 0, 0, 0.25))
				draw_arc(o, TouchControls.STICK_R, 0, TAU, 48, rim, 2.0, true)
				var knob := o + InputRouter.touch_move * TouchControls.STICK_R
				draw_circle(knob, 30.0, Color(1, 0.8, 0.5, 0.75) if controls._running else Color(1, 1, 1, 0.6))
		for b in controls._buttons:
			if not controls.button_visible(b.key):
				continue
			var pressed: bool = b.touch != -1
			draw_circle(b.pos, b.r, Color(0.95, 0.65, 0.3, 0.55) if pressed else fill)
			draw_arc(b.pos, b.r, 0, TAU, 40, rim, 2.0, true)
			var label: String = controls.use_label() if b.key == "use" else b.label
			if b.key == "mode":
				label = "NOW" if RenderMode.is_nostalgic() else "THEN"
			var size := 17 if b.r >= 45.0 else (13 if label.length() > 6 else 15)
			var y := 6.0 if b.label_ar == "" else -2.0
			draw_string(_font, b.pos + Vector2(-b.r, y), label, HORIZONTAL_ALIGNMENT_CENTER, b.r * 2.0, size, ink)
			if b.label_ar != "" and b.key != "use" or (b.key == "use" and label == "USE"):
				draw_string(_font_ar, b.pos + Vector2(-b.r, 18), b.label_ar, HORIZONTAL_ALIGNMENT_CENTER, b.r * 2.0, 12, Color(1, 0.95, 0.85, 0.7))
