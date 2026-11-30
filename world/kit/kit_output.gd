class_name KitOutput
extends RefCounted
## Accumulates assembled buildings/props (merged shell mesh + instanced kit
## pieces + sign labels), then turns them into nodes in one go. One KitOutput
## per tile keeps draw calls low: one shell mesh and one MultiMesh per piece type.

const SIGN_FONT := "res://assets/ui/font_sign.tres"
## Instanced pieces that get simple collision so people and cars can't pass
## through them: [shape, size, centre offset].
const COLLIDERS := {
	"car_parked": ["box", Vector3(1.8, 1.4, 4.4), Vector3(0, 0.75, 0)],
	"car_classic": ["box", Vector3(1.8, 1.4, 4.7), Vector3(0, 0.75, 0)],
	"pickup": ["box", Vector3(1.8, 1.8, 5.2), Vector3(0, 0.9, 0)],
	"pickup_sheep": ["box", Vector3(1.8, 1.8, 5.2), Vector3(0, 0.9, 0)],
	"minibus": ["box", Vector3(2.0, 2.5, 6.9), Vector3(0, 1.25, 0)],
	"sheep": ["box", Vector3(0.5, 0.9, 1.2), Vector3(0, 0.45, 0)],
	"sheep_graze": ["box", Vector3(0.5, 0.9, 1.2), Vector3(0, 0.45, 0)],
	"street_lamp": ["cyl", Vector3(0.12, 8.0, 0), Vector3(0, 4.0, 0)],
	"traffic_light": ["cyl", Vector3(0.12, 4.2, 0), Vector3(0, 2.1, 0)],
	"tree_palm": ["cyl", Vector3(0.24, 6.0, 0), Vector3(0, 3.0, 0)],
	"tree_olive": ["cyl", Vector3(0.2, 1.6, 0), Vector3(0, 0.8, 0)],
	"billboard": ["cyl", Vector3(0.3, 7.0, 0), Vector3(0, 3.5, 0)],
	"dumpster": ["box", Vector3(1.75, 1.3, 1.1), Vector3(0, 0.65, 0)],
	"planter": ["box", Vector3(1.1, 0.6, 1.1), Vector3(0, 0.3, 0)],
	"street_sign": ["cyl", Vector3(0.06, 2.6, 0), Vector3(0, 1.3, 0)],
}

var shell := MeshBuilder.new()
var instances: Dictionary = {}   # piece_id -> {"xf": Array[Transform3D], "color": Array[Color], "custom": Array[float]}
var labels: Array = []           # {text, xf, color, size}
## Street furniture gets physics colliders by default; scenery nobody can
## walk up to (the Airport Road drive) turns them off.
var make_colliders := true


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
		var kmm := KitMultiMesh.new()
		kmm.name = prefix + "Kit_" + id
		kmm.piece = id
		kmm.set_instances(e.xf, e.color, e.custom)
		# _ready() builds the MultiMesh once this is in the tree; tiles saved
		# offline keep only the compact instance data.
		parent.add_child(kmm)
		_own(kmm, scene_owner)
		if make_colliders and COLLIDERS.has(id):
			_add_colliders(parent, scene_owner, prefix + "Col_" + id, COLLIDERS[id], e.xf)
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


static func _add_colliders(parent: Node3D, scene_owner: Node, node_name: String, spec: Array, xforms: Array) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	# Street furniture and parked cars are obstacles (layer 3), not ground:
	# walkers bump into them but vehicle ground probes never land on them.
	body.collision_layer = 4
	body.collision_mask = 0
	parent.add_child(body)
	_own(body, scene_owner)
	var shape: Shape3D
	if spec[0] == "box":
		var b := BoxShape3D.new()
		b.size = spec[1]
		shape = b
	else:
		var c := CylinderShape3D.new()
		c.radius = spec[1].x
		c.height = spec[1].y
		shape = c
	for xf in xforms:
		var cs := CollisionShape3D.new()
		cs.shape = shape
		var t: Transform3D = xf
		cs.transform = Transform3D(t.basis.orthonormalized(), t.origin + t.basis.orthonormalized() * spec[2])
		body.add_child(cs)
		_own(cs, scene_owner)


static func _own(n: Node, scene_owner: Node) -> void:
	if scene_owner:
		n.owner = scene_owner
