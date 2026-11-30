// Yalla uber surface shader.
//
// Every world material is a ShaderMaterial using this shader. The Modern /
// Nostalgic switch is a handful of *global* uniforms (see project.godot
// [shader_globals]) pushed by the RenderMode autoload, so a toggle is instant:
// no material swaps, no shader recompiles, same meshes.
//
// Modern: procedural relief (bump from pattern height: mortar joints, paver
// gaps, chisel marks), weathering streaks on stone, fresnel sky reflections on
// glass, lit windows at night.
// Nostalgic: vertex snapping, affine warping, texel snapping, faceted normals,
// no specular, no relief.
//
// Generated geometry (OSM buildings/roads/terrain) has no UVs, so most
// materials use procedural patterns mapped from world (or object) position.

shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float yalla_retro;
global uniform vec2 yalla_snap_res;
global uniform float yalla_affine;
global uniform float yalla_texel_density;
global uniform float yalla_flat_shading;
global uniform float yalla_night;
global uniform vec3 yalla_origin;
global uniform vec3 yalla_sky_color;

group_uniforms surface;
uniform vec4 albedo : source_color = vec4(0.9, 0.87, 0.8, 1.0);
uniform vec4 albedo_secondary : source_color = vec4(0.72, 0.68, 0.6, 1.0);
uniform int pattern : hint_enum("None", "Limestone", "Asphalt", "Floor Tiles", "Pavers", "Plaster", "Stripes", "Glass", "Fabric", "Ground", "Metal", "Planks", "Shmagh", "Embroidery", "Denim", "Skin", "Lattice") = 0;
uniform vec2 pattern_scale = vec2(1.0, 1.0);
uniform float noise_amount : hint_range(0.0, 1.0) = 0.15;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.85;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;
uniform float specular_value : hint_range(0.0, 1.0) = 0.45;
uniform bool use_vertex_color = true;
uniform bool object_space_mapping = false;

group_uniforms relief;
// Strength of the bump derived from the pattern's height (0 = flat).
uniform float bump_strength : hint_range(0.0, 4.0) = 0.0;
// Dust streaks running down stone walls and darker grime near the ground.
uniform float weathering : hint_range(0.0, 1.0) = 0.0;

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

struct Surf {
	vec3 col;
	float rough;
	float h;
};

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

Surf surf(vec3 c, float r, float h) {
	Surf s;
	s.col = c;
	s.rough = r;
	s.h = h;
	return s;
}

// --- patterns ----------------------------------------------------------------
Surf pat_limestone(vec2 c) {
	// Amman ashlar: courses ~0.3 m, blocks 0.4-0.8 m, thin pale mortar,
	// chiselled ("tubzeh") faces with a slight pillow at the edges.
	vec2 s = c / pattern_scale;
	float course_h = 0.3;
	float row = floor(s.y / course_h);
	float block_w = 0.45 + hash12(vec2(row, 7.0)) * 0.35;
	float u = s.x + hash12(vec2(row, 3.0)) * 2.0;
	float col = floor(u / block_w);
	vec2 local = vec2(fract(u / block_w) * block_w, fract(s.y / course_h) * course_h);
	vec2 edge = min(local, vec2(block_w, course_h) - local);
	float joint = min(edge.x, edge.y);
	float mortar = 1.0 - smoothstep(0.006, 0.016, joint);
	float pillow = smoothstep(0.0, 0.05, joint);
	float block_tint = (hash12(vec2(col, row)) - 0.5) * 0.13;
	float chisel = fbm(s * 22.0 + vec2(col * 3.1, row * 1.7)) - 0.5;
	vec3 stone = albedo.rgb * (1.0 + block_tint + chisel * noise_amount * 0.8);
	stone = mix(stone, stone * vec3(1.03, 0.98, 0.9), fbm(s * 1.5 + row) * 0.6);
	vec3 colr = mix(stone, albedo_secondary.rgb, mortar);
	float h = pillow * (0.7 + chisel * 0.6);
	return surf(colr, 1.0 + mortar * 0.1, h);
}

