// Yalla uber surface shader.
//
// Every world material is a ShaderMaterial using this shader. The Modern /
// Nostalgic switch is a handful of *global* uniforms (see project.godot
// [shader_globals]) pushed by the RenderMode autoload, so a toggle is instant:
// no material swaps, no shader recompiles, same meshes.
//
// Nostalgic features driven from here:
//   - vertex snapping to the low internal resolution (PS1 jitter)
//   - affine (screen-linear) texture interpolation (PS1 warp)
//   - texel snapping of textures and procedural patterns (no filtering look)
//   - faceted normals (fake per-polygon lighting), no specular
//
// Generated geometry (OSM buildings/roads/terrain) has no UVs, so most
// materials use procedural patterns mapped from world position.

shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float yalla_retro;
global uniform vec2 yalla_snap_res;
global uniform float yalla_affine;
global uniform float yalla_texel_density;
global uniform float yalla_flat_shading;
global uniform float yalla_night;
global uniform vec3 yalla_origin;

group_uniforms surface;
uniform vec4 albedo : source_color = vec4(0.9, 0.87, 0.8, 1.0);
uniform vec4 albedo_secondary : source_color = vec4(0.72, 0.68, 0.6, 1.0);
uniform int pattern : hint_enum("None", "Limestone", "Asphalt", "Floor Tiles", "Pavers", "Plaster", "Stripes", "Glass", "Fabric", "Ground", "Metal", "Planks") = 0;
uniform vec2 pattern_scale = vec2(1.0, 1.0);
uniform float noise_amount : hint_range(0.0, 1.0) = 0.15;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.85;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;
uniform float specular_value : hint_range(0.0, 1.0) = 0.45;
uniform bool use_vertex_color = true;
uniform bool object_space_mapping = false;

group_uniforms emission;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
// Emission only at night, and only on instances whose INSTANCE_CUSTOM.x > 0.5 (lit windows).
uniform bool emission_night_instances = false;

group_uniforms texture;
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_albedo_texture = false;
uniform vec2 uv_scale = vec2(1.0, 1.0);
// Texture resolution emulated in Nostalgic mode.
uniform float retro_texture_size = 64.0;

varying vec3 v_map_pos;
varying vec3 v_map_normal;
varying vec4 v_map_affine;
varying vec3 v_uv_affine;
varying vec4 v_color;
varying float v_lit;

// --- noise -----------------------------------------------------------------
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
			mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * value_noise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

// --- patterns ----------------------------------------------------------------
// Each returns albedo in .rgb and a roughness multiplier in .a
vec4 pat_limestone(vec2 c) {
	// Amman ashlar: courses ~0.3m, blocks 0.4-0.8m, thin pale mortar, chiselled faces.
	vec2 s = c / pattern_scale;
	float course_h = 0.3;
	float row = floor(s.y / course_h);
	float block_w = 0.45 + hash12(vec2(row, 7.0)) * 0.35;
	float u = s.x + hash12(vec2(row, 3.0)) * 2.0;
	float col = floor(u / block_w);
	vec2 local = vec2(fract(u / block_w) * block_w, fract(s.y / course_h) * course_h);
	float mortar = 1.0 - step(0.012, local.x) * step(0.012, local.y);
	float block_tint = (hash12(vec2(col, row)) - 0.5) * 0.12;
	float chisel = fbm(s * 22.0) - 0.5;
	vec3 stone = albedo.rgb * (1.0 + block_tint + chisel * noise_amount * 0.8);
	stone = mix(stone, stone * vec3(1.02, 0.98, 0.9), fbm(s * 1.5 + row) * 0.6);
	return vec4(mix(stone, albedo_secondary.rgb, mortar), 1.0 + mortar * 0.1);
}

vec4 pat_asphalt(vec2 c) {
	vec2 s = c / pattern_scale;
	float grit = hash12(floor(s * 40.0)) - 0.5;
	float patches = smoothstep(0.55, 0.7, fbm(s * 0.15));
	float wear = fbm(s * 0.6);
	vec3 col = albedo.rgb * (1.0 + grit * noise_amount + (wear - 0.5) * 0.25);
	col = mix(col, albedo_secondary.rgb, patches * 0.6);
	return vec4(col, 1.0);
}

