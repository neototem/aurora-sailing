extends Node3D
## A stereo horizon plus mono positions in the ship's coordinate system.
## Source recordings and licenses are listed in art/audio/CREDITS.txt.
var ship: Node3D

const LOOPS := [&"swell", &"wake", &"gust", &"rain", &"chop", &"shrouds", &"blocks"]
const SPOTS := {
	&"chop": Vector3(0, 0.2, -8.3),
	&"spray": Vector3(1.65, 0.9, -8.4),
	&"breaking": Vector3(-1.65, 0.6, -8.8),
	&"shrouds": Vector3(-1.6, 10.3, -2.1),
	&"blocks": Vector3(1.7, 4.4, 4.8),
	&"canvas": Vector3(-1.8, 8.2, 3.1),
	&"snap": Vector3(1.2, 7.6, -5.7),
	&"planks": Vector3(-1.9, 1.8, 6.1),
	&"timber": Vector3(1.4, 2.2, -2.8),
	&"groan": Vector3(0, 0, 2.6),
}
const HULL := [&"timber", &"groan", &"planks"]
var voices := {}
var mix_bus: StringName
var rng := RandomNumberGenerator.new()
var gain := 0.0
var sleeping := false
var initialized := false
var previous_heel := 0.0
var previous_trim := 0.0
var strain := 0.0
var deck_mix := 0.0
var bow_hit := 0.0
var spray_in := 0.0
var creak_in := 3.0
var flap_in := 2.0
var clap_in := 6.0
var flash := 0.0
var flash_azimuth := 0.0
var flash_age := 1.0
var flash_strength := 0.0
var thunder_delay := 0.0
var next_creak := 0
var next_splash := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	rng.randomize()
	mix_bus = StringName("Aurora_%d" % get_instance_id())
	var index := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(index, mix_bus)
	AudioServer.set_bus_volume_db(index, -80.)
	var ceiling := AudioEffectHardLimiter.new()
	ceiling.ceiling_db = -1.5
	AudioServer.add_bus_effect(index, ceiling)
	for key in LOOPS + [&"spray", &"breaking", &"canvas", &"snap", &"planks", &"timber", &"groan", &"thunder"]:
		var path := "res://art/audio/%s.ogg" % key
		var recording: AudioStreamOggVorbis
		if ResourceLoader.exists(path):
			recording = load(path)
		else:
			recording = AudioStreamOggVorbis.load_from_file(path)
		if recording == null:
			push_warning("Sound file missing: " + path)
			continue
		recording.loop = key in LOOPS
		var player
		if key in SPOTS:
			player = AudioStreamPlayer3D.new()
			player.position = SPOTS[key]
			# The chase camera often moves 100m from the vessel. Use its
			# orientation for panning but crossfade perspective ourselves.
			player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
			player.panning_strength = .9
		else:
			player = AudioStreamPlayer.new()
		player.name = key
		player.stream = recording
		player.bus = mix_bus
		player.volume_db = -80.
		add_child(player)
		voices[key] = player
		if recording.loop:
			player.play(rng.randf() * recording.get_length())

func _exit_tree() -> void:
	# stop() queues the decoder release on the audio thread. Let that
	# thread mix its final buffer before Godot tears down the server.
	for p in voices.values():
		p.stop()
		p.stream = null
	voices.clear()
	var deadline := Time.get_ticks_msec() + 150
	var elapsed := AudioServer.get_time_since_last_mix()
	while Time.get_ticks_msec() < deadline:
		OS.delay_msec(2)
		var current := AudioServer.get_time_since_last_mix()
		if current < elapsed: break
		elapsed = current
	var index := AudioServer.get_bus_index(mix_bus)
	if index > 0:
		AudioServer.remove_bus(index)

func _loop(key: StringName, level: float, rate: float, blend: float) -> void:
	var p = voices.get(key)
	if p == null: return
	p.volume_linear = lerpf(p.volume_linear, maxf(.0001, level), blend)
	p.pitch_scale = lerpf(p.pitch_scale, rate, blend)

func _spot(key: StringName, level: float, rate: float) -> void:
	var p = voices.get(key)
	if p == null or p.playing: return
	p.volume_linear = level
	p.pitch_scale = rate
	p.play()

