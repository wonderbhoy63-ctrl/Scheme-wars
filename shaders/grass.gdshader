// Parks, gardens and verges: patchy Scottish grass with mowing stripes,
// worn bare patches, clover and wet sheen when it rains.
shader_type spatial;

uniform float wet : hint_range(0.0, 1.0) = 0.0;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dist = length(VERTEX);
	float lod = 1.0 - smoothstep(30.0, 160.0, dist);
	float big = noise(w.xz * 0.04);
	float mid = noise(w.xz * 0.35);
	float fine = noise(w.xz * 4.0);
	vec3 lush = vec3(0.13, 0.24, 0.08);
	vec3 dry = vec3(0.24, 0.27, 0.12);
	vec3 c = mix(lush, dry, smoothstep(0.35, 0.8, big) * 0.6);
	c *= 0.8 + 0.25 * mid + 0.15 * fine * lod;
	// Mowing stripes.
	float stripe = step(0.5, fract(w.x / 4.0 + big * 0.2));
	c *= mix(1.0, 0.9 + 0.12 * stripe, lod * smoothstep(0.3, 0.6, big));
	// Bare muddy patches.
	float bare = smoothstep(0.72, 0.8, noise(w.xz * 0.11 + 7.3));
	c = mix(c, vec3(0.16, 0.12, 0.08), bare * 0.8);
	ALBEDO = c * (1.0 - wet * 0.25);
	ROUGHNESS = mix(0.95, 0.55, wet);
	SPECULAR = mix(0.2, 0.4, wet);
}
