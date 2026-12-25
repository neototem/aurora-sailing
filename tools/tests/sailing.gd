extends SceneTree
## Run from source after import. See README.md for commands.
## Drive the real game clock and input paths without wall-time dependencies.

class ErrorLog extends Logger:
	var errors := 0
	func _log_error(_fn: String, _file: String, _line: int, _code: String,
			_reason: String, _notify: bool, kind: int, _stack: Array[ScriptBacktrace]) -> void:
		if kind != ERROR_TYPE_WARNING:
			errors += 1

const STEP := 1. / 60.
const PAD := 7
var log_sink := ErrorLog.new()
var game
var nav
var face
var checks := 0
var failures := 0
var frames := 0
var peak_flash := 0.
var first_flash := -1.
var thunder_at := -1.
var running := true
var deadline := 0

func _initialize() -> void:
	deadline = Time.get_ticks_msec() + 60000
	OS.add_logger(log_sink)
	call_deferred("run")

func _process(_dt: float) -> bool:
	# A failed script call can terminate a coroutine before it reaches quit().
	if running and (log_sink.errors > 0 or Time.get_ticks_msec() > deadline):
		printerr("FAIL: runner stopped after ", checks, " checks, ", log_sink.errors, " engine errors")
		finish(1)
	return false

func finish(code: int) -> void:
	running = false
	OS.remove_logger(log_sink)
	quit(code)

