// Stable game-pixel coordinates, independent of camera, atlas seams and display scale.
varying vec2 surface_position;

void vertex() {
	surface_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

int grain(ivec2 cell) {
	uint bits = uint(cell.x) * 15731u + uint(cell.y) * 789221u;
	bits = (bits ^ (bits >> 13u)) * 2246822519u;
	return int((bits ^ (bits >> 16u)) & 31u);
}

vec3 detail(vec3 c) {
	// Leave ink, highlights and leaf colours to the original sprite.
	float peak = max(c.r, max(c.g, c.b));
	if (peak < 0.24 || peak > 0.99 || c.g > c.r + 0.035) {
		return c;
	}
	vec2 p = floor(surface_position);
	int dot_value = grain(ivec2(p));
	float shift = 0.0;
	if (c.r > c.g * 1.22 && c.g > c.b * 1.25 && c.b < 0.37) {
		// Dark posts and boards carry narrow fibres interrupted by knots.
		vec2 fibres = vec2(p.x, floor((p.y + mod(p.x * 3.0, 5.0)) / 4.0));
		int streak = grain(ivec2(fibres));
		shift = streak < 6 ? -0.07 : (streak > 25 ? 0.065 : 0.0);
		if (dot_value == 0) { shift -= 0.075; }
		if (dot_value == 31) { shift += 0.075; }
	} else if (c.r > 0.68 && c.g > 0.47 && c.r - c.b > 0.18) {
		// Limewash wears in small, irregular flakes and larger shallow patches.
		int patch_value = grain(ivec2(floor((p + float(dot_value % 3)) / vec2(5.0, 3.0))));
		shift = patch_value < 7 ? -0.055 : (patch_value > 24 ? 0.04 : 0.0);
		if (dot_value < 2) { shift -= 0.085; }
		if (dot_value == 30) { shift += 0.075; }
	} else if (peak - min(c.r, min(c.g, c.b)) < 0.2) {
		// Mineral flecks in stonework.
		shift = dot_value < 2 ? -0.055 : (dot_value > 29 ? 0.05 : 0.0);
	} else {
		// Short bands of lighter and darker dye on cloth and painted surfaces.
		int dye = grain(ivec2(floor(p / vec2(3.0, 2.0))));
		shift = dye < 4 ? -0.04 : (dye > 27 ? 0.04 : 0.0);
	}
	return clamp(c + shift * vec3(1.0, 0.84, 0.57), vec3(0.0), vec3(1.0));
}
