class_name VoiceManager
extends Node
## Spoken dialogue using the phone's own text-to-speech (placeholder until real
## voice actors are recorded). Every character has their own voice: a different
## system voice where the phone has several, plus their own pitch and speed.
## Text messages ("TEXT – ...") are not spoken. Turn off in the pause menu.

## speaker -> [pitch (0-2), rate (1 = normal), voice slot]
const PROFILES := {
	"MICK": [0.82, 1.05, 0],
	"JIM": [0.95, 1.15, 3],
	"REPORTER": [1.2, 1.05, 4],
	"DA": [0.62, 0.92, 2],
	"MA": [1.18, 1.18, 3],
	"SHANNON": [1.45, 1.2, 1],
	"TAM": [0.55, 0.82, 2],
	"TAM MORAN": [0.55, 0.82, 2],
	"DEEK": [1.05, 1.28, 0],
	"KERR": [0.92, 0.88, 4],
	"STEVIE": [1.12, 1.32, 5],
	"MORAG": [0.98, 0.95, 3],
	"GORDY": [0.9, 1.15, 4],
	"TV LICENCE MAN": [1.25, 1.4, 5],
	"THOMAS": [1.1, 0.95, 4],
	"TRACK SAFE": [0.85, 1.15, 3],
	"STAG": [1.3, 1.35, 1],
	"BEST MAN": [1.0, 1.25, 5],
	"CAPTAIN": [0.75, 0.9, 2],
	"CABBIE": [0.7, 1.0, 2],
	"SATNAV": [1.15, 0.95, 1],
	"COURIER": [1.2, 1.3, 5],
	"AMY": [1.3, 1.0, 1],
	"999": [1.0, 1.05, 3],
	"BANK": [1.1, 1.0, 4],
}

var _voices: Array = []
var _ok := false


func _ready() -> void:
	Game.voice = self
	if not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		return
	var gb: Array = []
	var other: Array = []
	for v in DisplayServer.tts_get_voices():
		var lang: String = str(v.get("language", ""))
		if lang.begins_with("en_GB") or lang.begins_with("en-GB"):
			gb.append(v.id)
		elif lang.begins_with("en"):
			other.append(v.id)
	_voices = gb + other
	_ok = not _voices.is_empty()


func say(speaker: String, text: String) -> void:
	if not _ok or not bool(Game.settings.get("voices", true)):
		return
	var who := speaker.strip_edges().to_upper()
	if who.begins_with("TEXT"):
		return
	var prof: Array = PROFILES.get(who, [0.8 + float(hash(who) % 50) / 100.0, 1.05, hash(who) % 6])
	var voice_id: String = _voices[int(prof[2]) % _voices.size()]
	var line := Game.clean_text(text).replace("*", "").replace("♪", "")
	DisplayServer.tts_speak(line, voice_id, int(Game.settings.get("sfx_volume", 1.0) * 100.0), prof[0], prof[1], 0, false)


func stop() -> void:
	if _ok:
		DisplayServer.tts_stop()
