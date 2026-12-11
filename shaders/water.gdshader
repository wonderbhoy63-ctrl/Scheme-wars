// River Clyde: murky green-brown water with animated ripples.
shader_type spatial;
render_mode cull_disabled;

uniform vec3 deep_colour = vec3(0.06, 0.1, 0.09);
uniform float choppy = 0.15;

void fragment() {
	vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 p = w.xz;
	float t = TIME * 0.7;
	float dx = cos(p.x * 0.35 + t) * 0.175 + cos((p.x + p.y) * 0.9 + t * 2.0) * 0.27 + cos(p.x * 2.1 - t * 3.0) * 0.1;
	float dz = cos(p.y * 0.6 - t * 1.3) * 0.3 + cos((p.x + p.y) * 0.9 + t * 2.0) * 0.27 + cos(p.y * 1.7 + t * 2.4) * 0.1;
	vec3 n = normalize(vec3(-dx * choppy, 1.0, -dz * choppy));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = deep_colour;
	ROUGHNESS = 0.06;
	SPECULAR = 0.75;
}
