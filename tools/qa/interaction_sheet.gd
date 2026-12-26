extends SceneTree
## godot --headless --path . --script res://tools/qa/interaction_sheet.gd -- --qa
## Differential reaches, both tacks, real inputs and a continuous 18-minute voyage.
const Nav = preload("res://code/navigation.gd")
const DT := 1./60.
var checks := 0
var failures := 0

func ck(ok:bool, why:String):
	checks += 1
	if not ok:
		failures += 1
		if failures < 20: printerr("SHEET: ",why)

func flat(_x:float,_z:float) -> float: return 0.

func reach(limit:float, side:float):
	var n=Nav.new()
	n.heading = n.wind_dir + PI - side*1.25
	n.speed = 4.
	n.set_manual_sheet(true)
	n.sheet_limit = deg_to_rad(limit)
	for t in 3600:
		# Same controlled apparent-wind sector in all trials. No imposed speed,
		# heel, boom or sideways velocity: each is a result of the rig and hull.
		n.heading = n.wind_dir + PI - side*1.25
		n.advance(DT,0.,0.)
		n.buoyancy(DT,flat)
	var h:Dictionary=n.helm_readings()
	print("REACH side=%+.0f limit=%.0f boom=%.2f apparent=%.2f speed=%.3f heel=%.2f fill=%.3f luff=%s stall=%s" %
		[side,limit,rad_to_deg(absf(n.boom)),rad_to_deg(absf(h.angle)),n.speed,rad_to_deg(n.attitude.z),h.load,h.luff,h.stall])
	return n

func trials():
	var n=Nav.new()
	ck(not n.manual_sheet,"assist must be default")
	for t in 600:n.advance(DT,0.,0.)
	var before:float=n.boom
	n.set_manual_sheet(true)
	ck(n.boom==before,"taking a sheet teleported the boom")
	var line:float=n.sheet_limit
	n.advance(0.,0.,0.,1.)
	ck(n.sheet_limit==line,"zero dt ran the sheet")
	n.advance(DT,0.,0.,1.)
	ck(absf(n.sheet_limit-line-Nav.SHEET_RATE*DT)<.000001,"unbounded line rate")
	for i in 600:n.advance(DT,0.,0.,1.)
	ck(is_equal_approx(n.sheet_limit,Nav.SHEET_EASE),"no ease end stop")
	for i in 600:n.advance(DT,0.,0.,-1.)
	ck(is_equal_approx(n.sheet_limit,Nav.SHEET_CLOSE),"no haul end stop")
	ck(n.trim==1. and n.canvas==1.,"sheet raised or reefed the sail")
	for side:float in [-1.,1.]:
		var tight=reach(3.,side)
		var drawing=reach(28.,side)
		var loose=reach(85.,side)
		ck(loose.helm_readings().luff and loose._cloth_load < .1,"over-eased sail not luffing")
		ck(absf(loose.boom)<loose.sheet_limit-.15,"spare line forced the boom past wind")
		ck(tight.helm_readings().stall,"over-trimmed reach failed to separate")
		ck(drawing.speed>tight.speed+.05 and drawing.speed>loose.speed+1.,"incorrect reach trim performance")
		ck(absf(drawing.attitude.z)>absf(loose.attitude.z)+.02,"sheet did not depower heel")
		ck(drawing._cloth_load>.85 and not drawing.helm_readings().luff,"drawing sail did not refill")
		# Tack onto the other hand; the line does not wind itself in/out.
		var hand:float=signf(drawing.boom)
		var held:float=drawing.sheet_limit
		var crossed:=false
		var refill:=false
		var min_fill:=1.
		for t in 3600:
			var action:= side if not crossed else 0.
			drawing.advance(DT,action,0.)
			drawing.buoyancy(DT,flat)
			min_fill=minf(min_fill,drawing._cloth_load)
			if signf(drawing.boom)!=hand and absf(drawing.helm_readings().angle)>.76: crossed=true
			if crossed and drawing._cloth_load>.85: refill=true
		ck(crossed and refill and min_fill<.45,"tack did not unload, cross and refill")
		ck(drawing.sheet_limit==held,"tack secretly re-trimmed sheet")
		drawing.set_manual_sheet(false)
		ck(not drawing.helm_readings().manual_sheet and not drawing.helm_readings().stall,"assist did not restore")

func key(k:Key,down:bool):
	var e:=InputEventKey.new()
	e.physical_keycode=k;e.keycode=k;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events()

func button(k:JoyButton,down:bool):
	var e:=InputEventJoypadButton.new()
	e.device=0;e.button_index=k;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events()

