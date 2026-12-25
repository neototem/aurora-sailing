extends Node3D
## Two banks of bow emitters feed a time-indexed texture. The shader launches
## spray in world space from a historical contact, even during a turn or tack.
## A separate rain volume is anchored to the world and follows the camera.

const SPRAY_SHADER := preload("res://shaders/spray.gdshader")
const RAIN_SHADER := preload("res://shaders/spray_rain.gdshader")
const STATIONS := [Vector2(0.29, -10.50), Vector2(0.49, -10.05),
	Vector2(0.74, -9.40), Vector2(1.00, -8.68), Vector2(1.35, -7.67),
	Vector2(1.78, -6.30)]
const COUNT := 12
const COLUMNS := COUNT + 2
const STEP := 0.04
const ROWS := 40
const ROW_FLOATS := COLUMNS * 4
const SPRAY_BUDGET := 10240
const RAIN_BUDGET := 15500

var _previous := PackedFloat32Array()
var _history := PackedFloat32Array()
var _heights := PackedFloat32Array()
var _incidence := PackedFloat32Array()
var _bow_wave := PackedFloat32Array()
var _history_tex: ImageTexture
var _since_sample := 0.0
var _last_clock := -1.0
var _last_pivot := Vector3.ZERO
var _mist := ShaderMaterial.new()
var _rain := ShaderMaterial.new()
var _spray_geom: MultiMeshInstance3D
var _rain_geom: MultiMeshInstance3D
var _wind_integral := Vector3.ZERO
# Domain translation is not wind advection; each rain seed has different drag.
var _domain_offset := Vector3.ZERO
var _key_light: DirectionalLight3D

func _cloud(label: String, count: int, mat: ShaderMaterial, seed_value: int) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var quad := QuadMesh.new()
	quad.material = mat
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_custom_data = true
	instances.mesh = quad
	instances.instance_count = count
	var data := PackedFloat32Array()
	data.resize(count * 16)
	for i in count:
		var k := i * 16
		data[k] = 1.0
		data[k + 5] = 1.0
		data[k + 10] = 1.0
		for j in 4:
			data[k + 12 + j] = rng.randf()
	instances.buffer = data
	var item := MultiMeshInstance3D.new()
	item.name = label
	item.multimesh = instances
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	item.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	item.layers = 2
	item.custom_aabb = AABB(Vector3(-40, -30, -40), Vector3(80, 60, 80))
	add_child(item)
	return item

func _ready() -> void:
	_history.resize(ROWS * ROW_FLOATS)
	_previous.resize(ROW_FLOATS)
	_heights.resize(COUNT)
	_incidence.resize(COUNT)
	# The hull pressure field in water.gdshader is absent from the ocean sampler.
	# At these six fixed distances only its speed multiplier varies over time.
	for station: Vector2 in STATIONS:
		var aft := 10.93 + station.y
		var edge := station.x - (0.318 * aft + 0.33)
		var pressure := 0.39 * exp(-edge * edge * 0.771) * smoothstep(-0.21, 1.36, aft)
		var k := station.x - aft * 0.33
		var arm := exp(-0.127 * k * k) * smoothstep(0.5, 9.0, aft)
		_bow_wave.append(pressure + arm * (0.16 * cos(k * 2.3) - 0.061 * cos(aft * 0.87 + k * 1.42)))
	_history_tex = ImageTexture.create_from_image(_contact_image())
	_mist.shader = SPRAY_SHADER
	_mist.set_shader_parameter("source_history", _history_tex)
	var noise := FastNoiseLite.new()
	noise.seed = 63291
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.052
	noise.fractal_octaves = 5
	noise.fractal_gain = 0.56
	var breakup := noise.get_seamless_image(128, 128, false, false, 0.15)
	breakup.generate_mipmaps()
	_mist.set_shader_parameter("turbulence", ImageTexture.create_from_image(breakup))
	_rain.shader = RAIN_SHADER
	_spray_geom = _cloud("Bow spray", SPRAY_BUDGET, _mist, 956563)
	_rain_geom = _cloud("Wind driven rain", RAIN_BUDGET, _rain, 84213)
	_rain_geom.visible = false
	# main.gd creates Atmosphere before Weather. Falling back keeps this node
	# usable on its own in previews and headless tests.
	_key_light = get_node_or_null("../Atmosphere/Sun") as DirectionalLight3D

func _update_render_state(camera: Camera3D, pivot: Vector3, storm: float) -> void:
	# Random seeds are independent of instance index, so a stable prefix is an
	# unbiased sample. Fade its last 64 indices instead of popping whole bands.
	var screen_scale := clampf(get_viewport().scaling_3d_scale, 0.4, 1.0)
	var quality := screen_scale * screen_scale
	var far_mix := smoothstep(38.0, 116.0, camera.global_position.distance_to(pivot))
	var spray_count := float(SPRAY_BUDGET) * quality * lerpf(1.0, 0.28, far_mix)
	var rain_count := float(RAIN_BUDGET) * quality * smoothstep(0.16, 0.95, storm)
	_spray_geom.multimesh.visible_instance_count = ceili(spray_count)
	_mist.set_shader_parameter("budget", spray_count)
	_mist.set_shader_parameter("coverage", minf(1.8, sqrt(float(SPRAY_BUDGET) / maxf(1.0, spray_count))))
	_rain_geom.visible = rain_count >= 1.0
	_rain_geom.multimesh.visible_instance_count = ceili(rain_count)
	_rain.set_shader_parameter("budget", rain_count)
	_rain_geom.global_position = camera.global_position
	if is_instance_valid(_key_light):
		var sun := _key_light.global_basis.z.normalized()
		var c := _key_light.light_color.srgb_to_linear()
		var tint := Vector3(c.r, c.g, c.b) * clampf(_key_light.light_energy / 3.3, 0.0, 1.25)
		for mat: ShaderMaterial in [_mist, _rain]:
			mat.set_shader_parameter("to_sun", sun)
			mat.set_shader_parameter("key_tint", tint)

