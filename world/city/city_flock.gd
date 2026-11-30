class_name CityFlock
extends Node3D
## A shepherd grazing his flock on an empty lot in the middle of the
## neighbourhood — completely normal in Amman. The sheep wander and graze,
## bleat now and then, and scatter when you walk into them; the shepherd
## (and his dog) will chat, and try to sell you one.
## Placed from data/world/locations.json (amman > flocks).

var count := 12
var radius := 12.0
var global_pos := Vector3.ZERO
var _sheep: Array = []      # {node, target: Vector3 (local), wait, graze_mesh, stand_mesh}
var _built := false
var _bleat := 4.0
var _rng := RandomNumberGenerator.new()
var _ray_i := 0


static func spawn_all(parent: Node) -> void:
	for f in Locations.get_def("amman").get("flocks", []):
		var n := CityFlock.new()
		n.global_pos = GeoProjection.to_world(float(f.lat), float(f.lon))
		n.count = int(f.get("count", 12))
		n.radius = float(f.get("radius", 12.0))
		parent.add_child(n)


func _ready() -> void:
	name = "CityFlock"
	_rng.seed = 1511
	global_position = WorldStreamer.to_local(global_pos)
	WorldStreamer.tile_loaded.connect(func(_c): _try_build())
	_try_build.call_deferred()


func _try_build() -> void:
	if _built or not is_inside_tree():
		return
	var tile := WorldStreamer.tile_of(global_pos)
	if WorldStreamer.has_tile(tile) and not WorldStreamer.is_tile_loaded(tile):
		return
	_built = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	var g := global_position
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(g.x, g.y + 3000.0, g.z), Vector3(g.x, g.y - 3000.0, g.z))
	q.collision_mask = 1
	var hit := space.intersect_ray(q)
	global_position.y = hit.position.y if not hit.is_empty() else WorldStreamer.ground_height(WorldStreamer.to_global(g))
	var n := count if not InputRouter.touch_mode else count / 2
	for k in n:
		var a := _rng.randf() * TAU
		var p := Vector3(cos(a), 0, sin(a)) * _rng.randf_range(0.0, radius * 0.8)
		var node := MeshInstance3D.new()
		node.mesh = Kit.mesh("sheep_graze")
		node.position = p
		node.rotation.y = _rng.randf() * TAU
		node.scale = Vector3.ONE * _rng.randf_range(0.85, 1.1)
		add_child(node)
		_sheep.append({"node": node, "target": p, "wait": _rng.randf_range(0.0, 6.0), "y": 0.0})
	# The shepherd with his stick, and the dog lying at his feet.
	var shep := HumanRig.make("elder", 77)
	shep.position = Vector3(radius * 0.9, 0, 0)
	shep.rotation.y = -PI * 0.5
	add_child(shep)
	var stick := MeshInstance3D.new()
	var smb := MeshBuilder.new()
	smb.cylinder("wood", Vector3(0, -0.9, 0), 0.02, 1.6, 5)
	stick.mesh = smb.commit()
	shep.hold(stick)
	var dog := MeshInstance3D.new()
	dog.mesh = Kit.mesh("dog")
	dog.position = Vector3(radius * 0.9 - 1.2, 0, 1.0)
	dog.rotation.y = 2.4
	add_child(dog)
	var talk := Node3D.new()
	talk.position = shep.position + Vector3(0, 1.2, 0)
	add_child(talk)
	var it := Interactable.attach(talk, "shepherd", "Talk to the shepherd", "الراعي", 2.6)
	it.interacted.connect(func(_b): DialogueManager.play("city_shepherd", "conversation"))
	_settle_all()


func _ground(at: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 40, 0), at - Vector3(0, 40, 0))
	q.collision_mask = 1
	var hit := space.intersect_ray(q)
	return at.y if hit.is_empty() else hit.position.y


func _settle_all() -> void:
	for sh in _sheep:
		var n: Node3D = sh.node
		var g := _ground(n.global_position)
		n.global_position.y = g


func _process(delta: float) -> void:
	if _sheep.is_empty():
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var ppos := to_local(player.global_position) if player else Vector3.INF
	_bleat -= delta
	for sh in _sheep:
		var n: Node3D = sh.node
		var p := n.position
		var away := Vector3.ZERO
		if ppos != Vector3.INF:
			away = p - ppos
			away.y = 0.0
		if away != Vector3.ZERO and away.length() < 3.5:
			# Scatter from whoever walks into the flock.
			sh.target = p + away.normalized() * 4.0
			sh.wait = 0.0
			if _bleat <= 0.0:
				_baa(n)
		var to: Vector3 = sh.target - p
		to.y = 0.0
		if sh.wait > 0.0:
			sh.wait -= delta
			if sh.wait <= 0.0:
				var a := _rng.randf() * TAU
				sh.target = Vector3(cos(a), 0, sin(a)) * _rng.randf_range(0.0, radius * 0.8)
		elif to.length() > 0.15:
			var fast := away != Vector3.ZERO and away.length() < 3.5
			var step := (1.7 if fast else 0.35) * delta
			n.position += to.normalized() * minf(step, to.length())
			n.rotation.y = lerp_angle(n.rotation.y, atan2(-to.x, -to.z), minf(1.0, 4.0 * delta))
			if (n as MeshInstance3D).mesh != Kit.mesh("sheep"):
				(n as MeshInstance3D).mesh = Kit.mesh("sheep")
		else:
			sh.wait = _rng.randf_range(3.0, 10.0)
			(n as MeshInstance3D).mesh = Kit.mesh("sheep_graze")
	# Keep feet on the ground, a couple of sheep per frame.
	for k in 2:
		_ray_i = (_ray_i + 1) % _sheep.size()
		var n2: Node3D = _sheep[_ray_i].node
		n2.global_position.y = _ground(n2.global_position)
	if _bleat <= 0.0:
		_baa(_sheep[_rng.randi() % _sheep.size()].node)


func _baa(n: Node3D) -> void:
	_bleat = _rng.randf_range(5.0, 12.0)
	AudioDirector.play_at("baa", n, -6.0, _rng.randf_range(0.85, 1.2))
