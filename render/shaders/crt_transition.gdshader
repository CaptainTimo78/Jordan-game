// CRT "tube off / tube on" transition used when switching render modes.
// progress 0 = clear picture, 1 = tube collapsed to black.
// RenderMode drives 0 -> 1, swaps the profile while black, then 1 -> 0.

shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float progress : hint_range(0.0, 1.0) = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float p = progress;
	float vscale = mix(1.0, 0.006, smoothstep(0.0, 0.6, p));
	float hscale = mix(1.0, 0.0, smoothstep(0.6, 1.0, p));
	vec2 c = uv - 0.5;

	vec3 col = vec3(0.0);
	if (abs(c.y) < vscale * 0.5 && abs(c.x) < hscale * 0.5) {
		vec2 src = vec2(c.x / max(hscale, 0.0001), c.y / vscale) + 0.5;
		float line = floor(uv.y * 240.0);
		src.x += (hash(vec2(line, floor(TIME * 40.0))) - 0.5) * 0.05 * p;
		src.y += sin(TIME * 30.0 + uv.y * 20.0) * 0.01 * p;
		float ca = 0.006 * p;
		col.r = texture(screen_tex, clamp(src + vec2(ca, 0.0), 0.0, 1.0)).r;
		col.g = texture(screen_tex, clamp(src, 0.0, 1.0)).g;
		col.b = texture(screen_tex, clamp(src - vec2(ca, 0.0), 0.0, 1.0)).b;
		float flare = smoothstep(0.25, 0.85, p);
		col = mix(col, vec3(1.0, 0.98, 0.95), flare);
		float n = hash(uv * vec2(640.0, 360.0) + fract(TIME) * 91.0);
		col = mix(col, vec3(n), 0.4 * sin(clamp(p, 0.0, 1.0) * 3.14159));
		col *= 0.82 + 0.18 * sin(uv.y * 900.0);
	}
	COLOR = vec4(col, 1.0);
}
