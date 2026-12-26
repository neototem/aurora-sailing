extends Node3D
## Atlantic bottlenose dolphins. The pod swims in world space. The bow wave
## is a moving target and the boat, including its rate of turn, an obstacle.

# Horizontal speed is in world coordinates. The vertical component is
# relative to the moving interface, positive on exit and negative on entry.
signal surface_event(where: Vector3, velocity: Vector3, size: float, kind: String)

const MODEL := preload("res://art/fauna/dolphin_bottlenose.glb")
const SKIN := preload("res://shaders/fauna/dolphin_skin.gdshader")
const LENGTH := 2.73
const GRAVITY := 9.81
const SLOTS := [ # Metres forward and to starboard of the ship pivot.
	Vector2(14.6, 2.8), Vector2(15.8, -3.1), Vector2(10.6, 5.3),
	Vector2(11.1, -5.8), Vector2(18.6, 6.4)
]
const HULL := Vector2(13.7, 5.1) # Expanded to allow for a whole dolphin.
enum { SWIM, RISE, FLIGHT, DIVE }


class Swimmer:
	var body := MeshInstance3D.new()
	var length_scale := 1.0
	var slot: Vector2
	var orbit: float
	var phase: float
	var p: Vector2
	var v: Vector2
	var wish: Vector2
	var y: float
	var vy: float
	var sea: float
	var wave_rate: float
	var chin_gap: float
	var landed: bool
	var mode: int
	var timer: float
	var launch: float
	var leaps: int
	var roll: float
	var yaw: float
	var pitch: float
	var stroke: float
	var arch: float
	var effort: float


var _water
var _pod: Array[Swimmer] = []
var _rng := RandomNumberGenerator.new()
var _wanted := false
var _count := 0
var _elapsed := 0.0
var _departure := 0.0
var _ship: Vector2
var _bow: Vector2
var _drift: Vector2
var _turn: float
var _ride: float


func setup(water) -> void:
	_water = water
	if not _pod.is_empty():
		return
	var model := MODEL.instantiate()
	var source: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	var material := ShaderMaterial.new()
	material.shader = SKIN
	for i in SLOTS.size():
		var s := Swimmer.new()
		s.body.name = "Tursiops%d" % i
		s.body.mesh = source.mesh
		s.body.material_override = material
		s.body.layers = 4
		s.body.extra_cull_margin = .76
		s.body.hide()
		add_child(s.body)
		_pod.append(s)
	model.free()


func set_encounter(active: bool, seed_value: int) -> void:
	if active == _wanted:
		return
	_wanted = active
	_departure = 0.0
	if active and _count == 0:
		_rng.seed = seed_value


func translate_domain(shift: Vector2) -> void:
	_ship -= shift
	for i in _count:
		var s := _pod[i]
		s.p -= shift
		s.body.position = Vector3(s.p.x, s.y, s.p.y)


func bodies() -> Array[Vector4]:
	var result: Array[Vector4] = []
	for i in _count:
		var s := _pod[i]
		result.append(Vector4(s.p.x, s.y, s.p.y, LENGTH * s.length_scale))
	return result


func target() -> Vector3:
	return _pod[0].body.position if _count else Vector3.INF


func _arrive(nav, dt: float) -> void:
	_bow = nav.fwd
	_turn = 0.0
	_elapsed = 0.0
	var speed: float = nav.speed
	var side: Vector2 = nav.side
	_drift = _bow * speed
	_ship = nav.pos - _drift * dt
	_ride = smoothstep(1.05, 3.45, speed)
	_count = _rng.randi_range(3, SLOTS.size())
	var hand := 1.0 if _rng.randf() < .55 else -1.0
	var angle := _rng.randf_range(-.75, .75)
	for i in _count:
		var s := _pod[i]
		s.slot = SLOTS[i] * Vector2(1.0, hand)
		s.orbit = angle + 1.097 * i
		s.phase = _rng.randf_range(.0, TAU)
		var flank := signf(s.slot.y)
		s.p = (_ship + _bow * (s.slot.x - _rng.randf_range(1.5, 5.7))
				+ side * flank * (15.6 + i * 1.9 + _rng.randf_range(-1.5, 2.1)))
		s.v = _bow * clampf(speed + 1.1, 3.5, 7.6) - side * flank * 4.45
		s.sea = _water.surface(s.p.x, s.p.y)
		s.y = s.sea - _rng.randf_range(4.6, 6.0)
		s.wave_rate = 0.0
		s.vy = 1.45
		s.mode = SWIM
		s.timer = 1.84 + i * .94 + _rng.randf_range(-.16, .42)
		s.leaps = 0
		s.roll = 0.0
		s.pitch = .21
		s.yaw = 0.0
		s.stroke = s.phase
		s.arch = 0.0
		s.effort = .64
		s.length_scale = _rng.randf_range(.97, 1.105) if i < 2 else _rng.randf_range(.82, 1.04)
		var age := smoothstep(.79, 1.13, s.length_scale)
		s.body.set_instance_shader_parameter(&"markings",
				Vector4(_rng.randf(), _rng.randf_range(.79, 1.12), .31 + .95 * age, 1.0))
		s.body.show()


