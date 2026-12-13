// 1941: an old-photo wash over the whole screen (keeps a wee bit o' colour so
// the fires still glow orange).
shader_type canvas_item;
uniform sampler2D screen: hint_screen_texture, filter_linear;
uniform float amount = 0.6;
void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 sep = vec3(l * 1.08, l * 0.94, l * 0.76);
	float grain = fract(sin(dot(SCREEN_UV * 731.0 + TIME, vec2(12.9898, 78.233))) * 43758.5453);
	vec3 o = mix(c, sep, amount) * (0.96 + 0.08 * grain);
	COLOR = vec4(o, 1.0);
}