func _initialize():call_deferred("run")

func run():
	trials()
	var game=load("res://main.tscn").instantiate()
	root.add_child(game);game.set_process(false)
	var n=game.nav
	var paste:=InputEventKey.new()
	paste.physical_keycode=KEY_V;paste.pressed=true;paste.ctrl_pressed=true;game._input(paste)
	ck(not n.manual_sheet,"Ctrl-V was captured as sheet mode")
	var face=game.ui._face
	ck(face._width("A: горизонт   ·   B + ↑/↓: добрати / потравити   ·   L3: авто/руч.",14)<face.INNER,"controller help overflows panel")
	ck(face._width("J: добрати шкот  ·  K: потравити  ·  V: ручний / авто",16)<face.INNER,"keyboard help overflows panel")
	key(KEY_META,true);key(KEY_K,true);game._process(.1);key(KEY_K,false);key(KEY_META,false)
	ck(not n.manual_sheet,"Command-K was captured as sailing input")
	key(KEY_K,true);game._process(.1);key(KEY_K,false)
	ck(n.manual_sheet and n.canvas==1.,"K not wired through game input")
	var line:float=n.sheet_limit
	key(KEY_J,true);game._process(.1);key(KEY_J,false)
	ck(n.sheet_limit<line,"J failed to haul")
	key(KEY_V,true);key(KEY_V,false)
	ck(not n.manual_sheet,"V did not resume assist")
	var weather:int=n.weather;var light:int=game.light_mode
	button(JOY_BUTTON_B,true);button(JOY_BUTTON_DPAD_DOWN,true)
	game._process(.1)
	ck(n.manual_sheet and n.weather==weather,"pad ease changed weather or failed")
	line=n.sheet_limit
	button(JOY_BUTTON_DPAD_DOWN,false);button(JOY_BUTTON_DPAD_UP,true)
	game._process(.1)
	ck(n.sheet_limit<line and game.light_mode==light,"pad haul changed light or failed")
	button(JOY_BUTTON_DPAD_UP,false);button(JOY_BUTTON_B,false)
	button(JOY_BUTTON_LEFT_STICK,true);button(JOY_BUTTON_LEFT_STICK,false)
	ck(not n.manual_sheet,"L3 did not restore assist")
	button(JOY_BUTTON_DPAD_UP,true);button(JOY_BUTTON_DPAD_UP,false)
	ck(game.light_mode==(light+1)%4,"unmodified D-pad broken")
	game.action("pause");line=n.sheet_limit
	key(KEY_K,true);game._process(.1);key(KEY_K,false)
	key(KEY_V,true);key(KEY_V,false)
	ck(n.sheet_limit==line and not n.manual_sheet,"pause changed the sheet")
	game.action("resume")
	game.controls.focused=false
	key(KEY_K,true);game._process(.1);key(KEY_K,false)
	ck(not n.manual_sheet,"lost focus let trim through")
	game.controls.focused=true
	n.set_manual_sheet(true);n.sheet_limit=deg_to_rad(28.)
	var distance:float=n.miles;var hops:=0;var origin:Vector2i=n.log_distance
	for sec in 1080:
		if sec%360==0:n.select_weather(sec/360,true)
		for j in 4:
			var aim:float=n.wind_dir+1.65
			var turn:=clampf(1.4*angle_difference(n.heading,aim)-2.3*n.yaw_rate,-1.,1.)
			game.drive(.25,turn,0.)
		if n.log_distance!=origin:hops+=1;origin=n.log_distance
		ck(n.pose().is_finite() and n.speed>=0. and n.speed<13.,"passage pose/speed")
	ck((n.miles-distance)*1852.>700. and hops>0,"passage never sailed across a floating origin")
	ck(is_equal_approx(n.sheet_limit,deg_to_rad(28.)),"line length changed during passage")
	ck(is_equal_approx(game.ship.masts[0].mount.rotation.y,n.boom),"actual rig not driven by helm")
	game.instruments()
	ck(game.ui._face.state.helm.manual_sheet and is_equal_approx(game.ui._face.state.helm.sheet_limit,n.sheet_limit),"manual readings missing")
	print("MANUAL_PASSAGE steps=64800 simulated_s=1080 metres=%.1f origin_changes=%d" % [(n.miles-distance)*1852.,hops])
	for player in game.sound.voices.values():player.stop()
	await create_timer(.25).timeout
	game.queue_free();await process_frame;await create_timer(.15).timeout
	print("INTERACTION_SHEET checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
