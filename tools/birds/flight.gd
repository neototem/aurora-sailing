extends SceneTree
## CPU smoke tests against the game's actual displacement field. No window,
## audio driver, world import or editor plug-in is required to run the flight.
const Pilot = preload("res://code/fauna/birds.gd")
const Navigation = preload("res://code/navigation.gd")
const Ocean = preload("res://code/ocean.gd")
const Rig = preload("res://code/camera_rig.gd")
var _errors := 0
var _events := 0
var _camera := Rig.new()
var _ship := Node3D.new()
var _water := Ocean.new()
var _pilot := Pilot.new()


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		if _errors < 10:
			push_error("FAIL  " + message)


func _call_event(where: Vector3, velocity: Vector3, size: float, kind: String) -> void:
	_events += 1
	_check(kind == "bird" and size > 0. and velocity.is_finite(), "event payload")
	_check(where.distance_to(_camera.global_position) < 33.1, "sound without a nearby bird")


func _run() -> void:
	root.content_scale_size = Vector2i(1600, 900)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.size = root.content_scale_size
	root.add_child(_camera)
	root.add_child(_ship)
	# Do not enter the scene tree with the ocean. Only the two CPU bands
	# used by Ocean.surface() are needed, not the textures or the mirror.
	for k in 2:
		var file := FileAccess.open("res://art/ocean%d.bin" % k, FileAccess.READ)
		var bytes: int = 4 * Ocean.N[k] * Ocean.N[k] * Ocean.FRAMES[k]
		_water.displacement.append(file.get_buffer(bytes))
	root.add_child(_pilot)
	_pilot.setup(_water)
	_pilot.surface_event.connect(_call_event)
	_check(_pilot.target() == Vector3.INF, "a bird was visible before the trigger")
	for mesh: ArrayMesh in [Pilot.DETAIL, Pilot.DISTANT]:
		_check(mesh.get_surface_count() == 1, "material split")
		_check(absf(mesh.get_aabb().size.x - 3.22) < .01, "incorrect wingspan")
		_check(mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV2 != 0, "missing rig")
	for i in 6:
		_pass(i)
	_check(_events > 0, "none of the six encounters produced a call")
	_water.plane.free()
	_water.mirror.free()
	_water.flip.free()
	_water.free()
	print("Diomedea  |  6 encounters, %d calls, %d failures" % [_events, _errors])
	quit(0 if _errors == 0 else 1)


func _pass(index: int) -> void:
	var nav := Navigation.new()
	var weather := index % 3
	var fps: int = [60, 60, 60, 30, 120, 24][index]
	var dt := 1. / float(fps)
	nav.select_weather(weather, true)
	nav.advance(.001, .0, .0)
	_camera.choose(0)
	var calls_before := _events
	var closest := INF
	var rig_clearance := INF
	var tip_margin := INF
	var max_bank := .0
	var max_sweep := .0
	var max_flap := .0
	var frames_in_view := 0
	var stopped := false
	var previous := Vector3.INF
	var bird_seed := 517 + 59 * index
	var rudder: float = [.0, .0, .0, -.68, .98, -.96][index]
	_pilot.set_encounter(true, bird_seed)
	for frame in 43 * fps:
		nav.advance(dt, rudder if frame > 2 * fps else .0, .0)
		_water.advance(nav.time, nav.sea)
		nav.buoyancy(dt, _water.surface)
		_ship.transform = nav.pose()
		_camera.place(dt, _ship, nav, _water.surface)
		if frame == 5 * fps:
			var before := _pilot._model.global_transform
			var phase := _pilot._wing
			_pilot.step(.0, nav, _camera, .0, weather)
			_check(before.is_equal_approx(_pilot._model.global_transform) and phase == _pilot._wing, "motion on pause")
			var shift := Vector2(1024., -1024.)
			var delta := Vector3(shift.x, .0, shift.y)
			_pilot.translate_domain(shift)
			_water.translate_domain(shift)
			nav.pos -= shift
			_ship.position -= delta
			_camera.position -= delta
			previous -= delta
			_check(before.origin.distance_to(_pilot._model.global_position + delta) < .001, "origin discontinuity")
		if frame == 7 * fps:
			_pilot.set_encounter(true, bird_seed)
		if frame == (35 if index < 3 else 11) * fps:
			_pilot.set_encounter(false, 0)
			stopped = true
		_pilot.step(dt, nav, _camera, .0, weather)
		if not _pilot._airborne:
			if not stopped:
				_pilot.set_encounter(false, 0)
			break
		var p: Vector3 = _pilot._model.global_position
		_check(p.is_finite(), "invalid position")
		if previous.is_finite():
			_check(p.distance_to(previous) < dt * 62. + .001, "teleport, run %d frame %d" % [index, frame])
		previous = p
		var relative := Vector2(p.x, p.z) - nav.pos
		var arm := clampf(relative.dot(nav.fwd), -13.2, 17.9)
		rig_clearance = minf(rig_clearance, (relative - nav.fwd * arm).length())
		var tip := Pilot.WING_REACH * absf(sin(_pilot._bank)) + .49 * _pilot._flap
		tip_margin = minf(tip_margin, p.y - _water.surface(p.x, p.z) - tip)
		max_bank = maxf(max_bank, absf(_pilot._bank))
		max_sweep = maxf(max_sweep, _pilot._wing.w)
		max_flap = maxf(max_flap, _pilot._flap)
		if _pilot.target().is_finite():
			var distance := _camera.global_position.distance_to(p)
			closest = minf(closest, distance)
			var local := _camera.to_local(p)
			if distance < 38. and absf(local.x) < -.6 * local.z and absf(local.y) < -.34 * local.z:
				frames_in_view += 1
	_check(_pilot.target() == Vector3.INF and not _pilot._airborne, "departure failed")
	_check(_events - calls_before <= 1, "calls repeated")
	_check(rig_clearance > 8.5 and tip_margin > .1, "insufficient clearance")
	_check(max_bank > .12, "wings never banked")
	if index < 3:
		_check(frames_in_view > fps / 4, "missed the default crane")
	if index == 0:
		_check(max_flap > .92 and max_sweep > .16, "no recovery stroke in light air")
	print("  run %d, %d Hz, closest %.1f m, rig %.1f m, tip margin %.2f m" %
			[index, fps, closest, rig_clearance, tip_margin])
