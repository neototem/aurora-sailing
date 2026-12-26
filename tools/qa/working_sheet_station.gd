extends "res://tools/qa/seamanship_pump_deck.gd"
## Real game entry, physical keys, captured mouse, SDL events and the fixed
## physics. F5/F9 use a private process-specific test slot even without --qa.
const DT:=1./60.
var station
var goal_heading:=0.
func tick(n:=1,dt:=DT):
	for i in n:game._process(dt)
func point_to_line():
	# Invert the same stabilised deck/view projection, then let the ordinary
	# captured mouse input and its downward pitch stop position the eye.
	var vessel:Basis=Basis(Vector3.UP,-nav.heading)*Basis(Vector3.RIGHT,c._pitch_sea*.64*c._hull_follow)*Basis(Vector3.BACK,c.roll*.36*c._hull_follow)
	var d:Vector3=vessel.inverse()*(ship.to_global(ship.masts[0].winch)-c.global_position).normalized()
	var e:=InputEventMouseMotion.new()
	e.relative=Vector2(wrapf(atan2(d.x,-d.z)-c.orbit,-PI,PI)/.00281,-(asin(d.y)+c.eye_bias-c.tilt)/.0029)
	e.screen_relative=e.relative;Input.parse_input_event(e);Input.flush_buffered_events();game.draw_world(0.)
func approach():
	tap(KEY_E);game.draw_world(0.)
	check(c.walking and c.helm_reach() and not station.reachable(c),"entry E failed to leave wheel or duplicate hot spot")
	key(KEY_D,true)
	for i in 110:
		tick()
		if c.walker.feet.x>.93:break
	key(KEY_D,false);tick(12);point_to_line()
	check(not c.helm_reach() and station.reachable(c) and station.facing(c),"physical starboard approach from wheel failed")
func physics_trial(k:Key)->PackedFloat64Array:
	tap(KEY_F9);approach();tap(KEY_E)
	check(station.gripping,"trial did not engage the actual working end")
	key(k,true)
	for i in 270:nav.heading=goal_heading;tick()
	key(k,false)
	for i in 120:nav.heading=goal_heading;tick(1,.1)
	var r:=PackedFloat64Array([rad_to_deg(nav.sheet_limit),rad_to_deg(absf(nav.boom)),nav.helm_readings().load,nav.speed,rad_to_deg(absf(nav.attitude.z))])
	check(absf(ship.masts[0].mount.rotation.y-nav.boom)<.0001 and absf(ship.masts[1].mount.rotation.y-.773*nav.boom)<.0001,"visible booms did not follow shared simulated setting")
	return r
