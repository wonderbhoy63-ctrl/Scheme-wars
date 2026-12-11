// Distant pedestrians: hundreds of simple figures walking along pavements,
// animated entirely here so they cost the CPU nothing. Each MultiMesh
// instance starts at its transform's origin and walks along its local -Z.
// INSTANCE_CUSTOM: x = path length (m), y = speed (m/s), z = phase 0-1,
// w = look (picks clothes). Vertex colour red channel = body part.
// Close to the camera they shrink away: the real, interactive people take over.
shader_type spatial;
render_mode cull_back;

uniform float near_hide = 34.0;
uniform float crowd = 1.0;     // fraction of walkers out (fewer at night)
uniform float night = 0.0;
varying float part;
varying float look;

float h1(float n) { return fract(sin(n * 91.345) * 47453.12); }

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	float L = max(c.x, 1.0);
	float u = fract(TIME * c.y / L + c.z);
	float stride = sin(TIME * c.y * 5.2 + c.z * 37.0);
	vec3 v = VERTEX;
	float side = sign(v.x);
	// Legs swing from the hip, arms from the shoulder, in opposite phase.
	if (v.y < 0.9) {
		v.z += (0.9 - v.y) * 0.42 * stride * side;
	} else if (abs(v.x) > 0.21 && v.y < 1.45) {
		v.z -= (1.45 - v.y) * 0.45 * stride * side;
	}
	v.y += abs(stride) * 0.03;   // a wee bob
	// Fade in and out at the ends of the path, and stay home at night.
	float edge = clamp(u * L * 0.8, 0.0, 1.0) * clamp((1.0 - u) * L * 0.8, 0.0, 1.0);
	float out_ = step(h1(c.z * 13.7 + c.w), crowd);
	v *= edge * out_;
	v.z -= u * L;
	vec3 wp = (MODEL_MATRIX * vec4(v, 1.0)).xyz;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float near = smoothstep(near_hide - 6.0, near_hide, distance(wp.xz, cam.xz));
	VERTEX = v * near;
	part = COLOR.r;
	look = c.w;
}

void fragment() {
	// Clothes from a Glasgow-ish palette: lots of black, grey and navy, the odd colour.
	vec3 tops[8] = vec3[8](vec3(0.05, 0.05, 0.06), vec3(0.3, 0.31, 0.33), vec3(0.08, 0.12, 0.25), vec3(0.55, 0.08, 0.08),
		vec3(0.08, 0.35, 0.15), vec3(0.75, 0.72, 0.65), vec3(0.45, 0.33, 0.2), vec3(0.6, 0.45, 0.1));
	vec3 legs[4] = vec3[4](vec3(0.06, 0.06, 0.07), vec3(0.12, 0.16, 0.3), vec3(0.25, 0.25, 0.27), vec3(0.3, 0.26, 0.2));
	vec3 skins[3] = vec3[3](vec3(0.92, 0.75, 0.62), vec3(0.75, 0.55, 0.4), vec3(0.42, 0.28, 0.2));
	vec3 hairs[4] = vec3[4](vec3(0.08, 0.06, 0.05), vec3(0.35, 0.22, 0.1), vec3(0.75, 0.6, 0.35), vec3(0.6, 0.6, 0.6));
	int ti = int(h1(look) * 8.0);
	int li = int(h1(look + 3.1) * 4.0);
	int si = h1(look + 5.7) < 0.82 ? 0 : (h1(look + 6.1) < 0.6 ? 1 : 2);
	int hi = int(h1(look + 8.3) * 4.0);
	vec3 col = part < 0.15 ? skins[si] : (part < 0.35 ? hairs[hi] : (part < 0.6 ? tops[ti] : (part < 0.85 ? legs[li] : vec3(0.9, 0.9, 0.88) * (h1(look + 2.0) < 0.5 ? 1.0 : 0.1))));
	ALBEDO = col * (1.0 - night * 0.3);
	ROUGHNESS = 0.85;
}
