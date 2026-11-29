class_name SkyController
extends Node
## Drives the sun, sky colours, fog colour and the `yalla_night` shader global
## from WorldClock (real sun position for Amman). Golden hour turns the light
## and the dusty haze orange; night switches on lit windows and street lamps.

@export var sun: DirectionalLight3D
@export var environment_node: WorldEnvironment
## Optional override (e.g. tests / cutscenes): minutes of day, < 0 = follow WorldClock.
@export var fixed_minute := -1.0
@export var interior := false

const DAY_LIGHT := Color(1.0, 0.96, 0.88)
const GOLDEN_LIGHT := Color(1.0, 0.62, 0.32)
const NIGHT_LIGHT := Color(0.45, 0.55, 0.8)


func _process(_delta: float) -> void:
	update_now()


func update_now() -> void:
	var dir: Vector3
	if fixed_minute >= 0.0:
		var d := WorldClock.date_dict()
		dir = WorldClock.compute_sun_direction(int(d.year), int(d.month), int(d.day), fixed_minute,
			float(WorldClock.config.get("latitude", 31.95)), float(WorldClock.config.get("longitude", 35.91)),
			float(WorldClock.config.get("timezone", 3.0)))
	else:
		dir = WorldClock.sun_direction()
	var elev := dir.y
	# 0 at night, 1 in full day; golden band near the horizon.
	var day := smoothstep(-0.08, 0.25, elev)
	var golden := (1.0 - smoothstep(0.05, 0.35, elev)) * smoothstep(-0.05, 0.03, elev)
	var night := 1.0 - smoothstep(-0.12, 0.02, elev)
	RenderingServer.global_shader_parameter_set("yalla_night", night)

	if sun:
		var light_dir := dir if elev > -0.05 else Vector3(-dir.x, 0.6, -dir.z).normalized()
		sun.basis = Basis.looking_at(-light_dir, Vector3.UP if absf(light_dir.y) < 0.99 else Vector3.FORWARD)
		var col := DAY_LIGHT.lerp(GOLDEN_LIGHT, golden).lerp(NIGHT_LIGHT, night)
		sun.light_color = col
		sun.light_energy = lerpf(0.06, 1.25, day) + golden * 0.2

	if environment_node and environment_node.environment:
		var env := environment_node.environment
		var fog := Color("d9c9a6").lerp(Color("e0a36a"), golden).lerp(Color("1c2233"), night)
		env.fog_light_color = fog
		env.volumetric_fog_albedo = Color("efe2c8").lerp(Color("f0b27a"), golden).lerp(Color("39415c"), night)
		env.ambient_light_color = Color("cdbd9c").lerp(Color("c99a74"), golden).lerp(Color("232a3d"), night)
		env.ambient_light_energy = lerpf(0.25, 1.0, day) * (0.75 if interior else 1.0)
		var sky_ref := Color("8fa9c9").lerp(Color("e3a36c"), golden).lerp(Color("141a2b"), night)
		RenderingServer.global_shader_parameter_set("yalla_sky_color", Vector3(sky_ref.r, sky_ref.g, sky_ref.b))
		if env.sky and env.sky.sky_material is ProceduralSkyMaterial:
			var sm: ProceduralSkyMaterial = env.sky.sky_material
			sm.sky_top_color = Color("4d79ad").lerp(Color("5a6b9a"), golden).lerp(Color("070b18"), night)
			sm.sky_horizon_color = Color("cfc6b3").lerp(Color("f0a35e"), golden).lerp(Color("1b2133"), night)
			sm.ground_horizon_color = sm.sky_horizon_color
			sm.sky_energy_multiplier = lerpf(0.15, 1.0, day)
