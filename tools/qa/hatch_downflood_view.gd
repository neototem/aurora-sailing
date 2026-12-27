extends "res://tools/qa/hold_inspection_station.gd"
## Integration gate: MUST have the real companion damage sampler installed.
## No fake fixture, no setting hatch_travel, no manually emitted control signals.
func agree(note:String):
	var d=nav.damage
	var opened:bool=d.hatch_travel>0.
	var angle:=smoothstep(0.,1.,float(d.hatch_travel))*PI*.5
	check(absf(ship.hold_lid.rotation.z-angle)<.000002,note+" lid angle")
	check(ship.hold_lining.visible==opened and ship._hold_mask_on==opened,note+" lining/mask")
	check(ship.is_hold_hatch_open()==d.hatch_target,note+" command")
	if opened:check(game.water.mat.get_shader_parameter("hold_inspect_ocean_mask")==true,note+" live shader")

func run():
	game=load("res://main.tscn").instantiate()
	root.add_child(game);game.set_process(false)
	c=game.camera;ship=game.ship;nav=game.nav;station=c.hold_inspection
	game.voyage.file="qa-hatch-ingress-view-%d.aur"%OS.get_process_id()
	var d=nav.damage
	if not d.has_method("sample_hatch") or not ship._hold_physical:
		check(false,"Integrated fixed-step damage authority is required")
		await finish();return
	var trace:=[]
	for hz:int in [30,60,120]:
		ship.set_hold_hatch_open(true)
		var initial:float=nav.time
		# Repaints, including an arbitrary artistic clock, can never move a lid.
		for j in 5:ship._step_hold_hatch(initial+400.*j)
		check(d.hatch_travel==0. and ship.hold_lid.rotation.z==0.,"render-only advanced lid")
		for frame in int(hz/3):
			game.drive(1./hz,0.,0.);agree("opening %d/%d"%[hz,frame])
		var first:float=d.hatch_travel
		check(absf(first-20.*game.FIXED/.77)<.000001,"wrong opening time at %d"%hz)
		ship.set_hold_hatch_open(false)
		for frame in int(hz/6):
			game.drive(1./hz,0.,0.);agree("closing %d/%d"%[hz,frame])
		check(absf(d.hatch_travel-10.*game.FIXED/.77)<.000001,"reversal jumped at %d"%hz)
		trace.append([hz,first,float(d.hatch_travel)])
		ship.set_hold_hatch_open(true)
		for frame in hz:game.drive(1./hz,0.,0.)
		check(d.hatch_travel==1.,"never fully opened");agree("fully open")
		ship.set_hold_hatch_open(false)
		for frame in hz:game.drive(1./hz,0.,0.)
		check(d.hatch_travel==0.,"never fully closed");agree("fully closed")
	print("HATCH_RENDER fixed phase (Hz, 20 open ticks, 10 reversed ticks) ",trace)
	tap(KEY_E);tick()
	var foot:Vector3=ship.hold_inspect_point()
	var start:float=c.walker.distance_walked
	var reached:=pad_walk(path(c.walker.feet,Vector2(foot.x,foot.z)))
	check(reached and station.at_sill(c),"no genuine helm-to-latch route")
	if not reached:await finish();return
	walked=c.walker.distance_walked-start
	look_to(ship.hold_inspect_prompt_point())
	check(walked>7. and station.available(c),"out of reach")
	var feet:Vector2=c.walker.feet
	var eye:Vector3=c.global_position
	tap(KEY_E)
	check(d.hatch_target and d.hatch_travel==0. and feet==c.walker.feet and eye==c.global_position,"open was not command only")
	tick(4);var partial:float=d.hatch_travel
	tap(KEY_ESCAPE);tap(KEY_E);tick(22)
	check(game.paused and d.hatch_target and d.hatch_travel==partial and not station.hint.visible,"paused input advanced, shut or warned")
	tap(KEY_ESCAPE);tick(27);look_to(ship.hold_inspect_prompt_point())
	check(d.hatch_travel==1. and not ship.hold_hatch_taking_water() and not station.hint.text.contains("переливається"),"dry aperture emitted false warning")
	# Explicit adversarial initial condition (not a natural sea statistic): lower
	# the ship under the genuine CPU sea skin, then drive the normal game once.
	# No fake wave provider, fake last-flow, invented litres, or visual stubbing.
	var dry:Vector3=nav.attitude;var motion:Vector3=nav.motion
	var before:float=d.flood
	nav.attitude.x-=3.5;game.drive(game.FIXED,0.,0.)
	look_to(ship.hold_inspect_prompt_point())
	check(d.last_hatch_flow_m3s>0. and d.flood>before,"fixture failed to overtop a genuinely open sill")
	check(ship.hold_hatch_taking_water() and station.available(c) and station.hint.visible and station.hint.text.contains("переливається"),"missing local real-flow cue")
	var admitted:float=(d.flood-before)*d.MAX_FLOOD_M3*1000.
	nav.attitude=dry;nav.motion=motion;game.drive(game.FIXED,0.,0.);look_to(ship.hold_inspect_prompt_point())
	check(d.flood>0. and d.last_hatch_flow_m3s==0. and not station.hint.text.contains("переливається"),"stale cue for retained water")
	tap(KEY_F5);var saved:float=d.flood
	check(d.hatch_target and FileAccess.file_exists("user://"+game.voyage.file),"saving unexpectedly closed the aperture")
	chord();game.drive(game.FIXED,0.,0.)
	check(not d.hatch_target and d.hatch_travel>0.,"B+A skipped physical closure")
	tap(KEY_F9)
	check(d.hatch_travel==0. and not d.hatch_target and is_equal_approx(d.flood,saved),"accepted F9 did not secure without erasing saved contents")
	agree("F9");check(not ship.hold_hatch_taking_water(),"F9 retained cue")
	ship.set_hold_hatch_open(true);game.drive(.2,0.,0.)
	var wet:float=d.flood;var hull:float=d.hull
	game.remove_child(ship)
	check(wet>0. and d.flood==wet and d.hull==hull and not d.hatch_target and d.hatch_travel==0.,"detach drained or damaged hold, or left hatch open")
	game.add_child(ship);game.draw_world(0.);agree("reattach")
	ship.set_hold_hatch_open(true);game.drive(.2,0.,0.)
	tap(KEY_ESCAPE);game.action("repair")
	check(game.paused and not d.hatch_target and d.hatch_travel==0. and d.flood==0.,"practice repair did not secure & drain")
	agree("repair");check(not ship.hold_hatch_taking_water(),"repair retained cue")
	print("HATCH_VIEW real E/B+A, retained water & crest-only cue; fixture intake_litres=",admitted)
	await finish()
