class_name RenderProfile
extends Resource
## One presentation of the world. Modern and Nostalgic are two of these
## (render/profiles/*.tres). The same meshes and materials are used in both;
## a profile only changes global shader parameters, viewport resolution,
## post-processing, environment features, shadows and camera range.

@export var id := "modern"
@export var display_name := "Modern"

@export_group("Resolution")
## Internal render height in pixels. 0 = native resolution.
@export var target_height := 0
## Nearest-neighbour upscale of the low-res image (no filtering).
@export var nearest_upscale := false
@export var msaa := Viewport.MSAA_DISABLED
@export var screen_space_aa := Viewport.SCREEN_SPACE_AA_DISABLED
@export var mesh_lod_threshold := 1.0
@export var positional_shadow_atlas := 4096

@export_group("Surface shader (global uniforms)")
## 0 = modern surfaces, 1 = retro surfaces (vertex snap, affine, texel snap).
@export_range(0.0, 1.0) var retro := 0.0
## Vertex snap grid relative to the internal resolution (1 = snap to pixels, 0.5 = chunkier).
@export_range(0.1, 2.0) var snap_scale := 1.0
## Affine (screen-linear) texture interpolation amount — the PS1 "warp".
@export_range(0.0, 1.0) var affine := 0.0
## Texels per metre for procedural patterns. 0 = smooth (modern).
@export var texel_density := 0.0
## Faceted (flat) normals — fakes per-polygon lighting.
@export_range(0.0, 1.0) var flat_shading := 0.0

@export_group("Post")
@export var color_bits := 8.0
@export_range(0.0, 2.0) var dither := 0.0
@export_range(0.0, 1.0) var vignette := 0.12
@export_range(0.0, 0.2) var grain := 0.0
@export_range(0.0, 1.0) var scanlines := 0.0
@export_range(0.0, 2.0) var saturation := 1.0
@export var tint := Color(1, 1, 1)

@export_group("Environment overrides")
@export var sdfgi := true
@export var ssao := true
@export var ssil := false
@export var ssr := false
@export var glow := true
@export var volumetric_fog := true
@export var volumetric_fog_density := 0.006
@export var tonemapper := Environment.TONE_MAPPER_AGX
@export var exposure := 1.0
## Sky contribution to ambient light. 0 = flat ambient colour (retro).
@export_range(0.0, 1.0) var ambient_sky_contribution := 1.0
## Short depth fog wall (retro draw distance).
@export var depth_fog := false
## When true the fog wall distance comes from the story's "memory reach".
@export var fog_from_memory := false
@export var fog_end := 120.0
@export var fog_end_min := 30.0
@export var fog_end_max := 400.0
@export_range(0.0, 1.0) var fog_begin_ratio := 0.35

@export_group("Shadows & camera")
@export var directional_shadow_size := 4096
@export var shadow_filter_quality := RenderingServer.SHADOW_QUALITY_SOFT_LOW
@export var shadow_splits := DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
@export var shadow_max_distance := 250.0
@export var shadow_blur := 1.0
## Camera far plane. In retro mode it follows the fog wall.
@export var camera_far := 6000.0


func effective_fog_end(memory_reach: float) -> float:
	if fog_from_memory:
		return clampf(memory_reach, fog_end_min, fog_end_max)
	return fog_end


func effective_camera_far(memory_reach: float) -> float:
	if depth_fog:
		return effective_fog_end(memory_reach) + 4.0
	return camera_far


func apply_to_environment(env: Environment, memory_reach: float) -> void:
	env.sdfgi_enabled = sdfgi
	env.ssao_enabled = ssao
	env.ssil_enabled = ssil
	env.ssr_enabled = ssr
	env.glow_enabled = glow
	env.volumetric_fog_enabled = volumetric_fog
	if volumetric_fog:
		env.volumetric_fog_density = volumetric_fog_density
	env.tonemap_mode = tonemapper
	env.tonemap_exposure = exposure
	env.ambient_light_sky_contribution = ambient_sky_contribution
	if depth_fog:
		var end := effective_fog_end(memory_reach)
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_density = 1.0
		env.fog_depth_begin = end * fog_begin_ratio
		env.fog_depth_end = end
		env.fog_depth_curve = 1.0
		env.fog_sky_affect = 1.0
		env.fog_aerial_perspective = 0.0
	else:
		env.fog_enabled = env.get_meta("base_fog_enabled", false)
		env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		env.fog_density = env.get_meta("base_fog_density", 0.0006)
		env.fog_sky_affect = env.get_meta("base_fog_sky_affect", 0.3)
		env.fog_aerial_perspective = env.get_meta("base_fog_aerial", 0.4)


func apply_to_sun(sun: DirectionalLight3D) -> void:
	sun.directional_shadow_mode = shadow_splits
	sun.directional_shadow_max_distance = shadow_max_distance
	sun.shadow_blur = shadow_blur


func push_global_uniforms(internal_size: Vector2) -> void:
	RenderingServer.global_shader_parameter_set("yalla_retro", retro)
	RenderingServer.global_shader_parameter_set("yalla_affine", affine)
	RenderingServer.global_shader_parameter_set("yalla_texel_density", texel_density)
	RenderingServer.global_shader_parameter_set("yalla_flat_shading", flat_shading)
	RenderingServer.global_shader_parameter_set("yalla_snap_res", (internal_size * 0.5 * snap_scale).max(Vector2.ONE))
