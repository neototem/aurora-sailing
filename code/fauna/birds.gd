extends Node3D
## A solitary wandering albatross. One launch per encounter and one world-space
## crossing astern. Flight thereafter follows the wind, independently of the eye.

signal surface_event(where: Vector3, velocity: Vector3, size: float, kind: String)

const DETAIL := preload("res://art/fauna/bird_albatross.res")
const DISTANT := preload("res://art/fauna/bird_albatross_far.res")
const PLUMAGE := preload("res://shaders/fauna/bird_albatross.gdshader")
const TICK := 1.0 / 60.0
const G := 9.81
const CRANE_BEARING := .913
const WING_REACH := 1.61

var _water
var _model: MeshInstance3D
var _yaw_rate := .0
var _random := RandomNumberGenerator.new()
var _requested := false
var _pending := false
var _airborne := false
var _called := false
var _age := .0
var _remainder := .0
var _departure := .0
var _coverage := .0
var _phase := .0
var _offset := .0
var _frequency := .0
var _cross_time := .0
var _crossing := Vector2.ZERO
var _pass_axis := Vector2.ZERO
var _pass_depth := .0
var _tack := 1.
var _xy := Vector2.ZERO
var _height := .0
var _heading := .0
var _bank := .0
var _pitch := .0
var _evasion := .0
var _climb := .0
var _airspeed := .0
var _air := Vector2.ZERO
var _ground := Vector2.ZERO
var _sea := .0
var _ridge := .0
var _sound_in := .0
var _flap_time := .0
var _flap_hz := .0
var _flap_phase := .0
var _flap := .0
var _glide_time := .0
var _look_time := .0
var _look_dir := .0
var _neck := .0
var _wing := Vector4.ZERO
var _trim := Vector4.ZERO
var _gaze := Vector4.ZERO
var _prev_wing := Vector4.ZERO
var _prev_trim := Vector4.ZERO
var _prev_gaze := Vector4.ZERO
var _prev_position := Vector3.ZERO
var _prev_rotation := Vector3.ZERO


func setup(water) -> void:
	_water = water
	if _model != null:
		return
	_model = MeshInstance3D.new()
	_model.name = "DiomedeaExulans"
	_model.layers = 1
	_model.mesh = DISTANT
	var material := ShaderMaterial.new()
	material.shader = PLUMAGE
	_model.material_override = material
	# Include the full power stroke, tail fan and swept tips in GPU culling.
	_model.custom_aabb = AABB(Vector3(-1.78, -1.66, -.82), Vector3(3.56, 3.32, 1.87))
	_model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_model.visible = false
	add_child(_model)


func set_encounter(active: bool, seed_value: int) -> void:
	if active == _requested:
		return
	_requested = active
	_pending = active
	if active:
		_random.seed = seed_value
		# Cancelling a departure does not teleport a visible individual.
		if _airborne:
			_pending = false
			_departure = 0.


func translate_domain(shift: Vector2) -> void:
	if not _airborne:
		return
	var delta := Vector3(shift.x, 0., shift.y)
	_xy -= shift
	_crossing -= shift
	_prev_position -= delta
	_model.position -= delta


func target() -> Vector3:
	if _airborne and _model.visible and _coverage > .15:
		return _model.global_position
	return Vector3.INF


func step(dt: float, nav, cam: Camera3D, _night: float, quality: int) -> void:
	if _pending and dt > 0.:
		_launch(nav)
	if not _airborne:
		return
	_yaw_rate = float(nav.yaw_rate) if "yaw_rate" in nav else .0
	_remainder += clampf(dt, .0, .25)
	while _remainder >= TICK:
		_remember()
		_advance(nav)
		_remainder -= TICK
	var t := _remainder / TICK
	_model.position = _prev_position.lerp(Vector3(_xy.x, _height, _xy.y), t)
	_model.rotation = Vector3(lerpf(_prev_rotation.x, _pitch, t),
			lerp_angle(_prev_rotation.y, -_heading, t), lerpf(_prev_rotation.z, _bank, t))
	var distance := cam.global_position.distance_to(_model.global_position)
	var range_limit := 235. + 11. * quality
	var far_fade := 1. - smoothstep(range_limit - 54., range_limit, distance)
	var scatter := 1. - smoothstep(2.7, 6.5, _departure)
	_coverage = smoothstep(.0, 1.4, _age) * far_fade * scatter
	_model.visible = _coverage > .0
	# A bird which has vanished beyond the usable range cannot keep the
	# encounter alive indefinitely, or come back on a repeating loop.
	if _departure >= 6.5 or (_age > _cross_time + 6. and distance > range_limit + 8.):
		_model.visible = false
		_airborne = false
		return
	if not _model.visible:
		return
	var detail_range := 26. + 11. * quality + (7. if _model.mesh == DETAIL else .0)
	var mesh := DETAIL if distance < detail_range else DISTANT
	if _model.mesh != mesh:
		_model.mesh = mesh
	_model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if mesh == DETAIL and quality > 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_model.set_instance_shader_parameter(&"coverage", _coverage)
	_model.set_instance_shader_parameter(&"wing", _prev_wing.lerp(_wing, t))
	_model.set_instance_shader_parameter(&"trim", _prev_trim.lerp(_trim, t))
	_model.set_instance_shader_parameter(&"gaze", _prev_gaze.lerp(_gaze, t))
	if not _called and dt > 0. and distance < 33. and _age > _sound_in and _requested:
		_called = true
		surface_event.emit(_model.global_position, Vector3(_ground.x, _climb, _ground.y), 1., "bird")