# Track a drifting point and its derivative instead of tethering an animal
# to the deck. With little steerage the two groups swim overlapping ovals.
func _course(s: Swimmer, side: Vector2) -> Vector2:
	var flank := signf(s.slot.y)
	if not _wanted:
		return _bow * (3.3 + sin(s.phase)) + side * flank * (5.3 + cos(s.phase))
	var a := _elapsed * .59 + s.phase
	var b := _elapsed * .83 - s.phase
	var ride := s.slot + Vector2(1.33 * sin(a), .87 * sin(b))
	var ride_v := Vector2(.7847 * cos(a), .7221 * cos(b))
	var t := _elapsed * .421 + s.orbit
	var orbit := Vector2(14.25 + 6.75 * sin(t), flank * (8.3 + 4.33 * cos(t)))
	var orbit_v := Vector2(6.75 * cos(t), -flank * 4.33 * sin(t)) * .421
	var spot := orbit.lerp(ride, _ride)
	var v := orbit_v.lerp(ride_v, _ride) + Vector2(-spot.y, spot.x) * _turn
	var offset := _ship + _bow * spot.x + side * spot.y - s.p
	return _drift + _bow * v.x + side * v.y + (offset * .96).limit_length(6.1)


func _steer(s: Swimmer, side: Vector2) -> void:
	if s.mode == FLIGHT:
		s.wish = s.v
		return
	var course := _course(s, side)
	for i in _count:
		var other := _pod[i]
		if s == other:
			continue
		# Separate before two courses meet, with extra room for the tail.
		var dp := s.p - other.p
		var dv := s.v - other.v
		var lead := clampf(-dp.dot(dv) / maxf(.01, dv.length_squared()), 0.0, 1.38)
		var gap := dp + dv * lead
		var distance := gap.length()
		if distance < 3.65:
			var away := gap.normalized() if distance > .045 else dv.orthogonal().normalized()
			var strength := (3.65 - distance) * 2.64
			course += (away + .26 * dp.normalized()) * strength

	# The swept bow can move sideways several m/s in a hard tack.
	var arm := s.p - _ship
	var local := Vector2(arm.dot(_bow), arm.dot(side))
	var radius := (local / HULL).length()
	if radius < 1.65:
		var grad := local / (HULL * HULL)
		var n := (_bow * grad.x + side * grad.y).normalized()
		var margin := (radius - 1.0) * radius / maxf(grad.length(), .001)
		var hull_v := _drift + (side * local.x - _bow * local.y) * _turn
		var closing := (hull_v - s.v).dot(n)
		var pressure := 1.0 - smoothstep(.15, 2.9, margin - maxf(.0, closing) * .61)
		var escape := maxf(.0, (hull_v - course).dot(n) + 1.13 - .55 * margin)
		course += n * pressure * escape
	s.wish = course


func _move(s: Swimmer, side: Vector2, h: float) -> void:
	var old := s.v
	var speed := old.length()
	var steer := minf(1.89, 7.26 / maxf(.5, speed)) * h
	var turn := old.angle_to(s.wish)
	var angle := clampf(turn, -steer, steer)
	# Shed speed for a tight change in bearing and regain it out of the turn.
	var desired := clampf(s.wish.length(), 1.27, 9.85 - 6.8 * smoothstep(.35, 1.5, absf(turn)))
	# A low-speed reversal beside the hull needs a tighter turn than a
	# normal chase. Brake before the swimmer reaches the moving waterline.
	if absf(turn) > 1.05:
		desired = minf(desired, lerpf(3.4, 1.27, smoothstep(1.05, 1.94, absf(turn))))
	var thrust := move_toward(speed, desired, h * (4.3 if desired > speed else 5.6))
	s.v = old.rotated(angle).normalized() * thrust
	s.p += (old + s.v) * (.5 * h)
	# Numerical backstop if the boat turns into a ballistic trajectory.
	# Only remove inward motion relative to the moving hull.
	var arm := s.p - _ship
	var local := Vector2(arm.dot(_bow), arm.dot(side))
	var d := (local / HULL).length()
	if d < 1.0:
		var grad := local / (HULL * HULL)
		var n := (_bow * grad.x + side * grad.y).normalized()
		s.p += n * ((1.0 - d) * d / maxf(grad.length(), .001))
		var wall := _drift + (side * local.x - _bow * local.y) * _turn
		s.v += n * maxf(.0, (wall - s.v).dot(n))
	s.yaw = lerpf(s.yaw, angle / h, 1.0 - exp(-7.75 * h))


