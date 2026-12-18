shader_type canvas_item;

#include "res://game/world/region/effects/foliage.gdshaderinc"

// The lowest seven pixels are the rooted part of the tree and willow sprites.
const float TRUNK_HEIGHT = 7.0;
varying flat float sway;
varying float height;
varying vec4 tint;

void vertex() {
	vec2 foot = MODEL_MATRIX[3].xy;
	float phase = dot(foot, vec2(0.029, 0.014));
	float gust = 0.77 + 0.18 * sin(TIME * 0.79 - phase * 0.55);
	float lag = 0.32 * sin(dot(foot, vec2(0.17, 0.31)));
	sway = round(gust * sin(TIME * 1.4 - phase + lag));

	// Translate the entire quad so the crown moves as one piece, including
	// leaves at the very edge of a tightly packed atlas region.
	VERTEX.x += sway;
	height = -VERTEX.y;
	tint = COLOR;
}

void fragment() {
	vec2 sample_uv = UV;
	if (height < TRUNK_HEIGHT) {
		// Undo the translation for the narrower trunk, respecting mirrored trees.
		sample_uv.x += sway * sign(REGION_RECT.z) * TEXTURE_PIXEL_SIZE.x;
		float x = sample_uv.x - REGION_RECT.x;
		if (x < 0.0 || x >= abs(REGION_RECT.z)) {
			discard;
		}
	}
	COLOR = foliage(texture(TEXTURE, sample_uv)) * tint;
}
