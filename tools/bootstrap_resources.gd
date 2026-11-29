extends SceneTree
## Generates the default resources the game ships with:
##   render/materials/*.tres      uber-shader materials (Mats.definitions())
##   render/profiles/*.tres       Modern + Nostalgic RenderProfiles
##   render/environments/*.tres   outdoor / interior Environments
##   world/kit/styles/*.tres      BuildingStyles per district
##   world/kit/meshes/*.res       baked kit pieces
##
##   godot --headless --path . --script res://tools/bootstrap_resources.gd [-- --force]
##
## Existing files are kept unless --force is passed, so editor tweaks survive.

var force := false
## --force=materials,kit regenerates only those groups (keeps profile/env tweaks).
var force_groups: PackedStringArray = []
var _group := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--force":
			force = true
		elif a.begins_with("--force="):
			force_groups = a.substr(8).split(",")
	for d in ["res://render/materials", "res://render/profiles", "res://render/environments",
			"res://world/kit/styles", "res://world/kit/meshes"]:
		DirAccess.make_dir_recursive_absolute(d)
	_materials()
	_profiles()
	_environments()
	_styles()
	print("Baking kit meshes…")
	Kit.bake_all()
	print("bootstrap_resources: done")
	quit()


func _save(res: Resource, path: String) -> void:
	if ResourceLoader.exists(path) and not force and not force_groups.has(_group):
		print("  keep ", path)
		return
	var err := ResourceSaver.save(res, path)
	print("  %s %s" % ["wrote" if err == OK else "FAILED", path])


func _materials() -> void:
	_group = "materials"
	var defs := Mats.definitions()
	for mat_name in defs:
		var m := Mats.make(mat_name, defs[mat_name])
		_save(m, "res://render/materials/%s.tres" % mat_name)


func _profiles() -> void:
	_group = "profiles"
	var modern := RenderProfile.new()
	modern.id = "modern"
	modern.display_name = "Modern"
	modern.target_height = 0
	modern.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	modern.msaa = Viewport.MSAA_2X
	modern.vignette = 0.14
	modern.grain = 0.012
	modern.saturation = 1.04
	modern.tint = Color(1.0, 0.99, 0.965)
	modern.sdfgi = true
	modern.ssao = true
	modern.glow = true
	modern.volumetric_fog = true
	modern.volumetric_fog_density = 0.006
	modern.tonemapper = Environment.TONE_MAPPER_AGX
	modern.ambient_sky_contribution = 0.6   # warm the shadows: a little limestone bounce, not all sky blue
	modern.depth_fog = false
	modern.directional_shadow_size = 4096
	modern.shadow_filter_quality = RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
	modern.shadow_splits = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	modern.shadow_max_distance = 300.0
	modern.shadow_blur = 1.0
	modern.camera_far = 6000.0
	_save(modern, "res://render/profiles/modern.tres")

	var retro := RenderProfile.new()
	retro.id = "nostalgic"
	retro.display_name = "Nostalgic"
	retro.target_height = 240
	retro.nearest_upscale = true
	retro.msaa = Viewport.MSAA_DISABLED
	retro.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	retro.mesh_lod_threshold = 6.0
	retro.positional_shadow_atlas = 1024
	retro.retro = 1.0
	retro.snap_scale = 0.6
	retro.affine = 0.75
	retro.texel_density = 10.0
	retro.flat_shading = 0.55
	retro.color_bits = 5.0
	retro.dither = 1.0
	retro.vignette = 0.22
	retro.grain = 0.0
	retro.scanlines = 0.0
	retro.saturation = 1.18
	retro.tint = Color(1.05, 1.0, 0.9)
	retro.sdfgi = false
	retro.ssao = false
	retro.ssil = false
	retro.ssr = false
	retro.glow = false
	retro.volumetric_fog = false
	retro.tonemapper = Environment.TONE_MAPPER_LINEAR
	retro.exposure = 1.0
	retro.ambient_sky_contribution = 0.0
	retro.depth_fog = true
	retro.fog_from_memory = true
	retro.fog_end_min = 30.0
	retro.fog_end_max = 450.0
	retro.fog_begin_ratio = 0.3
	retro.directional_shadow_size = 1024
	retro.shadow_filter_quality = RenderingServer.SHADOW_QUALITY_HARD
	retro.shadow_splits = DirectionalLight3D.SHADOW_ORTHOGONAL
	retro.shadow_max_distance = 60.0
	retro.shadow_blur = 0.0
	_save(retro, "res://render/profiles/nostalgic.tres")