func _splash(s: Swimmer, point: Vector3, entering: bool, crossing_speed: float) -> void:
	# A rising crest can swallow a still-ascending animal. Use the measured
	# crossing for direction and blend its speed with the filtered rate to
	# reject the water's 60 Hz discretisation at high render frame rates.
	var normal_speed := s.wave_rate - s.vy if entering else s.vy - s.wave_rate
	var incidence := clampf(lerpf(maxf(0., normal_speed), crossing_speed, .42), .08, 10.5)
	var size := clampf((.54 + incidence * .184) * s.length_scale, .7, 1.6)
	var velocity := Vector3(s.v.x, -incidence if entering else incidence, s.v.y)
	surface_event.emit(point, velocity, size, "dolphin")


func _head_contact(s: Swimmer, dt: float) -> void:
	# The broad lower jaw wets before the body centre on a head-first dive.
	# Sample a point on the loft and include its spinal arch as in the skin
	# shader. Grazing breaths that never clear the chin use the centre probe.
	var chin := s.body.transform * Vector3(0., -.194 - .5 * s.arch * .68 * .68, -.68)
	var level: float = _water.surface(chin.x, chin.z)
	var gap := chin.y - level
	# The jaw must clear the water before a second probe is meaningful.
	# Otherwise a small ripple at takeoff would consume the landing cue.
	if s.chin_gap == -INF and gap <= .12:
		return
	if s.chin_gap > .0 and gap <= .0:
		s.landed = true
		_splash(s, Vector3(chin.x, level, chin.z), true, (s.chin_gap - gap) / dt)
	s.chin_gap = gap


func _dive(s: Swimmer) -> void:
	s.mode = DIVE
	s.timer = _rng.randf_range(.88, 1.4)


func _swim(s: Swimmer, dt: float, storm: float) -> void:
	# Body-centre probe against the displaced surface.
	var wave: float = _water.surface(s.p.x, s.p.y)
	var old_depth := s.sea - s.y
	var rate := clampf((wave - s.sea) / dt, -3.8, 3.8)
	s.wave_rate = lerpf(s.wave_rate, rate, 1.0 - exp(-7.0 * dt))
	s.sea = wave
	s.timer -= dt
	if s.mode == SWIM and s.timer <= .0 and _wanted:
		s.mode = RISE
		s.timer = 1.72
		var leap := (s.leaps == 0 and s.slot.x > 14.0) or _rng.randf() < .33
		if leap:
			s.launch = clampf(1.42 + .72 * s.v.length(), 2.54, 5.54)
		else:
			s.launch = _rng.randf_range(1.25, 2.17)
		s.leaps += 1
	if s.mode == RISE and (s.timer <= .0 or not _wanted):
		_dive(s)
	if s.mode == DIVE and s.timer <= .0:
		s.mode = SWIM
		s.timer = _rng.randf_range(3.25, 6.68)
	if s.mode == FLIGHT:
		# Gravity acts in world space. A crest may cut this arc short or a
		# falling surface reveal more of the animal before it re-enters.
		s.y += (s.vy - .5 * GRAVITY * dt) * dt
		s.vy -= GRAVITY * dt
		if s.y <= wave:
			if not s.landed:
				_splash(s, Vector3(s.p.x, wave, s.p.y), true, (wave - s.y - old_depth) / dt)
			_dive(s)
	else:
		var drive: float
		if s.mode == RISE:
			drive = s.launch + .56 * s.wave_rate
		else:
			var depth := .93 + .268 * sin(.81 * _elapsed + s.phase) + .17 * cos(1.53 * _elapsed - s.phase)
			depth += storm * .54 + (1.21 * smoothstep(.0, 1.0, s.timer) if s.mode == DIVE else .0)
			depth += 7.4 * smoothstep(.0, 3.9, _departure)
			drive = clampf((wave - depth - s.y) * 3.7 + .55 * s.wave_rate, -3.6, 2.95)
		var accel := 16.0 if s.mode == RISE else 9.6
		var change := clampf(drive - s.vy, -dt * accel, dt * accel)
		s.vy += change
		s.y += s.vy * dt - .5 * change * absf(change) / accel
		if s.y >= wave:
			# End thrust at the crossing inside this frame. Applying it until
			# the following frame would make leaps higher on a slow machine.
			var airborne := dt * (s.y - wave) / maxf(.00001, old_depth + s.y - wave)
			s.y -= .5 * GRAVITY * airborne * airborne
			s.vy -= GRAVITY * airborne
			if s.y < wave:
				_dive(s)
				return
			s.mode = FLIGHT
			s.chin_gap = -INF
			s.landed = false
			_splash(s, Vector3(s.p.x, wave, s.p.y), false, (s.y - wave + old_depth) / dt)


