extends "res://tools/qa/hold_inspection_station.gd"
## Real scene, real InputEvent routing, temporary QA save. Window notifications
## are delivered through the scene tree; this does not test a native window.
func focus(value:bool)->void:
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN if value else Node.NOTIFICATION_APPLICATION_FOCUS_OUT)

func joy(button:JoyButton)->void:
	pad(button,true);pad(button,false)

func standby():
	focus(false);check(not c.free_look and not game.controls.focused,"focus-out retained deck control")
	chord();check(not c.free_look,"unfocused A recaptured")
	focus(true);tick(3)
	check(not c.free_look and game.controls.focused,"focus-in alone recaptured")

func activate_only():
	var horizon:bool=c.level_horizon
	var start:Vector2=c.walker.feet
	chord()
	check(c.walking and c.free_look and c.level_horizon==horizon and c.walker.feet==start,"reclaiming B+A also performed a sailing action")

func run():
	# The headless window ignores --resolution on some hosts. Set the real
	# root Window size so canvas transforms match the requested desktop.
	var desktop:=Vector2i(1600,900)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--desktop="):
			var dims:=arg.trim_prefix("--desktop=").split("x")
			if dims.size()==2:desktop=Vector2i(maxi(1,int(dims[0])),maxi(1,int(dims[1])))
	root.size=desktop
	await process_frame
	check(root.size==desktop,"wrong root window size")
	game=load("res://main.tscn").instantiate();root.add_child(game);game.set_process(false)
	c=game.camera;ship=game.ship;nav=game.nav;station=c.hold_inspection;real=true
	game.voyage.file="qa-pad-deck-%d.aur"%OS.get_process_id()
	tap(KEY_E);tick();check(c.walking and c.helm_reach(),"deck start")
	# Acquire the virtual pad, then hold a look axis across the focus change.
	stick(JOY_AXIS_RIGHT_X,.85);tick();focus(false);focus(true)
	var initial:float=c.orbit
	stick(JOY_AXIS_RIGHT_X,.90);tick(12);chord()
	check(not c.free_look and c.walking and is_equal_approx(initial,c.orbit),"held look/A leaked through focus")
	stick(JOY_AXIS_RIGHT_X,0.);tick()
	stick(JOY_AXIS_LEFT_X,.13);tick();check(not c.free_look,"drift recaptured")
	stick(JOY_AXIS_LEFT_X,.75);tick(8);stick(JOY_AXIS_LEFT_X,0.);tick(8)
	check(c.free_look and c.walker.distance_walked>.08,"new left stick motion did not resume walking")
	# Mouse click still recaptures as before; keyboard movement doesn't.
	standby();key(KEY_W,true);tick(4);key(KEY_W,false);check(not c.free_look,"keyboard changed capture")
	var click:=InputEventMouseButton.new();click.button_index=MOUSE_BUTTON_LEFT;click.pressed=true
	Input.parse_input_event(click);Input.flush_buffered_events()
	click=click.duplicate();click.pressed=false;Input.parse_input_event(click);Input.flush_buffered_events()
	check(c.free_look,"mouse no longer recaptures")
	# Normal chart and pause input should work even when deck lacks focus.
	standby();joy(JOY_BUTTON_BACK);check(game.chart.visible and not c.free_look,"Back swallowed")
	stick(JOY_AXIS_LEFT_X,.8);tick();stick(JOY_AXIS_LEFT_X,0.);joy(JOY_BUTTON_A)
	check(game.chart.visible and game.pilot.marked and not c.free_look,"chart stole deck capture")
	joy(JOY_BUTTON_B);check(not game.chart.visible and c.free_look,"chart close")
	standby();joy(JOY_BUTTON_START);joy(JOY_BUTTON_DPAD_DOWN);joy(JOY_BUTTON_A)
	check(game.paused and not c.free_look,"pause A resumed deck")
	joy(JOY_BUTTON_B);check(not game.paused and c.free_look,"menu close")
	# Follow real walking grid with analog events, no teleporting to a fixture.
	var hatch:Vector3=ship.hold_inspect_point()
	if not pad_walk(path(c.walker.feet,Vector2(hatch.x,hatch.z))):check(false,"hatch route");await finish();return
	look_to(ship.hold_inspect_prompt_point());check(station.available(c),"no hatch cue")
	standby();activate_only();check(not ship.is_hold_hatch_open(),"reclaim opened the hatch")
	chord();tick(35);check(ship.is_hold_hatch_open(),"next deliberate open failed")
	standby();activate_only();check(ship.is_hold_hatch_open(),"reclaim closed hatch")
	look_to(ship.hold_inspect_prompt_point());tap(KEY_E);tick(34);check(not ship.is_hold_hatch_open(),"deliberate close")
	var pump:Vector3=ship.bilge_interaction_point()
	var elbow:Array[Vector2]=[Vector2(.95,1.78)]
	if not pad_walk(elbow) or not pad_walk(path(c.walker.feet,Vector2(pump.x,pump.z))):check(false,"pump route");await finish();return
	look_to(ship.bilge_prompt_point());chord();check(nav.damage.pump_active,"no pump")
	standby();activate_only();check(not nav.damage.pump_active,"pump automatically resumed")
	var feet:Vector2=c.walker.feet
	nav.pos+=Vector2(1010,-1015);game.recenter();game.draw_world(0.)
	check(c.walker.feet==feet and c.pump_reach(),"rebase lost pump")
	look_to(ship.bilge_prompt_point());chord();check(nav.damage.pump_active,"second deliberate pump failed")
	tap(KEY_F5);standby();tap(KEY_F9);tick()
	check(not c.walking and not c.free_look and not nav.damage.pump_active,"F9 restored pending capture/grip")
	stick(JOY_AXIS_LEFT_X,.8);tick(2);stick(JOY_AXIS_LEFT_X,0.);check(not c.walking and not c.free_look,"stale focus latch after F9")
	# Explicit moderate seam fixture; normal sail controls and physics stop
	# the ship, normal stance+aim must still make the real mat work.
	game.action("weather0");nav.damage.hull=.42;key(KEY_S,true)
	for i in 1600:
		game._process(.15)
		if nav.damage.mat_can_work() and nav.speed<1.:break
	key(KEY_S,false);tap(KEY_C);tap(KEY_E);tick()
	var mat:Vector3=ship.mat_interaction_point()
	var reached:=pad_walk(path(c.walker.feet,Vector2(mat.x,mat.z)))
	check(reached and c.mat_station.reachable(c) and nav.damage.mat_can_work(),"cannot reach safe real mat")
	if not reached:await finish();return
	look_to(ship.mat_prompt_point());chord();tick(4)
	check(nav.damage.mat_working and c.mat_station.gripping,"mat did not engage")
	standby();var done:float=nav.damage.mat_progress
	activate_only();tick(6);check(not nav.damage.mat_working and not c.mat_station.gripping and is_equal_approx(nav.damage.mat_progress,done),"reclaim silently resumed mat")
	look_to(ship.mat_prompt_point());chord();check(nav.damage.mat_working,"next deliberate mat input ignored")
	print("DECK_PAD_REFOCUS root_px=",root.size," logical=",root.get_visible_rect().size," traveled_m=",c.walker.distance_walked)
	await finish()
