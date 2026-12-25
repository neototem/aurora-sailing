extends SceneTree
## Run from project root: godot --headless --audio-driver Dummy --script res://tools/qa/soundscape_smoke.gd
## Uses the real recordings, real bus, fixed inputs and independent clock.
var failed := 0
var checks := 0
var ear: Camera3D
var hull: Node3D
var audio
var capture: AudioEffectCapture
var t := 0.0
const STEP := 1.0 / 60.0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL: ", label)

func tick(n: int, speed: float, wind: float, rain: float, rolling: bool, quiet := false) -> void:
	for i in n:
		t += STEP
		var heel := .32 * sin(t * 2.4) if rolling else .0
		var hit := maxf(0., sin(t * 3.6)) ** 5.0 if rolling else .0
		audio.update_sound(STEP, t, speed, wind, rain, .85, heel, hit, true, quiet, false)

func mix_sample() -> Vector3:
	capture.clear_buffer()
	await create_timer(.24).timeout
	var samples := capture.get_buffer(capture.get_frames_available())
	var peak := 0.0
	var square := 0.0
	for s in samples:
		peak = maxf(peak, maxf(absf(s.x), absf(s.y)))
		square += s.length_squared()
	return Vector3(samples.size(), peak, sqrt(square / maxf(1.0, 2.0 * samples.size())))

func _run() -> void:
	var before := AudioServer.bus_count
	hull = Node3D.new()
	root.add_child(hull)
	ear = Camera3D.new()
	root.add_child(ear)
	ear.current = true
	ear.position = Vector3(0, 3, 2)
	root.audio_listener_enable_3d = true
	audio = preload("res://code/soundscape.gd").new()
	audio.ship = hull
	root.add_child(audio)
	audio.rng.seed = 14
	var bus := AudioServer.get_bus_index(audio.mix_bus)
	check(bus >= before, "isolated ship mix bus")
	check(audio.voices.size() == 15, "all original recordings loaded")
	check(not audio.voices[&"rain"].playing, "clear sky has no rain decoder")
	capture = AudioEffectCapture.new()
	capture.buffer_length = .5
	AudioServer.add_bus_effect(bus, capture)
	await create_timer(.12).timeout
	tick(120, 1.2, 3.4, 0., false)
	var calm: Vector3 = await mix_sample()
	check(calm.x > 0 and calm.z > .00001 and calm.y < 1., "real calm samples are non-silent and unclipped")
	check(audio.next_creak == 0, "still hull accrues no creak")
	var close_blocks: float = audio.voices[&"blocks"].volume_linear
	ear.position = Vector3(0, 5, 100)
	tick(240, 1.2, 3.4, 0., false)
	check(audio.voices[&"blocks"].volume_linear < close_blocks * .65, "distant rig details recede")
	ear.position = Vector3(0, 3, 2)
	tick(300, 6.0, 20.4, 1., true)
	var storm: Vector3 = await mix_sample()
	check(audio.voices[&"rain"].playing, "storm opens rain voice")
	check(storm.x > 0 and storm.z > .00001 and storm.y < 1., "real storm samples are non-silent and unclipped")
	check(audio.bow_hit > .03 and audio.strain > .05, "independent impact and strain envelopes")
	check(audio.creak_in > 0 or audio.next_creak != 0, "dynamic wood releases under load")
	for i in 240:
		audio.update_sound(STEP, t, 5., 20., 1., .85, .1, .9, true, false, false)
	var after_first: bool = audio.next_splash
	for i in 240:
		audio.update_sound(STEP, t, 5., 20., 1., .85, .1, .9, true, false, false)
	check(after_first == audio.next_splash, "no repeated spray on sustained impact plateau")
	for i in 90:
		audio.update_sound(STEP, t, 5., 20., 1., .85, .1, .9, true, false, true)
	check(audio.sleeping and audio.voices[&"swell"].stream_paused, "pause fades then suspends")
	tick(90, 5., 20., 1., true)
	check(not audio.sleeping and not audio.voices[&"swell"].stream_paused, "resume")
	tick(120, 5., 20., 1., false, true)
	check(audio.sleeping, "mute")
	tick(300, 0., 0., 0., false)
	check(not audio.sleeping and not audio.voices[&"rain"].playing, "unmute & dry-weather virtualization")
	audio.clap_in = .001
	audio.update_sound(STEP, t, 5., 20., 1., .85, .1, 0., true, true, false)
	check(audio.flash > 0.0 and audio.thunder_delay > 2.0, "muted squall still flashes before distant thunder")
	var delay_before: float = audio.thunder_delay
	audio.update_sound(STEP, t, 5., 20., 1., .85, .1, 0., true, false, true)
	check(is_equal_approx(audio.thunder_delay, delay_before), "lightning pauses with the sea")
	audio.queue_free()
	await process_frame
	await process_frame
	await create_timer(.20).timeout # allow asynchronous Ogg stop callbacks to retire
	check(AudioServer.bus_count == before, "bus removed on teardown")
	print("AURORA_SOUND_QA checks=", checks, " failed=", failed, " calm frames/peak/RMS=", calm, " storm=", storm)
	quit(1 if failed else 0)
