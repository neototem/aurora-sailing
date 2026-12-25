extends SceneTree
## Real scene and virtual gamepad events; no physical controller is required.
## godot --headless --audio-driver Dummy --path . --script res://tools/qa/integration/controls_reconcile.gd -- --qa
var failures := 0
func _initialize():call_deferred("_run")
func check(ok:bool,why:String):
	if not ok:
		failures+=1
		printerr(why)
func joy(button:JoyButton) -> void:
	var event:=InputEventJoypadButton.new()
	event.device=0
	event.button_index=button
	event.pressed=true
	Input.parse_input_event(event)
	await process_frame
	event=event.duplicate()
	event.pressed=false
	Input.parse_input_event(event)
	await process_frame
func _run():
	var game=load("res://main.tscn").instantiate()
	root.add_child(game);game.set_process(false)
	var ui=game.ui._face
	# Every light setting continues to cycle when paused and when underway.
	for i in 4: game.action("light")
	check(game.light_mode==0,"Night cycle failed")
	for i in 3: game.action("light")
	game.drive(0.,0.,0.)
	check(game.light_mode==3 and game.dark,"Night state and lamps not activated")
	game.action("camera");game.action("camera")
	check(game.camera.view==2,"Helm not selected")
	await joy(JOY_BUTTON_A)
	check(game.camera.level_horizon,"Sailing A did not select comfort horizon")
	check(ui.gamepad,"Gamepad help not activated")
	await joy(JOY_BUTTON_START)
	check(game.paused and ui.menu,"Start failed to open pause")
	var initial_time:float=game.nav.time
	var c:Vector2=game.controls.sample(.1,true,game.camera)
	check(c==Vector2.ZERO,"Controls advanced while paused")
	game._process(.1)
	check(game.nav.time==initial_time,"Paused scene advanced time")
	await joy(JOY_BUTTON_DPAD_DOWN)
	check(ui.choice==1+game.nav.weather,"Gamepad did not select current weather")
	await joy(JOY_BUTTON_DPAD_RIGHT)
	var chosen:int=ui.choice
	await joy(JOY_BUTTON_A)
	check(game.nav.weather==chosen-1 and game.paused,"A did not activate selected weather or reopened sailing")
	await joy(JOY_BUTTON_B)
	check(not game.paused and not ui.menu,"B failed to close pause")
	check(game.camera.level_horizon,"Pause menu A incorrectly toggled sailing horizon")
	await joy(JOY_BUTTON_X)
	check(game.hidden and not ui.visible,"Gamepad X did not hide instruments")
	await joy(JOY_BUTTON_START)
	check(ui.visible and ui.menu,"Hidden instruments prevented pause")
	await joy(JOY_BUTTON_START)
	check(not game.paused and not ui.visible,"Start failed to return to HUD-hidden sailing")
	await joy(JOY_BUTTON_X)
	check(ui.visible,"Gamepad X failed to restore instruments")
	# Shift every coupled water effect once, keeping the absolute voyage log.
	game.nav.pos=Vector2(821,0)
	var old_log:Vector2i=game.nav.log_distance
	var absolute:Vector2=game.nav.pos+Vector2(old_log)
	var crest:float=game.water.surface(game.nav.pos.x,game.nav.pos.y)
	game.recenter()
	check((game.nav.pos+Vector2(game.nav.log_distance)).distance_to(absolute)<.001,"Voyage position changed at recenter")
	check(absf(crest-game.water.surface(game.nav.pos.x,game.nav.pos.y))<.003,"Ocean phase changed at recenter")
	game.drive(1./60.,.5,.0)
	check(game.nav.attitude.is_finite() and game.camera.global_transform.is_finite(),"Invalid first frame after rebase")
	for p in game.sound.voices.values():p.stop()
	await create_timer(.25).timeout
	game.queue_free();await process_frame
	await create_timer(.15).timeout
	print("CONTROL_RECONCILE failures=",failures)
	quit(0 if failures==0 else 1)