func _contact_image() -> Image:
	return Image.create_from_data(COLUMNS, ROWS, false, Image.FORMAT_RGBAF, _history.to_byte_array())

func _write(target: PackedFloat32Array, column: int, p: Vector3, value: float) -> void:
	var at := column * 4
	target[at] = p.x
	target[at + 1] = p.y
	target[at + 2] = p.z
	target[at + 3] = value

func _store(data: PackedFloat32Array, dt: float, reset: bool, velocity: Vector3) -> void:
	if reset:
		_since_sample = 0.0
		for y in range(1, ROWS):
			var sec := float(y - 1) * STEP
			for x in ROW_FLOATS:
				var value := data[x]
				if x < COUNT * 4:
					if x % 4 == 0:
						value -= sec * velocity.x
					elif x % 4 == 2:
						value -= sec * velocity.z
				_history[y * ROW_FLOATS + x] = value
	else:
		_since_sample += dt
		# Keep fixed spacing when the GPU frame rate changes. Row zero holds
		# the live sample; later rows are always STEP seconds apart.
		var n := mini(floori(_since_sample / STEP), ROWS - 1)
		if n > 0:
			_since_sample -= STEP * n
			for i in range(_history.size() - 1, ROW_FLOATS * (n + 1) - 1, -1):
				_history[i] = _history[i - ROW_FLOATS * n]
			for j in range(1, n + 1):
				var frac := clampf(1.0 - (_since_sample + (j - 1) * STEP) / maxf(dt, 0.00001), 0.0, 1.0)
				for x in ROW_FLOATS:
					_history[j * ROW_FLOATS + x] = lerpf(_previous[x], data[x], frac)
	for x in ROW_FLOATS:
		_history[x] = data[x]
	_previous = data
	_history_tex.update(_contact_image())

func update_spray(dt: float, t: float, ship: Node3D, speed: float, storm: float, wind: Vector3, camera: Camera3D, surface: Callable) -> void:
	# Advance with the simulation clock, including on high refresh displays.
	if t == _last_clock:
		_update_render_state(camera, _last_pivot, storm)
		return
	var step := t - _last_clock
	var hull := ship.global_transform
	var facing := -hull.basis.z
	facing.y = 0
	facing = facing.normalized()
	var pivot := hull.origin + facing * 8.5
	var reset := _last_clock < 0.0 or step < 0.0 or step > 0.5 or pivot.distance_squared_to(_last_pivot) > 144.0
	if reset:
		step = maxf(0.0001, dt)
		_incidence.fill(0.0)
	var buildup := clampf(0.195 * speed, 0.0, 1.55)
	var state := PackedFloat32Array()
	state.resize(ROW_FLOATS)
	for i in COUNT:
		var station: Vector2 = STATIONS[i % 6]
		var position_water := hull * Vector3(station.x * (-1.0 if i < 6 else 1.0), 0, station.y)
		var height: float = surface.call(position_water.x, position_water.z)
		var depth := height - position_water.y
		var closing := 0.0 if reset else clampf((depth - _heights[i]) / step, -5.0, 7.0)
		_heights[i] = depth
		var rate := 26.0 if closing > _incidence[i] else 6.0
		_incidence[i] = lerpf(_incidence[i], closing, 1.0 - exp(-step * rate))
		var slam := maxf(0.0, _incidence[i])
		var wet := smoothstep(-0.84 - 0.36 * station.x, -0.12, depth)
		var pressure := clampf(0.083 * speed + 0.168 * slam + 0.084 * depth, 0.0, 1.45)
		var energy := pressure * wet * (1.08 - 0.19 * station.x)
		position_water.y = height + 0.04 + _bow_wave[i % 6] * buildup
		_write(state, i, position_water, energy)
	_write(state, 12, facing, speed)
	_write(state, 13, wind, storm)
	_store(state, step, reset, facing * speed)
	_last_pivot = pivot
	_last_clock = t
	_spray_geom.global_position = pivot
	_mist.set_shader_parameter("clock", t)
	_mist.set_shader_parameter("recent", _since_sample)
	_update_render_state(camera, pivot, storm)
	_wind_integral += wind * step * 0.50
	if _rain_geom.visible:
		_rain.set_shader_parameter("drift", _wind_integral)
		_rain.set_shader_parameter("clock", t)
		_rain.set_shader_parameter("wind", wind)
		_rain.set_shader_parameter("storm", storm)

# Translate positions, not direction/velocity rows. Keep the time history intact
# and let each rain seed shift by exactly the world rebase, independent of drag.
func translate_domain(shift:Vector2) -> void:
	var base:=Vector3(shift.x,0.,shift.y)
	_domain_offset-=base
	_rain.set_shader_parameter("domain_offset",_domain_offset)
	if _last_clock<0.0:
		return
	_last_pivot-=base
	_spray_geom.global_position-=base
	for i in COUNT:
		_previous[i*4]-=shift.x
		_previous[i*4+2]-=shift.y
		for j in ROWS:
			var k:=j*ROW_FLOATS+i*4
			_history[k]-=shift.x
			_history[k+2]-=shift.y
	_history_tex.update(_contact_image())

func set_night(dark:bool) -> void:
	_mist.set_shader_parameter("night",float(dark))
	_rain.set_shader_parameter("night",float(dark))
