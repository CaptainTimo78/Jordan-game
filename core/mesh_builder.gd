class_name MeshBuilder
extends RefCounted
## Small procedural-geometry helper used by the building kit, the OSM
## importer and greybox interiors. Accumulates triangles per material name,
## then commits one ArrayMesh with one surface per material.
##
## Godot treats clockwise-wound triangles (seen from the front) as front faces.
## Every primitive here takes an explicit outward normal and orients its
## triangles from it, so callers never think about winding.

var color := Color.WHITE
## Triangles added while true are also recorded as collision faces.
var collide := false
var collision_faces := PackedVector3Array()

var _tools: Dictionary = {}
var _counts: Dictionary = {}


func is_empty() -> bool:
	return _tools.is_empty()


func triangle_count() -> int:
	var n := 0
	for k in _counts:
		n += _counts[k]
	return n


func _st(mat: String) -> SurfaceTool:
	var st: SurfaceTool = _tools.get(mat)
	if st == null:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[mat] = st
		_counts[mat] = 0
	return st


## One triangle; `normal` is the intended outward direction.
func tri(mat: String, a: Vector3, b: Vector3, c: Vector3, normal := Vector3.ZERO) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	if normal != Vector3.ZERO and n.dot(normal) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	var st := _st(mat)
	st.set_color(color)
	for v in [a, b, c]:
		st.set_normal(n)
		st.set_uv(_auto_uv(v, n))
		st.add_vertex(v)
	_counts[mat] += 1
	if collide:
		collision_faces.append(a)
		collision_faces.append(b)
		collision_faces.append(c)


## Triangle with a colour per vertex (for gradients such as grime near the ground).
func tri_colors(mat: String, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, normal := Vector3.ZERO) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	if normal != Vector3.ZERO and n.dot(normal) < 0.0:
		var t := b
		b = c
		c = t
		var tc := cb
		cb = cc
		cc = tc
		n = -n
	var st := _st(mat)
	var verts := [a, b, c]
	var cols := [ca, cb, cc]
	for i in 3:
		st.set_color(cols[i])
		st.set_normal(n)
		st.set_uv(_auto_uv(verts[i], n))
		st.add_vertex(verts[i])
	_counts[mat] += 1
	if collide:
		collision_faces.append(a)
		collision_faces.append(b)
		collision_faces.append(c)


## Walls like walls(), shaded from `c_bottom` at y0 to `c_top` at y1.
func walls_gradient(mat: String, pts: PackedVector2Array, y0: float, y1: float, c_bottom: Color, c_top: Color, outward := true) -> void:
	var ccw := Geometry2D.is_polygon_clockwise(pts) == false
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var d := (b - a)
		if d.length_squared() < 1e-6:
			continue
		var n2 := Vector2(d.y, -d.x).normalized()
		if not ccw:
			n2 = -n2
		if not outward:
			n2 = -n2
		var n := Vector3(n2.x, 0, n2.y)
		var p0 := Vector3(a.x, y0, a.y)
		var p1 := Vector3(b.x, y0, b.y)
		var p2 := Vector3(b.x, y1, b.y)
		var p3 := Vector3(a.x, y1, a.y)
		tri_colors(mat, p0, p1, p2, c_bottom, c_bottom, c_top, n)
		tri_colors(mat, p0, p2, p3, c_bottom, c_top, c_top, n)


## Quad p0-p1-p2-p3 (in order around the edge).
func quad(mat: String, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, normal := Vector3.ZERO) -> void:
	if normal == Vector3.ZERO:
		normal = (p1 - p0).cross(p3 - p0).normalized()
	tri(mat, p0, p1, p2, normal)
	tri(mat, p0, p2, p3, normal)


## Axis-aligned (in `basis`) box centred at `center`.
func box(mat: String, center: Vector3, size: Vector3, basis := Basis.IDENTITY, skip_bottom := false) -> void:
	var h := size * 0.5
	var ax := basis.x
	var ay := basis.y
	var az := basis.z
	var corner := func(sx: float, sy: float, sz: float) -> Vector3:
		return center + ax * (h.x * sx) + ay * (h.y * sy) + az * (h.z * sz)
	# +X, -X, +Y, -Y, +Z, -Z
	quad(mat, corner.call(1, -1, -1), corner.call(1, 1, -1), corner.call(1, 1, 1), corner.call(1, -1, 1), ax)
	quad(mat, corner.call(-1, -1, 1), corner.call(-1, 1, 1), corner.call(-1, 1, -1), corner.call(-1, -1, -1), -ax)
	quad(mat, corner.call(-1, 1, -1), corner.call(-1, 1, 1), corner.call(1, 1, 1), corner.call(1, 1, -1), ay)
	if not skip_bottom:
		quad(mat, corner.call(-1, -1, 1), corner.call(-1, -1, -1), corner.call(1, -1, -1), corner.call(1, -1, 1), -ay)
	quad(mat, corner.call(-1, -1, 1), corner.call(1, -1, 1), corner.call(1, 1, 1), corner.call(-1, 1, 1), az)
	quad(mat, corner.call(1, -1, -1), corner.call(-1, -1, -1), corner.call(-1, 1, -1), corner.call(1, 1, -1), -az)


