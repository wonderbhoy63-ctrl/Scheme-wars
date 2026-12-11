// Quay walls and bridge sides: big weathered stone blocks with a green tide line.
shader_type spatial;
render_mode cull_disabled;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float u = (w.x + w.z);
	float course = floor(w.y / 0.7);
	float bx = fract(u / 1.6 + course * 0.5);
	float by = fract(w.y / 0.7);
	float joint = 1.0 - step(0.04, bx) * step(bx, 0.96) * step(0.06, by) * step(by, 0.94);
	vec3 c = vec3(0.32, 0.3, 0.27) * (0.8 + 0.3 * hash(vec2(floor(u / 1.6 + course * 0.5), course)));
	c *= 1.0 - joint * 0.35;
	float tide = smoothstep(-1.2, -1.8, w.y);
	c = mix(c, vec3(0.1, 0.14, 0.08), tide * 0.8);
	ALBEDO = c;
	ROUGHNESS = 0.85;
}
