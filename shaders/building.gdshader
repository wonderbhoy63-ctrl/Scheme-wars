// Procedural building facade: windows, shopfronts, roofs and lit windows at night.
// Base colour comes from the MultiMesh instance colour; COLOR.a selects the style:
//   ~1.0 stone tenement, ~0.6 office glass, ~0.2 industrial cladding.
shader_type spatial;

uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float wet : hint_range(0.0, 1.0) = 0.0;

varying vec3 wpos;
varying vec3 wnorm;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 base = COLOR.rgb;
	float style = COLOR.a;
	vec3 albedo = base;
	float rough = 0.85;
	vec3 emit = vec3(0.0);

	if (wnorm.y > 0.5) {
		// Roof: dark slate or tar.
		albedo = mix(vec3(0.16, 0.17, 0.19), base * 0.35, 0.3);
		rough = mix(0.8, 0.25, wet);
	} else if (wnorm.y < -0.5) {
		albedo = base * 0.4;
	} else {
		float u = abs(wnorm.x) > 0.5 ? wpos.z : wpos.x;
		float v = wpos.y;
		float face = floor(dot(wnorm.xz, wpos.xz) * 0.25);
		if (style > 0.8) {
			// Sandstone tenement: regular sash windows, darker ground-floor shopfront band.
			vec2 c = vec2(u / 3.6, v / 3.4);
			vec2 f = fract(c);
			float win = step(0.28, f.x) * step(f.x, 0.72) * step(0.25, f.y) * step(f.y, 0.85) * step(3.6, v);
			float shop = step(0.4, v) * step(v, 3.2) * step(0.08, fract(u / 7.0)) * step(fract(u / 7.0), 0.92);
			float sill = step(3.3, v) * step(v, 3.6);
			// Subtle stone courses.
			float course = 0.94 + 0.06 * step(0.12, fract(v / 0.7));
			albedo = base * course;
			albedo = mix(albedo, base * 0.55, sill);
			albedo = mix(albedo, vec3(0.06, 0.07, 0.08), max(win, shop * 0.9));
			rough = mix(rough, 0.12, max(win, shop));
			float r = hash(floor(c) + vec2(face, face * 1.7));
			emit = win * step(0.62, r) * night * mix(vec3(1.0, 0.72, 0.4), vec3(0.7, 0.8, 1.0), step(0.9, r)) * 0.75;
			emit += shop * night * vec3(1.0, 0.85, 0.6) * 0.6 * step(0.35, hash(vec2(floor(u / 7.0), face)));
		} else if (style > 0.4) {
			// Office: ribbon glazing.
			vec2 c = vec2(u / 2.4, v / 3.8);
			vec2 f = fract(c);
			float win = step(0.08, f.x) * step(f.x, 0.92) * step(0.2, f.y) * step(f.y, 0.9);
			albedo = mix(base, vec3(0.12, 0.16, 0.2), win * 0.9);
			rough = mix(rough, 0.08, win);
			float r = hash(floor(vec2(u / 9.6, v / 3.8)) + vec2(face, 3.1));
			emit = win * step(0.7, r) * night * vec3(0.85, 0.9, 1.0) * 0.6;
		} else {
			// Industrial cladding: vertical ribs, a roller door band at ground level.
			float rib = 0.85 + 0.15 * step(0.5, fract(u / 0.6));
			albedo = base * rib;
			float door = step(v, 4.5) * step(0.2, fract(u / 14.0)) * step(fract(u / 14.0), 0.6);
			albedo = mix(albedo, base * 0.5, door);
			float strip = step(5.5, v) * step(v, 6.3);
			emit = strip * night * vec3(0.6, 0.8, 1.0) * 0.4 * step(0.6, hash(vec2(floor(u / 6.0), face)));
		}
		albedo *= 1.0 - wet * 0.25;
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
	EMISSION = emit;
}
