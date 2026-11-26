@tool
class_name KitMultiMesh
extends MultiMeshInstance3D
## Instanced kit piece whose per-instance data lives in this node (so tiles
## can be generated and saved without a GPU — a MultiMesh keeps its instance
## buffer only inside the RenderingServer). The MultiMesh is rebuilt on load.

## Floats per instance: 12 (basis x/y/z + origin) + 4 colour + 1 custom (lit window flag).
const STRIDE := 17

@export var piece := ""
@export var data := PackedFloat32Array()


func _ready() -> void:
	rebuild()


func instance_total() -> int:
	return data.size() / STRIDE


func set_instances(xforms: Array, colors: Array, custom: Array) -> void:
	var d := PackedFloat32Array()
	d.resize(xforms.size() * STRIDE)
	for i in xforms.size():
		var t: Transform3D = xforms[i]
		var c: Color = colors[i]
		var o := i * STRIDE
		var vals := [t.basis.x.x, t.basis.x.y, t.basis.x.z, t.basis.y.x, t.basis.y.y, t.basis.y.z,
			t.basis.z.x, t.basis.z.y, t.basis.z.z, t.origin.x, t.origin.y, t.origin.z,
			c.r, c.g, c.b, c.a, float(custom[i])]
		for k in STRIDE:
			d[o + k] = vals[k]
	data = d


func rebuild() -> void:
	var n := instance_total()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = Kit.mesh(piece)
	mm.instance_count = n
	for i in n:
		var o := i * STRIDE
		var basis := Basis(Vector3(data[o], data[o + 1], data[o + 2]), Vector3(data[o + 3], data[o + 4], data[o + 5]),
			Vector3(data[o + 6], data[o + 7], data[o + 8]))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(data[o + 9], data[o + 10], data[o + 11])))
		mm.set_instance_color(i, Color(data[o + 12], data[o + 13], data[o + 14], data[o + 15]))
		mm.set_instance_custom_data(i, Color(data[o + 16], 0, 0, 0))
	multimesh = mm