func _pose(s: Swimmer, dt: float, quality: int) -> void:
	var speed := s.v.length()
	var air := s.mode == FLIGHT
	var rising := s.mode == RISE
	var target_pitch := atan2(s.vy - (.57 if air else .0), maxf(speed, 2.32))
	var bank := -atan(s.yaw * speed / GRAVITY) * .92
	bank += sin(s.phase + 1.73 * _elapsed) * (.19 if air else .069)
	s.roll = lerpf(s.roll, bank, 1.0 - exp(-6.81 * dt))
	s.pitch = lerpf(s.pitch, clampf(target_pitch, -.96, .92), 1.0 - exp(-16.0 * dt))
	var dir := s.v.normalized() * cos(s.pitch)
	var axis := Basis.looking_at(Vector3(dir.x, sin(s.pitch), dir.y), Vector3.UP)
	axis = axis * Basis(Vector3.BACK, s.roll)
	s.body.transform = Transform3D(axis.scaled(Vector3.ONE * s.length_scale), Vector3(s.p.x, s.y, s.p.y))

	# Pendular strokes travel aft. The flexible foil rotates out of phase
	# with the peduncle. Tuck the flippers and let the back arch in flight.
	var load := clampf(.31 + .06 * speed + .28 * sin(.95 * _elapsed - s.phase), .17, .88)
	s.effort = lerpf(s.effort, .0 if air else (1.0 if rising else load), 1.0 - exp(-9.2 * dt))
	s.stroke += TAU * dt * (.61 + .095 * speed + .29 * s.effort) / s.length_scale
	var arc := .0
	if air:
		arc = clampf(GRAVITY * cos(s.pitch) / maxf(1.0, speed * speed + s.vy * s.vy), .083, .36)
	s.arch = lerpf(s.arch, arc, 1.0 - exp(-11.0 * dt))
	var spine := Vector4(.112 * sin(s.stroke) * s.effort,
			.217 * sin(s.stroke - .76) * s.effort,
			-.35 * cos(s.stroke - .61) * s.effort, s.arch)
	var bend := clampf(.91 * s.yaw / maxf(speed, 1.92), -.43, .43)
	var tuck := clampf(s.arch * 4.2 + .31 * s.effort, .0, 1.0)
	var posture := Vector4(bend, .12 + .123 * tuck + .046 * sin(s.stroke * .47), -.29 * s.roll, tuck)
	s.body.set_instance_shader_parameter(&"spine", spine)
	s.body.set_instance_shader_parameter(&"posture", posture)
	var shadow := quality > 0 and s.y > s.sea - 1.35
	s.body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func step(dt: float, nav, _cam: Camera3D, _night: float, quality: int) -> void:
	if dt <= .0 or not (_wanted or _count):
		return
	if _count == 0:
		_arrive(nav, dt)
	if not _wanted:
		_departure += dt
		if _departure >= 5.5:
			for i in _count:
				_pod[i].body.hide()
			_count = 0
			return
	var origin := _ship
	var start := _bow
	var move: Vector2 = nav.pos - origin
	var yaw := start.angle_to(nav.fwd)
	_drift = _drift.lerp((move / dt).limit_length(12.5), 1.0 - exp(-13.0 * dt))
	_turn = lerpf(_turn, yaw / dt, 1.0 - exp(-12.0 * dt))
	_ride = lerpf(_ride, smoothstep(1.05, 3.45, nav.speed), 1.0 - exp(-1.25 * dt))
	var ticks := maxi(1, ceili(dt * 30.0))
	var h := dt / ticks
	for tick in ticks:
		var u := (tick + 1.0) / ticks
		_elapsed += h
		_ship = origin + move * u
		_bow = start.rotated(yaw * u)
		var side := Vector2(-_bow.y, _bow.x)
		for i in _count:
			_steer(_pod[i], side)
		for i in _count:
			_move(_pod[i], side, h)
	for i in _count:
		_swim(_pod[i], dt, nav.storm)
		_pose(_pod[i], dt, quality)
		if _pod[i].mode == FLIGHT and not _pod[i].landed:
			_head_contact(_pod[i], dt)
