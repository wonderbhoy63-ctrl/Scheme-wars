class_name DayNight
extends Node3D
## Sun, moon, sky and fog driven by Game.time_of_day and the weather.
## Glasgow summer: sunrise about 04:40, sunset about 22:00, so evenings are long.

var sun: DirectionalLight3D
var env: Environment
var sky_mat: ShaderMaterial
var world_env: WorldEnvironment
var _wind := 0.0
var probe: ReflectionProbe
var _probe_timer := 0.0

const SUNRISE := 4.7
const SUNSET := 22.0


func _ready() -> void:
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.92
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_sky_affect = 0.6
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.15
	env.adjustment_contrast = 1.06
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1

	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 90.0
	sun.shadow_bias = 0.08
	sun.light_angular_distance = 0.5
	add_child(sun)
	# Reflection probe that follows the camera: wet streets and windows reflect the city (High only).
	probe = ReflectionProbe.new()
	probe.size = Vector3(220, 70, 220)
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.intensity = 0.85
	probe.max_distance = 300.0
	probe.box_projection = false
	probe.enable_shadows = false
	probe.mesh_lod_threshold = 4.0
	add_child(probe)
	Events.settings_changed.connect(_apply_quality)
	_apply_quality()


func _apply_quality() -> void:
	var q := int(Game.settings.graphics)
	sun.shadow_enabled = q > 0
	sun.directional_shadow_max_distance = 70.0 if q == 1 else 110.0
	env.glow_enabled = q > 0
	probe.visible = q >= 2