func _lightning(dt: float, storm: float, muted: bool) -> void:
	# The flash and its delayed sound share a simulation clock. Squalls
	# continue silently when muted but pause together with the sea.
	if thunder_delay > 0.:
		thunder_delay -= dt
		if thunder_delay <= 0. and not muted:
			_spot(&"thunder", .38 + .46 * flash_strength, rng.randf_range(.86, 1.04))
	if storm > .74:
		clap_in -= dt
		if clap_in <= 0.:
			var distance_m := rng.randf_range(720., 1950.)
			flash_azimuth = rng.randf_range(-PI, PI)
			flash_strength = lerpf(.91, .42, (distance_m - 720.) / 1230.)
			flash_age = 0.
			thunder_delay = distance_m / 343.
			clap_in = rng.randf_range(33., 76.)
	elif storm < .16:
		clap_in = 5.2
	# A single diffuse pulse with a softer afterglow.
	if flash_age < .85:
		flash = flash_strength * exp(-flash_age * 6.8)
		flash_age += dt
	else:
		flash = 0.

func update_sound(dt: float, t: float, speed: float, wind: float, storm: float,
		trim: float, heel: float, impact: float, deck: bool, muted: bool, paused: bool) -> void:
	# Fade before suspending decoder clocks so pause resumes the same wave.
	var quiet := muted or paused
	gain = move_toward(gain, 0. if quiet else 1., dt * (9. if quiet else 2.4))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(mix_bus), linear_to_db(maxf(.0001, gain)))
	var suspend := quiet and gain <= 0.
	if sleeping != suspend:
		sleeping = suspend
		for p in voices.values():
			p.stream_paused = sleeping
	if not paused and dt > 0.:
		_lightning(dt, storm, muted)
	if quiet or dt <= 0.:
		previous_trim = trim
		previous_heel = heel
		return

	if is_instance_valid(ship):
		global_transform = ship.global_transform
	if not initialized:
		previous_heel = heel
		previous_trim = trim
		initialized = true
	var blend := 1. - exp(-dt * 5.6)
	deck_mix = lerpf(deck_mix, float(deck), blend)
	var detail := .64 + .49 * deck_mix
	var roll := smoothstep(.022, .312, absf(heel - previous_heel) / dt)
	var hauling := absf(trim - previous_trim) > .1 * dt
	previous_heel = heel
	previous_trim = trim
	strain = maxf(roll, strain * exp(-dt * 2.3))
	bow_hit = maxf(impact, bow_hit * exp(-dt * 2.9))
	var flow := clampf(speed / 7.15, 0., 1.)
	var breeze := clampf(wind / 21., 0., 1.)
	var gust := .55 + .27 * sin(.646 * t + sin(.295 * t)) + .18 * sin(.344 * t + 2.3)
	var pressure := breeze * (.81 + .39 * gust)
	var luff := trim * (1. - smoothstep(.45, maxf(1.6, sqrt(wind) * 1.18), speed))
	var rig := pressure * (.39 + .61 * trim)
	_loop(&"swell", .16 + .19 * breeze - .052 * deck_mix, .92 + .11 * breeze, blend)
	_loop(&"wake", (.05 + .52 * flow) * (1. - .14 * deck_mix), .79 + .28 * flow, blend)
	_loop(&"gust", .034 + .45 * pressure + deck_mix * .042, .81 + .28 * pressure, blend)
	_loop(&"rain", .36 * smoothstep(.15, .95, storm), .96 + .05 * gust, blend)
	_loop(&"shrouds", detail * pressure * (.11 + .13 * breeze), .81 + .25 * pressure, blend)
	_loop(&"blocks", detail * (.017 + .044 * rig + strain * .028), .85 + .06 * breeze, blend)
	_loop(&"chop", detail * (.12 + .13 * flow + .31 * bow_hit), .87 + .23 * flow, blend)

	# The stem splits a new wave. Alternate sides and retain the previous
	# splash's decay, even on several consecutive strikes.
	spray_in -= dt
	if impact > .092 and spray_in <= 0.:
		next_splash = not next_splash
		_spot(&"breaking" if next_splash else &"spray", detail * (.18 + .64 * impact), rng.randf_range(.83, 1.09))
		spray_in = rng.randf_range(1.46, 2.65)

	creak_in -= dt * (.49 + .8 * rig + .31 * strain)
	if creak_in <= 0. and (strain > .16 or bow_hit > .12 or creak_in < -2.):
		next_creak = (next_creak + rng.randi_range(1, 2)) % HULL.size()
		var stress := .116 + .083 * strain + .078 * rig
		_spot(HULL[next_creak], stress * detail, rng.randf_range(.76, 1.14))
		creak_in = rng.randf_range(3.56, 9.44)

	flap_in -= dt
	if flap_in <= 0. and (hauling or (trim > .08 and (gust > .65 or luff > .27))):
		var short_flap := hauling or rng.randf() < .4
		var tension := .08 + .12 * rig + .16 * luff + (.17 if hauling else 0.)
		_spot(&"snap" if short_flap else &"canvas", detail * tension, rng.randf_range(.85, 1.13))
		flap_in = (3.3 if short_flap else 8.8) + rng.randf_range(1.1, 9.) * (1. - .7 * luff)
