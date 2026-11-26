class_name ModeEnvironment
extends WorldEnvironment
## A WorldEnvironment that holds one Environment per render mode.
##
## Assign `modern_environment` (and optionally a hand-tuned
## `nostalgic_environment`). If no nostalgic one is given, the modern one is
## duplicated and the active RenderProfile's overrides are applied (GI off,
## depth-fog wall at the player's memory reach, flat ambient, etc.).

@export var modern_environment: Environment
@export var nostalgic_environment: Environment
## Apply the RenderProfile overrides on top of the chosen Environment.
@export var apply_profile_overrides := true
@export var sun: DirectionalLight3D

var _per_mode: Dictionary = {}


func _ready() -> void:
	if modern_environment == null:
		modern_environment = environment
	add_to_group("mode_environment")
	RenderMode.register_environment(self)


func _exit_tree() -> void:
	RenderMode.unregister_environment(self)


func apply_profile(profile: RenderProfile, mode: int, memory_reach: float) -> void:
	var env: Environment = _per_mode.get(mode)
	if env == null:
		var src: Environment = modern_environment
		if mode == RenderMode.Mode.NOSTALGIC and nostalgic_environment != null:
			src = nostalgic_environment
		if src == null:
			src = Environment.new()
		env = src.duplicate()
		env.set_meta("base_fog_enabled", src.fog_enabled)
		env.set_meta("base_fog_density", src.fog_density)
		env.set_meta("base_fog_sky_affect", src.fog_sky_affect)
		env.set_meta("base_fog_aerial", src.fog_aerial_perspective)
		_per_mode[mode] = env
	if apply_profile_overrides:
		profile.apply_to_environment(env, memory_reach)
	environment = env
	if sun:
		profile.apply_to_sun(sun)
