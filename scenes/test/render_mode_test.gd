extends Control
## Render-mode demo: F2 toggles Modern / Nostalgic with the CRT transition.
## [ / ] shrink / grow memory reach (Nostalgic fog wall), T cycles time of day.

const TIMES := [18.0 * 60 + 55, 12.0 * 60 + 30, 7.0 * 60 + 15, 21.0 * 60 + 30]

@onready var content: Node = $ModeViewport/SubViewport/RenderTestContent
@onready var label: Label = $HUD/Info
var _time_index := 0


func _ready() -> void:
	RenderMode.mode_changed.connect(func(_m): _refresh())
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_BRACKETLEFT:
				GameState.set_var("memory_reach", maxf(20.0, RenderMode.memory_reach() - 25.0))
				RenderMode._apply_environments()
			KEY_BRACKETRIGHT:
				RenderMode.grow_memory_reach(25.0)
			KEY_T:
				_time_index = (_time_index + 1) % TIMES.size()
				content.get_node("SkyController").fixed_minute = TIMES[_time_index]
		_refresh()


func _refresh() -> void:
	label.text = "F2: switch  —  %s\nMemory reach: %d m   [ / ]\nT: time of day  (%s)\nWASD + mouse, Q/E, Shift" % [
		RenderMode.profile().display_name.to_upper(), int(RenderMode.memory_reach()),
		DataUtil.format_clock(TIMES[_time_index])]
