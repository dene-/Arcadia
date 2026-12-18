shader_type canvas_item;

#include "res://game/world/region/effects/foliage.gdshaderinc"

varying vec2 world;
varying vec4 tint;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	tint = COLOR;
}

void fragment() {
	// Atlas tiles share transforms, so derive the gust phase from the tree's
	// own footprint. Keep the trunk and the outermost texels in place.
	vec2 size = abs(REGION_RECT.zw) / TEXTURE_PIXEL_SIZE;
	vec2 local = (UV - REGION_RECT.xy) / TEXTURE_PIXEL_SIZE * sign(REGION_RECT.zw);
	vec2 foot = floor(world - local + vec2(size.x * 0.5, size.y));
	float phase = dot(foot, vec2(0.029, 0.014));
	float gust = 0.77 + 0.18 * sin(TIME * 0.79 - phase * 0.55);
	float dx = round(gust * sin(TIME * 1.4 - phase));
	vec2 sample_uv = UV;
	if (local.y < size.y - 10.0 && local.x > 1.0 && local.x < size.x - 1.0) {
		sample_uv.x -= dx * TEXTURE_PIXEL_SIZE.x * sign(REGION_RECT.z);
	}
	float shade = 0.92 + 0.02 * mod(foot.x * 3.0 + foot.y, 9.0);
	vec3 color = vec3(shade);
	if (foot.y < -400.0) {
		color *= vec3(0.78, 0.96, 1.15);
	} else if (foot.y > 440.0 && foot.x < 480.0) {
		color *= vec3(1.16, 0.95, 0.79);
	}
	COLOR = foliage(texture(TEXTURE, sample_uv)) * vec4(color, 1.0) * tint;
}
