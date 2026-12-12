class_name Radio
extends Node
## The car radio: four made-up Glesga stations, the music made by the game
## itself (nae copyright), wi' DJ patter and adverts popping up as captions.
## It comes on when Mick gets in a motor; RADIO flicks to the next station.

const RATE := 16000
const STATIONS := [
	{"name": "CLYDE FM", "dj": "Big Davie Mac", "bpm": 124.0, "minor": false, "wave": "square", "root": 57, "seed": 11},
	{"name": "RADIO GALLUS", "dj": "Morag", "bpm": 150.0, "minor": false, "wave": "reed", "root": 62, "seed": 23, "jig": true},
	{"name": "NECROPOLIS FM", "dj": "Raven (formerly Gary)", "bpm": 84.0, "minor": true, "wave": "saw", "root": 52, "seed": 31},
	{"name": "BAM FM", "dj": "DJ Wee Tam", "bpm": 172.0, "minor": true, "wave": "square", "root": 60, "seed": 47, "hard": true},
]
const PATTER := {
	"CLYDE FM": [
		"That was the hits. This is mair hits. Ye're welcome.",
		"Traffic: the M8's a car park. The Kingston Bridge is a bigger car park.",
		"Weather: rain. Later: mair rain. Big Davie Mac, Clyde FM.",
		"Phone in if ye've seen a guy in a green motor drivin' like a lunatic. Naw, don't, actually.",
	],
	"RADIO GALLUS": [
		"Get yer partner and strip the willow! Mind the coffee table.",
		"Morag here. That was 'The Dashing White Sergeant', dashed by a ned on a scooter.",
		"A ceilidh's just a rammy wi' an accordion.",
	],
	"NECROPOLIS FM": [
		"...it's dark. It's cold. It's Glasgow. Perfect.",
		"Raven here. Ma maw says ah'm still Gary. Ma maw is wrang.",
		"This next wan's aboot the inevitability of death. And the 62 bus.",
	],
	"BAM FM": [
		"WAN HUNNER PER CENT BANGERS! Bounce, ya dancer!",
		"DJ Wee Tam in the hoose! Well, ma maw's hoose. Ah'm no' allowed oot.",
		"Shout oot tae the young team at the swing park. Go hame, it's a school night.",
		"If yer motor's no' got a big exhaust, is it even a motor?",
	],
}
const ADS := [
	"AD: Girder. Made in Scotland fae girders. Mibbe.",
	"AD: McMoanagle's chip boat. Battered on the canal since forever.",
	"AD: Spray Ya Bass Motors. New colour, nae questions. Five hunner quid.",
	"AD: Brassic Bank. We'll lend ye money. Ye'll regret it.",
	"AD: Scot Trail. Apologies for the delay. And the next wan. And that wan.",
	"AD: Greggors. Steak bakes so hot they'll strip the roof aff yer mooth.",
	"AD: Scrappy's Crusher, Govan. Cash for motors. Any motor. We don't ask.",
]

var station := -1                   # -1 = off
var _player: AudioStreamPlayer
var _cache := {}
var _talk := 8.0


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.volume_db = -9.0
	add_child(_player)


func turn_on() -> void:
	if station < 0:
		station = Game.rng.randi() % STATIONS.size()
	_play()


func turn_off() -> void:
	_player.stop()


func next() -> void:
	station += 1
	if station >= STATIONS.size():
		station = -1
		_player.stop()
		Game.hud.radio_caption("Radio aff", 1.2)
		return
	_play()


func _play() -> void:
	if station < 0:
		return
	var s: Dictionary = STATIONS[station]
	if not _cache.has(station):
		_cache[station] = _make_tune(s)
	_player.stream = _cache[station]
	_player.play()
	Game.hud.radio_caption("%s  -  %s" % [s.name, s.dj], 2.5)
	_talk = 6.0


func _process(dt: float) -> void:
	var m = Game.player
	if m == null or m.car == null or station < 0 or not _player.playing:
		return
	_talk -= dt
	if _talk <= 0.0:
		_talk = Game.rng.randf_range(18.0, 30.0)
		var s: Dictionary = STATIONS[station]
		if Game.rng.randf() < 0.35:
			Game.hud.radio_caption(ADS[Game.rng.randi() % ADS.size()], 5.0)
		else:
			var lines: Array = PATTER[s.name]
			Game.hud.radio_caption("%s: %s" % [s.name, lines[Game.rng.randi() % lines.size()]], 5.5)


## Four bars of a wee tune: drums, a bass line round the chords, and a melody.
func _make_tune(s: Dictionary) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(s.seed)
	var bpm: float = s.bpm
	var minor: bool = s.minor
	var jig: bool = s.get("jig", false)
	var hard: bool = s.get("hard", false)
	var steps_per_beat := 3 if jig else 2
	var step_len := 60.0 / bpm / steps_per_beat
	var beats := 16
	var steps := beats * steps_per_beat
	var n := int(steps * step_len * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var scale := [0, 2, 3, 5, 7, 8, 10] if minor else [0, 2, 4, 5, 7, 9, 11]
	var chords := [0, 5, 3, 4] if minor else [0, 4, 5, 3]   # scale degrees per bar
	var root: int = s.root
	# Melody: a random walk on the scale, repeated wi' a wee change.
	var mel: Array = []
	var deg := 4
	for i in steps:
		if rng.randf() < 0.75:
			deg = clampi(deg + [-2, -1, -1, 1, 1, 2, 0][rng.randi() % 7], 0, 9)
			mel.append(deg)
		else:
			mel.append(-1)
	for i in steps:
		var t0 := int(i * step_len * RATE)
		var t1 := mini(n, int((i + 1) * step_len * RATE))
		var bar := i / (steps_per_beat * 4)
		var cd: int = chords[bar % 4]
		var bass_note: int = root - 24 + scale[cd % 7] + (7 if i % (steps_per_beat * 2) == steps_per_beat else 0)
		var bass_hz := 440.0 * pow(2.0, (bass_note - 69) / 12.0)
		var md: int = mel[i]
		var mel_hz := 0.0
		if md >= 0:
			mel_hz = 440.0 * pow(2.0, (root + scale[md % 7] + 12 * (md / 7) - 69) / 12.0)
		var beat_step := i % steps_per_beat == 0
		for k in range(t0, t1):
			var lt := float(k - t0) / RATE
			var env := exp(-lt * 9.0)
			var v := 0.0
			# Bass.
			var bp := fmod(lt * bass_hz, 1.0)
			v += (0.5 - bp) * 0.35 * minf(1.0, env * 3.0)
			# Melody.
			if mel_hz > 0.0:
				var ph := fmod(lt * mel_hz, 1.0)
				var w := 0.0
				match str(s.wave):
					"square":
						w = 0.5 if ph < 0.5 else -0.5
					"saw":
						w = ph - 0.5
					_:
						w = sin(ph * TAU) * 0.6 + (0.3 if ph < 0.25 else -0.1)
				v += w * 0.22 * (0.4 + 0.6 * env)
			# Drums: kick on the beat, a hat in between.
			if beat_step and (hard or i % (steps_per_beat * 2) == 0 or jig):
				v += sin(lt * TAU * (55.0 + 90.0 * exp(-lt * 30.0))) * exp(-lt * 14.0) * 0.6
			elif not beat_step:
				v += (rng.randf() - 0.5) * exp(-lt * 60.0) * 0.25
			buf[k] = v
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 26000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = n
	return wav
