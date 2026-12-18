shader_type canvas_item;
render_mode unshaded;

uniform vec2 projection = vec2(0.0, 0.25);
uniform float strength = 0.25;
varying vec2 original;
varying vec2 ground;

void vertex() {
	original = VERTEX;
	ground = vec2(VERTEX.x, 0.0) - projection * VERTEX.y;
	// Overscan the quad. Its diagonal edges must never cut through a game pixel.
	ground += vec2(sign(VERTEX.x) * 3.0, -sign(VERTEX.y));
	VERTEX = ground;
}

void fragment() {
	// Inverse projection at the centre of a game pixel. Both the silhouette
	// and the sample stay constant across all display pixels in that cell.
	vec2 cell = floor(ground) + 0.5;
	float height = cell.y / projection.y;
	vec2 source = vec2(cell.x - height * projection.x, -height);
	vec2 origin = REGION_RECT.xy / TEXTURE_PIXEL_SIZE;
	vec2 size = abs(REGION_RECT.zw) / TEXTURE_PIXEL_SIZE;
	vec2 texel = UV / TEXTURE_PIXEL_SIZE + (source - original) * sign(REGION_RECT.zw);
	texel = floor(texel + 0.0001) + 0.5;
	if (any(lessThan(texel, origin)) || any(greaterThanEqual(texel, origin + size))) {
		discard;
	}
	float coverage = texture(TEXTURE, texel * TEXTURE_PIXEL_SIZE).a;
	COLOR = vec4(0.065, 0.07, 0.15, coverage * strength);
}