Surf pat_asphalt(vec2 c) {
	vec2 s = c / pattern_scale;
	float grit = hash12(floor(s * 40.0)) - 0.5;
	float patches = smoothstep(0.55, 0.7, fbm(s * 0.15));
	float wear = fbm(s * 0.6);
	vec3 col = albedo.rgb * (1.0 + grit * noise_amount + (wear - 0.5) * 0.25);
	col = mix(col, albedo_secondary.rgb, patches * 0.6);
	return surf(col, 1.0 - patches * 0.15, grit * 0.5 + 0.5);
}

Surf pat_tiles(vec2 c) {
	vec2 s = c / (0.6 * pattern_scale);
	vec2 id = floor(s);
	vec2 f = fract(s);
	vec2 e = min(f, 1.0 - f);
	float grout = 1.0 - smoothstep(0.008, 0.02, min(e.x, e.y));
	float tint = (hash12(id) - 0.5) * 0.06;
	float marble = fbm(c * 3.0 + id) - 0.5;
	vec3 col = albedo.rgb * (1.0 + tint + marble * noise_amount);
	return surf(mix(col, albedo_secondary.rgb, grout), 1.0 + grout * 0.5, 1.0 - grout);
}

Surf pat_pavers(vec2 c) {
	vec2 s = c / (vec2(0.2, 0.1) * pattern_scale);
	float row = floor(s.y);
	s.x += mod(row, 2.0) * 0.5;
	vec2 id = floor(s);
	vec2 f = fract(s);
	vec2 e = min(f, 1.0 - f) * vec2(0.2, 0.1);
	float gap = 1.0 - smoothstep(0.004, 0.012, min(e.x, e.y));
	float alt = step(0.5, hash12(id));
	vec3 col = mix(albedo.rgb, albedo_secondary.rgb, alt * 0.5);
	col *= 1.0 + (hash12(id * 1.7) - 0.5) * noise_amount;
	return surf(col * (1.0 - gap * 0.35), 1.0, 1.0 - gap);
}

Surf pat_plaster(vec2 c) {
	vec2 s = c / pattern_scale;
	float stains = smoothstep(0.45, 0.8, fbm(s * 0.35 + vec2(0.0, s.y * 0.4)));
	float fine = fbm(s * 14.0) - 0.5;
	vec3 col = albedo.rgb * (1.0 + fine * noise_amount);
	return surf(mix(col, albedo_secondary.rgb, stains * 0.5), 1.0, fine * 0.5 + 0.5);
}

Surf pat_stripes(vec2 c) {
	// Painted kerbs: alternating blocks along the length.
	float s = c.x / pattern_scale.x;
	float band = step(0.5, fract(s));
	vec3 col = mix(albedo.rgb, albedo_secondary.rgb, band);
	col *= 1.0 + (fbm(c * 6.0) - 0.5) * noise_amount;
	return surf(col, 1.0, 0.5);
}

Surf pat_glass(vec2 c) {
	float streak = fbm(vec2(c.x * 0.5, c.y * 4.0)) * 0.2;
	return surf(albedo.rgb + streak * albedo_secondary.rgb, 0.3, 0.5);
}

Surf pat_fabric(vec2 c) {
	vec2 s = c / pattern_scale * 40.0;
	float weave = abs(sin(s.x * 3.14159) * sin(s.y * 3.14159));
	return surf(mix(albedo.rgb, albedo_secondary.rgb, weave * noise_amount), 1.0, weave);
}

