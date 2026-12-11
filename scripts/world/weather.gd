class_name Weather
extends Node3D
## Scottish weather: clear, overcast, rain and fog, blending smoothly between states.
## Other systems read the blended values: cloud, rain, fog (0-1) and wetness,
## which rises while it rains and dries off slowly afterwards.

const STATES := {
	"clear": {"cloud": 0.15, "rain": 0.0, "fog": 0.0},
	"overcast": {"cloud": 0.85, "rain": 0.0, "fog": 0.0},
	"rain": {"cloud": 1.0, "rain": 1.0, "fog": 0.1},
	"fog": {"cloud": 0.9, "rain": 0.0, "fog": 1.0},
}
## Chance of each state when the weather changes. Glasgow is not a sunny place.
const ODDS := {"clear": 0.2, "overcast": 0.35, "rain": 0.32, "fog": 0.13}

var state := "overcast"
var cloud := 0.85
var rain := 0.0
var fog := 0.0
var wetness := 0.0

var _next_change := 0.0
var _particles: GPUParticles3D
var _rain_mat: ParticleProcessMaterial
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_make_rain()
	_next_change = _rng.randf_range(120.0, 300.0)
	Events.settings_changed.connect(_apply_quality)
	_apply_quality()


func set_state(new_state: String, instant := false) -> void:
	if not STATES.has(new_state):
		return
	state = new_state
	if instant:
		cloud = STATES[state].cloud
		rain = STATES[state].rain
		fog = STATES[state].fog
	Events.weather_changed.emit(state)


func cycle() -> void:
	var names := STATES.keys()
	set_state(names[(names.find(state) + 1) % names.size()])


func _process(delta: float) -> void:
	_next_change -= delta
	if _next_change <= 0.0:
		_next_change = _rng.randf_range(180.0, 420.0)
		set_state(_pick())
	var target: Dictionary = STATES[state]
	var k := clampf(delta * 0.08, 0.0, 1.0)
	cloud = lerpf(cloud, target.cloud, k)
	rain = lerpf(rain, target.rain, k)
	fog = lerpf(fog, target.fog, k)
	if rain > 0.2:
		wetness = minf(1.0, wetness + delta * 0.05 * rain)
	else:
		wetness = maxf(0.0, wetness - delta * 0.006)

	var cam := get_viewport().get_camera_3d()
	if cam:
		_particles.global_position = cam.global_position + Vector3(0, 10, 0) - cam.global_basis.z * 8.0
	_particles.emitting = rain > 0.05
	_particles.amount_ratio = clampf(rain, 0.0, 1.0)


func _pick() -> String:
	var r := _rng.randf()
	var acc := 0.0
	for s in ODDS.keys():
		acc += ODDS[s]
		if r <= acc:
			return s
	return "overcast"


func _make_rain() -> void:
	_particles = GPUParticles3D.new()
	_particles.amount = 2500
	_particles.lifetime = 0.9
	_particles.preprocess = 0.9
	_particles.visibility_aabb = AABB(Vector3(-25, -20, -25), Vector3(50, 30, 50))
	_particles.local_coords = false
	_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain_mat = ParticleProcessMaterial.new()
	_rain_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_rain_mat.emission_box_extents = Vector3(22, 1, 22)
	_rain_mat.direction = Vector3(0.12, -1, 0.05)
	_rain_mat.spread = 3.0
	_rain_mat.initial_velocity_min = 22.0
	_rain_mat.initial_velocity_max = 26.0
	_rain_mat.gravity = Vector3(0, -9.8, 0)
	_rain_mat.particle_flag_align_y = true
	_particles.process_material = _rain_mat
	var streak := QuadMesh.new()
	streak.size = Vector2(0.018, 0.55)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.75, 0.8, 0.88, 0.2)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	streak.material = m
	_particles.draw_pass_1 = streak
	add_child(_particles)


func _apply_quality() -> void:
	match int(Game.settings.graphics):
		0:
			_particles.amount = 900
		1:
			_particles.amount = 1800
		_:
			_particles.amount = 3000
