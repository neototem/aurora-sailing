extends "res://tools/qa/damagecontrol_mat_deck.gd"
const DT:=1./60.
var cap:AudioEffectCapture
func capture_window()->Vector3:
	var deadline:=Time.get_ticks_msec()+320
	while Time.get_ticks_msec()<deadline:await process_frame
	var pcm:=cap.get_buffer(cap.get_frames_available());var peak:=0.;var sq:=0.
	for p in pcm:peak=maxf(peak,maxf(absf(p.x),absf(p.y)));sq+=p.length_squared()
	return Vector3(pcm.size(),peak,sqrt(sq/maxf(1.,2.*pcm.size())))
func next_hit(a,id:int,limit:int)->bool:
	var before:int=a.counts[id]
	for n in limit:
		game._process(DT)
		if a.counts[id]>before:return true
	return false
func run():
	game=preload("res://main.tscn").instantiate();root.add_child(game);game.set_process(false)
	root.audio_listener_enable_3d=true
	var sound=game.sound;c=game.camera;ship=game.ship;nav=game.nav;real=true
	var d=nav.damage
	AudioServer.add_bus()
	var silent:=AudioServer.bus_count-1
	AudioServer.set_bus_name(silent,"StationAmbienceMuted");AudioServer.set_bus_mute(silent,true)
	for p in sound.voices.values():p.bus=AudioServer.get_bus_name(silent)
	cap=AudioEffectCapture.new();cap.buffer_length=.9
	AudioServer.add_bus_effect(AudioServer.get_bus_index(sound.mix_bus),cap)
	for i in 150:game._process(DT)
	cap.clear_buffer()
	var idle:Vector3=await capture_window()
	check(idle.x>1024 and idle.y<.0001 and ship.station_foley==null,"idle scene allocated station audio/mixed PCM")
	game.action("weather0");game.action("camera");game.action("camera");game.draw_world(0.);tap(KEY_E);render()
	var pump:Vector3=ship.bilge_interaction_point()
	check(c.walking and walk_to(path(c.walker.feet,Vector2(pump.x,pump.z))),"pump approach failed")
	face();tap(KEY_E);game._process(DT)
	var a=ship.station_foley
	if not is_instance_valid(a):printerr("no station observer");quit(1);return
	check(d.pump_active and next_hit(a,0,150),"no mechanical stroke after actual E")
	cap.clear_buffer();var dry:Vector3=await capture_window()
	check(dry.z>.00005 and dry.y<.6,"dry mechanism did not mix cleanly")
	for i in 150:game._process(DT)
	check(a.counts[1]==0 and a.counts[0]>=2 and not a.voices.has(1),"dry pump played water")
	d.flood=.01 # Retained water only; no structural damage needed for this control fixture.
	cap.clear_buffer()
	check(next_hit(a,1,150) and d.last_pump_flow_m3s>0.,"no positive actual discharge at splash")
	var wet:Vector3=await capture_window()
	check(wet.z>.00005 and wet.y<.65,"wet discharge absent/clipped")
	check(a.voices[0].position.distance_to(ship.BILGE_FOOT+ship.BILGE_PIVOT)<.001 and a.voices[1].position.distance_to(ship.BILGE_FOOT+Vector3(-.199,.332,0.))<.001 and a.voices[1].bus==sound.mix_bus,"pump source not physical or bypassed limiter")
	tap(KEY_H)
	var n0:int=a.counts[0]
	check(next_hit(a,0,150) and game.hidden,"hiding instruments disabled diegetic station sound")
	game.muted=true;game._process(DT)
	var saved:=PackedInt32Array(a.counts)
	for i in 240:game._process(DT)
	check(a.counts==saved and not a.voices[0].playing and not a.voices[1].playing,"muted playback/backlog")
	game.muted=false;game._process(DT);check(a.counts==saved,"stale event after unmute")
	game.action("pause");game._process(DT);game.action("resume");game._process(DT)
	check(not d.pump_active and a.counts==saved,"pause/resume replayed a stroke")
	nav.pos+=Vector2(4000,-3000);game.recenter();game.draw_world(0.);game.draw_world(0.)
	check(a.counts==saved,"rebase/redraw made a sound")
	tap(KEY_H);d.hull=.42
	# Use normal navigation/controls to slow, then walk to the real rail station.
	calm();sight_line();tap(KEY_E)
	check(d.mat_working and next_hit(a,2,250),"rope did not run on an actual haul")
	cap.clear_buffer();var pull:Vector3=await capture_window()
	check(pull.z>.00005 and pull.y<.6 and a.voices[2].position==ship.mat_prompt_point(),"haul absent or not at port rail")
	chord();var stop_at:float=d.mat_progress;var n:int=a.counts[2]
	for i in 100:game._process(DT)
	check(not d.mat_working and a.counts[2]==n and is_equal_approx(stop_at,d.mat_progress),"belayed line sounded while stationary")
	# Stage a near-deployed mat and hazardous speed for this tear-only fixture.
	d.mat_progress=.99;nav.speed=8.;game._process(DT)
	check(next_hit(a,3,300),"peeling actual mat produced no tension release")
	cap.clear_buffer();var slip:Vector3=await capture_window()
	check(slip.z>.00005 and slip.y<.65 and not d.mat_working,"slip absent/clipped")
	game.action("pause");game.action("repair");var snap:=PackedInt32Array(a.counts)
	for i in 60:game._process(DT)
	game.action("resume");game._process(DT)
	check(a.counts==snap and d.mat_progress==0.,"practice repair sounded like streamed canvas")
	check(a.voices.size()==4,"more than four lazy sources")
	for v in a.voices.values():
		check(v is AudioStreamPlayer3D and v.stream is AudioStreamWAV and not v.stream.stereo and v.stream.mix_rate==24000 and v.bus==sound.mix_bus and v.get_parent()==sound,"non-spatial/nonlocal/wrong bus")
		v.stop()
	# Leave the test-only bus intact until scene teardown to avoid remapping.
	print("STATION_FOLEY checks=",checks," fail=",errors," idle/dry/wet/haul/slip (frames,peak,rms) ",[idle,dry,wet,pull,slip]," counts=",a.counts," hide_baseline=",n0)
	game.queue_free();await process_frame;await create_timer(.15).timeout
	AudioServer.remove_bus(AudioServer.get_bus_index("StationAmbienceMuted"))
	quit(0 if errors==0 else 1)
