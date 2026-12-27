extends SceneTree
## Model callbacks delivered between TREE_ENTERED and READY. Do not try to
## simulate AppKit itself. A normal launch and a live Mac stack are separate tests.
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, explanation: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("STARTUP_CALLBACK_ORDER: ", explanation)

func key_hide() -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = KEY_H
	key.physical_keycode = KEY_H
	key.pressed = true
	return key

func callback_during_entry(game) -> void:
	check(game.is_inside_tree() and not game.sky.sun.is_inside_tree(), "test did not run before child lights entered")
	# The player entry point enables live daylight before adding the sky node.
	# Test the difficult edge of that interval, not a dormant preset-only scene.
	game.start_live()
	var t: float = game.nav.time
	game._process(0.)
	game._input(key_hide())
	check(game.sky.time_id == -1, "an early frame touched the detached sun")
	check(not game.hidden, "early input hid HUD before the HUD existed")
	check(game.nav.time == t, "early callback advanced the voyage")

func run() -> void:
	var game = load("res://main.tscn").instantiate()
	game.tree_entered.connect(callback_during_entry.bind(game), CONNECT_ONE_SHOT)
	root.add_child(game)
	check(game.sky.sun.is_inside_tree() and game.sky.fill.is_inside_tree(), "lights are missing after normal startup")
	check(game.sky.time_id >= 0, "normal startup installation did not draw the sky")
	var t: float = game.nav.time
	game._process(1./30.)
	check(game.nav.time > t, "normal startup left the simulation disabled")
	game._input(key_hide())
	check(game.hidden, "normal keyboard handling was disabled by startup guard")
	game.free()
	print("STARTUP_CALLBACK_ORDER: %d/%d checks passed" % [checks-failures,checks])
	quit(1 if failures else 0)
