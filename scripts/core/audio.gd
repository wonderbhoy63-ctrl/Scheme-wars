class_name AudioManager
extends Node
## Sound effects, all synthesised at startup (no audio files, nothing to license).
## Replace any of them later by assigning a real AudioStream to sfx[name].
##
## One-shots: play(name) for 2D, play_at(name, position) for 3D.
## Loops: rain, city ambience, gulls near the river, the player's car engine.

const RATE := 22050

var sfx := {}
var _pool3d: Array = []
var _pool2d: Array = []
var _rain: AudioStreamPlayer
var _city: AudioStreamPlayer
var _engine: AudioStreamPlayer
var _engine_pb: AudioStreamGeneratorPlayback
var _engine_phase := 0.0
var _engine_rpm := 0.0
var _gull_timer := 5.0
var _step_timer := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	Game.audio = self
	_rng.seed = 7
	_make_sounds()
	for k in 8:
		var p := AudioStreamPlayer3D.new()
		p.max_distance = 120.0
		p.unit_size = 8.0
		add_child(p)
		_pool3d.append(p)
	for k in 6:
		var p2 := AudioStreamPlayer.new()
		add_child(p2)
		_pool2d.append(p2)
	_rain = _loop_player("rain", -60.0)
	_city = _loop_player("city", -14.0)
	_engine = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.15
	_engine.stream = gen
	_engine.volume_db = -8.0
	add_child(_engine)
	Events.player_entered_vehicle.connect(func(_v): play("door"); _engine.play(); _engine_pb = _engine.get_stream_playback())
	Events.player_exited_vehicle.connect(func(_v): play("door"); _engine.stop(); _engine_pb = null)
	Events.vehicle_destroyed.connect(func(v): play_at("crash", (v as Node3D).global_position, 4.0))
	Events.settings_changed.connect(_apply_volume)
	_apply_volume()


func _apply_volume() -> void:
	var v: float = Game.settings.sfx_volume
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.001)))


