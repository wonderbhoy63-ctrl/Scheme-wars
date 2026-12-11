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
	// Interior: shelves of stock.
	float row = floor(y / 0.42);
	float shelf = step(fract(y / 0.42), 0.08);
	vec2 cell = vec2(floor(x * (5.0 + seed * 6.0)), row);
	vec3 stock = vec3(hash(cell + seed), hash(cell * 1.7 + 3.1), hash(cell * 2.3 + 7.7));
	stock = mix(mix(stock, vec3(0.45), 0.35), tint, 0.3);
	float gap = step(0.18, fract(x * (5.0 + seed * 6.0)));
	vec3 inside = mix(vec3(0.85, 0.78, 0.62), stock * 0.75, gap * (1.0 - shelf) * step(0.5, y));
	// Posters and offers stuck on the glass.
	float poster = step(0.75, hash(vec2(floor(x / 0.9), seed * 10.0))) * step(1.0, y) * step(y, 1.7) * step(0.1, fract(x / 0.9)) * step(fract(x / 0.9), 0.75);
	inside = mix(inside, mix(vec3(1.0, 0.95, 0.2), vec3(0.95, 0.15, 0.1), step(0.5, hash(vec2(floor(x / 0.9), 2.0)))), poster);
	float lit = mix(0.12, 1.0, night);
	emit = inside * lit * 0.5;
	alb = mix(alb, inside * 0.25, 0.5);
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
