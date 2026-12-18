shader_type canvas_item;

#include "res://game/world/region/effects/foliage.gdshaderinc"

#include "res://game/world/region/effects/surface_detail.gdshaderinc"

uniform bool building = false;
uniform bool plant = false;

// Only roof tiles use these five ramps in the building atlas. Keep timber, panes,
// chimney bricks and the gable face clear, even on the two-storey buildings.
float snow_band(ivec3 c) {
	int rgb = c.r * 65536 + c.g * 256 + c.b;
	if (rgb == 0x953738 || rgb == 0x384359 || rgb == 0xa57115 || rgb == 0x601434 || rgb == 0x424938) {
		return 0.1;
	}
	if (rgb == 0xbf4c37 || rgb == 0x46647a || rgb == 0xbe8221 || rgb == 0x7e1429 || rgb == 0x6c753d) {
		return 0.62;
	}
	if (rgb == 0xdd6943 || rgb == 0x628996 || rgb == 0xdfa80e || rgb == 0xb72739 || rgb == 0x95a343) {
		return 0.86;
	}
	if (rgb == 0xff9950 || rgb == 0x92b6b9 || rgb == 0xd6bc76 || rgb == 0xdf5048 || rgb == 0xc6c866) {
		return 1.0;
	}
	return -1.0;
}

void fragment() {
	vec4 texel = texture(TEXTURE, UV);
	vec3 c = texel.rgb;
	vec2 pixel = floor((UV - REGION_RECT.xy) / TEXTURE_PIXEL_SIZE);
	if (building || plant) {
		c = foliage(texel).rgb;
	}
	if (plant && pixel.y < 9.0 && texel.a > 0.0 && c.r > c.g && c.r > 0.45) {
		if (season == 2) { c = vec3(0.95, 0.58, 0.12); }
		if (season == 3) { c = vec3(0.79, 0.87, 0.96); }
	}
	// Shelter goods below the awnings and preserve the well bucket.
	float height = round(REGION_RECT.w / TEXTURE_PIXEL_SIZE.y);
	if (season == 3 && texel.a > 0.0 && ((height != 32.0 && height != 38.0) || pixel.y < 12.0)) {
		if (building) {
			float band = snow_band(ivec3(round(texel.rgb * 255.0)));
			if (band >= 0.0) {
				c = mix(vec3(0.55, 0.66, 0.8), vec3(0.97, 0.99, 1.0), band);
			}
		}
		// The first two solid pixels below an exposed edge catch snow.
		vec2 up = vec2(0.0, TEXTURE_PIXEL_SIZE.y);
		if (pixel.y < 1.0 || texture(TEXTURE, UV - up).a < 0.5) {
			c = vec3(0.97, 0.99, 1.0);
		} else if (pixel.y < 2.0 || texture(TEXTURE, UV - 2.0 * up).a < 0.5) {
			c = vec3(0.69, 0.79, 0.91);
		}
	}
	COLOR = vec4(detail(c), texel.a);
}
