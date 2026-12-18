// Recolour vegetation only. Preserve atlas shading, outlines, stems and bare soil.
uniform int season = 0;

vec4 foliage(vec4 pixel) {
	vec3 c = pixel.rgb;
	if (season == 0 || c.g < c.r + 0.045 || c.g <= c.b || c.g < 0.18) {
		return pixel;
	}
	float light = c.g;
	if (season == 1) {
		c *= vec3(1.13, 0.96, 0.87);
	} else if (season == 2) {
		c = vec3(light * 1.28, light * (0.50 + c.r * 0.6), c.b * 0.45 + light * 0.11);
	} else {
		c = mix(vec3(0.13, 0.21, 0.34), vec3(0.96, 0.99, 1.0), smoothstep(0.15, 0.8, light));
	}
	return vec4(c, pixel.a);
}