func _remember() -> void:
	_prev_position = Vector3(_xy.x, _height, _xy.y)
	_prev_rotation = Vector3(_pitch, -_heading, _bank)
	_prev_wing = _wing
	_prev_trim = _trim
	_prev_gaze = _gaze


func _flow(nav) -> Vector2:
	# The shear layer over a crest is lower than the free stream. Recover
	# kinetic energy by climbing against the wind and descending with it.
	var wind: Vector3 = nav.air_velocity()
	var clearance := maxf(.35, _height - _sea)
	var shear := .314 + .706 * (1. - exp(-clearance / 5.2))
	return Vector2(wind.x, wind.z) * shear


func _launch(nav) -> void:
	_airborne = true
	_pending = false
	_age = .0
	_remainder = .0
	_departure = .0
	_called = _random.randf() < .39
	_offset = _random.randf_range(.0, TAU)
	_frequency = _random.randf_range(.484, .631)
	_cross_time = _random.randf_range(8.1, 10.4)
	_sound_in = _cross_time - _random.randf_range(.5, 1.84)
	_phase = -_cross_time * _frequency
	_flap_phase = .0
	_flap_time = .0
	_flap_hz = 1.86
	_flap = .0
	_glide_time = _random.randf_range(1.2, 3.7)
	_look_time = .0
	_look_dir = .0
	_neck = .0
	_climb = .0
	_pitch = .035
	_bank = .0
	_evasion = .0
	_sea = .0
	_ridge = .0
	_height = 7.9 + 1.44 * float(nav.storm)
	_air = _flow(nav)
	# Solve the wind triangle for a pass astern. Only the initial condition
	# uses the ship's expected course. The camera never feeds the flight path.
	var aft: Vector2 = -nav.fwd * cos(CRANE_BEARING) + nav.side * sin(CRANE_BEARING)
	var across := Vector2(aft.y, -aft.x)
	var boat: Vector2 = nav.fwd * float(nav.speed)
	_pass_axis = aft
	_pass_depth = _random.randf_range(25.1, 30.4)
	_crossing = nav.pos + boat * (_cross_time * .93) + aft * _pass_depth
	_crossing += across * _random.randf_range(-2.2, 2.2)
	var track := across * (-1. if _random.randf() < .5 else 1.)
	track = track.rotated(_random.randf_range(-.15, .15))
	var drift := _air - boat
	_airspeed = maxf(_random.randf_range(18.2, 20.4), absf(drift.cross(track)) + 3.4)
	var along := sqrt(maxf(.0, _airspeed * _airspeed - pow(drift.cross(track), 2.)))
	if drift.dot(track) + along < 10.2:
		track = -track
	var inbound := track * (drift.dot(track) + along)
	var nose := inbound - drift
	_heading = atan2(nose.x, -nose.y)
	_ground = nose + _air
	_xy = _crossing - _ground * _cross_time
	_tack = -1. if (-_air).cross(nose) < .0 else 1.
	_sample_sea()
	_pose(nav, .0)
	_remember()


func _sample_sea() -> void:
	# Sampling a short stretch ahead lets the pilot pull up before the crest.
	# The dominant JONSWAP band is centred at 51 m and heading -.57.
	# Its phase speed sqrt(g * wavelength / tau) is about 8.9 m/s.
	const SWELL := Vector2(-4.8, -7.5)
	var relative := _ground - SWELL
	var first := _xy + relative * .37
	var second := _xy + relative * .83
	_sea = _water.surface(_xy.x, _xy.y)
	var ahead: float = _water.surface(first.x, first.y)
	var distant: float = _water.surface(second.x, second.y)
	_ridge = maxf(_ridge - 1.83 * TICK, maxf(_sea, maxf(ahead, distant - .19)))


func _arm_offset(relative: Vector2, bow: Vector2) -> Vector2:
	return relative - bow * clampf(relative.dot(bow), -13.2, 17.9)


