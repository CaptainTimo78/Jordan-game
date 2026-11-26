class_name NPC
extends CharacterBody3D
## Greybox person: look, name tag, optional talk dialogue, walk_to(), face().

@export var character_id := ""
@export var look := "traveler"
@export var name_en := ""
@export var name_ar := ""
@export var talk_dialogue := ""
@export var talk_prompt := "Talk"
@export var seated := false
@export var show_name := true

var interactable: Interactable
var _walk_target := Vector3.INF
var _walk_speed := 1.4
var _name_tag: Label3D
var _bob := randf() * TAU

signal reached


func _ready() -> void:
	add_to_group("npc")
	collision_layer = 1 if not seated else 0
	collision_mask = 1
	if not seated:
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.3
		cap.height = 1.7
		cs.shape = cap
		cs.position.y = 0.85
		add_child(cs)
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = CharacterMesh.get_mesh(look)
	add_child(mi)
	if character_id != "" and name_en == "":
		name_en = Relationships.display_name(character_id)
		name_ar = Relationships.display_name(character_id, "ar")
	if show_name and name_en != "":
		_name_tag = Label3D.new()
		_name_tag.text = "%s\n%s" % [name_ar, name_en] if name_ar != "" else name_en
		_name_tag.font = load("res://assets/ui/font_ui.tres")
		_name_tag.font_size = 40
		_name_tag.pixel_size = 0.004
		_name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_name_tag.position.y = 2.05
		_name_tag.modulate = Color(1, 0.95, 0.85)
		_name_tag.outline_size = 8
		add_child(_name_tag)
	if talk_dialogue != "":
		interactable = Interactable.attach(self, "npc_" + (character_id if character_id != "" else name), talk_prompt, "", 2.4, talk_dialogue)
		interactable.position.y = 1.2


func _process(delta: float) -> void:
	_bob += delta * 2.0
	var body := get_node_or_null("Body") as Node3D
	if body and _walk_target == Vector3.INF:
		body.position.y = sin(_bob) * 0.006
	if _name_tag:
		var p := get_tree().get_first_node_in_group("player") as Node3D
		_name_tag.visible = p != null and p.visible and p.global_position.distance_to(global_position) < 7.0


func _physics_process(delta: float) -> void:
	if seated:
		return
	if _walk_target != Vector3.INF:
		var to := _walk_target - global_position
		to.y = 0.0
		if to.length() < 0.25:
			_walk_target = Vector3.INF
			velocity = Vector3.ZERO
			reached.emit()
		else:
			var dir := to.normalized()
			velocity.x = dir.x * _walk_speed
			velocity.z = dir.z * _walk_speed
			rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), minf(1.0, 8.0 * delta))
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0.0
	if _walk_target == Vector3.INF:
		velocity.x = 0.0
		velocity.z = 0.0
	move_and_slide()


func walk_to(target: Vector3, speed := 1.4) -> void:
	_walk_target = target
	_walk_speed = speed
	await reached


func face(target: Vector3) -> void:
	var to := target - global_position
	rotation.y = atan2(-to.x, -to.z)


static func spawn(parent: Node, look_: String, pos: Vector3, yaw := 0.0, char_id := "", dialogue := "", en := "", ar := "") -> NPC:
	var n := NPC.new()
	n.look = look_
	n.character_id = char_id
	n.talk_dialogue = dialogue
	n.name_en = en
	n.name_ar = ar
	n.position = pos
	n.rotation.y = yaw
	parent.add_child(n)
	return n
