// Road surface with lane markings and a wet look in the rain.
// UV.x runs across the road (0-1), UV.y along it in metres.
// COLOR.r = markings on, COLOR.g = cobbles, COLOR.b = motorway lanes.
shader_type spatial;
render_mode cull_disabled;

uniform float wet : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec3 asphalt = vec3(0.12, 0.12, 0.13);
	float cob = COLOR.g;
	vec3 base = mix(asphalt, vec3(0.3, 0.26, 0.22), cob);
	float u = UV.x;
	float v = UV.y;
	float marks = COLOR.r;
	float centre = step(abs(u - 0.5), 0.012) * step(fract(v / 6.0), 0.55);
	float edge = step(0.455, abs(u - 0.5)) * step(abs(u - 0.5), 0.47);
	float lanes = COLOR.b * step(abs(abs(u - 0.5) - 0.24), 0.008) * step(fract(v / 9.0), 0.4);
	float mot_centre = COLOR.b * step(abs(abs(u - 0.5) - 0.012), 0.006);
	float line = max(max(centre * (1.0 - COLOR.b), edge), max(lanes, mot_centre)) * marks;
	vec3 c = base;
	if (cob > 0.5) {
		vec2 g = fract(vec2(u * 24.0 + floor(v * 2.2) * 0.5, v * 2.2));
		c *= 0.75 + 0.25 * step(0.12, g.x) * step(0.12, g.y);
	}
	// Patchy repairs and wear.
	float patch = step(0.82, fract(sin(floor(v / 7.0) * 91.7 + floor(u * 3.0) * 13.1) * 437.5));
	c *= 1.0 - patch * 0.12;
	vec3 line_col = mix(vec3(0.86, 0.84, 0.76), vec3(0.95, 0.8, 0.2), step(0.5, edge) * step(0.5, 1.0 - COLOR.b) * 0.0);
	c = mix(c, line_col, line);
	ALBEDO = c * (1.0 - wet * 0.4);
	ROUGHNESS = mix(0.88, 0.1, wet);
	SPECULAR = mix(0.4, 0.9, wet);
}
