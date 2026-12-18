shader_type canvas_item;

#include "res://game/world/region/effects/foliage.gdshaderinc"

uniform float amplitude = 1.5;
uniform bool field = false;
varying vec2 position_px;
varying vec2 pivot;
varying vec4 tint;

void vertex() {
	pivot = MODEL_MATRIX[3].xy;
	position_px = field ? (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy : VERTEX;
	tint = COLOR;
}

void fragment() {
	// The long wave crosses the whole grove. Small eddies lag behind at the tips.
	vec2 pixel = floor(position_px) + 0.5;
	vec2 origin = field ? floor(pixel / 8.0) * 8.0 : pivot;
	float phase = dot(origin, vec2(0.029, 0.014));
	float gust = 0.62 + 0.38 * sin(TIME * 0.79 - phase * 0.55);
	float wind = sin(TIME * 1.68 - phase) * gust;
	wind += 0.21 * sin(TIME * 3.6 - phase * 2.7 + pixel.y * 0.18);
	float weight = field ? 1.0 - mod(pixel.y, 8.0) / 8.0
		: smoothstep(1.0, max(5.0, abs(REGION_RECT.w) / TEXTURE_PIXEL_SIZE.y * 0.72), -pixel.y);
	float dx = round(amplitude * weight * (wind + 0.19));
	// Region widths are signed when Godot mirrors the atlas sprite.
	vec2 start = REGION_RECT.xy;
	float direction = field ? 1.0 : sign(REGION_RECT.z);
	dx *= direction;
	vec2 sample_uv = UV - vec2(dx * TEXTURE_PIXEL_SIZE.x, 0.0);
	vec2 local = field ? mod(pixel, 8.0) : (UV - start) / TEXTURE_PIXEL_SIZE;
	float width = field ? 8.0 : abs(REGION_RECT.z) / TEXTURE_PIXEL_SIZE.x;
	if (local.x - dx < 0.0 || local.x - dx >= width) {
		// Adjacent grain heads overlap. Keep the outside edge of each tile intact.
		if (!field) { discard; }
		sample_uv = UV;
	}
	vec4 sample_color = texture(TEXTURE, sample_uv);
	vec4 leaf = foliage(sample_color);
	// Wither meadow blossoms and leave frost on the seed heads in winter.
	bool flower = sample_color.r > 0.55 && sample_color.g < sample_color.r * 0.82;
	if (!field && flower && season == 2) {
		leaf.rgb = vec3(0.82, 0.43, 0.13);
	}
	if ((field || flower) && season == 3 && sample_color.a > 0.0) {
		float value = max(sample_color.r, sample_color.g);
		leaf.rgb = mix(vec3(0.27, 0.26, 0.32), vec3(0.94, 0.96, 1.0), value);
	}
	COLOR = leaf * tint;
}