func _loop_player(name_: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = sfx[name_]
	p.volume_db = db
	p.autoplay = true
	add_child(p)
	return p


func play(name_: String, db := 0.0, pitch := 1.0) -> void:
	if not sfx.has(name_):
		return
	for p in _pool2d:
		var pl: AudioStreamPlayer = p
		if not pl.playing:
			pl.stream = sfx[name_]
			pl.volume_db = db
			pl.pitch_scale = pitch
			pl.play()
			return


func play_at(name_: String, pos: Vector3, db := 0.0, pitch := 1.0) -> void:
	if not sfx.has(name_):
		return
	for p in _pool3d:
		var pl: AudioStreamPlayer3D = p
		if not pl.playing:
			pl.stream = sfx[name_]
			pl.global_position = pos
			pl.volume_db = db
			pl.pitch_scale = pitch * _rng.randf_range(0.92, 1.08)
			pl.play()
			return


func _process(delta: float) -> void:
	var w = Game.weather
	if w:
		_rain.volume_db = lerpf(-60.0, -6.0, sqrt(clampf(w.rain, 0.0, 1.0)))
	var p = Game.player
	if p == null:
		return
	# Gulls cry now and then near the river.
	_gull_timer -= delta
	if _gull_timer <= 0.0:
		_gull_timer = _rng.randf_range(6.0, 16.0)
		var near_river := absf(p.global_position.z - 150.0) < 160.0
		if near_river and Game.night_factor() < 0.5:
			play_at("gull", p.global_position + Vector3(_rng.randf_range(-30, 30), 18, _rng.randf_range(-30, 30)), -4.0, _rng.randf_range(0.9, 1.15))
	# Footsteps.
	if p.vehicle == null and p.is_on_floor():
		var sp := Vector2(p.velocity.x, p.velocity.z).length()
		if sp > 0.5:
			_step_timer -= delta * sp
			if _step_timer <= 0.0:
				_step_timer = 1.6
				var wet: float = w.wetness if w else 0.0
				play("step_wet" if wet > 0.4 else "step", -12.0, _rng.randf_range(0.9, 1.1))
	# Engine: a pair of detuned sawtooth waves whose pitch follows the revs.
	if p.vehicle and _engine_pb:
		var v: Vehicle = p.vehicle
		var ratio := absf(v.speed) / float(v.def.max_speed)
		# Fake gear changes: revs climb, then drop at each change.
		var gear_pos := fmod(ratio * 5.0, 1.0)
		var target := 0.15 + gear_pos * 0.65 + ratio * 0.2 + v.throttle * 0.1
		if v.health <= 0.0:
			target = 0.0
		_engine_rpm = lerpf(_engine_rpm, target, clampf(delta * 6.0, 0.0, 1.0))
		_fill_engine(v)


func _fill_engine(v: Vehicle) -> void:
	var frames := _engine_pb.get_frames_available()
	var base := 38.0 if v.type_id != "motorbike" else 70.0
	if v.type_id == "bus" or v.type_id == "van":
		base = 28.0
	var freq := base + _engine_rpm * base * 3.2
	var load := 0.35 + v.throttle * 0.4
	for i in frames:
		_engine_phase = fmod(_engine_phase + freq / RATE, 1.0)
		var saw := _engine_phase * 2.0 - 1.0
		var sub := sin(_engine_phase * TAU * 0.5)
		var s := (saw * 0.45 + sub * 0.55) * load * (0.9 + 0.1 * _rng.randf())
		_engine_pb.push_frame(Vector2(s, s) * 0.5)


# ---------------------------------------------------------------------------
# Synthesis
# ---------------------------------------------------------------------------
func _wav(data: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = data.size()
	return w


func _noise(seconds: float, lowpass: float, decay: float, loop := false) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	var a := clampf(lowpass, 0.001, 1.0)
	for i in n:
		y += (_rng.randf_range(-1.0, 1.0) - y) * a
		var env := exp(-float(i) / RATE * decay) if decay > 0.0 else 1.0
		out[i] = y * env
	if loop:
		# Cross-fade the ends so the loop is seamless.
		var fade := int(0.2 * RATE)
		for i in fade:
			var t := float(i) / fade
			out[i] = out[i] * t + out[n - fade + i] * (1.0 - t)
		out.resize(n - fade)
	return out


## Sine tones summed, with a soft attack and release.
func _tone(freqs: Array, seconds: float, amp: float) -> PackedFloat32Array:
	var d := PackedFloat32Array()
	d.resize(int(seconds * RATE))
	for i in d.size():
		var t := float(i) / RATE
		var v := 0.0
		for f in freqs:
			v += sin(TAU * float(f) * t)
		d[i] = v / float(freqs.size()) * amp * minf(1.0, t * 200.0) * minf(1.0, (seconds - t) * 200.0)
	return d


func _normalise(d: PackedFloat32Array, peak := 0.9) -> PackedFloat32Array:
	var m := 0.0001
	for x in d:
		m = maxf(m, absf(x))
	for i in d.size():
		d[i] = d[i] / m * peak
	return d


func _make_sounds() -> void:
	# Horn: two detuned square-ish tones, like a cheap hatchback.
	var horn := PackedFloat32Array()
	var n := int(0.45 * RATE)
	horn.resize(n)
	for i in n:
		var t := float(i) / RATE
		var s := signf(sin(TAU * 415.0 * t)) * 0.5 + signf(sin(TAU * 518.0 * t)) * 0.5
		var env := minf(1.0, t * 60.0) * minf(1.0, (0.45 - t) * 30.0)
		horn[i] = s * env * 0.35
	sfx["horn"] = _wav(horn)
	# Crash: a crunch of low noise plus a metallic ring.
	var crash := _noise(0.9, 0.25, 5.0)
	for i in crash.size():
		var t := float(i) / RATE
		crash[i] += sin(TAU * 180.0 * t + sin(TAU * 7.0 * t) * 3.0) * exp(-t * 7.0) * 0.4
	sfx["crash"] = _wav(_normalise(crash))
	# Splash: a wash of bright noise that dies away, with a wee glug.
	var splash := _noise(0.8, 0.6, 4.5)
	for i in splash.size():
		var t := float(i) / RATE
		splash[i] += sin(TAU * (220.0 - t * 160.0) * t) * exp(-t * 9.0) * 0.25
	sfx["splash"] = _wav(_normalise(splash))
	sfx["thud"] = _wav(_normalise(_noise(0.25, 0.08, 18.0)))
	# Pigeons taking off: a rapid clatter of wingbeats.
	var flap := _noise(0.9, 0.35, 2.5)
	for i in flap.size():
		var tt := float(i) / RATE
		flap[i] *= 0.35 + 0.65 * absf(sin(tt * TAU * 9.0 + sin(tt * 3.0)))
	sfx["flap"] = _wav(_normalise(flap, 0.5))
	sfx["step"] = _wav(_normalise(_noise(0.09, 0.3, 45.0), 0.5))
	sfx["step_wet"] = _wav(_normalise(_noise(0.14, 0.7, 30.0), 0.5))
	# Car door: a click, then a thump.
	var door := _noise(0.3, 0.1, 14.0)
	for i in mini(400, door.size()):
		door[i] += _rng.randf_range(-1, 1) * 0.8 * (1.0 - i / 400.0)
	sfx["door"] = _wav(_normalise(door, 0.7))
	# Hotwire spark: crackle.
	var spark := PackedFloat32Array()
	spark.resize(int(0.25 * RATE))
	for i in spark.size():
		spark[i] = (_rng.randf_range(-1, 1) if _rng.randf() < 0.15 else 0.0) * exp(-float(i) / RATE * 10.0)
	sfx["spark"] = _wav(spark)
	# UI click.
	var click := PackedFloat32Array()
	click.resize(int(0.03 * RATE))
	for i in click.size():
		click[i] = sin(TAU * 1800.0 * i / RATE) * exp(-float(i) / RATE * 150.0) * 0.5
	sfx["click"] = _wav(click)
	# Gull: a falling, wavering cry, repeated.
	var gull := PackedFloat32Array()
	gull.resize(int(0.9 * RATE))
	var ph := 0.0
	for i in gull.size():
		var t := float(i) / RATE
		var cry := fmod(t, 0.3) / 0.3
		var f := lerpf(1900.0, 1100.0, cry) + sin(t * 70.0) * 60.0
		ph += f / RATE
		var env := sin(cry * PI) * (1.0 - t / 0.9)
		gull[i] = (sin(TAU * ph) + 0.3 * sin(TAU * ph * 2.0)) * env * 0.4
	sfx["gull"] = _wav(gull)
	# Loops: rain (bright hiss) and the city (low traffic rumble).
	var rain := _noise(3.0, 0.9, 0.0, true)
	var lp := _noise(3.0, 0.02, 0.0, true)
	for i in rain.size():
		rain[i] = rain[i] * 0.25 + lp[i] * 0.6
	sfx["rain"] = _wav(_normalise(rain, 0.6), true)
	sfx["city"] = _wav(_normalise(_noise(4.0, 0.012, 0.0, true), 0.5), true)
	# Guns: a sharp crack (bright noise burst) plus a low body thump.
	for g in [["pistol", 0.35, 0.55, 22.0, 90.0], ["shotgun", 0.6, 0.35, 9.0, 60.0], ["smg", 0.18, 0.6, 35.0, 110.0]]:
		var gs := _noise(float(g[1]), float(g[2]), float(g[3]))
		for i in gs.size():
			var t := float(i) / RATE
			gs[i] += sin(TAU * float(g[4]) * t) * exp(-t * 25.0) * 0.9
			if i < 300:
				gs[i] += _rng.randf_range(-1, 1) * 1.5
		sfx[g[0]] = _wav(_normalise(gs, 0.95))
	# Melee: whoosh and a fleshy smack.
	var whoosh := _noise(0.22, 0.15, 0.0)
	for i in whoosh.size():
		whoosh[i] *= sin(PI * float(i) / whoosh.size())
	sfx["swing"] = _wav(_normalise(whoosh, 0.4))
	var smack := _noise(0.15, 0.2, 30.0)
	for i in smack.size():
		smack[i] += sin(TAU * 140.0 * float(i) / RATE) * exp(-float(i) / RATE * 35.0)
	sfx["hit"] = _wav(_normalise(smack, 0.8))
	# Glass bottle smash.
	var glass := PackedFloat32Array()
	glass.resize(int(0.5 * RATE))
	for i in glass.size():
		var t := float(i) / RATE
		glass[i] = (_rng.randf_range(-1, 1) * 0.6 + sin(TAU * (3000.0 + _rng.randf() * 2000.0) * t) * 0.3) * exp(-t * 9.0)
	sfx["glass"] = _wav(_normalise(glass, 0.6))
	sfx["empty"] = sfx["click"]
	# Police siren (wail), looped.
	var siren := PackedFloat32Array()
	siren.resize(int(2.0 * RATE))
	var sp := 0.0
	for i in siren.size():
		var t := float(i) / RATE
		var f := 750.0 + 450.0 * (0.5 - 0.5 * cos(TAU * t / 2.0))
		sp += f / RATE
		siren[i] = (sin(TAU * sp) * 0.6 + signf(sin(TAU * sp)) * 0.15) * 0.5
	sfx["siren"] = _wav(siren, true)
	# Marching band loop: bass drum, snare rolls and a flute tune (original).
	var bpm := 112.0
	var beat := 60.0 / bpm
	var tune := [67, 71, 74, 71, 72, 71, 69, 67, 69, 71, 72, 74, 76, 74, 72, 71,
		67, 71, 74, 71, 72, 74, 76, 79, 78, 76, 74, 72, 71, 69, 67, 67]
	var bars := tune.size() * 0.5 * beat
	var band := PackedFloat32Array()
	band.resize(int(bars * RATE))
	for i in band.size():
		var t := float(i) / RATE
		var bt := fmod(t, beat)
		var v := 0.0
		# Bass drum on every beat.
		v += sin(TAU * (55.0 + 60.0 * exp(-bt * 30.0)) * bt) * exp(-bt * 9.0) * 0.6
		# Snare on the off-beats.
		var ot := fmod(t + beat * 0.5, beat)
		if int(t / beat) % 2 == 1:
			v += _rng.randf_range(-1, 1) * exp(-ot * 22.0) * 0.25
		# Flute: eighth notes with a wee vibrato.
		var note := int(t / (beat * 0.5)) % tune.size()
		var nt := fmod(t, beat * 0.5)
		var f := 440.0 * pow(2.0, (float(tune[note]) - 69.0) / 12.0) * 2.0
		var env := minf(1.0, nt * 40.0) * minf(1.0, (beat * 0.5 - nt) * 25.0)
		v += (sin(TAU * f * t + sin(TAU * 5.5 * t) * 0.6) * 0.7 + sin(TAU * f * 2.0 * t) * 0.1) * env * 0.22
		band[i] = v * 0.7
	sfx["band"] = _wav(band, true)
	# Helicopter: thudding rotor, looped.
	var heli := _noise(1.0, 0.05, 0.0, false)
	for i in heli.size():
		var t := float(i) / RATE
		heli[i] *= 0.4 + 0.6 * pow(absf(sin(PI * t * 11.0)), 6.0)
	sfx["heli"] = _wav(_normalise(heli, 0.7), true)
	# Pick-up chime.
	var chime := PackedFloat32Array()
	chime.resize(int(0.3 * RATE))
	for i in chime.size():
		var t := float(i) / RATE
		chime[i] = (sin(TAU * 880.0 * t) * (1.0 if t < 0.1 else 0.0) + sin(TAU * 1320.0 * t) * (1.0 if t >= 0.1 else 0.0)) * exp(-t * 6.0) * 0.4
	sfx["pickup"] = _wav(chime)
	sfx["beep"] = _wav(_tone([1000.0], 0.45, 0.4))
	# Phone: buzz (vibrate), ringing tone, sent "whoosh", till ka-ching.
	var buzz := PackedFloat32Array()
	buzz.resize(int(0.5 * RATE))
	for i in buzz.size():
		var t := float(i) / RATE
		var on := 1.0 if fmod(t, 0.25) < 0.17 else 0.0
		buzz[i] = sin(TAU * 160.0 * t) * signf(sin(TAU * 40.0 * t)) * 0.4 * on
	sfx["buzz"] = _wav(buzz)
	var ring := _tone([400.0, 450.0], 1.6, 0.25)
	for i in ring.size():
		var t := float(i) / RATE
		if not (t < 0.4 or (t > 0.6 and t < 1.0)):
			ring[i] = 0.0
	sfx["ring"] = _wav(ring)
	sfx["sent"] = _wav(_tone([880.0, 1320.0], 0.12, 0.3))
	var till := _tone([1568.0, 2093.0], 0.5, 0.35)
	for i in till.size():
		till[i] *= exp(-float(i) / RATE * 6.0)
	sfx["cash"] = _wav(till)
