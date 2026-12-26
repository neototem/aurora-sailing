extends "res://tools/qa/working_sheet_station.gd"
## Drive the stock scene and its actual keyboard/gamepad, not an isolated sound engine.
var cap:AudioEffectCapture
var a
func window()->Vector3:
	var deadline:=Time.get_ticks_msec()+330
	while Time.get_ticks_msec()<deadline:await process_frame
	var pcm:=cap.get_buffer(cap.get_frames_available());var peak:=0.;var sq:=0.
	for p in pcm:peak=maxf(peak,maxf(absf(p.x),absf(p.y)));sq+=p.length_squared()
	return Vector3(pcm.size(),peak,sqrt(sq/maxf(1.,2.*pcm.size())))
func hit(id:int)->bool:
	var n:int=a.counts[id]
	for i in 80:
		tick()
		if a.counts[id]>n:return true
	return false
func hits()->int:return a.counts[4]+a.counts[5]
func quiet_after_change(label:String,old:int):
	tick(18)
	check(hits()==old,label+" emitted new sheet contact")
	check(not a.voices[4].playing and not a.voices[5].playing,label+" left a voice active")
func engage():
	point_to_line();tap(KEY_E);tick()
	check(station.gripping,"failed to acquire working end")
func run():
	game=preload("res://main.tscn").instantiate();root.add_child(game);game.set_process(false)
	root.audio_listener_enable_3d=true
	c=game.camera;ship=game.ship;nav=game.nav;station=c.sheet_station;real=true
	game.voyage.file="qa-deckwork-sheet-%d.aur"%OS.get_process_id()
	var sound=game.sound
	AudioServer.add_bus();var silent:=AudioServer.bus_count-1
	AudioServer.set_bus_name(silent,"SheetAmbienceMuted");AudioServer.set_bus_mute(silent,true)
	for p in sound.voices.values():p.bus=AudioServer.get_bus_name(silent)
	var bus:=AudioServer.get_bus_index(sound.mix_bus)
	check(bus>0 and AudioServer.get_bus_effect(bus,0) is AudioEffectHardLimiter,"missing real per-game limiter")
	cap=AudioEffectCapture.new();cap.buffer_length=1.;AudioServer.add_bus_effect(bus,cap)
	game.action("weather0");tick(30)
	check(ship.station_foley==null,"idle ship allocated station observer")
	approach()
	for p in sound._shoe_voices:p.bus=AudioServer.get_bus_name(silent)
	engage();a=ship.station_foley
	if not is_instance_valid(a):printerr("fresh sheet-only use never wakened observer");quit(1);return
	check(a.voices.is_empty() and not nav.manual_sheet,"grip alone allocated or moved anything")
	# Drain unrelated pre-approach sound before sampling the sheet-only bus.
	await window();cap.clear_buffer();var idle:Vector3=await window()
	check(idle.x>1024 and idle.y<.0001,"stationary grip emitted PCM: %s"%idle)
	key(KEY_K,true);var pre:float=nav.sheet_limit
	cap.clear_buffer()
	check(hit(5) and nav.manual_sheet and a.counts[4]==0,"no routed ease, or wrong direction")
	var payout:Vector3=await window()
	check(payout.y<.65 and payout.z>.00006,"missing/clipped sampled easing: %s"%payout)
	key(KEY_K,false);tick()
	var nn:=hits();tick(50);check(hits()==nn,"held length but heard running line")
	await window();cap.clear_buffer();var belayed:Vector3=await window()
	check(belayed.x>1024 and belayed.y<.0001,"idle accepted setting still mixing")
	key(KEY_J,true);var old:float=nav.sheet_limit
	cap.clear_buffer()
	check(hit(4) and nav.sheet_limit<old,"actual J did not haul line")
	var haul:Vector3=await window()
	check(haul.y<.65 and haul.z>.00006,"missing/clipped sampled hauling: %s"%haul)
	for id in [4,5]:
		var v:AudioStreamPlayer3D=a.voices[id]
		check(v.stream is AudioStreamWAV and v.stream.format==AudioStreamWAV.FORMAT_16_BITS and v.stream.mix_rate==24000 and not v.stream.stereo and not v.stream.loop_mode and v.bus==sound.mix_bus and v.get_parent()==sound and v.max_polyphony==1,"unbounded, looping, or nonspatial sheet cue")
		check(v.position.distance_to(station.rig.winch)<.00001 and v.global_position.distance_to(ship.to_global(station.rig.winch))<.002,"source not at loaded tackle tail")
	tick(300);var n:=hits()
	check(absf(nav.sheet_limit-nav.SHEET_CLOSE)<.00001,"did not reach physical tight stop")
	quiet_after_change("held J at hard stop",n);key(KEY_J,false)
	pad(JOY_BUTTON_B,true);pad(JOY_BUTTON_DPAD_DOWN,true)
	check(hit(5),"gamepad payout did not run tackle")
	pad(JOY_BUTTON_DPAD_DOWN,false);pad(JOY_BUTTON_DPAD_UP,true)
	check(hit(4),"gamepad haul did not reverse the cue")
	pad(JOY_BUTTON_DPAD_UP,false);pad(JOY_BUTTON_B,false)
	n=hits();nav.pos+=Vector2(4013,-3090);game.recenter();game.draw_world(0.);game.draw_world(0.)
	check(hits()==n and station.gripping,"rebase/duplicate draw became sheet contact")
	tick();key(KEY_K,true);check(hit(5),"new post-rebase payout failed")
	game.muted=true;n=hits();quiet_after_change("mute with K accepted",n)
	key(KEY_K,false);game.muted=false;quiet_after_change("unmute at rest",n)
	var pilot_start:float=nav.sheet_limit
	game.action("pilot");key(KEY_K,true);quiet_after_change("autopilot",n)
	check(game.pilot.active and nav.sheet_limit>pilot_start,"pilot silence test did not include accepted motion")
	key(KEY_K,false);game.action("pilot");tick()
	key(KEY_J,true);check(hit(4),"manual hauling after pilot failed");key(KEY_J,false)
	tap(KEY_E);n=hits();quiet_after_change("released station",n)
	engage();key(KEY_J,true);tap(KEY_TAB);quiet_after_change("route chart",n);key(KEY_J,false)
	tap(KEY_TAB);tick();engage();key(KEY_K,true);check(hit(5),"re-grip did not sound")
	tap(KEY_ESCAPE);n=hits();quiet_after_change("pause",n);key(KEY_K,false);tap(KEY_ESCAPE);tick()
	engage();tap(KEY_F5);key(KEY_J,true);check(hit(4),"pre-restore haul failed");key(KEY_J,false)
	tap(KEY_F9);n=hits();quiet_after_change("load restored line without a sailor",n)
	check(not c.walking and not station.gripping,"save/load restored a working grip")
	tap(KEY_R);approach();engage();key(KEY_K,true);check(hit(5),"post-restore physical approach failed")
	c.walker.feet=Vector2(c.BOW_EYE.x,c.BOW_EYE.z)
	n=hits();quiet_after_change("out of reach",n);key(KEY_K,false)
	tap(KEY_R);approach();engage();key(KEY_J,true);check(hit(4),"remote-view preparation failed")
	tap(KEY_C);n=hits();quiet_after_change("camera switch with input held",n);key(KEY_J,false)
	check(not station.gripping and a.voices.size()==2,"unexpected mixer growth or remote grip")
	# Restore the identical saved voyage before each render-rate profile.
	var by_rate:=[]
	for hz:int in [30,60,120]:
		tap(KEY_F9);approach();engage()
		var before:=hits();var start:float=nav.sheet_limit
		key(KEY_K,true);tick(roundi(.1*hz),1./hz)
		check(hits()==before+1 and nav.sheet_limit>start,"short accepted tug lost or spammed at %d Hz"%hz)
		tick(roundi(.7*hz),1./hz);key(KEY_K,false);tick()
		by_rate.append(hits()-before)
	check(by_rate[0]==by_rate[1] and by_rate[1]==by_rate[2],"cadence tied to render rate: %s"%str(by_rate))
	print("SHEET_FOLEY contacts per 0.8s at 30/60/120 Hz=",by_rate)
	print("SHEET_FOLEY checks=",checks," failures=",errors," idle/ease/haul/belayed(frames,peak,rms)=",[idle,payout,haul,belayed]," count=",a.counts," initial=",pre)
	for suffix in ["",".bak",".tmp"]:
		if FileAccess.file_exists("user://"+game.voyage.file+suffix):DirAccess.remove_absolute("user://"+game.voyage.file+suffix)
	game.queue_free();await process_frame;await create_timer(.1).timeout
	AudioServer.remove_bus(AudioServer.get_bus_index("SheetAmbienceMuted"))
	quit(0 if errors==0 else 1)
