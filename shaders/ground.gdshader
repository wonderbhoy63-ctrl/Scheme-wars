// The ground under everything: flat map shapes get a texture worked out here,
// in world space, so it lines up across tiles. Which surface a pixel is comes
// from its colour's alpha (see Map2D.code()):
//   0.99 grass  0.98 water  0.97 road  0.96 motorway  0.95 pavement
//   0.94 plaza (setts)  0.93 footpath  0.92 ground  0.91 airside  0.90 deck
// Anything else (markings, shadows) passes through untouched.
shader_type canvas_item;

uniform float wet = 0.0;      // 0 dry .. 1 pourin'
uniform float night = 0.0;    // 0 day .. 1 night

varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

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

float fbm(vec2 p) {
	return noise(p) * 0.5 + noise(p * 2.03) * 0.3 + noise(p * 4.1) * 0.2;
}

bool is_code(float a, float c) {
	return abs(a - c) < 0.004;
}

// Rain: puddles that sit in the dips, a bit of sky in them.
vec3 wet_it(vec3 c, vec2 w, float amount) {
	if (wet <= 0.01) {
		return c;
	}
	float puddle = smoothstep(0.62, 0.7, fbm(w * 0.18)) * wet * amount;
	vec3 damp = c * (1.0 - 0.25 * wet * amount);
	vec3 sky = mix(vec3(0.42, 0.47, 0.52), vec3(0.08, 0.09, 0.14), night);
	float ripple = noise(w * 3.0 + vec2(TIME * 1.7, -TIME * 1.3)) * 0.12;
	return mix(damp, sky + ripple, puddle * 0.75);
}

