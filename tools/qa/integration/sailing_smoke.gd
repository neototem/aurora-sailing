extends SceneTree
## Run after importing the same checkout:
## godot --headless --audio-driver Dummy --path . --script res://tools/qa/integration/sailing_smoke.gd
## This is a full scene/asset/physics wiring test, NOT a GPU image or FPS test.

var errors: Array[String] = []
var samples := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, why: String) -> void:
	if not ok and errors.size() < 20:
		errors.append(why)

func _run() -> void:
	var scene: PackedScene = load("res://main.tscn")
	if not scene:
		printerr("Aurora smoke: main.tscn failed to load")
		quit(1)
		return
	var game = scene.instantiate()
	# Adding as a child, not current_scene, enables main's isolated test mode.
	root.add_child(game)
	game.set_process(false)
	check(game.water.displacement.size() >= 2, "missing CPU ocean sample layers")
	check(game.ship.masts.size() == 2, "two-mast rig was not constructed")
	check(game.camera.current, "player camera not active")
	check(game.sound != null and game.sound.voices.size() > 0, "sound resources not ready")
	for weather in 3:
		game.nav.select_weather(weather, true)
		game.action("light")
		game.action("quality")
		for station in 3:
			game.camera.choose(station)
			for frame in 24:
				var dt: float = [1.0/120.0, 1.0/60.0, 1.0/30.0][frame % 3]
				game.drive(dt, -0.45 if station == 1 else 0.65, 0.5 if weather == 2 else -0.1)
				game.instruments()
				var tr: Transform3D = game.ship.global_transform
				var eye: Vector3 = game.camera.global_position
				check(tr.is_finite() and game.camera.global_transform.is_finite(), "non-finite boat/camera pose")
				check(game.nav.speed >= 0.0 and is_finite(game.nav.speed), "invalid speed")
				check(absf(tr.basis.determinant() - 1.0) < 0.005, "invalid hull orientation")
				check(is_finite(game.water.surface(tr.origin.x, tr.origin.z)), "invalid sea height")
				if station == 0:
					check(eye.y >= game.water.surface(eye.x, eye.z) + 0.77, "exterior camera under crest")
				samples += 1
			var a: Variant = game.sky.sky_material.get_shader_parameter("to_sun")
			var b: Variant = game.water.mat.get_shader_parameter("to_sun")
			check(a is Vector3 and b is Vector3 and is_equal_approx(a.distance_to(b), 0.0), "sky/water sun disagreement")
			check(is_instance_valid(game.spray._key_light) and game.spray._key_light == game.sky.sun, "spray not bound to scene sun")
	var t: float = game.nav.time
	game.action("pause")
	game._process(1.0/30.0)
	check(game.nav.time == t, "pause advanced simulation time")
	game.action("resume")
	game._process(1.0/30.0)
	check(game.nav.time > t, "resume did not advance simulation")
	# Let Godot's asynchronous mixer drain playback before quitting a fast
	# headless session; otherwise shutdown diagnostics can race Ogg streams.
	for player in game.sound.voices.values():
		player.stop()
	await create_timer(0.25).timeout
	game.queue_free()
	await process_frame
	await create_timer(0.15).timeout
	if errors.is_empty():
		print("AURORA_INTEGRATION_OK samples=%d weather=3 cameras=3" % samples)
		quit(0)
	else:
		for error in errors: printerr("Aurora smoke: ", error)
		quit(1)
