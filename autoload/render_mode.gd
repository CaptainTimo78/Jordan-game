extends Node
## Modern ⇄ Nostalgic presentation switch — the game's signature feature.
##
## Story framing (main quest "Thakira"): Nostalgic is how Sami *remembers*
## Jordan; Modern is how it is *now*. The Nostalgic draw distance is his memory
## reach (GameState var "memory_reach") and grows as he reconnects.
##
## Pieces this coordinates:
##   - global shader uniforms read by render/shaders/yalla_surface.gdshader
##   - every ModeViewport (internal resolution, upscale filter, post shader)
##   - every ModeEnvironment (Environment per mode + profile overrides, sun shadows)
##   - global shadow atlas/filter quality
##   - EraLayer nodes (THEN/NOW content)
##   - the CRT transition overlay

signal mode_changed(mode: int)

enum Mode { MODERN, NOSTALGIC }

const PROFILE_PATHS := {
	Mode.MODERN: "res://render/profiles/modern.tres",
	Mode.NOSTALGIC: "res://render/profiles/nostalgic.tres",
}
const CRT_SHADER := preload("res://render/shaders/crt_transition.gdshader")

var current_mode: int = Mode.MODERN
var profiles: Dictionary = {}
## Story/cutscenes can lock the toggle.
var toggle_locked := false
var transition_time := 0.75

var _viewports: Array = []
var _environments: Array = []
var _transitioning := false
var _crt_layer: CanvasLayer
var _crt_mat: ShaderMaterial
var _memory_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_profiles()
	_build_crt_overlay()
	_apply()


func _ensure_profiles() -> void:
	if not profiles.is_empty():
		return
	for mode in PROFILE_PATHS:
		var path: String = PROFILE_PATHS[mode]
		var p: RenderProfile = load(path) if ResourceLoader.exists(path) else null
		if p == null:
			push_warning("RenderMode: %s missing, using defaults" % path)
			p = RenderProfile.new()
		profiles[mode] = p


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_render_mode"):
		toggle()
		get_viewport().set_input_as_handled()


func profile() -> RenderProfile:
	_ensure_profiles()
	return profiles[current_mode]


func is_nostalgic() -> bool:
	return current_mode == Mode.NOSTALGIC


func is_transitioning() -> bool:
	return _transitioning


func toggle() -> void:
	if toggle_locked:
		EventBus.notify.emit("…")
		return
	set_mode(Mode.NOSTALGIC if current_mode == Mode.MODERN else Mode.MODERN)


func set_mode(mode: int, instant := false) -> void:
	if instant or not is_inside_tree() or _crt_layer == null:
		current_mode = mode
		_apply()
		return
	if _transitioning or mode == current_mode:
		return
	_transitioning = true
	AudioDirector.play_sfx("crt_off")
	_crt_layer.visible = true
	var t := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	t.tween_method(_set_crt, 0.0, 1.0, transition_time * 0.5).set_ease(Tween.EASE_IN)
	await t.finished
	current_mode = mode
	_apply()
	# Give SDFGI / shadows a couple of frames to settle while the tube is dark.
	await get_tree().process_frame
	await get_tree().process_frame
	AudioDirector.play_sfx("crt_on")
	var t2 := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	t2.tween_method(_set_crt, 1.0, 0.0, transition_time * 0.5).set_ease(Tween.EASE_OUT)
	await t2.finished
	_crt_layer.visible = false
	_transitioning = false


func memory_reach() -> float:
	var v: Variant = GameState.get_var("memory_reach")
	return float(v) if v != null else 60.0


## Story progression: Sami remembers more of the city. Smoothly pushes the
## Nostalgic fog wall out.
func grow_memory_reach(meters: float) -> void:
	var from := memory_reach()
	var to := from + meters
	GameState.set_var("memory_reach", to)
	if _memory_tween:
		_memory_tween.kill()
	_memory_tween = create_tween()
	_memory_tween.tween_method(_set_memory_reach_live, from, to, 3.0)
	EventBus.notify.emit("A memory comes back.")


func _set_memory_reach_live(v: float) -> void:
	GameState.vars["memory_reach"] = v
	_apply_environments()


func register_viewport(v: Node) -> void:
	if not _viewports.has(v):
		_viewports.append(v)
	v.apply_profile(profile())


func unregister_viewport(v: Node) -> void:
	_viewports.erase(v)


func register_environment(e: Node) -> void:
	if not _environments.has(e):
		_environments.append(e)
	e.apply_profile(profile(), current_mode, memory_reach())


func unregister_environment(e: Node) -> void:
	_environments.erase(e)


func _apply() -> void:
	var p := profile()
	RenderingServer.directional_shadow_atlas_set_size(p.directional_shadow_size, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(p.shadow_filter_quality)
	RenderingServer.positional_soft_shadow_filter_set_quality(p.shadow_filter_quality)
	if _viewports.is_empty():
		p.push_global_uniforms(Vector2(DisplayServer.window_get_size()) / 3.0)
	for v in _viewports:
		v.apply_profile(p)
	_apply_environments()
	if is_inside_tree():
		for n in get_tree().get_nodes_in_group("era_layer"):
			n.apply_mode(current_mode)
	mode_changed.emit(current_mode)
	EventBus.render_mode_changed.emit(current_mode)


func _apply_environments() -> void:
	var p := profile()
	for e in _environments:
		e.apply_profile(p, current_mode, memory_reach())


func _build_crt_overlay() -> void:
	_crt_layer = CanvasLayer.new()
	_crt_layer.layer = 120
	_crt_layer.visible = false
	add_child(_crt_layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crt_mat = ShaderMaterial.new()
	_crt_mat.shader = CRT_SHADER
	rect.material = _crt_mat
	_crt_layer.add_child(rect)


func _set_crt(v: float) -> void:
	_crt_mat.set_shader_parameter("progress", v)
