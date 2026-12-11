class_name Radio
extends Node
## The car radio. Three made-up stations whose music is composed in code at
## runtime (nothing to license), each with its own DJ patter. RADIO button (or
## D-pad right / N key) in a vehicle flicks through stations, then off.
##
## Tracks are built on a worker thread the first time a station is tuned, so
## the game never stalls. To use real songs later, put AudioStreams in
## `songs[station]` and they play instead of the generated loop.

const RATE := 22050
const STATIONS := [
	{
		"name": "Clyde FM", "tag": "Glasgow's hits, mostly",
		"dj": [
			"Ye're listenin' tae Clyde FM: the only station that's sober before noon.",
			"Traffic news: the M8's a car park. Again. Back tae the music.",
			"Weather: it's raining. That's it. That's the forecast.",
			"Phone-in later: is a roll an' square sausage a breakfast or a lifestyle?",
		],
	},
	{
		"name": "Radio Gallus", "tag": "Ceilidh bangers an' folk wi' nae shame",
		"dj": [
			"Radio Gallus. Here's wan for the ceilidh crowd. Strip the Willow, ya dancer!",
			"Dedication goes oot tae Senga in Drumchapel. She knows whit she did.",
			"If ye're no' birlin' in yer motor the noo, whit are ye even daein'?",
		],
	},
	{
		"name": "Necropolis FM", "tag": "Darkwave fae a crypt near the Cathedral",
		"dj": [
			"Necropolis FM. It's dark, it's wet, it's Glasgow. Perfect.",
			"Next up: a song aboot feelin' nothing. Ye'll love it.",
			"Shoutout tae aw the goths at the Cathouse. Ye look miserable. Lovely.",
		],
	},
]

var station := -1          # -1 = off
var songs := {}            # station index -> AudioStream (generated or real)
var _pending := {}         # station index -> WorkerThreadPool task id
var _results := {}         # station index -> PackedFloat32Array (from the worker)
var _mutex := Mutex.new()
var _player: AudioStreamPlayer
var _in_vehicle := false
var _last_station := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	Game.radio = self
	_rng.randomize()
	_last_station = _rng.randi() % STATIONS.size()
	_player = AudioStreamPlayer.new()
	_player.volume_db = -9.0
	add_child(_player)
	Events.player_entered_vehicle.connect(_on_enter)
	Events.player_exited_vehicle.connect(_on_exit)
	Events.settings_changed.connect(_apply_volume)
	_apply_volume()


func _apply_volume() -> void:
	var v: float = float(Game.settings.get("music_volume", 0.8))
	_player.volume_db = -9.0 + linear_to_db(maxf(v, 0.001))


func _on_enter(v: Node) -> void:
	_in_vehicle = true
	# Trains and planes have no radio worth the name; the rest get the last station.
	var k: String = (v as Vehicle).kind() if v is Vehicle else "road"
	if k == "road" or k == "boat":
		tune(_last_station, false)


func _on_exit(_v: Node) -> void:
	_in_vehicle = false
	_player.stop()
	station = -1


## Next station, and after the last one, off.
func cycle() -> void:
	if not _in_vehicle:
		return
	var next := station + 1
	if next >= STATIONS.size():
		station = -1
		_player.stop()
		Events.notify.emit("Radio aff. Peace at last.", 1.5)
		return
	tune(next, true)


func tune(i: int, announce: bool) -> void:
	station = i
	_last_station = i
	var st: Dictionary = STATIONS[i]
	Events.notify.emit("RADIO: %s  -  %s" % [st.name, st.tag], 2.5)
	if Game.audio:
		Game.audio.play("click", -6.0)
	if songs.has(i):
		_start(i)
	else:
		_build(i)
	if announce or _rng.randf() < 0.5:
		var lines: Array = st.dj
		Game.hud.say("DJ", str(lines[_rng.randi() % lines.size()]), 3.5)


func _start(i: int) -> void:
	if station != i or not _in_vehicle:
		return
	_player.stream = songs[i]
	# Drop in partway through, like real radio.
	var length: float = (songs[i] as AudioStream).get_length()
	_player.play(_rng.randf() * maxf(0.0, length - 1.0))


func _build(i: int) -> void:
	if _pending.has(i):
		return
	var seed := 1000 + i * 77 + _rng.randi() % 5
	_pending[i] = WorkerThreadPool.add_task(_compose_task.bind(i, seed), false, "radio")


func _compose_task(i: int, seed: int) -> void:
	var data := RadioComposer.compose(i, seed, RATE)
	_mutex.lock()
	_results[i] = data
	_mutex.unlock()


func _process(_dt: float) -> void:
	if _pending.is_empty():
		return
	_mutex.lock()
	var ready: Array = _results.keys()
	_mutex.unlock()
	for i in ready:
		WorkerThreadPool.wait_for_task_completion(_pending[i])
		_pending.erase(i)
		_mutex.lock()
		var data: PackedFloat32Array = _results[i]
		_results.erase(i)
		_mutex.unlock()
		songs[i] = _wav(data)
		_start(i)


func _wav(data: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for k in data.size():
		bytes.encode_s16(k * 2, int(clampf(data[k], -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = data.size()
	return w