func _risk(nav, relative: Vector2, command: float) -> float:
	# Trial turns in the ship's moving frame. The airspeed vector turns
	# with the bank. The ambient wind does not, crucial in a headwind.
	const INTERVAL := .337
	var bow: Vector2 = nav.fwd
	var turn := _yaw_rate * INTERVAL
	var velocity := Vector2(sin(_heading), -cos(_heading)) * _airspeed
	var bank := _bank
	var goal := clampf(-atan2(command * _airspeed, G), -.92, .92)
	var risk := .0
	var weight := 1.
	for i in 11:
		bank = move_toward(bank, goal, 1.27 * INTERVAL)
		var angle := -G * tan(bank) * INTERVAL / _airspeed
		var next := velocity.rotated(angle)
		var new_bow := bow.rotated(turn)
		relative += ((velocity + next) * .5 + _air - (bow + new_bow) * (.5 * float(nav.speed))) * INTERVAL
		bow = new_bow
		velocity = next
		var deficit := maxf(.0, 19.2 - _arm_offset(relative, bow).length())
		risk += weight * deficit * deficit
		weight *= .879
	return risk


func _clear_spars(nav, command: float) -> float:
	var relative: Vector2 = _xy - nav.pos
	if relative.length_squared() > 121. * 121.:
		return command
	var planned := _risk(nav, relative, command)
	if planned < .17:
		_evasion = .0
		return command
	var left := _risk(nav, relative, -.84)
	var right := _risk(nav, relative, .84)
	if minf(left, right) >= planned:
		return command
	var preferred := -.84 if left < right else .84
	# Keep the chosen side between near-equal alternatives.
	if _evasion == .0 or absf(left - right) > .042 * planned:
		_evasion = preferred
	return lerpf(command, _evasion, smoothstep(.16, 8.81, planned))


func _advance(nav) -> void:
	_age += TICK
	if not _requested:
		_departure += TICK
	var gust := smoothstep(2.9, 17.7, float(nav.wind))
	var cycle := _frequency * (.911 + .127 * gust + .091 * sin(_age * .379 + _offset))
	var elapsed := _age - _cross_time
	_phase = elapsed * _frequency if elapsed <= .0 else _phase + TICK * cycle
	var depart := smoothstep(.0, 2.8, _departure)
	var inbound := (1. - smoothstep(-1.87, -.29, elapsed)) * (1. - depart)
	_sample_sea()
	var last_air := _air
	_air = _air.lerp(_flow(nav), 1. - exp(-TICK * 4.5))
	# At the top of each arc the locked wings bank across the wind. The
	# following downwind dive sweeps into a second turn close to the surface.
	var upwind := atan2(-_air.x, _air.y)
	var carve := .385 + .354 * gust + .082 * sin(_age * .248 + _offset)
	var target_heading := upwind + _tack * (PI * .5 + carve * sin(_phase))
	target_heading += .118 * sin(_age * .366 + _offset)
	var feed := _tack * carve * cycle * cos(_phase)
	var command := angle_difference(_heading, target_heading) * 1.26 + feed
	# Correct the initial estimate for changes in hull speed alone. Break
	# contact two seconds before reaching the stern and commit to the pass.
	if elapsed < -2.:
		var forecast: Vector2 = nav.pos - nav.fwd * float(nav.speed) * elapsed
		var correction := _pass_depth - _pass_axis.dot(_crossing - forecast)
		_crossing += _pass_axis * clampf(correction, -2.31, 2.31) * TICK
	var aim := (_crossing - _xy) / maxf(.47, -elapsed) - _air
	if inbound > .0:
		command = lerpf(command, angle_difference(_heading, atan2(aim.x, -aim.y)) * 1.34, inbound)
	# Leaving birds level off, choose a beam reach and glide into the distance.
	var egress := angle_difference(_heading, upwind + _tack * 1.88)
	command = lerpf(command, egress, depart)
	command = _clear_spars(nav, command)
	var roll := clampf(-atan2(command * _airspeed, G), -.92, .92)
	var previous_bank := _bank
	_bank = move_toward(_bank, roll, minf(1.27, absf(roll - _bank) * 4.8) * TICK)
	_heading = wrapf(_heading - G * tan(_bank) * TICK / _airspeed, -PI, PI)
	var nose := Vector2(sin(_heading), -cos(_heading))
	var span := WING_REACH * absf(sin(_bank)) + .71 + .49 * _flap
	var squall := smoothstep(.92, 2.46, float(nav.sea))
	var trough := 1.96 + .90 * float(nav.sea) + 2.47 * squall
	var arch := 1.39 + 3.11 * gust
	var goal := trough + arch * (1. + cos(_phase))
	var approach := smoothstep(-4.72, -1.07, elapsed) * (1. - smoothstep(.0, 3.23, elapsed))
	goal = lerpf(goal, 8.1 + 1.16 * float(nav.storm), approach)
	goal = lerpf(goal, 8.4 + 1.23 * gust, depart)
	goal = maxf(goal + .24 * _sea, _ridge + maxf(span, 1.69) + .82 + squall)
	var lift := -arch * cycle * sin(_phase) * (1. - approach) * (1. - depart)
	var accel := 4.7 * (goal - _height) + 3.7 * (lift - _climb)
	_climb = clampf(_climb + clampf(accel, -5.73, 6.9) * TICK, -6.9, 7.4)
	_height += _climb * TICK
	if _height < _sea + span:
		_height = _sea + span
		_climb = maxf(_climb, .0)
	_pitch = lerpf(_pitch, atan2(_climb, _airspeed) + .041, 1. - exp(-TICK * 6.9))
	_strokes(gust)
	# Specific kinetic energy changes with shear, climb work and drag. The
	# extra lift needed in a bank raises induced drag by load factor squared.
	var speed_ratio := _airspeed / 19.
	var drag := .322 * speed_ratio * speed_ratio + .174 / pow(speed_ratio * cos(_bank), 2.)
	var power := _flap * (2.67 - 1.12 * cos(_flap_phase))
	var rate := power - drag - G * _climb / _airspeed
	rate += clampf((aim.length() - _airspeed) * 1.18 - rate, -2.74, 2.74) * inbound
	_airspeed = clampf(_airspeed + rate * TICK - nose.dot(_air - last_air), 13.3, 30.4)
	_ground = nose * _airspeed + _air
	# The wake of the sails diverts an incoming trajectory around the rig.
	# In a severe crosswind the vessel itself can overtake a gliding bird.
	var radial := _arm_offset(_xy - nav.pos, nav.fwd)
	if radial.length_squared() < 13. * 13.:
		var arm := clampf((_xy - Vector2(nav.pos)).dot(nav.fwd), -13.2, 17.9)
		var spar_speed: Vector2 = nav.fwd * nav.speed + nav.side * _yaw_rate * arm
		var outward := radial.normalized()
		var sink := maxf(.0, 1.9 - (_ground - spar_speed).dot(outward))
		_ground += outward * sink * (1. - smoothstep(9.6, 13., radial.length()))
	_xy += _ground * TICK
	_pose(nav, (_bank - previous_bank) / TICK)


