// Sky with drifting layered clouds, sun glow and stars.
// DayNight sets the colours and cloud cover every frame.
shader_type sky;
render_mode use_half_res_pass;

uniform vec3 top_color = vec3(0.3, 0.45, 0.7);
uniform vec3 horizon_color = vec3(0.7, 0.75, 0.8);
uniform vec3 ground_color = vec3(0.12, 0.12, 0.12);
uniform vec3 cloud_lit = vec3(0.92, 0.92, 0.94);
uniform vec3 cloud_shade = vec3(0.42, 0.44, 0.48);
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.6;
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float energy = 1.0;
uniform float wind_time = 0.0;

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
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 5; k++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 col = mix(horizon_color, top_color, smoothstep(-0.02, 0.45, h));
	if (h < 0.0) {
		col = mix(horizon_color, ground_color, smoothstep(0.0, -0.25, h));
	}
	float sun_vis = 0.0;
	if (LIGHT0_ENABLED) {
		float sd = max(dot(d, LIGHT0_DIRECTION), 0.0);
		sun_vis = 1.0 - night;
		col += LIGHT0_COLOR * (pow(sd, 6.0) * 0.25 + pow(sd, 60.0) * 0.5) * sun_vis * (1.0 - cloud_cover * 0.6);
		col += LIGHT0_COLOR * smoothstep(0.9993, 0.9997, sd) * 6.0 * sun_vis * (1.0 - cloud_cover * 0.85);
	}
	if (h > 0.0) {
		// Stars, faded out by cloud.
		vec2 sp = d.xz / (h + 0.3) * 160.0;
		float st = step(0.996, hash(floor(sp))) * smoothstep(0.55, 1.0, night) * (1.0 - cloud_cover);
		col += vec3(st) * 0.8;
		// Two cloud layers projected onto a dome.
		vec2 uv = d.xz / (h + 0.12);
		float t = wind_time;
		float n1 = fbm(uv * 0.9 + vec2(t * 0.006, t * 0.002));
		float n2 = fbm(uv * 2.2 + vec2(t * 0.011, -t * 0.003) + 7.0);
		float n = n1 * 0.7 + n2 * 0.3;
		float thresh = 1.0 - cloud_cover;
		float c = smoothstep(thresh - 0.12, thresh + 0.25, n);
		float shade = smoothstep(0.3, 0.8, fbm(uv * 1.6 + 3.0 + t * 0.004));
		vec3 cc = mix(cloud_lit, cloud_shade, clamp(shade * 0.7 + cloud_cover * 0.35, 0.0, 1.0));
		// Clouds catch the sun around their edges.
		if (LIGHT0_ENABLED) {
			float sd2 = max(dot(d, LIGHT0_DIRECTION), 0.0);
			cc += LIGHT0_COLOR * pow(sd2, 10.0) * (1.0 - c) * 0.6 * sun_vis;
		}
		float fade = smoothstep(0.0, 0.18, h);
		col = mix(col, cc, c * fade);
	}
	COLOR = col * energy;
}