Surf pat_ground(vec2 c, float up) {
	vec2 s = c / pattern_scale;
	float dirt = fbm(s * 0.25);
	// Scattered round stones (jittered cells), not a grid of squares.
	vec2 cell = floor(s * 3.0);
	vec2 jitter = vec2(hash12(cell + 7.1), hash12(cell + 3.7)) - 0.5;
	float d = length(fract(s * 3.0) - 0.5 - jitter * 0.45);
	float pebbles = smoothstep(0.2, 0.1, d) * step(0.72, hash12(cell));
	float grain = fbm(s * 3.0);
	float scrub = smoothstep(0.62, 0.78, fbm(s * 0.08 + 13.0)) * smoothstep(0.75, 0.95, up);
	vec3 col = albedo.rgb * (0.86 + dirt * 0.26 + grain * 0.06 + pebbles * 0.07);
	col = mix(col, albedo_secondary.rgb, scrub);
	// Steep slopes expose pale limestone bedrock.
	float rock = 1.0 - smoothstep(0.55, 0.8, up);
	col = mix(col, vec3(0.78, 0.74, 0.66) * (0.85 + fbm(s * 2.0) * 0.3), rock);
	return surf(col, 1.0, pebbles * 0.35 + dirt * 0.45 + grain * 0.2);
}

Surf pat_metal(vec2 c) {
	float brushed = fbm(vec2(c.x * 30.0, c.y * 0.5));
	return surf(albedo.rgb * (0.9 + brushed * 0.2 * noise_amount * 4.0), 0.8, brushed);
}

Surf pat_planks(vec2 c) {
	vec2 s = c / (vec2(1.2, 0.15) * pattern_scale);
	float row = floor(s.y);
	s.x += hash12(vec2(row, 1.0)) * 3.0;
	vec2 id = floor(s);
	vec2 f = fract(s);
	float seam = 1.0 - step(0.02, f.x) * step(0.06, f.y);
	float grain = fbm(vec2(c.x * 2.0, c.y * 40.0) + id) - 0.5;
	vec3 col = albedo.rgb * (1.0 + grain * noise_amount + (hash12(id) - 0.5) * 0.15);
	return surf(mix(col, albedo_secondary.rgb, seam), 1.0, 1.0 - seam);
}

// Red-and-white shmagh: woven check with a darker border feel.
Surf pat_shmagh(vec2 c) {
	vec2 s = c / pattern_scale * 26.0;
	vec2 cell = floor(s);
	vec2 f = fract(s);
	float checker = mod(cell.x + cell.y, 2.0);
	float dots = step(0.35, abs(f.x - 0.5)) * step(0.35, abs(f.y - 0.5));
	float red = clamp(checker * 0.85 + dots * 0.4, 0.0, 1.0);
	return surf(mix(albedo.rgb, albedo_secondary.rgb, red), 1.0, red);
}

// Cross-stitch embroidery (tatreez) on a dark thobe.
Surf pat_embroidery(vec2 c) {
	vec2 s = c / pattern_scale * 6.0;
	vec2 f = fract(s) - 0.5;
	float d = abs(f.x) + abs(f.y);
	float diamond = step(d, 0.4) * step(0.32, d);
	float rows = step(0.66, fract(c.y / pattern_scale.y * 0.8));
	float band = step(0.9, fract(c.y / pattern_scale.y * 1.6)) * step(0.5, fract(s.x * 2.0));
	float stitch = max(diamond * rows, band);
	return surf(mix(albedo.rgb, albedo_secondary.rgb, stitch), 1.0, stitch);
}

Surf pat_denim(vec2 c) {
	vec2 s = c / pattern_scale * 120.0;
	float twill = fract((s.x + s.y) * 0.5);
	float n = fbm(c * 8.0);
	return surf(albedo.rgb * (0.85 + twill * 0.15 + (n - 0.5) * noise_amount), 1.0, twill);
}

Surf pat_skin(vec2 c) {
	float n = fbm(c * 30.0);
	return surf(albedo.rgb * (0.96 + n * 0.08), 1.0, n);
}

