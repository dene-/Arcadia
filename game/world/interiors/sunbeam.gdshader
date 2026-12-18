shader_type canvas_item;
render_mode unshaded, blend_add;

uniform vec2 extent;
uniform vec2 origin;
uniform bool air;
uniform float daylight;
uniform float slope;
uniform float drift_time;

void fragment() {
	// All masks, including the drifting flecks, sample the same logical pixel centre.
	vec2 p = floor(UV * extent) + 0.5 - origin;
	float reach = 33.0 + 15.0 * abs(slope);
	float travel = p.y / reach;
	float x = p.x - round(p.y * slope * 0.72);
	float width = 5.0 + floor(travel * 4.0);
	float edge = clamp(width + 1.0 - abs(x), 0.0, 1.0);
	float light = 0.0;
	if (travel < 1.0 && air) {
		float shaft = edge * (abs(x) > 0.85 ? 1.0 : 0.38);
		light = shaft * round((1.0 - travel) * 5.0) * 0.034;
		for (int i = 0; i < 6; i++) {
			float seed = float(i) * 7.47 + origin.x;
			float t = fract(seed + drift_time * (0.075 + 0.02 * sin(seed)));
			float dx = sin(6.28 * t + seed) * 3.5 + 2.0 * sin(seed * 3.0);
			vec2 dust = vec2(dx + t * reach * slope * 0.72, t * reach);
			if (all(equal(floor(p), floor(dust)))) {
				light += 0.65 * sin(3.14159 * t);
			}
		}
	} else if (travel < 1.1 && !air) {
		float pane = step(0.9, abs(x)) * step(0.43, travel) * step(travel, 0.96);
		pane *= step(0.035, abs(travel - 0.69)) * edge;
		float glow = max(0.0, 1.0 - length(vec2(x * 0.055, (travel - 0.58) * 1.9)));
		light = pane * 0.28 + floor(glow * 7.0) * 0.017;
	}
	vec3 tint = mix(vec3(1.0, 0.47, 0.12), vec3(1.0, 0.85, 0.48), daylight);
	COLOR = vec4(tint, light * daylight);
}
