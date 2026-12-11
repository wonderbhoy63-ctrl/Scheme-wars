// Shop windows: frame and mullions, a door, a stall riser, and stock on shelves
// inside (tins, packets, bottles, clothes rails), lit up at night.
// Drawn on a unit box scaled per instance (MultiMesh); COLOR = the shop's tint.
shader_type spatial;

uniform float night : hint_range(0.0, 1.0) = 0.0;

varying vec3 lp;
varying float wid;
varying float seed;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	lp = VERTEX;
	wid = length(MODEL_MATRIX[0].xyz);
	seed = hash(MODEL_MATRIX[3].xz * 0.013);
}

void fragment() {
	float x = (lp.x + 0.5) * wid;
	float y = (lp.y + 0.5) * 2.2;
	vec3 tint = COLOR.rgb;
	// Default: dark glass.
	vec3 alb = vec3(0.05, 0.06, 0.07);
	vec3 emit = vec3(0.0);
	float rough = 0.06;
	float metal = 0.5;
	// Interior, by kind of shop: 0 shelves, 1 cafe / chippy, 2 clothes rails, 3 counter and display.
	float kind = floor(hash(vec2(seed * 31.0, 5.0)) * 4.0);
	float iv = y / 2.2;
	vec3 back = mix(vec3(0.8, 0.77, 0.7), tint * 0.5 + 0.35, 0.35);
	vec3 inside = back;
	if (kind < 0.5) {
		float sh = fract((y - 0.5) / 0.5);
		float srow = floor((y - 0.5) / 0.5);
		float item = floor(x / 0.2 + srow * 3.1);
		float fill = step(0.15, sh) * step(sh, 0.82) * step(0.2, hash(vec2(item, srow + seed * 9.0)));
		vec3 goods = mix(tint, 0.3 + 0.6 * vec3(hash(vec2(item, 1.0)), hash(vec2(item, 2.0)), hash(vec2(item, 3.0))), 0.5);
		inside = mix(back * 0.85, goods * 0.8, fill * step(0.5, y) * step(y, 1.95));
		inside = mix(inside, vec3(0.86, 0.86, 0.84), step(0.86, sh) * step(0.5, y) * step(y, 2.0) * 0.8);
	} else if (kind < 1.5) {
		float tile_l = max(step(0.93, fract(x / 0.15)), step(0.93, fract(y / 0.15)));
		inside = mix(vec3(0.9, 0.89, 0.86), vec3(0.62, 0.64, 0.62), tile_l * 0.5);
		inside = mix(inside, mix(vec3(0.55, 0.57, 0.6), tint, 0.3), step(0.5, y) * step(y, 1.05));
		float board = step(1.45, y) * step(y, 1.95) * step(0.15, fract(x / 2.4)) * step(fract(x / 2.4), 0.85);
		float menu_l = step(0.6, fract(y / 0.08)) * step(0.45, hash(vec2(floor(x / 0.5), floor(y / 0.08))));
		inside = mix(inside, mix(vec3(0.06, 0.07, 0.08), vec3(0.9, 0.85, 0.55), menu_l * 0.85), board);
	} else if (kind < 2.5) {
		float rail = step(0.75, y) * step(y, 1.7);
		float g = floor(x / 0.11);
		vec3 cloth = mix(vec3(0.1, 0.1, 0.12), mix(tint, vec3(hash(vec2(g, 4.0)), hash(vec2(g, 5.0)), hash(vec2(g, 6.0))), 0.5), step(0.4, hash(vec2(g, seed * 7.0))));
		inside = mix(back, cloth * 0.85, rail * step(0.15, fract(x / 0.11)));
		inside = mix(inside, vec3(0.75, 0.75, 0.78), step(1.7, y) * step(y, 1.74));
	} else {
		// Counter at the back, display stands with a few bright items.
		inside = mix(back, tint * 0.6, step(0.5, y) * step(y, 1.0));
		float stand = step(0.35, fract(x / 1.6)) * step(fract(x / 1.6), 0.65) * step(0.5, y) * step(y, 1.4);
		float thing = stand * step(0.55, hash(vec2(floor(x / 0.25), floor(y / 0.3))));
		inside = mix(inside, vec3(0.3, 0.3, 0.32), stand * 0.6);
		inside = mix(inside, 0.4 + 0.5 * vec3(hash(vec2(floor(x / 0.25), 9.0)), 0.5, hash(vec2(floor(x / 0.25), 11.0))), thing);
	}
	// Strip lights along the ceiling, darker towards the floor.
	inside = mix(inside, vec3(1.0, 0.98, 0.92), step(0.93, iv) * step(iv, 0.955) * step(0.2, fract(x / 1.8)));
	inside *= mix(0.55, 1.0, smoothstep(0.05, 0.35, iv));
	// Posters and offers stuck on the glass.
	float poster = step(0.78, hash(vec2(floor(x / 0.9), seed * 10.0))) * step(1.0, y) * step(y, 1.7) * step(0.1, fract(x / 0.9)) * step(fract(x / 0.9), 0.75);
	inside = mix(inside, mix(vec3(1.0, 0.95, 0.2), vec3(0.95, 0.15, 0.1), step(0.5, hash(vec2(floor(x / 0.9), 2.0)))), poster);
	float lit = mix(0.12, 1.0, night);
	emit = inside * lit * 0.45;
	// Glass: a dark sheen over what's inside, stronger near the top.
	alb = mix(inside * 0.45, vec3(0.1, 0.12, 0.15), 0.3 + 0.25 * iv);
	// Stall riser (bottom panel) and fascia line.
	float riser = step(y, 0.45);
	// Mullions and frame.
	float pane = wid / max(1.0, floor(wid / 1.5));
	float mull = step(fract(x / pane), 0.03 / pane * 1.0) + step(1.0 - 0.03 / pane, fract(x / pane));
	float frame = max(max(step(x, 0.08), step(wid - 0.08, x)), max(step(2.12, y), mull));
	// Door at one end.
	float door_x = mix(0.25, wid - 1.25, step(0.5, seed));
	float door = step(door_x, x) * step(x, door_x + 1.0) * step(y, 2.05);
	float door_frame = door * (step(x, door_x + 0.06) + step(door_x + 0.94, x) + step(1.99, y) + step(abs(y - 1.0), 0.03));
	vec3 framecol = mix(tint * 0.45, vec3(0.08), 0.5);
	if (riser > 0.5 && door < 0.5) {
		alb = framecol * 0.8;
		emit = vec3(0.0);
		rough = 0.6;
		metal = 0.0;
	}
	if (frame > 0.5 || door_frame > 0.5) {
		alb = framecol;
		emit = vec3(0.0);
		rough = 0.45;
		metal = 0.2;
	}
	ALBEDO = alb;
	EMISSION = emit;
	ROUGHNESS = rough;
	METALLIC = metal;
}
