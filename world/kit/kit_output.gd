class_name KitOutput
extends RefCounted
## Accumulates assembled buildings/props (merged shell mesh + instanced kit
## pieces + sign labels), then turns them into nodes in one go. One KitOutput
## per tile keeps draw calls low: one shell mesh and one MultiMesh per piece type.

const SIGN_FONT := "res://assets/ui/font_sign.tres"

var shell := MeshBuilder.new()
var instances: Dictionary = {}   # piece_id -> {"xf": Array[Transform3D], "color": Array[Color], "custom": Array[float]}
var labels: Array = []           # {text, xf, color, size}


func add_instance(piece: String, xf: Transform3D, color := Color.WHITE, custom := 0.0) -> void:
	var e: Dictionary = instances.get(piece, {})
	if e.is_empty():
		e = {"xf": [], "color": [], "custom": []}
		instances[piece] = e
	e.xf.append(xf)
	e.color.append(color)
	e.custom.append(custom)


func add_label(text: String, xf: Transform3D, color := Color.WHITE, size := 40) -> void:
	labels.append({"text": text, "xf": xf, "color": color, "size": size})


func instance_count() -> int:
	var n := 0
	for k in instances:
		n += instances[k].xf.size()
	return n


## Creates the nodes under `parent`. `scene_owner` is set as owner on every
## created node so the result can be packed into a .scn (tiles).
func build(parent: Node3D, scene_owner: Node = null, prefix := "") -> void:
	if not shell.is_empty():
		var mi := MeshInstance3D.new()
		mi.name = prefix + "Shells"
		mi.mesh = shell.commit()
		parent.add_child(mi)
		_own(mi, scene_owner)
		var shape := shell.collision_shape()
		if shape:
			var body := StaticBody3D.new()
			body.name = prefix + "ShellCollision"
			parent.add_child(body)
			_own(body, scene_owner)
			var cs := CollisionShape3D.new()
			cs.shape = shape
			body.add_child(cs)
			_own(cs, scene_owner)
	var ids := instances.keys()
	ids.sort()
	for id in ids:
		var e: Dictionary = instances[id]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = Kit.mesh(id)
		mm.instance_count = e.xf.size()
		for i in e.xf.size():
			mm.set_instance_transform(i, e.xf[i])
			mm.set_instance_color(i, e.color[i])
			mm.set_instance_custom_data(i, Color(e.custom[i], 0, 0, 0))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = prefix + "Kit_" + id
		mmi.multimesh = mm
		parent.add_child(mmi)
		_own(mmi, scene_owner)
	if not labels.is_empty():
		var font: Font = load(SIGN_FONT)
		var holder := Node3D.new()
		holder.name = prefix + "Signs"
		parent.add_child(holder)
		_own(holder, scene_owner)
		for l in labels:
			var lab := Label3D.new()
			lab.text = l.text
			lab.font = font
			lab.font_size = l.size
			lab.pixel_size = 0.006
			lab.modulate = l.color
			lab.outline_size = 0
			lab.transform = l.xf
			lab.double_sided = false
			holder.add_child(lab)
			_own(lab, scene_owner)


static func _own(n: Node, scene_owner: Node) -> void:
	if scene_owner:
		n.owner = scene_owner
