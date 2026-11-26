@tool
class_name EraLayer
extends Node3D
## Content that only exists in one era.
##
## THEN = how the player remembers Amman (visible in Nostalgic mode),
## NOW  = how it is today (visible in Modern mode).
## Example: Abdoun Bridge (opened 2006) is NOW-only; the old airport terminal
## ceiling is THEN-only. Physics of hidden layers is disabled too, so in memory
## you really can't drive across a bridge that didn't exist yet.

enum Era { NOW, THEN }

@export var era: Era = Era.NOW:
	set(value):
		era = value
		if is_inside_tree() and not Engine.is_editor_hint():
			apply_mode(RenderMode.current_mode)

## In the editor, preview this layer regardless of mode.
@export var editor_preview := true


func _ready() -> void:
	add_to_group("era_layer")
	if Engine.is_editor_hint():
		visible = editor_preview
		return
	apply_mode(RenderMode.current_mode)


func apply_mode(mode: int) -> void:
	var nostalgic := mode == 1
	var show := (era == Era.THEN) == nostalgic
	visible = show
	process_mode = Node.PROCESS_MODE_INHERIT if show else Node.PROCESS_MODE_DISABLED