func expect(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	printerr("FAIL: ", label, " (simulation frame ", frames, ")")

func run() -> void:
	var smoke := OS.get_cmdline_user_args().has("--smoke")
	var scene := load("res://main.tscn") as PackedScene
	if not scene:
		printerr("FAIL: could not load main.tscn. Import the project before running.")
		finish(1)
		return
	game = scene.instantiate()
	root.add_child(game)
	# The same _process that reads physical inputs is advanced explicitly.
	# Pause menu rendering and input dispatch remain active in the scene tree.
	game.set_process(false)
	nav = game.nav
	face = game.ui.get_child(0)
	game.sound.rng.seed = 7319
	await process_frame
	await process_frame
	expect(game.testing, "test scene bypasses player preferences")
	expect(game.camera.current and game.ship.is_inside_tree(), "ship and camera active")
	expect(game.sound.voices.size() == 15, "all water, weather and deck recordings loaded")
	expect(game.water.plane.mesh != null and game.water.displacement.size() >= 2, "ocean mesh and fields")
	expect(face.visible and not face.menu and not face.gamepad, "unpaused keyboard HUD at launch")
	var clock: float = nav.time
	tick(1, STEP * .5)
	expect(nav.time == clock, "sub-frame interval is accumulated")
	tick(1, STEP * .5)
	expect(absf(nav.time - clock - STEP) < .00001, "two half steps advance one physics tick")
	tick(1, 2.)
	expect(absf(nav.time - clock - STEP * 11.) < .00001, "slow frame catch-up is bounded")
	keyboard_and_mouse()
	await pause_and_controller()
	if not smoke:
		sails()
		await process_frame
		weather()
		buoyancy()
		long_waves()
		rebase()
	# Include the production shutdown path in error reporting.
	game.queue_free()
	await process_frame
	await process_frame
	var ok := failures == 0 and log_sink.errors == 0
	print("PASS" if ok else "FAIL", " Aurora ", "smoke" if smoke else "regression",
		" | ", checks, " checks | ", frames, " frames | ", failures, " failures | ",
		log_sink.errors, " engine errors")
	finish(0 if ok else 1)

func tick(count := 1, dt := STEP) -> void:
	var stable := true
	for i in count:
		var before: float = nav.miles
		game._process(dt)
		peak_flash = maxf(peak_flash, game.sound.flash)
		if first_flash < 0. and game.sound.flash > .1:
			first_flash = nav.time
		if thunder_at < 0. and game.sound.voices.thunder.playing:
			thunder_at = nav.time
		frames += 1
		if (not nav.pos.is_finite() or not nav.motion.is_finite() or not nav.attitude.is_finite()
				or not game.ship.global_transform.is_finite() or not game.camera.global_transform.is_finite()
				or not game.water.amp.is_finite() or not game.water.frame_index.is_finite()
				or not is_finite(nav.speed + nav.miles + nav.heading + nav.canvas + nav.impact)
				or nav.speed < 0. or nav.miles < before or nav.heading < 0. or nav.heading >= TAU
				or nav.impact < 0. or nav.impact > 1. or nav.canvas < 0. or nav.canvas > 1.):
			stable = false
			break
	expect(stable, "finite simulation state, valid controls and monotonic distance")

func send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func hold(k: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = k
	event.keycode = k
	event.pressed = down
	send(event)

func key(k: Key) -> void:
	hold(k, true)
	hold(k, false)

func button(b: JoyButton, down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = PAD
	event.button_index = b
	event.pressed = down
	send(event)

func press(b: JoyButton) -> void:
	button(b, true)
	button(b, false)

func axis(a: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = PAD
	event.axis = a
	event.axis_value = value
	send(event)

func mouse(index: MouseButton, down: bool, at := Vector2(800, 450)) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.position = at
	event.pressed = down
	root.push_input(event, true)

func click(item: String) -> void:
	var at: Vector2 = face.zones[item].get_center()
	mouse(MOUSE_BUTTON_LEFT, true, at)
	mouse(MOUSE_BUTTON_LEFT, false, at)

func keyboard_and_mouse() -> void:
	print("Input, sailing, cameras, daylight, HUD and graphics settings")
	var start: float = nav.heading
	hold(KEY_D, true)
	tick(20, 1./30.)
	hold(KEY_D, false)
	expect(nav.rudder > .8 and angle_difference(start, nav.heading) > .02, "D turns to starboard")
	hold(KEY_LEFT, true)
	tick(45, 1./30.)
	hold(KEY_LEFT, false)
	expect(nav.rudder < -.9 and angle_difference(start, nav.heading) < 0., "left arrow reverses turn")
	var camera = game.camera
	mouse(MOUSE_BUTTON_LEFT, true)
	var drag := InputEventMouseMotion.new()
	drag.relative = Vector2(47, -38)
	root.push_input(drag, true)
	mouse(MOUSE_BUTTON_LEFT, false)
	mouse(MOUSE_BUTTON_WHEEL_UP, true)
	mouse(MOUSE_BUTTON_WHEEL_UP, false)
	expect(absf(camera.orbit) > .1 and camera.tilt < 0. and camera.zoom < 1., "mouse orbit and zoom")
	key(KEY_R)
	expect(camera.orbit == 0. and camera.tilt == 0. and camera.zoom == 1., "restore camera")
	for k in [1, 2, 0]:
		key(KEY_C)
		if k==0:
			key(KEY_T)
			tick()
			expect(game.light_mode==3 and game.sky.time_id==3 and game.sky.catalog!=null,"night sky and star catalog")
			expect(game.dark and game.water.mat.get_shader_parameter("night")==1.,"night water and illumination")
		key(KEY_T)
		tick()
		var eye: Vector3 = game.ship.to_local(camera.global_position)
		expect(camera.view == k and face.state.camera == k, "camera and HUD mode %d" % k)
		if k == 1: expect(eye.z < -6., "bow camera is forward")
		if k == 2: expect(eye.z > 6., "helm camera is aft")
		if k == 0: expect(eye.length() > 20., "external camera restores distance")
		expect(game.light_mode == k and game.sky.time_id == k, "daylight mode %d" % k)
		expect(game.water.mat.get_shader_parameter("panorama") == game.sky.data, "sea uses current sky")
	key(KEY_M)
	tick(2, .1)
	expect(game.sound.sleeping and face.state.muted, "mute suspends playback")
	key(KEY_M)
	tick()
	expect(not game.sound.sleeping and not game.muted, "unmute resumes playback")
	for level in [0, 1, 2]:
		key(KEY_Q)
		tick()
		expect(game.quality == level and game.water.quality_level == level, "quality %d" % level)
		expect(game.water.mat.get_shader_parameter("use_mirror") == (level > 0), "reflection quality")
	key(KEY_H)
	expect(game.hidden and not face.visible, "hide instruments")

func pause_and_controller() -> void:
	print("Pause menu, mouse targets, controller axes and action routing")
	key(KEY_ESCAPE)
	await process_frame
	await process_frame
	expect(game.paused and face.visible and face.menu, "pause remains accessible when HUD is hidden")
	expect(face.zones.size() == face.ITEMS.size(), "all menu hit targets drawn")
	var clock: float = nav.time
	var pose: Transform3D = game.ship.transform
	var distance: float = nav.miles
	var last: Vector2 = nav.pos
	hold(KEY_D, true)
	key(KEY_C)
	key(KEY_3)
	tick(3, .1)
	hold(KEY_D, false)
	expect(nav.time == clock and game.water.sea_clock == clock and nav.pos == last
		and nav.miles == distance and game.ship.transform == pose, "pause freezes the vessel and sea")
	expect(nav.weather == 1 and game.camera.view == 0, "no gameplay keys leak through pause")
	key(KEY_DOWN)
	key(KEY_LEFT)
	key(KEY_ENTER)
	expect(nav.weather == 0 and game.paused, "keyboard confirms weather in menu")
	click("weather1")
	click("camera")
	expect(nav.weather == 1 and game.camera.view == 1 and nav.time == clock, "mouse changes paused settings")
	click("resume")
	expect(not game.paused and not face.visible, "resume retains hidden HUD")
	key(KEY_H)
	key(KEY_R)
	axis(JOY_AXIS_LEFT_X, .08)
	expect(not face.gamepad and game.controls.sample(STEP, false, game.camera) == Vector2.ZERO,
		"resting stick cannot take over")
	axis(JOY_AXIS_LEFT_X, .64)
	axis(JOY_AXIS_TRIGGER_LEFT, .68)
	axis(JOY_AXIS_RIGHT_X, .65)
	button(JOY_BUTTON_RIGHT_SHOULDER, true)
	tick(8, .1)
	button(JOY_BUTTON_RIGHT_SHOULDER, false)
	expect(face.gamepad and nav.rudder > .12 and nav.rudder < .8 and nav.trim < .93,
		"analog steering and LT reefing")
	expect(game.camera.orbit > .1 and game.camera.zoom < .9, "right stick and shoulder zoom")
	hold(KEY_A, true)
	tick(5, .1)
	hold(KEY_A, false)
	expect(nav.rudder < -.45, "physical steering overrides a held controller axis")
	axis(JOY_AXIS_LEFT_X, 0.)
	axis(JOY_AXIS_TRIGGER_LEFT, 0.)
	axis(JOY_AXIS_RIGHT_X, 0.)
	axis(JOY_AXIS_TRIGGER_RIGHT, 1.)
	tick(9, .1)
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.)
	expect(nav.trim > .99, "RT raises sails")
	press(JOY_BUTTON_Y)
	expect(game.camera.view == 1, "Y switches camera")
	press(JOY_BUTTON_RIGHT_STICK)
	expect(game.camera.view == 0 and game.camera.zoom == 1., "stick click resets camera")
	press(JOY_BUTTON_X)
	expect(not face.visible, "X hides HUD")
	press(JOY_BUTTON_X)
	press(JOY_BUTTON_DPAD_UP)
	expect(game.light_mode == 1, "D-pad switches daylight")
	press(JOY_BUTTON_DPAD_LEFT)
	expect(nav.weather == 0, "D-pad light breeze")
	press(JOY_BUTTON_DPAD_RIGHT)
	expect(nav.weather == 2, "D-pad storm")
	press(JOY_BUTTON_DPAD_DOWN)
	expect(nav.weather == 1, "D-pad fresh wind")
	press(JOY_BUTTON_START)
	press(JOY_BUTTON_DPAD_DOWN)
	press(JOY_BUTTON_DPAD_RIGHT)
	expect(game.paused and nav.weather == 1 and face.choice == 3, "paused D-pad moves selection only")
	press(JOY_BUTTON_A)
	expect(nav.weather == 2 and game.paused, "A confirms storm")
	press(JOY_BUTTON_B)
	expect(not game.paused, "B resumes")
	press(JOY_BUTTON_START)
	press(JOY_BUTTON_START)
	expect(not game.paused, "Start toggles without double dispatch")
	key(KEY_2)
	expect(not face.gamepad, "keyboard restores its prompts")

func sails() -> void:
	print("Propulsion under fresh wind")
	var run_start: float = nav.miles
	var pre_furl_speed: float = nav.speed
	hold(KEY_S, true)
	tick(116, .1)
	hold(KEY_S, false)
	var furled: float = nav.speed
	expect(nav.trim == 0. and nav.canvas < .001, "fully reefed sails")
	# A force-based displacement hull coasts under its own momentum; it
	# retains residual bare-pole windage instead of targeting zero speed.
	# tools/qa/coasting.gd verifies longer settling and a full re-hoist.
	expect(furled < pre_furl_speed * .8, "hull measurably decelerates with sails down")
	hold(KEY_W, true)
	tick(122, .1)
	hold(KEY_W, false)
	expect(nav.trim == 1. and nav.canvas > .999, "fully raised sails")
	expect(nav.speed > 3.5, "boat accelerates on a reach")
	expect(nav.miles > run_start + .012, "voyage log advances")
	print("  furled %.3f m/s, raised %.3f m/s" % [furled, nav.speed])

func weather() -> void:
	print("Weather interpolation, storm effects and recovery")
	key(KEY_1)
	tick(102, .1)
	var calm: float = nav.sea
	expect(nav.weather == 0 and calm < .4 and nav.wind < 5., "breeze settles")
	expect(not game.lens.visible and not game.spindrift._field.visible, "calm suppresses spray effects")
	key(KEY_3)
	tick()
	expect(nav.weather == 2 and nav.sea > calm and nav.sea - calm < .05
		and nav.storm > 0. and nav.storm < .05, "storm ramps in continuously")
	tick(154, .1)
	expect(nav.storm > .99 and nav.sea > 2. and nav.wind > 16., "storm reaches full strength")
	expect(game.lens.visible and game.spray._rain_geom.visible and game.spindrift._field.visible,
		"storm activates lens rain and crest spray")
	expect(game.spray._last_clock == nav.time and game.water.sea_clock == nav.time,
		"spray and ocean share the simulation clock")
	expect(peak_flash > .25 and thunder_at - first_flash > 1.9 and thunder_at - first_flash < 6.,
		"lightning precedes thunder by a physical travel delay")
	var sea_sky = game.water.mat.get_shader_parameter("squall_clouds")
	expect(sea_sky is Texture2D and sea_sky == game.sky.sky_material.get_shader_parameter("squall_clouds"),
		"ocean and storm background share the cloud panorama")
	var line = game.waterline
	var contact_ok: bool = line.level.size() == line.STATIONS * 2
	for i in line.level.size():
		contact_ok = contact_ok and is_finite(line.level[i]) and is_finite(line.damp[i])
		contact_ok = contact_ok and line.damp[i] >= line.level[i] - .0001
	expect(contact_ok, "wet hull marks cover current water contact on both sides")
	key(KEY_Q)
	tick()
	expect(not game.lens.visible and not game.spindrift._field.visible, "economy suppresses expensive effects")
	key(KEY_Q)
	tick()
	expect(not game.lens.visible and game.spindrift._field.visible, "balanced keeps crest spray")
	key(KEY_Q)
	tick()
	expect(game.lens.visible, "high restores rain on glass")
	for view in [1, 2, 0]:
		key(KEY_C)
		tick(8, .1)
		expect(game.camera.view == view and absf(game.camera.global_basis.determinant() - 1.) < .001,
			"orthonormal storm camera %d" % view)
	key(KEY_2)
	tick(106, .1)
	expect(nav.storm < .02 and nav.sea < 1.09 and not game.lens.visible
		and not game.spray._rain_geom.visible, "rain clears after storm")

func buoyancy() -> void:
	print("Independent hydrostatic reference surfaces")
	var boat = nav.get_script().new()
	boat.wind = 0.
	boat.canvas = 0.
	var flat := func(_x: float, _z: float) -> float: return 1.25
	boat.buoyancy(0., flat)
	expect(boat.attitude.distance_to(Vector3(1.25, 0., 0.)) < .0001, "neutral hull on a flat sea")
	boat.attitude += Vector3(2.1, .26, -.28)
	boat.motion = Vector3(.5, -.2, .17)
	var freefall := true
	var finite := true
	for i in 600:
		var v: float = boat.motion.x
		boat.buoyancy(STEP, flat)
		freefall = freefall and (boat.motion.x - v) / STEP > -9.815
		finite = finite and boat.attitude.is_finite() and boat.motion.is_finite()
	expect(freefall, "downward heave acceleration stays within gravity")
	expect(finite and boat.attitude.distance_to(Vector3(1.25, 0., 0.)) < .001
		and boat.motion.length() < .001, "perturbed hull settles without residual oscillation")
	var slope: Vector2 = boat.fwd * .07 + boat.side * .05
	var ramp := func(x: float, z: float) -> float: return 1.25 + slope.dot(Vector2(x, z))
	for i in 600:
		boat.buoyancy(STEP, ramp)
	expect(absf(boat.attitude.x - 1.25) < .002 and absf(boat.attitude.y - .07) < .004
		and absf(boat.attitude.z - .035) < .004, "bow and starboard respond to a known incline")
	var frozen: Vector3 = boat.attitude
	boat.buoyancy(0., flat)
	expect(boat.attitude == frozen, "zero duration does not integrate motion")

func long_waves() -> void:
	print("Ocean texture repeat and independent deep-water swells")
	var water = game.water
	var location := Vector2(-17.2, 13.8)
	var period: float = water.PERIOD[0]
	water.advance(0., nav.sea)
	var sample_a: Vector3 = water.sample_layer(location, 0)
	var lift_a: float = water.roll_height(location)
	water.advance(period, nav.sea)
	var sample_b: Vector3 = water.sample_layer(location, 0)
	expect(sample_b.distance_to(sample_a) < .0001, "FFT animation loops seamlessly")
	expect(absf(water.roll_height(location) - lift_a) > .005, "long waves do not loop with FFT data")
	var phase_ok := true
	for i in water.TRAINS.size():
		var wave: Vector4 = water.long_waves[i]
		var wavelength: float = TAU / Vector2(wave.x, wave.y).length()
		phase_ok = phase_ok and absf(wavelength - water.TRAINS[i].x) < .001
	expect(phase_ok, "long-wave phase gradients preserve physical wavelengths")
	water.advance(nav.time, nav.sea)

func rebase() -> void:
	print("Origin rebasing with real wave fields")
	var water = game.water
	var old: Vector2 = nav.pos
	var initial_log: Vector2i = nav.log_distance
	var miles: float = nav.miles
	var max_error := 0.
	# At identical physical time sample a patch of water before and after
	# each cross-boundary move, including coordinates south and west of zero.
	for shift in [Vector2(1000., -1000.), Vector2(-1000., 1000.)]:
		nav.pos = shift * .80675
		var world: Vector2 = nav.pos + Vector2(nav.log_distance)
		var stern: Vector4 = water.track[5]
		var spray_pivot: Vector3 = game.spray._last_pivot
		var anchor: Vector2 = game.wake.anchor
		var samples := {}
		for x in range(-4, 5):
			for z in range(-4, 5):
				var p: Vector2 = nav.pos + Vector2(x, z) * 3.3
				samples[p] = water.surface(p.x, p.y)
		game.recenter()
		expect((nav.pos + Vector2(nav.log_distance)).distance_to(world) < .001,
			"rebase preserves absolute position")
		expect(nav.pos.length() < 400. and nav.miles == miles, "local coordinates reset without adding miles")
		for p in samples:
			var q: Vector2 = p - shift
			var h: float = water.surface(q.x, q.y)
			max_error = maxf(max_error, absf(h - samples[p]))
		expect(water.mat.get_shader_parameter("long_waves") == water.long_waves,
			"shader receives rebased deep-water swell phases")
		expect(water.track[5].distance_to(stern - Vector4(shift.x, shift.y, 0., 0.)) < .001,
			"foam history follows the new origin")
		expect(game.spray._last_pivot.distance_to(spray_pivot - Vector3(shift.x, 0., shift.y)) < .001
			and game.wake.anchor.distance_to(anchor - shift) < .001, "spray and wake coordinates rebase")
		for i in water.offsets.size():
			var actual = water.mat.get_shader_parameter(water.SHIFT_UNIFORMS[i])
			expect(actual is Vector2 and actual.distance_to(water.offsets[i]) < .0001,
				"geometry and shader share phase origin %d" % i)
	expect(is_finite(max_error) and max_error < .002, "wave height continuity within 2 mm")
	print("  max surface error %.6f m across 162 samples" % max_error)
	expect(nav.log_distance == initial_log, "opposing coordinate shifts cancel")
	nav.pos = old
	nav.pos.x = 768.5
	tick()
	expect(nav.log_distance == initial_log + Vector2i(1000, 0) and absf(nav.pos.x) < 250.,
		"production fixed step automatically recenters the vessel")
