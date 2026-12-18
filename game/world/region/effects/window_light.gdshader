shader_type canvas_item;
render_mode unshaded, blend_add;

uniform float night = 0.0;
varying float phase;

void vertex() {
	phase = dot(MODEL_MATRIX[3].xy, vec2(0.4, 0.23));
}

void fragment() {
	// Only the pale blue panes in the village atlas emit light.
	vec4 source = texture(TEXTURE, UV);
	float pane = step(0.65, source.r) * step(source.r + 0.12, source.b) * step(0.88, source.b);
	float flicker = 0.93 + 0.045 * sin(TIME * 3.1 + phase) + 0.025 * sin(TIME * 6.7 - phase);
	COLOR = vec4(1.0, 0.52, 0.12, pane * source.a * night * flicker);
}
