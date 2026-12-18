shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Grade the outdoor canvas after lighting, before inventory, dialogue and HUD layers.
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_nearest;
uniform int season;

void fragment() {
	vec3 c = textureLod(scene, SCREEN_UV, 0.0).rgb;
	float luma = dot(c, vec3(0.299, 0.587, 0.114));
	if (season == 1) {
		c = mix(vec3(luma), c, 1.12) * vec3(1.055, 1.025, 0.93);
	} else if (season == 2) {
		c = mix(vec3(luma), c, 0.92) * vec3(1.06, 0.95, 0.91);
	} else if (season == 3) {
		c = mix(vec3(luma), c, 0.63) * vec3(0.95, 0.99, 1.06);
	}
	COLOR = vec4(c, 1.0);
}
