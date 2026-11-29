class_name TrafficLight
extends Node3D
## A working signal head on a pole (optionally with a mast arm reaching over
## the lanes). Faces -Z, like the static kit piece. Jordanian cycle:
## green -> flashing green -> amber -> red -> green.

signal changed(state: String)

@export var arm := 0.0          ## mast-arm length over the road (m, toward +X); 0 = plain pole
@export var height := 4.2
var state := "red"

var _lamps: Dictionary = {}     # "red"/"amber"/"green" -> MeshInstance3D
var _flash := 0.0
var _cycle_busy := false

static var _pole_cache: Dictionary = {}


func _ready() -> void:
	var key := "%0.1f_%0.1f" % [arm, height]
	if not _pole_cache.has(key):
		var mb := MeshBuilder.new()
		mb.cylinder("metal_dark", Vector3.ZERO, 0.1, height + (1.4 if arm > 0.0 else 0.0), 8)
		mb.box("signage_yellow", Vector3(0, 1.2, -0.11), Vector3(0.26, 0.32, 0.03))
		if arm > 0.0:
			var top := height + 1.25
			mb.box("metal_dark", Vector3(arm * 0.5, top, 0), Vector3(arm, 0.14, 0.14))
			mb.box("metal_dark", Vector3(0.8, top - 0.45, 0), Vector3(1.6, 0.08, 0.08), Basis(Vector3.BACK, 0.5))
		for hp in _head_positions():
			mb.box("metal_dark", hp + Vector3(0, -0.35, 0.03), Vector3(0.4, 1.15, 0.32))
			mb.box("metal_dark", hp + Vector3(0, -0.35, 0.2), Vector3(0.6, 1.35, 0.03))  # backboard
			for k in 3:
				mb.box("metal_dark", hp + Vector3(0, -0.02 - k * 0.34, -0.2), Vector3(0.28, 0.05, 0.12))  # visors
		_pole_cache[key] = mb.commit()
	var pole := MeshInstance3D.new()
	pole.mesh = _pole_cache[key]
	add_child(pole)
	for hp in _head_positions():
		for k in 3:
			var lamp := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.11
			sm.height = 0.12
			sm.radial_segments = 10
			sm.rings = 4
			lamp.mesh = sm
			lamp.position = hp + Vector3(0, -0.12 - k * 0.34, -0.13)
			add_child(lamp)
			var id: String = ["red", "amber", "green"][k]
			if not _lamps.has(id):
				_lamps[id] = []
			_lamps[id].append(lamp)
	set_state(state)


func _head_positions() -> Array:
	if arm > 0.0:
		return [Vector3(0, height, -0.05), Vector3(arm * 0.55, height + 1.05, 0), Vector3(arm * 0.95, height + 1.05, 0)]
	return [Vector3(0, height, -0.05)]


func set_state(s: String) -> void:
	state = s
	for id: String in _lamps:
		var lit: bool = id == s or (s == "flash_green" and id == "green")
		for lamp: MeshInstance3D in _lamps[id]:
			lamp.material_override = Mats.get_mat("lamp_" + id if lit else "lamp_off")
	changed.emit(s)


func _process(delta: float) -> void:
	if state != "flash_green":
		return
	_flash += delta
	var on := fmod(_flash, 0.6) < 0.3
	for lamp: MeshInstance3D in _lamps.get("green", []):
		lamp.material_override = Mats.get_mat("lamp_green" if on else "lamp_off")


## green -> flashing green -> amber -> red, then stays red.
func cycle_to_red(green_time := 0.0) -> void:
	if _cycle_busy:
		return
	_cycle_busy = true
	if green_time > 0.0:
		set_state("green")
		await get_tree().create_timer(green_time).timeout
	set_state("flash_green")
	await get_tree().create_timer(2.4).timeout
	set_state("amber")
	await get_tree().create_timer(2.0).timeout
	set_state("red")
	_cycle_busy = false