func run():
	game=preload("res://main.tscn").instantiate();root.add_child(game);game.set_process(false)
	c=game.camera;ship=game.ship;nav=game.nav;station=c.sheet_station;real=true
	game.voyage.file="qa-working-sheet-%d.aur"%OS.get_process_id()
	goal_heading=nav.wind_dir+PI-1.25;nav.heading=goal_heading;nav.speed=4.
	game.draw_world(0.)
	var line:Vector3=ship.masts[0].winch
	var tail:MeshInstance3D=ship.masts[0].sheet_tail
	check(tail.visible and (tail.position+.5*tail.basis.y).distance_to(line)<.00001,"interaction point not installed sheet tail endpoint")
	tap(KEY_E);game.draw_world(0.)
	key(KEY_J,true);tick(3);key(KEY_J,false)
	check(not nav.manual_sheet and not station.gripping,"remote sheet on walking entry")
	tap(KEY_E);check(not c.walking and c.view==2,"wheel E got stolen by sheet")
	approach();var feet:Vector2=c.walker.feet
	check(station.hint!=null and station.hint.visible and station.hint.layers==4,"no local cue or visible to reflection")
	tap(KEY_H);game.draw_world(0.);check(not station.hint.visible,"H did not hide cue")
	tap(KEY_H);game.draw_world(0.)
	var e:=InputEventMouseMotion.new();e.relative=Vector2(0,-800);e.screen_relative=e.relative
	Input.parse_input_event(e);Input.flush_buffered_events();game.draw_world(0.);tap(KEY_E)
	check(not station.gripping,"blind acquisition of low working end")
	point_to_line();chord()
	check(station.gripping and not nav.manual_sheet,"taking line changed assist or B+A fell through")
	key(KEY_K,true);tick(1,.1);key(KEY_K,false)
	var first:float=nav.sheet_limit
	key(KEY_J,true);tick(2,.05);key(KEY_J,false)
	check(nav.manual_sheet and absf(first-nav.sheet_limit-nav.SHEET_RATE*.1)<.00001,"physical K/J not routed once per fixed step")
	var w:int=nav.weather;var light:int=game.light_mode;var held:float=nav.sheet_limit
	pad(JOY_BUTTON_B,true);pad(JOY_BUTTON_DPAD_DOWN,true);tick(1,.1)
	check(absf(nav.sheet_limit-held-nav.SHEET_RATE*.1)<.00001 and nav.weather==w,"pad ease switched weather or wrong rate")
	pad(JOY_BUTTON_DPAD_DOWN,false);pad(JOY_BUTTON_DPAD_UP,true);tick(1,.1);pad(JOY_BUTTON_DPAD_UP,false);pad(JOY_BUTTON_B,false)
	check(absf(nav.sheet_limit-held)<.00001 and game.light_mode==light and c.walker.feet==feet,"pad haul changed light/walk")
	nav.pos+=Vector2(1031,-901);game.recenter();game.draw_world(0.)
	check(station.gripping and station.reachable(c) and c.walker.feet==feet,"origin rebase lost ship-local grip")
	tap(KEY_E);check(not station.gripping and nav.manual_sheet and absf(nav.sheet_limit-held)<.00001,"letting go did not belay sheet")
	point_to_line();tap(KEY_E);key(KEY_J,true);key(KEY_D,true);tick()
	key(KEY_J,false);key(KEY_D,false);tick(12)
	check(not station.gripping and absf(nav.sheet_limit-held)<.00001 and absf(nav.rudder)<.00001,"first movement frame still trimmed or steered")
	point_to_line();tap(KEY_E);tap(KEY_ESCAPE)
	check(game.paused and not station.gripping and not station.hint.visible,"pause retained grip")
	tap(KEY_ESCAPE);tick();point_to_line();chord();tap(KEY_TAB)
	check(game.chart.visible and not station.gripping,"chart retained grip")
	key(KEY_J,true);tick();key(KEY_J,false);check(absf(nav.sheet_limit-held)<.00001,"chart input trimmed sheets")
	tap(KEY_TAB);tick();point_to_line();chord();c._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not station.gripping and not c.free_look,"focus loss retained grip")
	c.set_walk_capture(true);game.draw_world(0.);point_to_line();tap(KEY_E)
	c.walker.feet=Vector2(c.BOW_EYE.x,c.BOW_EYE.z) # invalid remote pose, not an approach
	key(KEY_K,true);tick();key(KEY_K,false)
	check(not station.gripping and absf(nav.sheet_limit-held)<.00001,"out-of-range hand kept moving sheet")
	tap(KEY_R);approach();tap(KEY_E)
	check(station.gripping,"actual approach after reset lost grip")
	tap(KEY_F5);check(FileAccess.file_exists("user://"+game.voyage.file),"physical F5 did not save")
	key(KEY_K,true);tick(1,.1);key(KEY_K,false);tap(KEY_F9)
	check(not c.walking and not station.gripping and nav.manual_sheet and absf(nav.sheet_limit-held)<.00001,"F9 grip persisted or saved line changed")
	var tight:=physics_trial(KEY_J);var loose:=physics_trial(KEY_K)
	check(tight[0]<3.01 and loose[0]>84.99 and loose[1]>tight[1]+15.,"sheet settings did not reach different boom angles")
	check(absf(loose[2]-tight[2])>.1 and absf(loose[3]-tight[3])>.1,"matching reached conditions show no sail load/speed change")
	print("SHEET_STATION line=",line," stance=",feet," reach_m=",feet.distance_to(Vector2(line.x,line.z))," [limit_deg,boom_deg,load,speed_m_s,heel_deg] hauled=",tight," eased=",loose)
	chord();check(not station.gripping and c.walking,"release B+A left station control active")
	for hz in [30,120]:
		tap(KEY_F9);approach();tap(KEY_E)
		var old:float=nav.sheet_limit
		key(KEY_J,true);tick(hz/2,1./hz);key(KEY_J,false)
		check(absf(old-nav.sheet_limit-nav.SHEET_RATE*.5)<.00001,"render rate changed physical sheet rate at %d Hz"%hz)
	tap(KEY_C);check(not station.gripping and not station.hint.visible,"C left grip or hint behind")
	for suffix in ["",".bak",".tmp"]:
		if FileAccess.file_exists("user://"+game.voyage.file+suffix):DirAccess.remove_absolute("user://"+game.voyage.file+suffix)
	for voice in game.sound.voices.values():voice.stop()
	await create_timer(.16).timeout;game.queue_free();await process_frame;await create_timer(.1).timeout
	print("SHEET_STATION checks=",checks," failures=",errors)
	quit(0 if errors==0 else 1)
