// Screen-space stage applied when the world SubViewport is drawn to the screen.
// Nostalgic: 15/16-bit colour quantisation with 4x4 ordered (Bayer) dithering
// computed at the *internal* low resolution, so the dither pattern is chunky.
// Modern: light grade, vignette and grain.

shader_type canvas_item;

uniform float retro = 0.0;
uniform float color_bits = 5.0;
uniform float dither = 1.0;
uniform vec2 source_size = vec2(426.0, 240.0);
uniform float vignette = 0.12;
uniform float grain = 0.0;
uniform float scanlines = 0.0;
uniform float saturation = 1.0;
uniform vec3 tint = vec3(1.0);

const float BAYER[16] = float[16](
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0);

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	return BAYER[y * 4 + x] / 16.0 - 0.5;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 col = texture(TEXTURE, UV).rgb;
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(lum), col, saturation) * tint;

	if (retro > 0.5) {
		vec2 px = floor(UV * source_size);
		float levels = exp2(color_bits) - 1.0;
		col = floor(col * levels + 0.5 + bayer4(px) * dither) / levels;
		float line = fract(UV.y * source_size.y);
		col *= 1.0 - scanlines * 0.35 * step(0.5, line);
	} else if (grain > 0.0) {
		col += (hash(UV * 1371.0 + fract(TIME) * 17.0) - 0.5) * grain;
	}

	vec2 d = UV - 0.5;
	col *= 1.0 - vignette * dot(d, d) * 2.2;
	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