// Queen Alia's dome soffits: a fine diamond lattice of raised ribs over
// smooth concrete, like the geometric pattern under the real domes.
Surf pat_lattice(vec2 c) {
	vec2 s = c / pattern_scale;
	float ta = s.x + s.y;
	float tb = s.x - s.y;
	float da = min(fract(ta), 1.0 - fract(ta));
	float db = min(fract(tb), 1.0 - fract(tb));
	float rib = 1.0 - smoothstep(0.018, 0.055, min(da, db));
	float node = 1.0 - smoothstep(0.03, 0.09, max(da, db));
	float n = fbm(c * 0.6);
	vec3 col = albedo.rgb * (0.95 + n * 0.08);
	col = mix(col, albedo_secondary.rgb, rib * 0.75);
	col = mix(col, albedo_secondary.rgb * 0.85, node * 0.6);
	return surf(col, 1.0, rib * 0.8 + node * 0.4);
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

Surf sample_pattern(vec2 coords, float up) {
	if (pattern == 1) return pat_limestone(coords);
	if (pattern == 2) return pat_asphalt(coords);
	if (pattern == 3) return pat_tiles(coords);
	if (pattern == 4) return pat_pavers(coords);
	if (pattern == 5) return pat_plaster(coords);
	if (pattern == 6) return pat_stripes(coords);
	if (pattern == 7) return pat_glass(coords);
	if (pattern == 8) return pat_fabric(coords);
	if (pattern == 9) return pat_ground(coords, up);
	if (pattern == 10) return pat_metal(coords);
	if (pattern == 11) return pat_planks(coords);
	if (pattern == 12) return pat_shmagh(coords);
	if (pattern == 13) return pat_embroidery(coords);
	if (pattern == 14) return pat_denim(coords);
	if (pattern == 15) return pat_skin(coords);
	if (pattern == 16) return pat_lattice(coords);
	return surf(albedo.rgb, 1.0, 0.5);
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

	Surf base = sample_pattern(coords, mn.y);
	vec3 col = base.col;

	if (weathering > 0.0 && retro < 0.5) {
		// Rain-and-dust streaks running down from sills, darker near the ground.
		float streak = fbm(vec2(coords.x * 2.6, coords.y * 0.12 + 7.0));
		streak = smoothstep(0.52, 0.8, streak) * smoothstep(0.0, 0.5, fbm(vec2(coords.x * 0.4, 3.0)));
		col *= 1.0 - streak * 0.22 * weathering;
		col = mix(col, col * vec3(0.93, 0.9, 0.84), weathering * 0.35 * fbm(coords * 0.7));
	}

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

	float rough = clamp(roughness_value * base.rough, 0.02, 1.0);
	float metal = metallic_value;

	if (bump_strength > 0.0 && retro < 0.5) {
		// Bump mapping without tangents (Mikkelsen 2010): perturb the normal
		// by the screen-space gradient of the pattern height.
		vec3 dpdx = dFdx(VERTEX);
		vec3 dpdy = dFdy(VERTEX);
		float dhdx = dFdx(base.h);
		float dhdy = dFdy(base.h);
		vec3 r1 = cross(dpdy, NORMAL);
		vec3 r2 = cross(NORMAL, dpdx);
		float det = dot(dpdx, r1);
		vec3 grad = sign(det) * (dhdx * r1 + dhdy * r2);
		NORMAL = normalize(abs(det) * NORMAL - grad * bump_strength * 0.02);
	}

	if (pattern == 7 && retro < 0.5) {
		// Glass: fresnel reflection of the sky, warmer at golden hour, dark at night.
		float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		vec3 sky = yalla_sky_color;
		float horizon = clamp(0.5 + dot(normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz), vec3(0.0, 1.0, 0.0)) * 0.5, 0.0, 1.0);
		vec3 sky_grey = mix(vec3(dot(sky, vec3(0.33))), sky, 0.55);
		vec3 refl = mix(sky_grey * 0.45, sky_grey * 1.1, horizon);
		col = mix(col, refl, clamp(0.12 + fres * 0.7, 0.0, 0.85) * (1.0 - yalla_night * 0.75));
		rough = 0.06;
	}

	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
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
