extends "res://tools/qa/seamanship_pump_deck.gd"
## One live water contact plus controlled dry/wet/heeled repeatable routes.
## Only the controlled A/B front fixture fills the station arrays directly.
func excursion(wash,p:Vector2,up:Vector3,hz:int)->Dictionary:
	var w=Walker.new();w.wash=wash
	check(w.board(Vector3(p.x,Walker.floor_height(p)+Walker.EYE,p.y)),"stance starts on real side deck")
	w.input=Vector2.UP
	var contacts:int=0
	var stamp:=0.
	var spacing:float=0.
	for i in hz*3:
		w.move(1./hz,0.,up)
		if w.step_serial!=contacts:
			if contacts>0:spacing+=w.distance_walked-stamp
			stamp=w.distance_walked;contacts=w.step_serial
	return {"m":w.distance_walked,"speed":w.velocity.length(),"step":spacing/maxf(1.,contacts-1.),"n":contacts}
func run():
	game=load("res://main.tscn").instantiate();root.add_child(game);game.set_process(false)
	c=game.camera;ship=game.ship;nav=game.nav
	c.choose(2);game.draw_world(0.);tap(KEY_E)
	var w=c.walker;var d=game.waterline.deck
	check(c.walking and w.wash==d,"E enters with real deck contact bound")
	var fixture=preload("res://code/deck_wash.gd").new()
	# Separate arrays on the same real rail; never replace a game texture.
	fixture.rail=d.rail.duplicate();fixture.film=d.film.duplicate();fixture.damp=d.damp.duplicate()
	fixture.film.fill(0.);fixture.damp.fill(0.)
	var p:=Vector2(1.8,3.7);var up:=Vector3.UP
	var bare:=excursion(null,p,up,60)
	var dry:=excursion(fixture,p,up,60)
	check(dry==bare,"dry camera and isolated baseline differ")
	fixture.active=true
	for i in fixture.STATIONS:
		fixture.damp[i+fixture.STATIONS]=2.1
	var mild:=excursion(fixture,p,up,60)
	for i in fixture.STATIONS:
		fixture.film[i+fixture.STATIONS]=2.1
	var soaked:=excursion(fixture,p,up,60)
	check(dry.m>mild.m and mild.m>soaked.m and soaked.m>.62*dry.m,"free sheet or damp wood pace out of bounds")
	check(dry.step>mild.step and mild.step>soaked.step and soaked.n>=4,"shorter wet support was not distance-based")
	check(fixture.sole_cover(Vector2(-1.8,.1))==Vector2.ZERO and fixture.sole_cover(Vector2(1.8,.1))==Vector2.ONE,"flooded bank mirrored")
	check(fixture.sole_cover(Vector2(5.,.1))==Vector2.ZERO and fixture.sole_cover(Vector2(0.,23.))==Vector2.ZERO,"water outside planks")
	var slant:=Vector3(.34202,.93969,0.).normalized()
	var heel_dry:=excursion(null,p,slant,60)
	var heel_wet:=excursion(fixture,p,slant,60)
	check(heel_wet.m/heel_dry.m<soaked.m/dry.m-.045 and heel_wet.m/heel_dry.m>.59,"heel does not change grip reserve")
	var eco:=excursion(fixture,p,up,30);var fast:=excursion(fixture,p,up,120)
	check(absf(eco.m-soaked.m)<.003 and absf(fast.m-soaked.m)<.008 and eco.n==fast.n,"cadence depends on frame tier")
	var wall=Walker.new();wall.wash=fixture;wall.board(Vector3(1.8,3.5,3.7));wall.input=Vector2.RIGHT
	for i in 260:wall.move(1./60.,0.,slant)
	var a:Vector2=wall.feet;var ticks:int=wall.step_serial
	for i in 180:wall.move(1./60.,0.,slant)
	check(wall.feet==a and wall.step_serial==ticks,"wet rail creates phantom steps")
	wall.stop()
	for i in 120:wall.move(1./60.,i*.01,slant)
	check(wall.feet==a and wall.step_serial==ticks,"idle stance drifts on wet heel")

	# Let the existing drainage solver retreat under the stationary boots. One
	# state transition per step isn't assumed; even damp grip recovers to dry.
	var still=Walker.new();still.wash=fixture
	still.board(Vector3(p.x,Walker.floor_height(p)+Walker.EYE,p.y))
	var wet_risk:float=still.wet_caution(Vector2.RIGHT,Vector2.ZERO,Vector2.UP)
	var saw_damp:=false;var last_risk:=wet_risk
	for t in 400:
		for idx in range(fixture.STATIONS,2*fixture.STATIONS):
			fixture.advance_station(idx,.1,-.1,.04)
		var risk:float=still.wet_caution(Vector2.RIGHT,Vector2.ZERO,Vector2.UP)
		if risk>=.055 and risk<=.065:saw_damp=true
		check(risk<=last_risk+.0001,"drainage increased caution on a stationary patch")
		last_risk=risk
	check(saw_damp and wet_risk>.23 and last_risk==0.,"film did not transition through residual damp to dry")
	check(still.feet==p and still.step_serial==0,"sampling a retreating front moved the observer")

	# Unmodified real gale, from the normal wheel. Choose reachable walking
	# boards from an actual wave event (no offset to sea height or hull).
	game.nav.select_weather(2,true)
	var wet_local:=Vector2.ZERO;var stamp:=0.
	var found:=false
	for i in 2700:
		game.drive(1./60.,0.,0.)
		if i%6!=5 or not d.active:continue
		for j in d.rail.size():
			var x:float=d.rail[j].x;var z:float=d.rail[j].z
			for inset:float in [.45,.65,.85]:
				var pt:=Vector2(x-signf(x)*inset,z)
				if absf(pt.x)<.5 or not w.can_stand(pt) or not w.can_stand(pt+Vector2.UP*.1):continue
				if d.sole_cover(pt).x>.98 and d.sole_cover(Vector2(-pt.x,pt.y)).x<.02:
					wet_local=pt;found=true;break
			if found:break
		if found:stamp=game.nav.time;break
	check(found,"no natural wetted sole on a reachable deck cell in shipped gale")
	var route:=path(w.feet,wet_local)
	check(found and not route.is_empty() and walk_to(route),"did not physically traverse deck to true storm contact")
	var before:Vector2=w.feet;var dry_twin=Walker.new()
	dry_twin.board(Vector3(before.x,Walker.floor_height(before)+Walker.EYE,before.y));dry_twin.input=Vector2.UP
	var mark:Vector2=d.sole_cover(before)
	var credit:int=w.step_serial;var distance:float=w.distance_walked
	key(KEY_W,true);game._process(1./60.);key(KEY_W,false)
	dry_twin.move(1./60.,c.yaw,ship.global_basis.transposed()*Vector3.UP)
	var taken:float=w.distance_walked-distance
	check(mark.x>.7 and taken>.00001 and taken<.91*dry_twin.distance_walked,"routed W did not shorten actual stride onset at the wetted rail")
	check(w.step_serial==credit and not c.helm_reach(),"single brief input invented footfall or helm takeover")
	w.stop();var steady:Vector2=w.feet;var mark2:Vector2=d.sole_cover(steady)
	game.nav.pos+=Vector2(1000.,-1000.);game.recenter();game.draw_world(0.)
	check(d.sole_cover(steady)==mark2 and w.feet==steady,"origin shift moved the salt film under the player")
	game.action("pause")
	for i in 10:game._process(1./30.)
	check(w.feet==steady and w.step_serial==credit and d.sole_cover(steady)==mark2,"pause advanced footing or contact")
	print("WET_FOOTING checks=",checks," errors=",errors," dry/damp/film metres ",dry.m,"/",mild.m,"/",soaked.m," dry/wet step ",dry.step,"/",soaked.step," heel wet/dry ",heel_wet.m/heel_dry.m," wave at ",stamp,"s ",wet_local," route=",route.size()," W wet/dry initial ratio=",taken/maxf(.000001,dry_twin.distance_walked))
	for voice in game.sound.voices.values():voice.stop()
	game.queue_free();await process_frame;await create_timer(.15).timeout
	quit(1 if errors else 0)