void fragment() {
	vec4 c = COLOR;
	float a = c.a;
	vec2 w = world;
	if (a < 0.895 || a > 0.995) {
		COLOR = c;
	} else {
		vec3 col = c.rgb;
		if (is_code(a, 0.99)) {
			// Grass: mottled, with darker clumps and tiny lighter flecks.
			float m = fbm(w * 0.35);
			float clump = noise(w * 2.4);
			float fleck = step(0.93, hash(floor(w * 6.0)));
			col = col * (0.82 + 0.35 * m) * (0.92 + 0.12 * clump);
			col = mix(col, col * vec3(1.25, 1.2, 0.8), fleck * 0.35);
			col = mix(col, vec3(0.36, 0.33, 0.22), smoothstep(0.78, 0.9, fbm(w * 0.07 + 3.0)) * 0.35);  // worn paths
			// The cooncil's mower: broad light/dark stripes in mown patches,
			// running a different way in each bit o' park.
			vec2 cell = floor(w / 90.0);
			float ang = hash(cell) * 3.1416;
			vec2 dir = vec2(cos(ang), sin(ang));
			float mown = smoothstep(0.42, 0.58, noise(w * 0.011 + 21.0));
			float stripe = step(0.5, fract(dot(w, dir) / 5.0));
			col *= 1.0 + mown * (stripe - 0.5) * 0.12;
			// Rough grass where it isnae mown: darker tufts.
			col *= 1.0 - (1.0 - mown) * step(0.8, noise(w * 1.7 + 5.0)) * 0.12;
			// Daisies and dandelions in drifts.
			float drift = smoothstep(0.62, 0.8, noise(w * 0.09 + 13.0));
			float fl = fract(sin(dot(floor(w * 4.0), vec2(12.9898, 78.233))) * 43758.5453);
			float flower = step(0.965, fl) * drift;
			vec3 petal = fl > 0.985 ? vec3(0.95, 0.82, 0.2) : vec3(0.92, 0.92, 0.88);
			col = mix(col, petal, flower * 0.85 * (1.0 - 0.6 * night));
			col = wet_it(col, w, 0.35);
		} else if (is_code(a, 0.98)) {
			// Water: two drifting swells, glints, darker in the middle o' the Clyde.
			float t = TIME;
			float s1 = noise(w * 0.22 + vec2(t * 0.25, t * 0.08));
			float s2 = noise(w * 0.55 - vec2(t * 0.18, -t * 0.3));
			float glint = smoothstep(0.82, 0.95, s1 * 0.6 + s2 * 0.6);
			col = col * (0.8 + 0.35 * s1 + 0.15 * s2);
			col += vec3(0.55, 0.6, 0.62) * glint * (0.35 - 0.25 * night);
			col = mix(col, col * vec3(0.8, 0.9, 1.0), 0.3);
		} else if (is_code(a, 0.97) || is_code(a, 0.96)) {
			// Tarmac: fine grain, patched repairs, oil, cracks.
			float grain = hash(floor(w * 9.0));
			float patch = step(0.72, noise(floor(w * 0.25) * 0.9 + 7.0)) * step(0.5, noise(w * 0.2));
			float oil = smoothstep(0.75, 0.9, noise(w * 0.9 + 11.0)) * 0.5;
			float crack = smoothstep(0.02, 0.0, abs(noise(w * 0.6) - 0.5)) * step(0.6, noise(w * 0.1 + 5.0));
			col = col * (0.88 + 0.22 * grain) * (1.0 + 0.12 * patch);
			col = mix(col, vec3(0.08), oil * 0.35 + crack * 0.5);
			col = wet_it(col, w, 1.0);
			// Wet road sheen.
			col += vec3(0.05, 0.055, 0.06) * wet * noise(w * 0.4 + vec2(0.0, TIME * 0.05));
		} else if (is_code(a, 0.95)) {
			// Pavement: grey slabs wi' joints and the odd stain (chewin' gum included).
			vec2 g = w / vec2(0.9, 0.6);
			vec2 cell = floor(g);
			cell.x += floor(mod(cell.y, 2.0)) * 0.5;
			vec2 f = fract(vec2(g.x + floor(mod(floor(g.y), 2.0)) * 0.5, g.y));
			float joint = step(f.x, 0.04) + step(f.y, 0.05);
			float tone = hash(cell);
			float gum = step(0.985, hash(floor(w * 4.0)));
			col = col * (0.9 + 0.15 * tone) * (1.0 - 0.22 * min(joint, 1.0));
			col = mix(col, vec3(0.22), gum * 0.6);
			col = mix(col, col * 0.85, smoothstep(0.7, 0.85, fbm(w * 0.3)));
			col = wet_it(col, w, 0.6);
		} else if (is_code(a, 0.94)) {
			// Squares and precincts: big sandstone flags in a running bond.
			vec2 g = w / vec2(1.2, 0.8);
			float row = floor(g.y);
			float gx = g.x + mod(row, 2.0) * 0.5;
			vec2 f = fract(vec2(gx, g.y));
			float gap = step(f.x, 0.03) + step(f.y, 0.045);
			float tone = hash(vec2(floor(gx), row));
			col = col * (0.93 + 0.1 * tone) * (1.0 - 0.15 * min(gap, 1.0));
			col *= 0.95 + 0.08 * noise(w * 0.15);
			col = wet_it(col, w, 0.8);
		} else if (is_code(a, 0.93)) {
			// Footpaths: gravel and blaes.
			float speck = hash(floor(w * 12.0));
			col = col * (0.85 + 0.25 * speck) * (0.9 + 0.15 * noise(w * 0.8));
			col = wet_it(col, w, 0.7);
		} else if (is_code(a, 0.92)) {
			// Waste ground and yards: concrete, weeds pushin' through.
			float m = fbm(w * 0.25);
			col = col * (0.85 + 0.25 * m) * (0.94 + 0.08 * hash(floor(w * 5.0)));
			col = mix(col, vec3(0.32, 0.4, 0.24), smoothstep(0.72, 0.85, fbm(w * 0.6 + 9.0)) * 0.45);
			col = wet_it(col, w, 0.8);
		} else if (is_code(a, 0.91)) {
			// Airside: big concrete panels.
			vec2 f = fract(w / 6.0);
			float seam = step(f.x, 0.012) + step(f.y, 0.012);
			col = col * (0.92 + 0.1 * hash(floor(w / 6.0))) * (1.0 - 0.25 * min(seam, 1.0));
			col = wet_it(col, w, 0.6);
		} else {
			// Bridge decks: planks/expansion joints.
			float f = fract(w.x * 0.5 + w.y * 0.5);
			col = col * (0.9 + 0.1 * step(0.5, f)) * (0.95 + 0.1 * hash(floor(w * 3.0)));
			col = wet_it(col, w, 0.8);
		}
		COLOR = vec4(col, 1.0);
	}
}
