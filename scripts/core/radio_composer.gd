class_name RadioComposer
extends RefCounted
## Writes a looping instrumental for a radio station from scratch: drums,
## bass, chords and a lead line, mixed into mono samples. Pure maths, safe to
## run on a worker thread. Each style is a few rules, so every seed gives a
## different (but in-style) tune.
##   0 Clyde FM      dance-pop, 124 bpm, major, four-on-the-floor
##   1 Radio Gallus  ceilidh folk, 118 bpm, D major, bodhran and a fiddle-ish lead
##   2 Necropolis FM darkwave, 96 bpm, A minor, slow pads and an echoing lead

const BARS := 8


static func compose(style: int, seed: int, rate: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var bpm: float = [124.0, 118.0, 96.0][style]
	var spb := int(rate * 60.0 / bpm)          # samples per beat
	var total := spb * 4 * BARS
	var out := PackedFloat32Array()
	out.resize(total)
	out.fill(0.0)
	var key: int = [60, 62, 57][style]          # C, D, A
	var minor := style == 2
	var scale: Array = [0, 2, 3, 5, 7, 8, 10] if minor else [0, 2, 4, 5, 7, 9, 11]
	# Chord roots as scale degrees, one chord every two bars.
	var progs := [[0, 4, 5, 3], [0, 3, 0, 4], [0, 5, 2, 6]]
	var prog: Array = progs[style]
	if style == 0 and rng.randf() < 0.5:
		prog = [5, 3, 0, 4]
	for bar in BARS:
		var deg: int = prog[(bar / 2) % prog.size()]
		var chord := [_note(key, scale, deg), _note(key, scale, deg + 2), _note(key, scale, deg + 4)]
		var bar0 := bar * 4 * spb
		# --- Drums ---
		for beat in 4:
			var t0 := bar0 + beat * spb
			match style:
				0:
					_kick(out, t0, rate, 0.9)
					_hat(out, t0 + spb / 2, rate, 0.25, rng)
					if beat % 2 == 1:
						_snare(out, t0, rate, 0.45, rng, 0.14)
				1:
					_kick(out, t0, rate, 0.55 if beat % 2 == 0 else 0.3)
					_hat(out, t0 + spb / 2, rate, 0.12, rng)
					if beat == 3:
						_kick(out, t0 + spb / 2, rate, 0.25)
				2:
					if beat % 2 == 0:
						_kick(out, t0, rate, 0.8)
					else:
						_snare(out, t0, rate, 0.5, rng, 0.45)
					_hat(out, t0, rate, 0.1, rng)
					_hat(out, t0 + spb / 2, rate, 0.08, rng)
		# --- Bass: eighths on the root, octave jumps for the pop station ---
		var root_f := _hz(chord[0] - 24)
		for e in 8:
			var t1 := bar0 + e * spb / 2
			var f := root_f * (2.0 if style == 0 and e % 2 == 1 else 1.0)
			if style == 1 and e % 2 == 1:
				continue
			_bass(out, t1, int(spb * 0.45), rate, f, 0.32 if style != 2 else 0.36)
		# --- Chords ---
		if style == 0:
			# Off-beat stabs.
			for beat in 4:
				for n in chord:
					_pad(out, bar0 + beat * spb + spb / 2, int(spb * 0.35), rate, _hz(n), 0.07, 0.005)
		else:
			for n in chord:
				_pad(out, bar0, spb * 4, rate, _hz(n - (12 if style == 2 else 0)), 0.06 if style == 1 else 0.075, 0.25 if style == 2 else 0.05)
			if style == 1:
				# Drone on the tonic, like pipes in the distance.
				_pad(out, bar0, spb * 4, rate, _hz(key - 12), 0.05, 0.02)
	# --- Lead melody, written over the whole loop ---
	var pos := rng.randi_range(0, 4)
	var step_len: int = [spb / 4, spb / 2, spb][style]
	var t := 0
	var vib := 5.5 if style == 1 else 0.0
	while t < total:
		var bar := t / (spb * 4)
		var deg2: int = prog[(bar / 2) % prog.size()]
		var len := step_len
		if style == 2 and rng.randf() < 0.4:
			len = step_len * 2
		var rest := rng.randf() < (0.2 if style == 0 else 0.12)
		if style == 0:
			# Arpeggio of the chord tones.
			var arp: int = [0, 2, 4, 7][(t / step_len) % 4]
			var n2 := _note(key + 12, scale, deg2 + arp)
			if not rest:
				_lead(out, t, len, rate, _hz(n2), 0.11, 0.0, 0)
		else:
			pos = clampi(pos + rng.randi_range(-2, 2), -2, 9)
			if rng.randf() < 0.3:
				pos = deg2 + [0, 2, 4][rng.randi() % 3]
			var n3 := _note(key + 12, scale, pos)
			if not rest:
				_lead(out, t, len, rate, _hz(n3), 0.12 if style == 1 else 0.1, vib, 1 if style == 1 else 2)
				if style == 2:
					# Echo.
					var echo_at := t + spb * 3 / 4
					if echo_at < total:
						_lead(out, echo_at, len, rate, _hz(n3), 0.045, 0.0, 2)
		t += len
	# Soft limit and fade the loop seam.
	var peak := 0.0
	for i in total:
		peak = maxf(peak, absf(out[i]))
	var g := 0.85 / maxf(peak, 0.001)
	for i in total:
		var x: float = out[i] * g
		out[i] = x / (1.0 + absf(x) * 0.25)
	return out


static func _note(key: int, scale: Array, deg: int) -> int:
	var octave := floori(float(deg) / scale.size())
	var idx := deg - octave * scale.size()
	return key + octave * 12 + int(scale[idx])


static func _hz(midi: int) -> float:
	return 440.0 * pow(2.0, (midi - 69) / 12.0)


static func _add(out: PackedFloat32Array, at: int, i: int, v: float) -> void:
	var k := at + i
	if k >= 0 and k < out.size():
		out[k] += v


static func _kick(out: PackedFloat32Array, at: int, rate: int, amp: float) -> void:
	var n := int(rate * 0.28)
	var ph := 0.0
	for i in n:
		var tt := float(i) / rate
		var f := 45.0 + 85.0 * exp(-tt * 30.0)
		ph += TAU * f / rate
		_add(out, at, i, sin(ph) * exp(-tt * 9.0) * amp)


static func _snare(out: PackedFloat32Array, at: int, rate: int, amp: float, rng: RandomNumberGenerator, decay: float) -> void:
	var n := int(rate * (decay + 0.05))
	var lp := 0.0
	for i in n:
		var tt := float(i) / rate
		var nz := rng.randf_range(-1.0, 1.0)
		lp += (nz - lp) * 0.5
		var tone := sin(TAU * 185.0 * tt) * exp(-tt * 30.0) * 0.5
		_add(out, at, i, (lp * exp(-tt / decay * 2.5) + tone) * amp)


static func _hat(out: PackedFloat32Array, at: int, rate: int, amp: float, rng: RandomNumberGenerator) -> void:
	var n := int(rate * 0.05)
	var prev := 0.0
	for i in n:
		var tt := float(i) / rate
		var nz := rng.randf_range(-1.0, 1.0)
		var hp := nz - prev
		prev = nz
		_add(out, at, i, hp * 0.5 * exp(-tt * 70.0) * amp)


static func _bass(out: PackedFloat32Array, at: int, n: int, rate: int, f: float, amp: float) -> void:
	for i in n:
		var tt := float(i) / rate
		var ph := TAU * f * tt
		var s := sin(ph) + 0.45 * sin(ph * 2.0) + 0.2 * sin(ph * 3.0)
		var env := minf(1.0, tt * 200.0) * exp(-tt * 3.5) * minf(1.0, float(n - i) / 200.0)
		_add(out, at, i, s * env * amp)


static func _pad(out: PackedFloat32Array, at: int, n: int, rate: int, f: float, amp: float, attack: float) -> void:
	var a := maxf(attack, 0.002)
	for i in n:
		var tt := float(i) / rate
		var ph := TAU * f * tt
		var s := sin(ph) * 0.7 + sin(ph * 1.003) * 0.5 + sin(ph * 2.0) * 0.15
		var env := minf(1.0, tt / a) * minf(1.0, float(n - i) / (rate * 0.05))
		_add(out, at, i, s * env * amp)


## kind 0 = plucky square, 1 = fiddle (saw-ish with vibrato), 2 = soft square.
static func _lead(out: PackedFloat32Array, at: int, n: int, rate: int, f: float, amp: float, vib: float, kind: int) -> void:
	var ph := 0.0
	for i in n:
		var tt := float(i) / rate
		var ff := f * (1.0 + (0.006 * sin(TAU * vib * tt) if vib > 0.0 else 0.0))
		ph += TAU * ff / rate
		var s: float
		match kind:
			0:
				s = sin(ph) + sin(ph * 3.0) / 3.0 + sin(ph * 5.0) / 5.0
			1:
				s = sin(ph) + sin(ph * 2.0) / 2.0 + sin(ph * 3.0) / 3.0 + sin(ph * 4.0) / 4.0
			_:
				s = sin(ph) + sin(ph * 3.0) / 5.0
		var env: float
		if kind == 0:
			env = minf(1.0, tt * 300.0) * exp(-tt * 7.0)
		else:
			env = minf(1.0, tt * 40.0) * minf(1.0, float(n - i) / (rate * 0.03))
		_add(out, at, i, s * env * amp)
