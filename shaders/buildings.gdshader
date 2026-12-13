// Top-down buildings with height: every vertex carries its height (metres) in
// UV.x, and is pushed away from the camera centre in proportion, so roofs lean
// outwards and the walls facing the camera show, like the old top-down games.
// UV.y says what the pixel is:
//   >= 0  a wall; the value is metres along the wall (windows are laid out on it)
//   -1    a roof   -2 a tree or bush   -3 a chimney stack (plain)
shader_type canvas_item;

uniform vec2 cam = vec2(0.0);
uniform float lean = 0.012;   // metres of lean per metre of height per metre from the camera
uniform float night = 0.0;
uniform float wet = 0.0;
uniform float lit_share = 1.0;      // share of windows lit at night (1 = normal)

varying vec2 world;

void vertex() {
	float h = UV.x;
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	vec2 off = (world - cam) * h * lean;
	// Rotate the offset into the node's local space (tiles aren't rotated, but be safe).
	VERTEX += (inverse(mat2(MODEL_MATRIX[0].xy, MODEL_MATRIX[1].xy)) * off);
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

void fragment() {
	vec3 col = COLOR.rgb;
	float kind = UV.y;
	float h = UV.x;
	if (kind >= -0.5) {
		// Wall: storeys of windows, a darker band at street level, grime at the foot.
		float along = kind;
		float storey = floor(h / 3.2);
		vec2 f = vec2(fract(along / 2.6), fract(h / 3.2));
		float win = step(0.28, f.x) * step(f.x, 0.72) * step(0.3, f.y) * step(f.y, 0.78) * step(0.5, storey);
		float id = hash(vec2(floor(along / 2.6), storey) + col.rg * 17.0);
		vec3 glass = mix(vec3(0.16, 0.2, 0.25), vec3(0.45, 0.5, 0.55), 0.25 + 0.3 * id) * (1.0 - 0.5 * night);
		vec3 lit = id > 0.9 ? vec3(0.7, 0.9, 1.6) : vec3(1.7, 1.3, 0.75);   // the odd telly glow
		float on = step(1.0 - 0.48 * lit_share, hash(vec2(id, 3.1))) * smoothstep(0.25, 0.6, night);
		vec3 window = mix(glass, lit, on);
		col = col * (0.75 + 0.25 * smoothstep(0.0, 2.5, h));            // grime near the pavement
		col = mix(col, col * 0.7, step(h, 3.0) * 0.35);                  // shopfronts / ground floor
		col *= 0.95 + 0.08 * noise(vec2(along, h) * 1.3);
		col = mix(col, window, win);
		// Sills: a lighter line under each window.
		col = mix(col, col * 1.25, step(0.28, f.x) * step(f.x, 0.72) * step(0.24, f.y) * step(f.y, 0.3) * step(0.5, storey));
	} else if (kind > -1.5) {
		// Roof: slates or felt, weathered, moss in the corners, shiny when wet.
		float m = noise(world * 0.6);
		float pitched = step(h, 22.0);
		float rows = step(0.85, fract(world.y * 2.2 + noise(world * 0.3) * 0.3)) * pitched;
		float moss = smoothstep(0.72, 0.88, noise(world * 0.7 + 4.0));
		float grain = noise(world * 4.0);
		col = col * (0.86 + 0.18 * m) * (1.0 - 0.1 * rows) * (0.96 + 0.08 * grain);
		col = mix(col, vec3(0.3, 0.36, 0.22), moss * 0.22 * pitched);
		// Flat roofs: felt seams and the odd puddle stain.
		float seam = (1.0 - pitched) * step(0.94, fract(world.x * 0.25));
		col *= 1.0 - 0.12 * seam;
		col = mix(col, col * vec3(0.9, 0.95, 1.1) + vec3(0.06), wet * 0.4 * noise(world * 0.5 + TIME * 0.02));
		// Skylights and vents.
		float vent = step(0.997, hash(floor(world * 0.8)));
		col = mix(col, col * 0.6, vent);
	} else if (kind > -2.5) {
		// Trees: dappled leaves, darker underneath.
		float leaf = noise(world * 2.2) * 0.6 + noise(world * 5.0) * 0.4;
		col = col * (0.72 + 0.5 * leaf);
	} else if (kind < -3.5) {
		// Parapet / roof rim: catches the light.
		col *= 0.97 + 0.06 * noise(world * 3.0);
	} else {
		col *= 0.95 + 0.1 * noise(world * 3.0);
	}
	COLOR = vec4(col, COLOR.a);
}
