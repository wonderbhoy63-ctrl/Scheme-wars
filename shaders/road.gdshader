// Asphalt with lane markings, double yellow lines, wear, patches, manholes and rain puddles.
// UV.x runs across the carriageway (0-1), UV.y along it in metres.
// COLOR.r = markings on, COLOR.g = cobbles, COLOR.b = motorway.
shader_type spatial;
render_mode cull_disabled;

uniform float wet : hint_range(0.0, 1.0) = 0.0;
// Nearest street lamps (xyz, w = strength) for the long wet-road reflections.
uniform vec4 lamps[8];
uniform float lamp_night = 0.0;

varying vec3 wpos;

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

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float dist = length(VERTEX);
	float lod = 1.0 - smoothstep(30.0, 120.0, dist);
	float cob = COLOR.g;
	float mot = COLOR.b;
	float marks = COLOR.r;
	float u = UV.x;
	float v = UV.y;
	// Asphalt grain, darker polished wheel tracks, repair patches.
	float grain = noise(wpos.xz * 6.0) * 0.5 + noise(wpos.xz * 0.6) * 0.5;
	vec3 c = vec3(0.11, 0.11, 0.12) * (0.85 + 0.3 * grain);
	float tracks = 0.0;
	for (int k = 0; k < 4; k++) {
		float centre = 0.14 + float(k) * 0.24;
		tracks += 1.0 - smoothstep(0.0, 0.05, abs(u - centre));
	}
	c *= 1.0 - tracks * 0.12;
	float patch = step(0.8, noise(vec2(floor(v / 6.0), floor(u * 3.0)) * 1.7)) * step(0.15, fract(v / 6.0));
	c = mix(c, vec3(0.08, 0.08, 0.09), patch * 0.6);
	if (cob > 0.5) {
		vec2 gc = fract(vec2(u * 26.0 + floor(v * 2.4) * 0.5, v * 2.4));
		c = vec3(0.28, 0.25, 0.22) * (0.75 + 0.35 * hash(floor(vec2(u * 26.0 + floor(v * 2.4) * 0.5, v * 2.4))));
		c *= 0.7 + 0.3 * step(0.1, gc.x) * step(0.1, gc.y);
	}
	// Manhole covers.
	vec2 mh = vec2((u - 0.3) * 12.0, fract(v / 37.0) * 37.0 - 18.0);
	float manhole = 1.0 - step(0.45, length(mh));
	c = mix(c, vec3(0.16, 0.15, 0.14) * (0.8 + 0.2 * step(0.5, fract(mh.x * 4.0))), manhole * marks);
	// Markings.
	float centre_line = step(abs(u - 0.5), 0.012) * step(fract(v / 6.0), 0.55) * (1.0 - mot);
	float lanes = mot * step(abs(abs(u - 0.5) - 0.24), 0.008) * step(fract(v / 9.0), 0.4);
	float mot_edge = mot * step(0.46, abs(u - 0.5)) * step(abs(u - 0.5), 0.47);
	float mot_centre = mot * step(abs(abs(u - 0.5) - 0.012), 0.006);
	float white = max(max(centre_line, lanes), max(mot_edge, mot_centre)) * marks;
	float yellow = (1.0 - mot) * marks * (step(0.47, abs(u - 0.5)) * step(abs(u - 0.5), 0.477) + step(0.482, abs(u - 0.5)) * step(abs(u - 0.5), 0.489));
	float wear = 0.75 + 0.25 * noise(vec2(u * 40.0, v * 2.0));
	c = mix(c, vec3(0.85, 0.84, 0.78) * wear, white);
	c = mix(c, vec3(0.85, 0.65, 0.08) * wear, yellow);
	// Rain: darker, shinier, with standing water in the dips.
	float puddle = smoothstep(0.6, 0.68, noise(wpos.xz * 0.09)) * wet;
	puddle = max(puddle, (1.0 - smoothstep(0.0, 0.06, 0.5 - abs(u - 0.5))) * wet * 0.8);
	ALBEDO = c * (1.0 - wet * 0.45) * (1.0 - puddle * 0.4);
	ROUGHNESS = mix(mix(0.85, 0.22, wet), 0.02, puddle);
	SPECULAR = mix(0.4, 0.85, wet);
	// Streaks of lamplight on wet tarmac: where each lamp would mirror in the
	// road, stretched towards the viewer and broken up by the surface.
	if (lamp_night > 0.01 && wet > 0.05) {
		vec3 cam = CAMERA_POSITION_WORLD;
		float refl = 0.0;
		for (int i = 0; i < 8; i++) {
			vec4 L = lamps[i];
			if (L.w <= 0.0) {
				continue;
			}
			float ch = max(cam.y - wpos.y, 0.3);
			float lh = max(L.y - wpos.y, 0.5);
			vec2 to_l = L.xz - cam.xz;
			float dist = length(to_l) + 0.001;
			vec2 dir = to_l / dist;
			vec2 P = cam.xz + to_l * (ch / (ch + lh));
			vec2 d = wpos.xz - P;
			float al = dot(d, dir);
			float ac = dot(d, vec2(-dir.y, dir.x));
			float len = 0.8 + dist * 0.16;
			float wid = 0.12 + dist * 0.006;
			refl += L.w * smoothstep(6.0, 22.0, dist) * exp(-(ac * ac) / (wid * wid) - (al * al) / (len * len));
		}
		float breakup = 0.45 + 0.55 * noise(wpos.xz * vec2(1.7, 0.6));
		EMISSION = vec3(1.0, 0.7, 0.38) * refl * breakup * lamp_night * wet * (0.4 + puddle) * 0.55;
	}
}
