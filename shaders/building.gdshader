// Procedural Glasgow facades.
// The instance colour is the base material; COLOR.a picks the style:
//   >0.95  sandstone tenement with shops on the ground floor
//   >0.85  sandstone tenement, residential ground floor (close entrances)
//   >0.75  harled (pebbledash) council houses and low flats
//   >0.45  office (curtain-wall glass, or concrete panels)
//   >0.25  slate roof (pitched prisms)
//   else   industrial cladding
// Detail fades with distance to avoid shimmering on small screens.
shader_type spatial;

uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float wet : hint_range(0.0, 1.0) = 0.0;
// Real-map meshes carry wall coordinates in UV (metres along the wall, height)
// and a per-building random number in UV2.x, so walls can face any direction.
uniform bool real_map = false;

varying vec3 wpos;
varying vec3 wnorm;
varying float seed;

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

float box(vec2 p, vec2 lo, vec2 hi) {
	return step(lo.x, p.x) * step(p.x, hi.x) * step(lo.y, p.y) * step(p.y, hi.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// A per-building random number from the instance's position.
	vec3 o = MODEL_MATRIX[3].xyz;
	seed = real_map ? UV2.x : hash(o.xz * 0.37 + o.y);
}

void fragment() {
	vec3 base = COLOR.rgb;
	float style = COLOR.a;
	float dist = length(VERTEX);
	float lod = 1.0 - smoothstep(90.0, 260.0, dist);   // 1 near, 0 far
	vec3 albedo = base;
	float rough = 0.85;
	float spec = 0.4;
	vec3 emit = vec3(0.0);

	if (style > 0.25 && style < 0.45) {
		// ---- Slate roof: overlapping rows of tiles, moss and wet sheen.
		float along = abs(wnorm.x) > abs(wnorm.z) ? wpos.z : wpos.x;
		float row = fract(wpos.y / 0.22);
		float tile = fract(along / 0.35 + floor(wpos.y / 0.22) * 0.5);
		vec3 slate = vec3(0.17, 0.18, 0.21) * (0.85 + 0.3 * hash(floor(vec2(along / 0.35, wpos.y / 0.22))));
		float edges = (1.0 - step(0.08, row)) + (1.0 - step(0.05, tile));
		slate *= 1.0 - clamp(edges, 0.0, 1.0) * 0.35 * lod;
		float moss = smoothstep(0.6, 0.85, noise(vec2(along, wpos.y) * 0.4 + seed * 10.0));
		albedo = mix(slate, vec3(0.2, 0.25, 0.12), moss * 0.5);
		rough = mix(0.65, 0.18, wet);
		spec = 0.5;
	} else if (wnorm.y > 0.5) {
		// ---- Flat roof: tar and gravel with puddles.
		float g = noise(wpos.xz * 2.0) * 0.5 + noise(wpos.xz * 9.0) * 0.5;
		albedo = mix(vec3(0.13, 0.13, 0.14), vec3(0.25, 0.24, 0.22), g);
		float puddle = smoothstep(0.62, 0.7, noise(wpos.xz * 0.3)) * wet;
		rough = mix(0.9, 0.05, puddle);
	} else if (wnorm.y < -0.5) {
		albedo = base * 0.35;
	} else {
		// ---- Walls ----
		float u = abs(wnorm.x) > 0.5 ? wpos.z * sign(wnorm.x) : -wpos.x * sign(wnorm.z);
		float v = wpos.y;
		float face = mod(floor(dot(wnorm.xz, wpos.xz) * 0.5), 97.0) + floor(seed * 89.0);
		if (real_map) {
			u = UV.x;
			// Rounded so tiny interpolation differences don't turn into speckle.
			face = floor(mod(UV2.y, 97.0) + 0.5) + floor(seed * 89.0);
		}

		if (style > 0.85) {
			// Sandstone: courses of ashlar blocks with mottled colour.
			float course = floor(v / 0.55);
			float joint_h = 1.0 - step(0.06, fract(v / 0.55));
			float joint_v = 1.0 - step(0.04, fract(u / 1.15 + course * 0.5));
			float mottle = noise(vec2(u, v) * 0.9 + face) * 0.6 + noise(vec2(u, v) * 4.0) * 0.4;
			vec3 stone = base * (0.82 + 0.3 * mottle);
			stone *= 1.0 - max(joint_h, joint_v) * 0.18 * lod;
			// Soot: some buildings never got cleaned and stay near-black, as many still are.
			float soot_amount = step(0.6, seed) * 0.55 + 0.12;
			float soot = soot_amount * (0.55 + 0.45 * noise(vec2(u * 0.15, v * 0.08) + seed * 31.0));
			stone = mix(stone, stone * 0.3 + vec3(0.03), soot);
			// Rain streaks and street-level grime.
			float streak = smoothstep(0.55, 0.9, noise(vec2(u * 2.5, v * 0.12 + seed * 9.0))) * 0.25;
			stone *= 1.0 - streak * lod;
			stone *= mix(0.7, 1.0, smoothstep(0.0, 1.2, v));

			// Windows: 3.6 m bays, 3.4 m storeys from the first floor up.
			vec2 cell = vec2(u / 3.6, (v - 0.4) / 3.4);
			vec2 f = fract(cell);
			vec2 id = floor(cell);
			float upper = step(1.0, cell.y);
			float opening = box(f, vec2(0.3, 0.2), vec2(0.7, 0.86)) * upper;
			float sill = box(f, vec2(0.27, 0.15), vec2(0.73, 0.2)) * upper;
			float lintel = box(f, vec2(0.28, 0.86), vec2(0.72, 0.93)) * upper;
			// Sash frame: outer frame, central meeting rail, glazing bars.
			float fx = (f.x - 0.3) / 0.4;
			float fy = (f.y - 0.2) / 0.66;
			float frame = 1.0 - box(vec2(fx, fy), vec2(0.06, 0.05), vec2(0.94, 0.95));
			frame = max(frame, box(vec2(fx, fy), vec2(0.0, 0.47), vec2(1.0, 0.53)));
			frame = max(frame, box(vec2(fx, fy), vec2(0.485, 0.0), vec2(0.515, 1.0)) * step(0.5, hash(vec2(face, 2.0))));
			float r = hash(id + vec2(face, face * 1.7));
			// Behind the glass: dark rooms, curtains or blinds.
			vec3 curtain = mix(vec3(0.35, 0.12, 0.1), vec3(0.75, 0.7, 0.55), hash(id + 3.1));
			float curtain_on = step(0.55, r) * (step(0.75, fy) + step(fx, 0.2) + step(0.8, fx));
			vec3 glass = mix(vec3(0.03, 0.04, 0.05), curtain * 0.5, clamp(curtain_on, 0.0, 1.0) * 0.8);
			vec3 frame_col = mix(vec3(0.86, 0.85, 0.8), vec3(0.25, 0.2, 0.18), step(0.8, hash(vec2(face, 7.0))));
			vec3 win = mix(glass, frame_col, frame * lod);
			albedo = mix(stone, stone * 1.15 + vec3(0.03), max(sill, lintel) * lod);
			albedo = mix(albedo, win, opening);
			rough = mix(rough, mix(0.08, 0.6, frame), opening);
			spec = mix(spec, 0.65, opening * (1.0 - frame));
			float lit = step(0.6, r) * opening * (1.0 - frame);
			vec3 lamp = mix(vec3(1.0, 0.7, 0.38), vec3(0.65, 0.78, 1.0), step(0.88, r));
			emit = lit * night * mix(lamp, curtain * 1.2, clamp(curtain_on, 0.0, 1.0) * 0.6) * 0.8;

			// Ground floor.
			float gf = step(0.0, v) * step(v, 3.7);
			if (style > 0.95) {
				// Shopfronts: stallriser, big glazing with mullions, coloured fascia.
				float shop_w = 7.2;
				float sid = floor(u / shop_w);
				float sf = fract(u / shop_w);
				float pier = 1.0 - step(0.06, sf) * step(sf, 0.94);
				vec3 fascia_col = 0.25 + 0.6 * vec3(hash(vec2(sid, face)), hash(vec2(sid, face + 1.0)), hash(vec2(sid, face + 2.0)));
				fascia_col = mix(fascia_col, vec3(0.05, 0.06, 0.08), step(0.6, hash(vec2(sid, face + 5.0))));
				float fascia = step(2.85, v) * step(v, 3.5);
				float riser = step(v, 0.45);
				float glaze = step(0.45, v) * step(v, 2.85) * (1.0 - step(0.97, fract(sf * 4.0)));
				float door = step(0.42, sf) * step(sf, 0.58) * step(v, 2.4);
				// Inside: each unit is a kind of shop, lit from strip lights.
				// 0 newsagent / grocer, 1 chippy / cafe, 2 bookies, 3 clothes, 4 pound shop.
				float kind = floor(hash(vec2(sid, face + 23.0)) * 5.0);
				float iv = (v - 0.45) / 2.4;               // 0..1 up the glazing
				vec3 back = mix(vec3(0.78, 0.74, 0.66), vec3(0.62, 0.6, 0.58), hash(vec2(sid, 51.0)));
				vec3 tint = 0.35 + 0.5 * vec3(hash(vec2(sid, 61.0)), hash(vec2(sid, 62.0)), hash(vec2(sid, 63.0)));
				vec3 inside = back;
				if (kind < 0.5 || kind > 3.5) {
					// Shelving: three shelves of soft-coloured stock with gaps.
					float sh = fract((v - 0.55) / 0.55);
					float srow = floor((v - 0.55) / 0.55);
					float item = floor(u / 0.22 + srow * 3.1);
					float fill = step(0.15, sh) * step(sh, 0.8) * step(0.18, hash(vec2(item, srow + sid)));
					vec3 goods = mix(tint, 0.3 + 0.6 * vec3(hash(vec2(item, 1.0)), hash(vec2(item, 2.0)), hash(vec2(item, 3.0))), kind > 3.5 ? 0.8 : 0.45);
					inside = mix(back * 0.85, goods * 0.8, fill * step(v, 2.2));
					inside = mix(inside, vec3(0.85, 0.85, 0.82), step(0.85, sh) * step(v, 2.25) * 0.8);
				} else if (kind < 1.5) {
					// Chippy / cafe: white tiles, a steel counter, a dark menu board.
					float tile_l = max(step(0.94, fract(u / 0.15)), step(0.94, fract(v / 0.15)));
					inside = mix(vec3(0.88, 0.88, 0.85), vec3(0.6, 0.62, 0.6), tile_l * 0.5);
					inside = mix(inside, vec3(0.55, 0.57, 0.6), step(v, 1.1) * step(0.55, v));
					float board = box(vec2(sf, v), vec2(0.12, 1.75), vec2(0.88, 2.35));
					float menu_l = step(0.6, fract(v / 0.09)) * step(0.5, hash(vec2(floor(u / 0.6), floor(v / 0.09))));
					inside = mix(inside, mix(vec3(0.06, 0.07, 0.08), vec3(0.85, 0.8, 0.5), menu_l * 0.8), board);
				} else if (kind < 2.5) {
					// Bookies: dark green walls and a row of bright telly screens.
					inside = vec3(0.08, 0.2, 0.12);
					float scr = box(vec2(fract(u / 1.1), v), vec2(0.1, 1.85), vec2(0.9, 2.3));
					inside = mix(inside, mix(vec3(0.2, 0.55, 0.3), vec3(0.85, 0.85, 0.9), hash(vec2(floor(u / 1.1), 71.0))), scr);
				} else {
					// Clothes: rails of hanging garments.
					float rail = step(0.95, v) * step(v, 1.9);
					float g = floor(u / 0.12);
					vec3 cloth = mix(vec3(0.1, 0.1, 0.12), tint, step(0.45, hash(vec2(g, sid))));
					inside = mix(back, cloth * 0.85, rail * step(0.12, fract(u / 0.12)));
					inside = mix(inside, vec3(0.75, 0.75, 0.78), step(1.88, v) * step(v, 1.93));
				}
				// Strip lights along the ceiling and a darker floor.
				float strip = step(0.94, iv) * step(iv, 0.97) * step(0.2, fract(u / 1.8));
				inside = mix(inside, vec3(1.0, 0.98, 0.92), strip);
				inside *= mix(0.55, 1.0, smoothstep(0.0, 0.25, iv));
				float poster = box(vec2(sf, v), vec2(0.12, 1.1), vec2(0.3, 1.8)) * step(0.55, hash(vec2(sid, face + 21.0)));
				inside = mix(inside, 0.45 + 0.5 * vec3(hash(vec2(sid, 31.0)), 0.4, hash(vec2(sid, 32.0))), poster);
				// Glass: a dark reflective sheen over the shop, stronger near the top.
				vec3 shop_glass = mix(inside * 0.7, vec3(0.12, 0.14, 0.17), 0.25 + 0.25 * iv);
				float open = step(0.3, hash(vec2(sid, face + 11.0)));
				// After dark most units pull the shutter down; some get tagged.
				float shut = step(0.5, night) * step(hash(vec2(sid, face + 13.0)), 0.6);
				float ribs = 0.8 + 0.2 * step(0.5, fract(v / 0.12));
				vec3 shutter = vec3(0.42, 0.43, 0.45) * ribs;
				float tag = smoothstep(0.55, 0.75, noise(vec2(u * 1.3, v * 2.0) + sid * 7.0)) * step(0.4, hash(vec2(sid, face + 17.0))) * step(v, 2.2);
				vec3 tag_col = 0.2 + 0.8 * vec3(hash(vec2(sid, 41.0)), hash(vec2(sid, 42.0)), hash(vec2(sid, 43.0)));
				shutter = mix(shutter, tag_col, tag * 0.85);
				float shut_zone = shut * step(0.45, v) * step(v, 2.85) * (1.0 - pier);
				vec3 gcol = stone * 0.9;
				gcol = mix(gcol, vec3(0.08, 0.08, 0.09), riser * (1.0 - pier));
				gcol = mix(gcol, shop_glass, glaze * (1.0 - pier));
				gcol = mix(gcol, vec3(0.1, 0.08, 0.07), door * (1.0 - pier));
				gcol = mix(gcol, fascia_col, fascia * (1.0 - pier));
				gcol = mix(gcol, shutter, shut_zone);
				albedo = mix(albedo, gcol, gf);
				rough = mix(rough, mix(0.85, 0.06, glaze * (1.0 - shut_zone)), gf);
				vec3 glow = mix(vec3(1.0, 0.9, 0.75), inside * 1.2, 0.7);
				emit += gf * (glaze * (1.0 - pier) * (1.0 - shut_zone) * glow * 0.55 * open + fascia * (1.0 - pier) * fascia_col * 0.5) * max(night, 0.12 * open);
			} else {
				// Residential: windows plus a close entrance every ~14 m.
				vec2 gfc = vec2(u / 3.6, v / 3.4);
				vec2 gff = fract(gfc);
				vec2 gid = floor(gfc);
				float cu = fract(u / 14.4);
				float close_zone = step(0.36, cu) * step(cu, 0.52);
				float gwin = box(gff, vec2(0.3, 0.3), vec2(0.7, 0.85)) * step(v, 3.4) * (1.0 - close_zone);
				float gsill = box(gff, vec2(0.27, 0.25), vec2(0.73, 0.3)) * step(v, 3.4) * (1.0 - close_zone);
				// Sash frame with a meeting rail and a centre bar.
				float gx = (gff.x - 0.3) / 0.4;
				float gy = (gff.y - 0.3) / 0.55;
				float gframe = 1.0 - box(vec2(gx, gy), vec2(0.07, 0.06), vec2(0.93, 0.94));
				gframe = max(gframe, box(vec2(gx, gy), vec2(0.0, 0.47), vec2(1.0, 0.53)));
				gframe = max(gframe, box(vec2(gx, gy), vec2(0.48, 0.0), vec2(0.52, 1.0)));
				float gr = hash(gid + vec2(face * 3.0, 5.0));
				vec3 net = mix(vec3(0.8, 0.78, 0.72), vec3(0.45, 0.15, 0.12), step(0.7, gr));
				float nets = step(0.35, gr) * step(gy, 0.5);
				vec3 gglass = mix(vec3(0.04, 0.05, 0.06), net * 0.55, nets);
				vec3 gw = mix(gglass, vec3(0.88, 0.87, 0.82), gframe * lod);
				// Close entrance: stone surround, arched fanlight, a dark painted door.
				float cl = (cu - 0.36) / 0.16;
				float door_box = box(vec2(cl, v), vec2(0.12, 0.0), vec2(0.88, 2.45));
				float fan = box(vec2(cl, v), vec2(0.12, 2.5), vec2(0.88, 2.95));
				float surround = box(vec2(cl, v), vec2(0.0, 0.0), vec2(1.0, 3.15)) * (1.0 - door_box) * (1.0 - fan);
				vec3 door_col = mix(vec3(0.08, 0.14, 0.1), vec3(0.32, 0.06, 0.05), step(0.5, hash(vec2(floor(u / 14.4), face + 2.0))));
				float panel = box(vec2(cl, v), vec2(0.22, 0.25), vec2(0.78, 1.1)) + box(vec2(cl, v), vec2(0.22, 1.35), vec2(0.78, 2.3));
				door_col *= 1.0 - (1.0 - clamp(panel, 0.0, 1.0)) * 0.3;
				vec3 g = mix(stone, stone * 1.15 + 0.03, gsill * lod);
				g = mix(g, gw, gwin);
				g = mix(g, stone * 1.2 + 0.04, surround * close_zone * lod);
				g = mix(g, door_col, door_box * close_zone);
				g = mix(g, vec3(0.05, 0.05, 0.04), fan * close_zone);
				albedo = mix(albedo, g, gf);
				rough = mix(rough, mix(0.08, 0.6, gframe), gwin * gf);
				spec = mix(spec, 0.65, gwin * (1.0 - gframe) * gf);
				float glit = step(0.65, gr) * gwin * (1.0 - gframe);
				emit += gf * (fan * close_zone * vec3(1.0, 0.85, 0.6) * 0.9 + glit * vec3(1.0, 0.72, 0.42) * 0.7) * night;
			}
			// Cornice line just under the roof and a string course above the shops.
			float string_course = step(3.5, v) * step(v, 3.75);
			albedo = mix(albedo, stone * 1.2 + 0.03, string_course * lod);
		} else if (style > 0.75) {
			// Harl (pebbledash render): council houses and low flats.
			float pebble = noise(vec2(u, v) * 18.0) * 0.5 + noise(vec2(u, v) * 3.0) * 0.5;
			vec3 harl = base * (0.86 + 0.22 * pebble * lod);
			float damp = smoothstep(0.6, 0.0, v) * 0.35 + smoothstep(0.55, 0.9, noise(vec2(u * 0.3, v * 0.1) + seed * 13.0)) * 0.2;
			harl *= 1.0 - damp;
			// Brick-faced ground floor on some, a dark base course on all.
			float base_course = step(v, 0.45);
			harl = mix(harl, vec3(0.2, 0.19, 0.18), base_course);
			vec2 cell = vec2(u / 4.2, v / 2.7);
			vec2 f = fract(cell);
			vec2 id = floor(cell);
			float r = hash(id + vec2(face, face * 1.3));
			float opening = box(f, vec2(0.28, 0.3), vec2(0.72, 0.82));
			float door = step(0.55, hash(vec2(id.x, face + 4.0))) * box(f, vec2(0.08, 0.0), vec2(0.26, 0.78)) * step(v, 2.7);
			float frame = 1.0 - box(f, vec2(0.3, 0.33), vec2(0.7, 0.79));
			vec3 glass = mix(vec3(0.03, 0.04, 0.05), vec3(0.55, 0.5, 0.45) * 0.5, step(0.6, r) * 0.6);
			vec3 win = mix(glass, vec3(0.88, 0.88, 0.86), frame * lod);
			albedo = mix(harl, win, opening);
			vec3 door_col = mix(vec3(0.5, 0.08, 0.06), vec3(0.1, 0.2, 0.35), step(0.5, hash(vec2(id.x, face + 9.0))));
			albedo = mix(albedo, door_col, door);
			// Tags on the harl at hand height.
			float tagz = smoothstep(0.62, 0.7, noise(vec2(u * 0.9, v * 1.6) + seed * 19.0)) * step(0.3, v) * step(v, 2.3) * (1.0 - opening) * (1.0 - door);
			vec3 tagc = 0.15 + 0.85 * vec3(hash(vec2(floor(u / 3.0), seed)), hash(vec2(floor(u / 3.0), seed + 1.0)), hash(vec2(floor(u / 3.0), seed + 2.0)));
			albedo = mix(albedo, tagc, tagz * 0.8 * step(0.4, hash(vec2(floor(u / 6.0), face + 31.0))) * lod);
			rough = mix(0.95, mix(0.08, 0.5, frame), opening);
			spec = mix(0.25, 0.6, opening);
			emit = step(0.55, r) * opening * (1.0 - frame) * night * vec3(1.0, 0.72, 0.42) * 0.7;
		} else if (style > 0.45) {
			// Office: glass curtain wall, or concrete panels with ribbon windows.
			bool concrete = seed > 0.6;
			vec2 cell = vec2(u / (concrete ? 1.8 : 1.5), v / 3.8);
			vec2 f = fract(cell);
			float r = hash(floor(vec2(u / 6.0, v / 3.8)) + vec2(face, 3.1));
			if (concrete) {
				float win = step(0.35, f.y) * step(f.y, 0.85) * step(0.04, f.x) * step(f.x, 0.96);
				vec3 conc = base * (0.85 + 0.2 * noise(vec2(u, v) * 0.6 + face));
				conc *= mix(0.8, 1.0, smoothstep(0.0, 1.5, v));
				albedo = mix(conc, vec3(0.06, 0.08, 0.1), win);
				rough = mix(0.8, 0.06, win);
				spec = mix(0.4, 0.7, win);
				emit = win * step(0.62, r) * night * vec3(0.85, 0.9, 1.0) * 0.6;
			} else {
				float mull = 1.0 - step(0.04, f.x) * step(f.x, 0.96);
				float spandrel = 1.0 - step(0.22, f.y);
				vec3 glass = mix(vec3(0.1, 0.14, 0.18), base * 0.5, 0.35) * (0.85 + 0.3 * hash(floor(cell) + face));
				albedo = mix(glass, vec3(0.2, 0.22, 0.24), max(mull, spandrel) * lod);
				rough = mix(0.04, 0.5, max(mull, spandrel));
				spec = 0.75;
				emit = (1.0 - spandrel) * (1.0 - mull) * step(0.66, r) * night * vec3(0.85, 0.92, 1.0) * 0.55;
			}
			albedo *= mix(0.75, 1.0, smoothstep(0.0, 1.0, v));
		} else if (seed > 0.58 && lod > 0.0) {
			// Retail sheds and shopping centres: flat composite panels, a
			// coloured fascia band, glass shopfronts with mullions at street level.
			float panel_v = fract(v / 1.2);
			float panel_u = fract(u / 2.4);
			float seams = (1.0 - step(0.03, panel_v)) + (1.0 - step(0.015, panel_u));
			vec3 clad = mix(vec3(0.72, 0.73, 0.74), base, 0.35) * (0.93 + 0.07 * hash(floor(vec2(u / 2.4, v / 1.2)) + face));
			clad *= 1.0 - clamp(seams, 0.0, 1.0) * 0.18 * lod;
			float hue = hash(vec2(face, 71.0));
			vec3 brand = hue < 0.25 ? vec3(0.55, 0.08, 0.1) : (hue < 0.5 ? vec3(0.05, 0.22, 0.5) : (hue < 0.75 ? vec3(0.1, 0.4, 0.2) : vec3(0.85, 0.5, 0.05)));
			float fascia = step(4.3, v) * step(v, 5.5);
			float trim_l = step(5.5, v) * step(v, 5.65);
			float sf = fract(u / 3.0);
			float shop = step(0.25, v) * step(v, 3.6) * step(0.5, hash(vec2(floor(u / 12.0), face + 3.0)));
			float mullion = 1.0 - step(0.03, sf) * step(sf, 0.97);
			float transom = step(2.7, v) * step(v, 2.8);
			vec3 glass = vec3(0.07, 0.09, 0.11) + vec3(0.25, 0.22, 0.18) * step(0.5, hash(vec2(floor(u / 3.0), face + 5.0))) * 0.4;
			albedo = clad;
			albedo = mix(albedo, brand, fascia);
			albedo = mix(albedo, vec3(0.85, 0.86, 0.88), trim_l);
			vec3 front = mix(glass, vec3(0.2, 0.21, 0.23), max(mullion, transom));
			albedo = mix(albedo, front, shop);
			rough = mix(mix(0.6, 0.35, wet), mix(0.05, 0.5, max(mullion, transom)), shop);
			spec = mix(0.5, 0.75, shop);
			emit = (fascia * brand * 1.6 + shop * (1.0 - max(mullion, transom)) * vec3(1.0, 0.92, 0.78) * 0.9) * night;
		} else {
			// Industrial cladding: ribbed metal, roller doors, rust streaks.
			float rib = 0.82 + 0.18 * smoothstep(0.2, 0.5, abs(fract(u / 0.6) - 0.5) * 2.0);
			float rust = smoothstep(0.55, 0.85, noise(vec2(u * 0.8, v * 0.25) + face)) * smoothstep(6.0, 0.0, v);
			albedo = mix(base * rib, vec3(0.35, 0.18, 0.08), rust * 0.6);
			float df = fract(u / 16.0);
			float door = step(v, 4.6) * step(0.2, df) * step(df, 0.55);
			float slats = 0.85 + 0.15 * step(0.5, fract(v / 0.25));
			albedo = mix(albedo, vec3(0.35, 0.37, 0.38) * slats, door);
			float itag = smoothstep(0.6, 0.68, noise(vec2(u * 0.7, v * 1.3) + face * 5.0)) * step(0.2, v) * step(v, 3.0);
			vec3 itagc = 0.2 + 0.8 * vec3(hash(vec2(floor(u / 4.0), face)), hash(vec2(floor(u / 4.0), face + 1.0)), hash(vec2(floor(u / 4.0), face + 2.0)));
			albedo = mix(albedo, itagc, itag * 0.85 * lod);
			float strip = step(5.4, v) * step(v, 6.1) * step(0.5, hash(vec2(floor(u / 6.0), face)));
			albedo = mix(albedo, vec3(0.1, 0.12, 0.14), strip);
			emit = strip * night * vec3(0.7, 0.85, 1.0) * 0.4;
			rough = mix(0.55, 0.3, wet);
			spec = 0.5;
		}
		// Everything far away settles to an average so windows don't shimmer.
		vec3 far_col = style > 0.85 ? base * 0.7 : (style > 0.75 ? base * 0.8 : (style > 0.45 ? mix(base, vec3(0.12, 0.15, 0.18), 0.6) : base * 0.85));
		albedo = mix(far_col, albedo, max(lod, 0.35));
		albedo *= 1.0 - wet * 0.25;
		rough = mix(rough, rough * 0.6, wet);
	}
	if (abs(wnorm.y) < 0.5) {
		// Walls: soot and splash-back near the pavement (fake contact shadow),
		// plus faint rain streaks running down from the roofline.
		float base_ao = mix(0.6, 1.0, smoothstep(0.0, 1.8, wpos.y));
		float splash = (1.0 - smoothstep(0.0, 0.6, wpos.y)) * 0.25;
		float streak_u = abs(wnorm.x) > abs(wnorm.z) ? wpos.z : wpos.x;
		float streak = smoothstep(0.55, 0.9, noise(vec2(streak_u * 1.6, wpos.y * 0.04) + seed * 7.0)) * 0.12 * lod;
		albedo *= base_ao * (1.0 - streak);
		albedo = mix(albedo, vec3(0.12, 0.11, 0.1), splash);
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = emit;
}
