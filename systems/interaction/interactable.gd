class_name Interactable
extends Node3D
## Something the player can use with E: an NPC to talk to, a door, a fridge.
## The player scans the "interactable" group each frame and shows the prompt
## of the closest one in front of them.

signal interacted(by: Node3D)

@export var id := ""
@export var prompt_en := "Interact"
@export var prompt_ar := ""
@export var radius := 2.2
@export var enabled := true
## Optional: play this dialogue (conversation mode) when used.
@export var dialogue_id := ""
## Optional: expression that must be true for the prompt to show.
@export var condition := ""


func _ready() -> void:
	add_to_group("interactable")


func can_interact() -> bool:
	return enabled and is_visible_in_tree() and ScriptContext.check(condition)


func prompt_text() -> String:
	return "%s — %s%s" % ["USE" if InputRouter.touch_mode else "E", prompt_en, ("   ·   " + prompt_ar) if prompt_ar != "" else ""]


func interact(by: Node3D) -> void:
	EventBus.interacted.emit(id)
	interacted.emit(by)
	if dialogue_id != "":
		await DialogueManager.play(dialogue_id, "conversation")


static func attach(parent: Node3D, id_: String, en: String, ar := "", r := 2.2, dlg := "") -> Interactable:
	var i := Interactable.new()
	i.name = "Interactable_" + id_
	i.id = id_
	i.prompt_en = en
	i.prompt_ar = ar
	i.radius = r
	i.dialogue_id = dlg
	parent.add_child(i)
	return i