## Box spanning two points (a thin beam / rod between them).
func beam(mat: String, from: Vector3, to: Vector3, thickness: float, up := Vector3.UP) -> void:
	var d := to - from
	var length := d.length()
	if length < 1e-4:
		return
	var z := d / length
	var x := up.cross(z)
	if x.length_squared() < 1e-6:
		x = Vector3.RIGHT.cross(z)
	x = x.normalized()
	var y := z.cross(x).normalized()
	box(mat, (from + to) * 0.5, Vector3(thickness, thickness, length), Basis(x, y, z))


## Cylinder along `axis` (default up) from `base`.
func cylinder(mat: String, base: Vector3, radius: float, height: float, segments := 10,
		axis := Vector3.UP, caps := true, top_radius := -1.0) -> void:
	if top_radius < 0.0:
		top_radius = radius
	var up := axis.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var fwd := up.cross(side).normalized()
	var top := base + up * height
	for i in segments:
		var a0 := TAU * i / segments
		var a1 := TAU * (i + 1) / segments
		var d0 := side * cos(a0) + fwd * sin(a0)
		var d1 := side * cos(a1) + fwd * sin(a1)
		var mid := (d0 + d1).normalized()
		quad(mat, base + d0 * radius, base + d1 * radius, top + d1 * top_radius, top + d0 * top_radius, mid)
		if caps:
			tri(mat, top, top + d0 * top_radius, top + d1 * top_radius, up)
			tri(mat, base, base + d1 * radius, base + d0 * radius, -up)


## Low-poly UV sphere (scaled per axis).
func sphere(mat: String, center: Vector3, radii: Vector3, rings := 5, segments := 8) -> void:
	for r in rings:
		var t0 := PI * r / rings
		var t1 := PI * (r + 1) / rings
		for s in segments:
			var p0 := TAU * s / segments
			var p1 := TAU * (s + 1) / segments
			var v := func(t: float, p: float) -> Vector3:
				return center + Vector3(sin(t) * cos(p) * radii.x, cos(t) * radii.y, sin(t) * sin(p) * radii.z)
			var a: Vector3 = v.call(t0, p0)
			var b: Vector3 = v.call(t0, p1)
			var c: Vector3 = v.call(t1, p1)
			var d: Vector3 = v.call(t1, p0)
			var n := ((a + b + c + d) * 0.25 - center).normalized()
			quad(mat, a, b, c, d, n)


## Flat polygon (points in the XZ plane at height y). Handles concave shapes.
func polygon(mat: String, pts: PackedVector2Array, y: float, facing_up := true) -> void:
	var idx := Geometry2D.triangulate_polygon(pts)
	var n := Vector3.UP if facing_up else Vector3.DOWN
	for i in range(0, idx.size(), 3):
		var a := pts[idx[i]]
		var b := pts[idx[i + 1]]
		var c := pts[idx[i + 2]]
		tri(mat, Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y), n)


## Vertical walls around a polygon from y0 to y1 (outward-facing).
func walls(mat: String, pts: PackedVector2Array, y0: float, y1: float, outward := true) -> void:
	var ccw := Geometry2D.is_polygon_clockwise(pts) == false
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var d := (b - a)
		if d.length_squared() < 1e-6:
			continue
		var n2 := Vector2(d.y, -d.x).normalized()
		if not ccw:
			n2 = -n2
		if not outward:
			n2 = -n2
		var n := Vector3(n2.x, 0, n2.y)
		quad(mat, Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y), n)


## Commits everything into an ArrayMesh (one surface per material name).
## `material_lookup` maps names to Materials (defaults to Mats.get_mat).
func commit(mesh: ArrayMesh = null, material_lookup: Callable = Callable()) -> ArrayMesh:
	if mesh == null:
		mesh = ArrayMesh.new()
	var names := _tools.keys()
	names.sort()
	for mat_name in names:
		var st: SurfaceTool = _tools[mat_name]
		st.index()
		var surface_index := mesh.get_surface_count()
		st.commit(mesh)
		var m: Material = material_lookup.call(mat_name) if material_lookup.is_valid() else Mats.get_mat(mat_name)
		mesh.surface_set_material(surface_index, m)
		mesh.surface_set_name(surface_index, mat_name)
	return mesh


func collision_shape() -> ConcavePolygonShape3D:
	if collision_faces.is_empty():
		return null
	var s := ConcavePolygonShape3D.new()
	s.set_faces(collision_faces)
	return s


static func _auto_uv(v: Vector3, n: Vector3) -> Vector2:
	var an := n.abs()
	if an.y > 0.7:
		return Vector2(v.x, v.z)
	if an.x > an.z:
		return Vector2(v.z, -v.y)
	return Vector2(v.x, -v.y)
