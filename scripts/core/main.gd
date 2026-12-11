extends Node3D
## Entry point: shows the loading screen, builds Glasgow, then the player,
## camera, vehicles and on-screen controls, and starts the opening scene.

var city: CityStreamer
var spawner: VehicleSpawner


func _ready() -> void:
	var audio := AudioManager.new()
	audio.name = "Audio"
	add_child(audio)
	var hud := HUD.new()
	add_child(hud)
	# Let the loading screen draw before the heavy work starts.
	await get_tree().process_frame
	await get_tree().process_frame

	var weather := Weather.new()
	weather.name = "Weather"
	add_child(weather)
	Game.weather = weather
	weather.set_state("overcast", true)

	var day_night := DayNight.new()
	day_night.name = "DayNight"
	add_child(day_night)
	Game.day_night = day_night

	city = CityStreamer.new()
	city.name = "City"
	add_child(city)
	city.build()
	Game.city = city

	# Start on the quay at Clydebank, next to the Titan crane.
	var titan: Vector3 = city.landmark("titan_crane")
	# A wide-open bit of quay, so the cutscene cameras have room.
	var spawn_pos: Vector3 = city.find_open_spot(titan + Vector3(-10, 0, -30), 6.0, 120.0)

	spawner = VehicleSpawner.new()
	spawner.name = "Vehicles"
	spawner.city = city
	add_child(spawner)

	var player := Player.new()
	player.name = "Mick"
	add_child(player)
	player.global_position = spawn_pos + Vector3(0, 0.3, 0)
	var to_crane := (titan - spawn_pos).normalized()
	var face_yaw := atan2(-to_crane.x, -to_crane.z)
	player.model.rotation.y = face_yaw

	# Mick's own car, a tired old hatchback, parked up beside him.
	var car_pos: Vector3 = city.find_open_spot(spawn_pos + Vector3(5, 0, 3), 2.6, 60.0)
	var car := spawner.spawn("hatchback", car_pos + Vector3(0, 0.3, 0), face_yaw + PI * 0.5, Color(0.42, 0.5, 0.36))
	car.is_player_owned = true
	hud.minimap.blips.append({"pos": spawn_pos, "color": Color(0.3, 0.9, 0.4), "label": "H"})

	var rig := CameraRig.new()
	rig.name = "CameraRig"
	add_child(rig)
	rig.global_position = player.global_position + Vector3(0, 1.6, 0)
	rig.snap_behind(face_yaw)

	var touch_layer := CanvasLayer.new()
	touch_layer.layer = 4
	add_child(touch_layer)
	touch_layer.add_child(TouchControls.new())

	await get_tree().process_frame
	hud.hide_loading()
	_opening_scene(hud)


## Prologue "The Titan" (storyboard in docs/STORY.md).
func _opening_scene(hud: HUD) -> void:
	await get_tree().create_timer(0.8).timeout
	var titan: Vector3 = city.landmark("titan_crane")
	var mick: Vector3 = Game.player.global_position
	var d := Vector3(titan.x - mick.x, 0, titan.z - mick.z).normalized()
	var side := d.cross(Vector3.UP)
	var up := Vector3.UP
	var shots := [
		{"from": mick - d * 34 + side * 22 + up * 3, "to": mick - d * 18 + side * 12 + up * 4,
		 "look": titan + up * 34, "dur": 5.0, "caption": "CLYDEBANK"},
		{"from": titan + up * 52 - d * 4, "to": titan + up * 40 - d * 22, "look": mick + up * 1.5, "dur": 5.0,
		 "lines": [["MICK", "The Titan. My granda built ships under that. Now it's a tourist thing wi' a gift shop."]]},
		{"from": mick - d * 1.3 + side * 0.55 + up * 1.85, "to": mick - d * 1.1 + side * 0.5 + up * 1.8,
		 "look": mick + d * 3 + up * 1.2, "dur": 4.0, "fov": 50.0,
		 "lines": [["TEXT – STEVIE", "CLOVERS 3 – 0 SEVCO. GET IT RIGHT UP THEM"], ["MICK", "Three-nil. *Three-nil.* Ya dancer."]]},
		{"from": mick + d * 1.7 + side * 0.3 + up * 1.7, "to": mick + d * 1.5 + side * 0.2 + up * 1.7,
		 "look": mick + up * 1.62, "dur": 4.5, "fov": 45.0,
		 "lines": [["TEXT – TAM MORAN", "Tomorrow. Nine sharp. Bring yer da's manners."], ["MICK", "...Aw, for fuck's sake."]]},
		{"from": mick - d * 9 + side * -2 + up * 2.6, "to": mick - d * 6 + up * 2.1, "look": titan + up * 26, "dur": 4.0,
		 "lines": [["MICK", "Eleven minutes. That's how long the good days last roond here."]]},
	]
	await Cutscene.play(self, shots)
	Events.district_changed.emit("Clydebank")
	hud.say("MICK", "Right. The motor's there. Let's see whit the city's got.", 4.0)
	Events.objective_changed.emit("Free roam: real Glasgow, Clydebank to Parkhead. Missions arrive in the next update.")
