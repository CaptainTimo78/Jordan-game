class_name ModeViewport
extends SubViewportContainer
## Hosts the 3D world in a SubViewport so the Nostalgic profile can render it at
## ~240p and upscale with nearest filtering, then run the dither/colour post
## shader at the low resolution. UI is drawn outside, so it stays crisp.
##
## Put this at the root of any scene that shows the world; add 3D content under
## the child SubViewport (see render/mode_viewport.tscn).

const POST_SHADER := preload("res://render/shaders/post_screen.gdshader")

@export var viewport_path: NodePath = ^"SubViewport"

var viewport: SubViewport
var _profile: RenderProfile
var _post: ShaderMaterial


func _ready() -> void:
	viewport = get_node(viewport_path)
	stretch = true
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport.audio_listener_enable_3d = true
	viewport.physics_object_picking = false
	_post = ShaderMaterial.new()
	_post.shader = POST_SHADER
	material = _post
	resized.connect(_refresh)
	RenderMode.register_viewport(self)


func _exit_tree() -> void:
	RenderMode.unregister_viewport(self)


func apply_profile(profile: RenderProfile) -> void:
	_profile = profile
	_refresh()


func _refresh() -> void:
	if _profile == null or viewport == null:
		return
	var p := _profile
	var h := size.y if size.y > 0.0 else float(get_viewport_rect().size.y)
	stretch_shrink = maxi(1, roundi(h / p.target_height)) if p.target_height > 0 else 1
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if p.nearest_upscale else CanvasItem.TEXTURE_FILTER_LINEAR
	viewport.msaa_3d = p.msaa
	viewport.screen_space_aa = p.screen_space_aa
	viewport.mesh_lod_threshold = p.mesh_lod_threshold
	viewport.positional_shadow_atlas_size = p.positional_shadow_atlas
	var internal := Vector2(viewport.size)
	if internal.x <= 0.0:
		internal = Vector2(1280, 720) / float(stretch_shrink)
	p.push_global_uniforms(internal)
	_post.set_shader_parameter("retro", p.retro)
	_post.set_shader_parameter("color_bits", p.color_bits)
	_post.set_shader_parameter("dither", p.dither)
	_post.set_shader_parameter("source_size", internal)
	_post.set_shader_parameter("vignette", p.vignette)
	_post.set_shader_parameter("grain", p.grain)
	_post.set_shader_parameter("scanlines", p.scanlines)
	_post.set_shader_parameter("saturation", p.saturation)
	_post.set_shader_parameter("tint", Vector3(p.tint.r, p.tint.g, p.tint.b))


func _process(_delta: float) -> void:
	if _profile == null:
		return
	var cam := viewport.get_camera_3d()
	if cam:
		var far := _profile.effective_camera_far(RenderMode.memory_reach())
		if not is_equal_approx(cam.far, far):
			cam.far = far


## Captures the final composited frame (world + post) for screenshots/tests.
func capture() -> Image:
	return get_viewport().get_texture().get_image()