func _strokes(gust: float) -> void:
	_glide_time -= TICK
	if _flap_time <= .0 and _glide_time <= .0:
		if _airspeed < 15.4 or (gust < .26 and _climb > .37):
			_flap_hz = _random.randf_range(1.69, 2.14)
			_flap_time = float(_random.randi_range(2, 4)) / _flap_hz
			_flap_phase = .0
			_glide_time = _flap_time + _random.randf_range(3.7, 6.9) + gust * 3.4
	if _flap_time > .0:
		_flap_phase += TAU * TICK * _flap_hz
		_flap_time -= TICK
	_flap = move_toward(_flap, smoothstep(.0, .23, _flap_time), TICK * 5.3)


func _pose(nav, bank_rate: float) -> void:
	var t := _age + _offset
	var tremor := sin(t * 4.7 + sin(t * .63)) + .54 * sin(t * 7.96)
	var recovery := maxf(.0, cos(_flap_phase - .2)) * _flap
	var stroke := sin(_flap_phase) * _flap
	var shoulder := .082 + .015 * tremor + .028 * sin(t * 1.39) + .551 * stroke
	var elbow := -.062 - .015 * tremor - .157 * recovery + .041 * stroke
	var wrist := -.075 - .028 * sin(t * 1.61) - .344 * recovery + .257 * _flap * sin(_flap_phase - 1.72)
	var sweep := .013 + .233 * recovery + .027 * absf(_bank)
	_wing = Vector4(shoulder, elbow, wrist, sweep)
	var asymmetric := -.039 * bank_rate + .016 * sin(t * 2.66 + _offset)
	var twist := -.016 - .12 * _flap * cos(_flap_phase)
	var flex := .052 + .029 * tremor - .185 * _flap * cos(_flap_phase - .73)
	_trim = Vector4(asymmetric, twist, flex, -.48 * _pitch + .034 * sin(t * 2.8))
	_look_time -= TICK
	if _look_time <= .0:
		_look_time = _random.randf_range(1.02, 3.7)
		_look_dir = _random.randf_range(-.249, .249)
	_neck = lerpf(_neck, _look_dir - .215 * _bank, 1. - exp(-TICK * 5.7))
	_gaze = Vector4(-.632 * _pitch - .034 + .023 * sin(t * 2.51), _neck, -.74 * _bank, float(nav.storm))
