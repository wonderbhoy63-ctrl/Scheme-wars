// 1941: an old-photo wash over the whole screen. It multiplies a warm brown
// tint over everything and adds a flicker of film grain. It never reads the
// screen back (that crashes some phone graphics drivers).
shader_type canvas_item;
render_mode blend_mul;
uniform float amount = 0.6;
void fragment() {
	float grain = fract(sin(dot(floor(FRAGCOORD.xy * 0.5) + floor(TIME * 12.0) * 17.0, vec2(12.9898, 78.233))) * 43758.5453);
	vec3 tint = mix(vec3(1.0), vec3(1.0, 0.86, 0.62), amount);
	COLOR = vec4(tint * (0.95 + 0.08 * grain), 1.0);
}