func _sky() -> Sky:
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("4d79ad")
	sm.sky_horizon_color = Color("cfc6b3")
	sm.ground_bottom_color = Color("5a4f42")
	sm.ground_horizon_color = Color("cfc6b3")
	sm.sun_angle_max = 25.0
	sm.sun_curve = 0.12
	var sky := Sky.new()
	sky.sky_material = sm
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	return sky


func _environments() -> void:
	_group = "environments"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = _sky()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color("cdbd9c")
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.sdfgi_enabled = true
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 4
	env.ssao_enabled = true
	env.ssao_radius = 1.5
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.04
	env.fog_enabled = true
	env.fog_light_color = Color("d9c9a6")
	env.fog_density = 0.0004
	env.fog_aerial_perspective = 0.55
	env.fog_sky_affect = 0.25
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.006
	env.volumetric_fog_albedo = Color("efe2c8")
	env.volumetric_fog_anisotropy = 0.65
	env.volumetric_fog_length = 140.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.05
	_save(env, "res://render/environments/outdoor.tres")

	var inner := env.duplicate(true)
	inner.ambient_light_energy = 0.7
	inner.volumetric_fog_density = 0.012
	inner.volumetric_fog_length = 50.0
	inner.fog_density = 0.0
	inner.fog_enabled = false
	_save(inner, "res://render/environments/interior.tres")


func _styles() -> void:
	_group = "styles"
	var generic := BuildingStyle.new()
	generic.id = "generic"
	_save(generic, "res://world/kit/styles/generic.tres")

	var abdoun := BuildingStyle.new()
	abdoun.id = "abdoun"
	abdoun.min_levels = 3
	abdoun.max_levels = 5
	abdoun.balcony_chance = 0.45
	abdoun.stone_balcony_chance = 0.55
	abdoun.arch_window_chance = 0.12
	abdoun.pair_window_chance = 0.25
	abdoun.unfinished_top_chance = 0.1
	abdoun.tanks_per_100m2 = 1.4
	abdoun.solar_chance = 0.5
	abdoun.ground_grille_chance = 0.5
	# White, cream, honey and the faint pink of Ma'an stone.
	abdoun.stone_tints = [Color(1, 1, 1), Color(0.99, 0.97, 0.92), Color(0.97, 0.93, 0.84), Color(1.0, 0.99, 0.96), Color(0.98, 0.92, 0.88), Color(0.95, 0.9, 0.78)]
	_save(abdoun, "res://world/kit/styles/abdoun.tres")

	var old := BuildingStyle.new()
	old.id = "jabal_amman"
	old.min_levels = 2
	old.max_levels = 4
	old.wall_material = "limestone_old"
	old.arch_window_chance = 0.38
	old.balcony_chance = 0.22
	old.stone_balcony_chance = 0.3
	old.unfinished_top_chance = 0.25
	old.ac_unit_chance = 0.5
	old.stone_tints = [Color(1, 1, 1), Color(0.97, 0.93, 0.84), Color(0.93, 0.88, 0.78), Color(0.95, 0.88, 0.82), Color(0.9, 0.85, 0.72)]
	_save(old, "res://world/kit/styles/jabal_amman.tres")

	var road := BuildingStyle.new()
	road.id = "airport_road"
	road.min_levels = 1
	road.max_levels = 3
	road.balcony_chance = 0.1
	road.shopfront_chance = 0.9
	road.unfinished_top_chance = 0.35
	road.shop_road_classes = PackedStringArray(["trunk", "primary", "secondary", "tertiary"])
	_save(road, "res://world/kit/styles/airport_road.tres")
