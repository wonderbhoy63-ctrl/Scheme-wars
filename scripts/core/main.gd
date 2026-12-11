extends Node3D
## Entry point: shows the loading screen, builds Glasgow, then the player,
## camera, vehicles and on-screen controls, and starts the opening scene.

var city: CityBuilder
var spawner: VehicleSpawner


func _ready() -> void:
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

	city = CityBuilder.new()
	city.name = "City"
	add_child(city)
	city.build()
	Game.city = city

	spawner = VehicleSpawner.new()
	spawner.name = "Vehicles"
	spawner.city = city
	add_child(spawner)

	var player := Player.new()
	player.name = "Davie"
	add_child(player)
	player.global_position = CityData.PLACES.player_spawn
	player.model.rotation.y = -PI * 0.5   # facing the street

	# Davie's own car, a tired old hatchback parked outside the close.
	var car := spawner.spawn("hatchback", CityData.PLACES.davies_car, 0.0, Color(0.42, 0.5, 0.36))
	car.is_player_owned = true

	var rig := CameraRig.new()
	rig.name = "CameraRig"
	add_child(rig)
	rig.global_position = player.global_position + Vector3(0, 1.6, 0)
	rig.snap_behind(-PI * 0.5)

	var touch_layer := CanvasLayer.new()
	touch_layer.layer = 4
	add_child(touch_layer)
	touch_layer.add_child(TouchControls.new())

	await get_tree().process_frame
	hud.hide_loading()
	_opening_scene(hud)


func _opening_scene(hud: HUD) -> void:
	await get_tree().create_timer(1.2).timeout
	Events.district_changed.emit("Dalmuir & Clydebank")
	hud.say("DAVIE", "Dalmuir. Same auld street, same auld rain.")
	hud.say("DAVIE", "Shannon's at her pal's, Ma's on a double shift. Just me an' the motor, then.")
	hud.say("DAVIE", "Sixty grand. Da owed the Morans sixty grand, an' now it's mine. Brilliant.", 4.0)
	hud.say("TEXT FROM: TAM MORAN", "Tomorrow. Nine sharp. Don't make me come lookin for ye, son.", 4.5)
	await get_tree().create_timer(15.0).timeout
	Events.objective_changed.emit("Free roam: explore Glasgow. Missions arrive in the next update.")