func _process(_delta: float) -> void:
	var t := Game.time_of_day
	var cloud := 0.5
	var fog_amount := 0.0
	var rain := 0.0
	if Game.weather:
		cloud = Game.weather.cloud
		fog_amount = Game.weather.fog
		rain = Game.weather.rain

	# Sun travels east to west across the southern sky.
	var day_len := SUNSET - SUNRISE
	var f := (t - SUNRISE) / day_len         # 0 at sunrise, 1 at sunset
	var elevation := sin(clampf(f, 0.0, 1.0) * PI) * deg_to_rad(52.0)
	var is_day := f > 0.0 and f < 1.0
	# Yaw of the light direction: 130 deg (from the north-east at dawn) through 0 (from the south at noon).
	var azimuth := lerpf(deg_to_rad(130.0), deg_to_rad(-130.0), clampf(f, 0.0, 1.0))
	if not is_day:
		# Moonlight from high in the south.
		elevation = deg_to_rad(35.0)
		azimuth = 0.0
	sun.rotation = Vector3(-maxf(elevation, deg_to_rad(4.0)), azimuth, 0.0)

	var night := Game.night_factor()
	var golden := 0.0
	if is_day:
		golden = clampf(1.0 - absf(f - 0.5) * 2.0, 0.0, 1.0)
		golden = 1.0 - smoothstep(0.0, 0.35, golden)  # strong near sunrise/sunset
	var sun_col := Color(1.0, 0.96, 0.9).lerp(Color(1.0, 0.62, 0.35), golden * 0.85)
	var overcast := clampf(cloud, 0.0, 1.0)
	var day_energy := lerpf(1.25, 0.45, overcast) * (1.0 - golden * 0.35)
	if is_day:
		sun.light_color = sun_col
		sun.light_energy = day_energy * (1.0 - night)
	else:
		sun.light_color = Color(0.55, 0.65, 0.9)
		sun.light_energy = 0.12
	sun.light_energy = maxf(sun.light_energy, 0.1 * night)
	# Under thick cloud the sun is a glow, not a point: no mirror glints in puddles.
	sun.light_specular = lerpf(1.0, 0.08, smoothstep(0.5, 0.95, overcast))

	# Sky: blue on fair days, grey when overcast, dusky orange at golden hour, deep blue at night.
	var top_day := Color(0.32, 0.5, 0.78).lerp(Color(0.5, 0.53, 0.57), overcast)
	var hor_day := Color(0.7, 0.78, 0.86).lerp(Color(0.62, 0.64, 0.66), overcast)
	var hor_gold := Color(0.95, 0.6, 0.38).lerp(Color(0.7, 0.55, 0.5), overcast)
	var top := top_day.lerp(Color(0.25, 0.3, 0.5), golden * 0.5)
	var hor := hor_day.lerp(hor_gold, golden * 0.8)
	var top_night := Color(0.02, 0.03, 0.07)
	var hor_night := Color(0.12, 0.1, 0.12).lerp(Color(0.2, 0.14, 0.1), 0.5)  # sodium glow over the city
	# Dusk and dawn: the purple-and-orange Glasgow sky (strongest round sunset,
	# lingering into the long summer twilight).
	var dusk := maxf(1.0 - absf(t - (SUNSET + 0.2)) / 1.7, 1.0 - absf(t - SUNRISE) / 1.2)
	dusk = clampf(dusk, 0.0, 1.0) * (1.0 - overcast * 0.45) * (1.0 - rain * 0.6)
	top = top.lerp(Color(0.3, 0.19, 0.46), dusk * 0.85)
	hor = hor.lerp(Color(1.0, 0.47, 0.24), dusk * 0.9)
	var top_final := top.lerp(top_night, night * (1.0 - dusk * 0.6))
	var hor_final := hor.lerp(hor_night, night * (1.0 - dusk * 0.7))
	sky_mat.set_shader_parameter("top_color", top_final)
	sky_mat.set_shader_parameter("horizon_color", hor_final)
	sky_mat.set_shader_parameter("ground_color", Color(0.12, 0.12, 0.12).lerp(Color(0.02, 0.02, 0.03), night))
	sky_mat.set_shader_parameter("cloud_cover", clampf(0.25 + overcast * 0.75, 0.0, 1.0))
	var lit := Color(0.95, 0.94, 0.92).lerp(Color(1.0, 0.7, 0.5), golden * 0.7).lerp(Color(0.12, 0.11, 0.13), night)
	var shade := Color(0.45, 0.47, 0.52).lerp(Color(0.4, 0.3, 0.35), golden * 0.5).lerp(Color(0.05, 0.05, 0.07), night)
	lit = lit.lerp(Color(1.0, 0.52, 0.42), dusk * 0.85)
	shade = shade.lerp(Color(0.33, 0.2, 0.4), dusk * 0.75)
	sky_mat.set_shader_parameter("cloud_lit", lit.darkened(rain * 0.35))
	sky_mat.set_shader_parameter("cloud_shade", shade.darkened(rain * 0.3))
	if is_day or dusk > 0.0:
		sun.light_color = sun.light_color.lerp(Color(1.0, 0.55, 0.4), dusk * 0.6)
	env.ambient_light_color = Color(0.85, 0.85, 0.9).lerp(Color(0.75, 0.6, 0.85), dusk * 0.7)
	sky_mat.set_shader_parameter("night", night)
	sky_mat.set_shader_parameter("energy", lerpf(0.9, 0.5, night))
	_wind += _delta
	_probe_timer -= _delta
	var cam := get_viewport().get_camera_3d()
	if probe.visible and cam and _probe_timer <= 0.0:
		# Re-render when the camera has moved on, or every 20 s for the changing light.
		var cp := cam.global_position
		if probe.global_position.distance_to(cp) > 40.0 or _probe_timer < -20.0:
			probe.global_position = Vector3(snappedf(cp.x, 10.0), 20.0, snappedf(cp.z, 10.0))
			_probe_timer = 2.0
	sky_mat.set_shader_parameter("wind_time", _wind)

	env.ambient_light_energy = lerpf(0.55, 0.3, night)
	var fog_col := hor_final.lerp(top_final, 0.35 + dusk * 0.2).lerp(Color(0.6, 0.62, 0.64), overcast * 0.5)
	env.fog_light_color = fog_col
	var base_density := lerpf(0.0012, 0.0024, overcast) + rain * 0.003
	env.fog_density = base_density + fog_amount * 0.014
	env.fog_light_energy = lerpf(1.0, 0.25, night)
