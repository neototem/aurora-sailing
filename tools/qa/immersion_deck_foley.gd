extends SceneTree
## Run Godot headless with --audio-driver Dummy; this reads actual mixed PCM,
## not a volume slider. Checks both full game controls and the spatial emitters.
var checks:=0
var fail:=0
var cap:AudioEffectCapture
const DT:=1./60.
func ck(ok:bool,label:String):
	checks+=1
	if not ok:fail+=1;printerr("DECK_FOLEY: ",label)
func _initialize():call_deferred("run")
func key(k:Key,on:bool):
	var e:=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=on
	Input.parse_input_event(e);Input.flush_buffered_events()
func mixed() -> Vector3:
	var deadline:=Time.get_ticks_msec()+310
	while Time.get_ticks_msec()<deadline:await process_frame
	var b:=cap.get_buffer(cap.get_frames_available());var peak:=0.;var energy:=0.
	for x in b:
		peak=maxf(peak,maxf(absf(x.x),absf(x.y)));energy+=x.length_squared()
	return Vector3(b.size(),peak,sqrt(energy/maxf(1.,2.*b.size())))
func run():
	var game=preload("res://main.tscn").instantiate()
	root.add_child(game);game.set_process(false)
	root.audio_listener_enable_3d=true
	var sound=game.sound
	var w=game.camera.walker
	game.apply_quality()
	ck(sound._shoe_voices.size()==0,"Idle crane owns no playing shoe voices")
	# Original horizon recordings run on a test-only inaudible bus. Leave boot
	# emitters on their actual scene bus and post-limiter measurement tap.
	AudioServer.add_bus()
	var silent:=AudioServer.bus_count-1
	AudioServer.set_bus_name(silent,"BackgroundMutedForSoleQA")
	AudioServer.set_bus_mute(silent,true)
	for player in sound.voices.values():player.bus=AudioServer.get_bus_name(silent)
	cap=AudioEffectCapture.new();cap.buffer_length=.7
	AudioServer.add_bus_effect(AudioServer.get_bus_index(sound.mix_bus),cap)
	game.camera.choose(2);game.draw_world(0.)
	key(KEY_E,true);key(KEY_E,false)
	game._process(DT)
	ck(game.camera.walking and sound._foot_valid,"E enters actual step observer")
	var anchor:Vector2=w.feet
	var initial_serial:int=w.step_serial if "step_serial" in w else -1
	for i in 120:game._process(DT)
	ck(sound.foot_contacts==0 and w.feet==anchor,"moving/rolling hull must not invent steps")
	cap.clear_buffer()
	var quiet:Vector3=await mixed()
	ck(quiet.y<.0001 and sound._shoe_voices.is_empty(),"stationary isolated deck is silent, no active/mixed shoe voice")
	key(KEY_D,true)
	for i in 250:game._process(DT)
	var hits:int=sound.foot_contacts
	var pos:Vector2=w.feet
	if initial_serial>=0:ck(hits==int(w.step_serial)-initial_serial,"audio and embodied gait agree exactly on contact count")
	ck(hits>=1 and pos.distance_to(anchor)>.65,"D actually crossed the deck and struck boards")
	for i in 90:game._process(DT)
	ck(w.feet.distance_to(pos)<.0002 and sound.foot_contacts==hits,"pushing the collision rail makes no further sounds")
	key(KEY_D,false)
	ck(sound._shoe_voices.size()==3,"at most two soles and one wet texture")
	# Drive back to the other rail at normal speed. Capture immediately at an actual step.
	key(KEY_A,true)
	for i in 300:
		game._process(DT)
		if sound.foot_contacts>hits:break
	key(KEY_A,false)
	ck(sound.foot_contacts==hits+1,"first reverse foot plant is exactly one event")
	# Concrete file fingerprints: no protected recording or runtime oscillator.
	for clip in sound.BOOTS+sound.FILM:
		ck(clip is AudioStreamWAV and clip.format==AudioStreamWAV.FORMAT_16_BITS and not clip.stereo and clip.mix_rate==24000 and clip.get_length()<.24,"small mono, 24kHz contact asset")
	cap.clear_buffer()
	var dry:Vector3=await mixed()
	ck(dry.x>=1024 and dry.z>.00005 and dry.y<.75,"real dry heel mixed non-silent, unclipped")
	var stationary:int=sound.foot_contacts
	game.action("pause")
	for i in 30:game._process(DT)
	game.action("resume")
	game.camera.walker.stop()
	game._process(DT)
	ck(sound.foot_contacts==stationary,"resume did not emit missed foot plants")
	# Compare true physical runout rather than a storm preset/incorrect side.
	var wash=game.waterline.deck
	wash.active=false
	ck(sound.contact_film(wash,Vector2.ZERO)==Vector2.ZERO,"no fictitious film on dry timber")
	wash.active=true;wash.film.fill(0.);wash.damp.fill(0.)
	for i in wash.STATIONS:
		wash.film[i]=1.55;wash.damp[i]=2.05
	var mid:int=wash.STATIONS/2
	var xx:float=absf(wash.rail[mid].x)
	var z:float=wash.rail[mid].z
	var wet:=Vector2(-xx+.5,z)
	ck(sound.contact_film(wash,wet).x>.99 and sound.contact_film(wash,Vector2(-wet.x,wet.y)).x<.01,"salt swish only on overtopped port boards")
	var damp:Vector2=sound.contact_film(wash,Vector2(-xx+1.70,z))
	ck(damp.x<.01 and damp.y>.99,"residual damp footprint has no free sheet")
	# Test a real player-local step with the film overtopping both rails here.
	for i in wash.film.size():wash.film[i]=10.;wash.damp[i]=10.
	var fields=game.nav
	for i in 60:
		sound.update_sound(DT,fields.time,fields.speed,fields.wind,fields.storm,fields.canvas,fields.attitude.z,fields.impact,true,false,false)
	cap.clear_buffer()
	var feet_pos:Vector2=w.feet
	sound._contact(feet_pos,0.,0,1.48)
	var p=sound._shoe_voices[0]
	ck(sound.last_foot_wet>.99 and sound._shoe_voices[2].playing,"actual standing film plays second transient layer")
	ck(p.stream in sound.BOOTS and p.position.y>1. and p.global_position.distance_to(game.camera.global_position)<2.8,"positional foot is at the real planks below the listener")
	var clip_prev=p.stream
	var film_prev=sound._shoe_voices[2].stream
	var soaked:Vector3=await mixed()
	ck(soaked.x>=1024 and soaked.z>.00005 and soaked.y<.75,"real layered wet step mixed without clipping")
	sound._contact(feet_pos,0.,0,1.48)
	ck(p.stream!=clip_prev and sound._shoe_voices[2].stream!=film_prev,"no immediate acoustic sample repeat")
	var total:int=sound.foot_contacts
	game.muted=true
	key(KEY_D,true)
	for i in 90:game._process(DT)
	key(KEY_D,false)
	ck(sound.foot_contacts==total and sound.sleeping and not sound._shoe_voices[0].playing,"muted walking emits no samples")
	game.muted=false;game._process(DT)
	game.nav.pos=Vector2(1200.,900.);game.recenter();game._process(DT)
	ck(sound.foot_contacts==total,"unmute and world rebase do not create a phantom heavy step")
	AudioServer.remove_bus(silent)
	game.queue_free();await process_frame;await process_frame
	await create_timer(.18).timeout
	print("AURORA_DECK_FOLEY checks=",checks," failed=",fail," stopped=",quiet," dry=",dry," wet=",soaked," (frames,peak,RMS) contacts to rail=",hits)
	quit(1 if fail else 0)
