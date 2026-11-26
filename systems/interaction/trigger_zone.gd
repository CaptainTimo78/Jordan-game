class_name TriggerZone
extends Area3D
## Box volume that reports the player entering it (EventBus.area_entered) and
## optionally sets a flag — quests use `flag('...')` in complete_when.

@export var zone_id := ""
@export var size := Vector3(4, 3, 4)
@export var set_flag_on_enter := ""
@export var once := true

var _fired := false


func _ready() -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	add_child(cs)
	monitoring = true
	monitorable = false
	collision_layer = 0
	collision_mask = 2   # the player's layer
	body_entered.connect(_on_body)
	body_exited.connect(func(b): if b.is_in_group("player"): EventBus.area_exited.emit(zone_id))


func _on_body(body: Node3D) -> void:
	if not body.is_in_group("player") or (once and _fired):
		return
	_fired = true
	if set_flag_on_enter != "":
		GameState.set_flag(set_flag_on_enter)
	EventBus.area_entered.emit(zone_id)


static func create(parent: Node3D, id_: String, pos: Vector3, box_size: Vector3, flag := "") -> TriggerZone:
	var t := TriggerZone.new()
	t.name = "Trigger_" + id_
	t.zone_id = id_
	t.size = box_size
	t.set_flag_on_enter = flag
	t.position = pos
	parent.add_child(t)
	return t
