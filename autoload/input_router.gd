extends Node
## Registers default input actions and owns mouse capture.
##
## Mouse motion is collected here (root viewport) and polled by controllers, so
## gameplay input keeps working even though the 3D world renders inside a
## SubViewport (needed for the low-res Nostalgic mode).

const DEFAULT_BINDINGS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"run": [KEY_SHIFT],
	"jump": [KEY_SPACE],
	"interact": [KEY_E],
	"advance_dialogue": [KEY_E, KEY_SPACE, KEY_ENTER],
	"phone": [KEY_TAB],
	"toggle_render_mode": [KEY_F2],
	"camera_toggle": [KEY_V],
	"horn": [KEY_H],
	"pause": [KEY_ESCAPE],
	"quick_save": [KEY_F5],
	"quick_load": [KEY_F9],
	"debug_skip": [KEY_F8],
	"choice_1": [KEY_1],
	"choice_2": [KEY_2],
	"choice_3": [KEY_3],
	"choice_4": [KEY_4],
}

const DEFAULT_JOY_BINDINGS := {
	"jump": [JOY_BUTTON_A],
	"interact": [JOY_BUTTON_X],
	"advance_dialogue": [JOY_BUTTON_A],
	"phone": [JOY_BUTTON_BACK],
	"toggle_render_mode": [JOY_BUTTON_Y],
	"run": [JOY_BUTTON_LEFT_STICK],
	"pause": [JOY_BUTTON_START],
}

var mouse_sensitivity := 0.0025
## Phone / tablet play (on-screen controls). Set by main.gd from `--touch` or
## the web launcher's "Play on phone". Also used as the low-power hint.
var touch_mode := false
## Stick vector from TouchControls (x right, y back), length <= 1.
var touch_move := Vector2.ZERO
var _mouse_delta := Vector2.ZERO
var _blockers: Dictionary = {}
var _wants_capture := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for action in DEFAULT_BINDINGS:
		_ensure_action(action, DEFAULT_BINDINGS[action], DEFAULT_JOY_BINDINGS.get(action, []))
	var left_click := InputEventMouseButton.new()
	left_click.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("advance_dialogue", left_click)


func _ensure_action(action: String, keys: Array, joy_buttons: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for key in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		InputMap.action_add_event(action, ev)
	for button in joy_buttons:
		var jev := InputEventJoypadButton.new()
		jev.button_index = button
		InputMap.action_add_event(action, jev)


func _input(event: InputEvent) -> void:
	if touch_mode and (event is InputEventMouseMotion or event is InputEventMouseButton):
		return   # emulated from touches; TouchControls handles looking
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_mouse_delta += event.relative
	elif event is InputEventMouseMotion and _wants_capture and not is_blocked() \
			and (event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT)) != 0:
		# Fallback when the browser refuses pointer lock: drag to look.
		_mouse_delta += event.relative
	elif event is InputEventMouseButton and event.pressed and _wants_capture and not is_blocked():
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Touch drag (in screen pixels) from the on-screen controls.
func add_look(pixels: Vector2) -> void:
	_mouse_delta += pixels


## True when the launcher or command line asked for phone controls.
static func wants_touch() -> bool:
	if "--touch" in OS.get_cmdline_user_args() or "--touch" in OS.get_cmdline_args():
		return true
	if OS.has_feature("web") and ClassDB.class_exists("JavaScriptBridge"):
		var v: Variant = JavaScriptBridge.eval("window.YALLA_TOUCH === true", true)
		return v == true
	return false


## Returns accumulated mouse motion (radians-scaled) and resets it.
func consume_look() -> Vector2:
	var d := _mouse_delta * mouse_sensitivity
	_mouse_delta = Vector2.ZERO
	var joy := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if joy.length() > 0.15:
		d += joy * 0.04
	return d


func move_vector() -> Vector2:
	if is_blocked():
		return Vector2.ZERO
	var v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if touch_move.length() > 0.12:
		v = touch_move.limit_length(1.0)
	var joy := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if joy.length() > 0.2:
		v = joy.limit_length(1.0)
	return v


## Gameplay wants the mouse captured (on-foot / in-car). UI can still block it.
func set_gameplay_capture(enabled: bool) -> void:
	_wants_capture = enabled
	_refresh_capture()


## A UI element (phone, dialogue choices, pause) takes the cursor.
func push_block(reason: String) -> void:
	_blockers[reason] = true
	_refresh_capture()


func pop_block(reason: String) -> void:
	_blockers.erase(reason)
	_refresh_capture()


func is_blocked() -> bool:
	return not _blockers.is_empty()


func is_blocked_by(reason: String) -> bool:
	return _blockers.has(reason)


func gameplay_action_pressed(action: String) -> bool:
	return not is_blocked() and Input.is_action_just_pressed(action)


func _refresh_capture() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif _wants_capture and not is_blocked():
		# Browsers only grant pointer lock from a click, and a refused request
		# leaves the mouse state stuck; on the web we capture in _input() on
		# the next click instead.
		if not OS.has_feature("web"):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_mouse_delta = Vector2.ZERO
