extends SceneTree
## Exercise the real boot scene, first-person input, measured distance, real heel
## and fittings, and the authoritative per-foot contact sequence. No GPU claims.
const Walker:=preload("res://code/deck_walker.gd")
var checks:=0
var failures:=0
func test(ok:bool,which:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<12:printerr("IMMERSION_DECK: ",which)
func _initialize():call_deferred("run")
func key(k:Key,pressed:bool)->void:
	var e:=InputEventKey.new();e.physical_keycode=k;e.keycode=k;e.pressed=pressed
	Input.parse_input_event(e);Input.flush_buffered_events()
func body()->RefCounted:
	var w:=Walker.new()
	var p:=Vector2(1.8,3.7) # long fitted side deck, not an empty artificial room
	test(w.board(Vector3(p.x,Walker.floor_height(p)+Walker.EYE,p.y)),"fixture not on deck")
	return w
func cruise(hz:int,up:Vector3)->Dictionary:
	var w=body();w.input=Vector2.UP
	for i in hz*3:w.move(1./hz,0.,up)
	return {"d":float(w.distance_walked),"p":Vector2(w.feet),"n":int(w.step_serial),"v":float(w.last_step_speed)}
func run()->void:
	var game=load("res://main.tscn").instantiate();root.add_child(game);game.set_process(false)
	var cam=game.camera;var w=cam.walker
	game.action("camera");game.action("camera");game.drive(0.,0.,0.)
	var at_wheel:Vector3=game.ship.to_local(cam.global_position)
	key(KEY_E,true);key(KEY_E,false);game.draw_world(0.)
	test(cam.walking and cam.free_look,"public E failed")
	test(game.ship.to_local(cam.global_position).distance_to(at_wheel)<.0001,"jumped on entering")
	var ev:=InputEventMouseMotion.new();ev.relative=Vector2(54,-17);ev.screen_relative=ev.relative
	Input.parse_input_event(ev);Input.flush_buffered_events();game._process(1./30.)
	test(absf(angle_difference(cam.yaw,cam.orbit))<.000001 and absf(cam.pitch-cam.tilt)<.000001 and cam.yaw>.05,"mouse response missed first rendered frame")
	var entry_count:int=w.step_serial
	for i in 120:game._process(1./60.)
	test(w.step_serial==entry_count and w.distance_walked==0.,"rocking water generated a footfall")
	# Release capture: stale movement must not move feet before click-to-resume.
	var start:Vector2=w.feet
	cam.set_walk_capture(false);key(KEY_S,true)
	for i in 15:game._process(1./30.)
	key(KEY_S,false)
	test(w.feet.distance_to(start)<.00001,"released first-person cursor still walked")
	cam.set_walk_capture(true)
	var ref:=cruise(60,Vector3.UP);var eco:=cruise(30,Vector3.UP);var fast:=cruise(120,Vector3.UP)
	test(ref.d>3.7 and ref.n>=5 and ref.v>1.3,"walker did not make real alternating contacts")
	test(absf(ref.d-eco.d)<.004 and absf(ref.d-fast.d)<.012 and ref.n==eco.n and fast.n==ref.n,"cadence varies by quality frame rate")
	var uphill:=cruise(60,Vector3(0.,.93969,-.34202).normalized())
	var downhill:=cruise(60,Vector3(0.,.93969,.34202).normalized())
	var crossheel:=cruise(60,Vector3(.34202,.93969,0.).normalized())
	test(uphill.d<downhill.d-.22 and downhill.d<ref.d-.15 and crossheel.d<ref.d-.2,"20-degree live hull tilt did not shorten the step")
	# Isolate walking at the same spot and course: sideways and backwards take
	# shorter deliberate steps, rather than changing the steer or sail command.
	var p0:=Vector2(1.8,3.7)
	var side=body();side.input=Vector2.RIGHT;var back=body();back.input=Vector2.DOWN
	for i in 180:
		side.move(1./60.,-PI*.5);back.move(1./60.,PI)
	test(side.feet.y<p0.y and back.feet.y<p0.y and absf(side.feet.x-p0.x)<.001,"view-relative progress incorrect")
	test(back.distance_walked<side.distance_walked-.14 and side.distance_walked<ref.d-.25,"sidestep/backpedal same as forward stride")
	var probe=body();probe.input=Vector2.RIGHT
	for i in 180:probe.move(1./60.,0.)
	var blocked:Vector2=probe.feet;var n:int=probe.step_serial;var d:float=probe.distance_walked
	for i in 120:probe.move(1./60.,0.)
	test(blocked.x>1.8 and Walker.is_clear(blocked),"real rail collision fixture invalid")
	test(probe.feet.distance_to(blocked)<.001 and probe.distance_walked-d<.001 and probe.step_serial==n and probe.stride_weight<.002,"leaning into hull stored velocity or counted phantom footfalls")
	# Caution-only heel: no physical slide across the deck while feet are planted.
	probe.stop();var rest:Vector2=probe.feet
	for i in 120:probe.move(1./60.,i*.1,Vector3(.5,.86,.12).normalized())
	test(probe.feet==rest and probe.step_serial==n,"idle heel slid soles or generated contacts")
	# Measure added vertical eye travel relative to the dynamic boom-duck eye.
	var walker=body();walker.input=Vector2.UP
	var peak:=0.;var previous:=0;var gaps:Array[float]=[];var old_d:=0.;var min_gap:=100.;var max_gap:=0.
	for i in 185:
		walker.move(1./60.,0.)
		var built:Vector3=walker.local_eye(game.ship,1./60.)
		var neutral:float=Walker.floor_height(walker.feet)+walker.eye_height
		var dip:float=neutral-built.y
		test(dip>=-.000001 and dip<=Walker.MAX_STEP_DIP+.00001,"gait exceeded safe contact bounds")
		peak=maxf(peak,dip)
		if walker.step_serial!=previous:
			var gap:float=walker.distance_walked-old_d;gaps.append(gap);old_d=walker.distance_walked
			test(walker.step_serial==previous+1,"duplicate/omitted alternating footfall")
			test(walker.last_step_speed>0. and walker.last_step_speed<1.49,"invalid completed contact speed")
			min_gap=minf(min_gap,gap);max_gap=maxf(max_gap,gap);previous=walker.step_serial
	test(gaps.size()>=5 and min_gap>.60 and max_gap<.76,"distance-derived stride not human scale")
	test(peak>.006 and peak<.01201,"no restrained weight transfer")
	var projected:Vector3=walker.local_eye(game.ship,0.,0.)
	test(absf(projected.y-(Walker.floor_height(walker.feet)+walker.eye_height))<.00001,"comfort still applied footstep displacement")
	# Retaking a wheel mid-step must preserve the rendered eye, not the standing
	# height. The authentic public deck input is sufficient to make the transfer.
	cam.choose(2);game.draw_world(0.);game.action("deck_walk");game.draw_world(0.)
	key(KEY_D,true)
	for i in 9:game._process(1./60.)
	key(KEY_D,false)
	test(cam.helm_reach(),"fixture walked out of reach")
	var before:Vector3=game.ship.to_local(cam.global_position);var s:int=w.step_serial
	game.action("deck_walk");game.draw_world(0.)
	var held:Vector3=game.ship.to_local(cam.global_position)
	test(not cam.walking and held.distance_to(before)<.0001,"regaining helm changed the rendered eye height")
	game.action("deck_walk");game.draw_world(0.)
	test(w.step_serial==s and game.ship.to_local(cam.global_position).distance_to(held)<.0001,"reboarding reset counter or teleported")
	for v in game.sound.voices.values():v.stop()
	await create_timer(.15).timeout;game.queue_free();await process_frame;await create_timer(.15).timeout
	print("IMMERSION_DECK forward=",ref.d," up20=",uphill.d," down20=",downhill.d," across20=",crossheel.d," step_range=",min_gap,"..",max_gap," peak_dip_m=",peak," contacts=",previous," wall_drift_m=",probe.feet.distance_to(blocked)," checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
