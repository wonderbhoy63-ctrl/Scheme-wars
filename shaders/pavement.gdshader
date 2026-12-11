// Pavements and plazas: concrete flags with joints, stains, chewing gum and puddles.
shader_type spatial;

uniform float wet : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint = vec3(0.36, 0.355, 0.35);
// 1 = open ground: patches of old tarmac, flags and rough grass instead of
// endless paving (back courts, car parks, waste ground, quays).
uniform float mixed = 0.0;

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
	float lod = 1.0 - smoothstep(40.0, 140.0, dist);
	vec2 g = w.xz / vec2(0.9, 0.6);
	vec2 f = fract(g);
	vec2 id = floor(g);
	float joint = (1.0 - step(0.035, f.x) * step(f.x, 0.965) * step(0.05, f.y) * step(f.y, 0.95)) * lod;
	float slab = 0.88 + 0.2 * hash(id);
	float stain = noise(w.xz * 0.15) * 0.6 + noise(w.xz * 1.3) * 0.4;
	float gum = step(0.985, hash(floor(w.xz * 9.0))) * lod;
	vec3 c = tint * slab * (0.82 + 0.3 * stain);
	c *= 1.0 - joint * 0.3;
	c = mix(c, vec3(0.15, 0.15, 0.15), gum * 0.7);
	float puddle = smoothstep(0.58, 0.66, noise(w.xz * 0.12 + 4.0)) * wet;
	float rough = 0.9;
	if (mixed > 0.5) {
		float zone = noise(w.xz * 0.03) * 0.7 + noise(w.xz * 0.09) * 0.3;
		// Tarmac: dark, patched, with faded parking bays and cracks.
		vec3 tar = vec3(0.16, 0.16, 0.17) * (0.85 + 0.3 * noise(w.xz * 0.7)) * (0.9 + 0.15 * noise(w.xz * 0.05));
		float bay = step(0.965, fract(w.x / 2.5)) * step(fract(w.z / 13.0), 0.4) * step(0.5, noise(w.xz * 0.01 + 7.0)) * lod;
		tar = mix(tar, vec3(0.6, 0.6, 0.56), bay * 0.55);
		float crack = smoothstep(0.012, 0.0, abs(noise(w.xz * 0.9) - 0.5)) * lod * step(0.45, noise(w.xz * 0.05 + 9.0));
		tar *= 1.0 - crack * 0.18;
		// Rough grass with bare dirt and weeds.
		float gn = noise(w.xz * 0.45) * 0.6 + noise(w.xz * 2.2) * 0.4;
		vec3 grass = mix(vec3(0.17, 0.25, 0.1), vec3(0.27, 0.34, 0.15), gn);
		grass = mix(grass, vec3(0.3, 0.26, 0.2), smoothstep(0.6, 0.75, noise(w.xz * 0.2 + 3.0)) * 0.8);
		// Mostly paving now (open land is real grass from the map pass), with
		// soft-edged tarmac yards and the odd worn verge.
		float t_w = (1.0 - smoothstep(0.3, 0.4, zone)) * 0.95;
		float g_w = smoothstep(0.66, 0.78, zone) * 0.85;
		c = mix(c, tar, t_w);
		c = mix(c, grass, g_w);
		rough = mix(mix(0.9, 0.8, t_w), 0.95, g_w);
		puddle *= 1.0 - g_w * 0.7;
	}
	ALBEDO = c * (1.0 - wet * 0.45) * (1.0 - puddle * 0.3);
	ROUGHNESS = mix(mix(rough, 0.35, wet), 0.03, puddle);
	SPECULAR = mix(0.3, 0.55, wet);
}