vec4 pat_tiles(vec2 c) {
	vec2 s = c / (0.6 * pattern_scale);
	vec2 id = floor(s);
	vec2 f = fract(s);
	float grout = 1.0 - step(0.015, f.x) * step(0.015, f.y) * step(f.x, 0.985) * step(f.y, 0.985);
	float tint = (hash12(id) - 0.5) * 0.06;
	float marble = fbm(c * 3.0 + id) - 0.5;
	vec3 col = albedo.rgb * (1.0 + tint + marble * noise_amount);
	return vec4(mix(col, albedo_secondary.rgb, grout), 1.0 + grout * 0.5);
}

vec4 pat_pavers(vec2 c) {
	vec2 s = c / (vec2(0.2, 0.1) * pattern_scale);
	float row = floor(s.y);
	s.x += mod(row, 2.0) * 0.5;
	vec2 id = floor(s);
	vec2 f = fract(s);
	float gap = 1.0 - step(0.06, f.x) * step(0.1, f.y);
	float alt = step(0.5, hash12(id));
	vec3 col = mix(albedo.rgb, albedo_secondary.rgb, alt * 0.5);
	col *= 1.0 + (hash12(id * 1.7) - 0.5) * noise_amount;
	return vec4(col * (1.0 - gap * 0.35), 1.0);
}

vec4 pat_plaster(vec2 c) {
	vec2 s = c / pattern_scale;
	float stains = smoothstep(0.45, 0.8, fbm(s * 0.35 + vec2(0.0, s.y * 0.4)));
	float fine = fbm(s * 14.0) - 0.5;
	vec3 col = albedo.rgb * (1.0 + fine * noise_amount);
	return vec4(mix(col, albedo_secondary.rgb, stains * 0.5), 1.0);
}

vec4 pat_stripes(vec2 c) {
	// Painted kerbs: alternating blocks along the length.
	float s = c.x / pattern_scale.x;
	float band = step(0.5, fract(s));
	vec3 col = mix(albedo.rgb, albedo_secondary.rgb, band);
	col *= 1.0 + (fbm(c * 6.0) - 0.5) * noise_amount;
	return vec4(col, 1.0);
}

vec4 pat_glass(vec2 c) {
	float streak = fbm(vec2(c.x * 0.5, c.y * 4.0)) * 0.2;
	return vec4(albedo.rgb + streak * albedo_secondary.rgb, 0.3);
}

vec4 pat_fabric(vec2 c) {
	vec2 s = c / pattern_scale * 40.0;
	float weave = abs(sin(s.x * 3.14159) * sin(s.y * 3.14159));
	return vec4(mix(albedo.rgb, albedo_secondary.rgb, weave * noise_amount), 1.0);
}

vec4 pat_ground(vec2 c, float up) {
	vec2 s = c / pattern_scale;
	float dirt = fbm(s * 0.25);
	float pebbles = step(0.82, hash12(floor(s * 6.0)));
	float scrub = smoothstep(0.62, 0.78, fbm(s * 0.08 + 13.0)) * smoothstep(0.75, 0.95, up);
	vec3 col = albedo.rgb * (0.85 + dirt * 0.3 + pebbles * 0.12);
	col = mix(col, albedo_secondary.rgb, scrub);
	// Steep slopes expose pale limestone bedrock.
	float rock = 1.0 - smoothstep(0.55, 0.8, up);
	col = mix(col, vec3(0.78, 0.74, 0.66) * (0.85 + fbm(s * 2.0) * 0.3), rock);
	return vec4(col, 1.0);
}

vec4 pat_metal(vec2 c) {
	float brushed = fbm(vec2(c.x * 30.0, c.y * 0.5));
	return vec4(albedo.rgb * (0.9 + brushed * 0.2 * noise_amount * 4.0), 0.8);
}

vec4 pat_planks(vec2 c) {
	vec2 s = c / (vec2(1.2, 0.15) * pattern_scale);
	float row = floor(s.y);
	s.x += hash12(vec2(row, 1.0)) * 3.0;
	vec2 id = floor(s);
	vec2 f = fract(s);
	float seam = 1.0 - step(0.02, f.x) * step(0.06, f.y);
	float grain = fbm(vec2(c.x * 2.0, c.y * 40.0) + id) - 0.5;
	vec3 col = albedo.rgb * (1.0 + grain * noise_amount + (hash12(id) - 0.5) * 0.15);
	return vec4(mix(col, albedo_secondary.rgb, seam), 1.0);
}

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + yalla_origin;
	vec3 world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_map_pos = object_space_mapping ? VERTEX : world_pos;
	v_map_normal = object_space_mapping ? NORMAL : world_n;
	v_color = use_vertex_color ? COLOR : vec4(1.0);
	v_lit = INSTANCE_CUSTOM.x;

	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	if (yalla_retro > 0.5) {
		vec2 grid = max(yalla_snap_res, vec2(1.0));
		vec2 ndc = clip.xy / clip.w;
		ndc = floor(ndc * grid + 0.5) / grid;
		clip.xy = ndc * clip.w;
	}
	POSITION = clip;
	float w = max(clip.w, 0.0001);
	v_map_affine = vec4(v_map_pos * w, w);
	v_uv_affine = vec3(UV * uv_scale * w, w);
}

vec2 planar_coords(vec3 p, vec3 n) {
	vec3 an = abs(n);
	if (an.y > 0.7) {
		return p.xz;
	}
	// Run along the wall in whatever direction it faces, height on y.
	vec2 t = normalize(vec2(-n.z, n.x) + vec2(0.0001));
	return vec2(dot(p.xz, t), p.y);
}

void fragment() {
	float retro = yalla_retro;
	float aff = clamp(yalla_affine * retro, 0.0, 1.0);

	vec3 mp = mix(v_map_pos, v_map_affine.xyz / v_map_affine.w, aff);
	vec3 mn = normalize(v_map_normal);
	vec2 coords = planar_coords(mp, mn);
	if (retro > 0.5 && yalla_texel_density > 0.0) {
		coords = (floor(coords * yalla_texel_density) + 0.5) / yalla_texel_density;
	}

	vec4 base = vec4(albedo.rgb, 1.0);
	if (pattern == 1) base = pat_limestone(coords);
	else if (pattern == 2) base = pat_asphalt(coords);
	else if (pattern == 3) base = pat_tiles(coords);
	else if (pattern == 4) base = pat_pavers(coords);
	else if (pattern == 5) base = pat_plaster(coords);
	else if (pattern == 6) base = pat_stripes(coords);
	else if (pattern == 7) base = pat_glass(coords);
	else if (pattern == 8) base = pat_fabric(coords);
	else if (pattern == 9) base = pat_ground(coords, mn.y);
	else if (pattern == 10) base = pat_metal(coords);
	else if (pattern == 11) base = pat_planks(coords);

	vec3 col = base.rgb;
	if (use_albedo_texture) {
		vec2 uv = mix(UV * uv_scale, v_uv_affine.xy / v_uv_affine.z, aff);
		vec4 tex;
		if (retro > 0.5) {
			vec2 tsize = vec2(textureSize(albedo_texture, 0));
			float res = min(tsize.x, retro_texture_size);
			vec2 snapped = (floor(uv * res) + 0.5) / res;
			tex = textureLod(albedo_texture, snapped, log2(max(tsize.x / res, 1.0)));
		} else {
			tex = texture(albedo_texture, uv);
		}
		col *= tex.rgb;
	}
	col *= v_color.rgb;

	ALBEDO = col;
	ROUGHNESS = clamp(roughness_value * base.a, 0.02, 1.0);
	METALLIC = metallic_value;
	SPECULAR = mix(specular_value, 0.05, retro);

	if (yalla_flat_shading > 0.0 && retro > 0.5) {
		vec3 fn = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		if (dot(fn, VIEW) < 0.0) {
			fn = -fn;
		}
		NORMAL = normalize(mix(NORMAL, fn, yalla_flat_shading));
	}

	float e = emission_energy;
	if (emission_night_instances) {
		e *= yalla_night * step(0.5, v_lit);
	}
	EMISSION = emission_color.rgb * e;
}
