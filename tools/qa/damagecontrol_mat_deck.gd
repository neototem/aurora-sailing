extends "res://tools/qa/seamanship_pump_deck.gd"
## Uses the game's keyboard/controller routing and mouse-look. On the joined
## candidate, no fake mat controller is installed: nav and ship are real.
class MatShip extends FixtureShip:
	func mat_interaction_point()->Vector3:return Vector3(-.68,Walker.floor_height(Vector2(-.68,-8.20)),-8.20)
	func mat_prompt_point()->Vector3:return Vector3(-1.2425,2.87,-8.20)
class MatState extends FixtureDamage:
	var hull:=1.
	var mat_working:=false
	var mat_progress:=0.
	var safe:=true
	func breach_area_m2()->float:return 0. if hull>=.65 else .03
	func mat_can_work()->bool:return safe and hull<.65 and mat_progress<1.
func turn_head(delta:Vector2):
	var e:=InputEventMouseMotion.new();e.relative=delta;e.screen_relative=delta
	Input.parse_input_event(e);Input.flush_buffered_events();render()
func sight_line()->bool:
	var target:Vector3=ship.to_global(ship.mat_prompt_point())
	for p:float in [-.95,-.70,-.45,-.20,0.]:
		turn_head(Vector2(0.,(p-c.tilt)/-.0029))
		for n in 32:
			turn_head(Vector2((TAU/32.)/.00281,0.))
			if -c.global_basis.z.dot((target-c.global_position).normalized())>.92:return true
	return false
func calm():
	if real:
		# Return to the normal helm camera and reduce sail with the actual
		# keyboard command; do not set speed or the safety flag by hand.
		c.choose(2);game.draw_world(0.);key(KEY_S,true)
		for i in 1600:
			game._process(.15)
			if nav.damage.mat_can_work() and nav.speed<1.:break
		key(KEY_S,false);tap(KEY_E);render()
		var q:Vector3=ship.mat_interaction_point()
		check(c.walking and nav.damage.mat_can_work() and walk_to(path(c.walker.feet,Vector2(q.x,q.z))),"could not strike canvas and return on foot")
	else:nav.damage.safe=true
func work_tick():
	if real:game.drive(1./60.,0.,0.)
	else:
		if nav.damage.mat_working:
			nav.damage.mat_progress=minf(1.,nav.damage.mat_progress+.001)
			if nav.damage.mat_progress>=1.:nav.damage.mat_working=false
		render()
func run():
	game=load("res://main.tscn").instantiate();root.add_child(game);game.set_process(false)
	c=game.camera;ship=game.ship;nav=game.nav
	real=ship.has_method("mat_interaction_point") and nav.damage.has_method("mat_can_work")
	game.action("camera");game.action("camera");game.draw_world(0.);tap(KEY_E)
	if not real:
		ship=MatShip.new();root.add_child(ship);nav=FixtureNav.new();nav.damage=MatState.new()
	else:game.action("weather0")
	render()
	var d=nav.damage;var m=c.mat_station;var q:Vector3=ship.mat_interaction_point()
	check(c.walking and m.capable and not m.reachable(c) and not d.mat_working,"no remote mat at wheel")
	var route:=path(c.walker.feet,Vector2(q.x,q.z))
	check(route.size()>100 and walk_to(route),"real helm-to-port-foredeck route")
	check(m.reachable(c) and not c.pump_reach() and not c.helm_reach(),"station overlaps helm/pump")
	check(sight_line(),"work point unreachable with routed mouse look")
	tap(KEY_E);check(not d.mat_working and not is_instance_valid(m.hint),"intact seam got job or prompt")
	d.hull=.42 # Explicitly seed structural damage; never set a completed mat.
	if real:game.drive(1./60.,0.,0.)
	else:d.safe=false
	render();sight_line();tap(KEY_E)
	check(not d.mat_working and m.hint!=null and m.hint.visible and m.hint.text.contains("хід"),"unsafe work not blocked/explained")
	calm();sight_line()
	check(d.mat_can_work() and m.hint.visible,"safe work point not offered")
	turn_head(Vector2(PI/.00281,0.));tap(KEY_E)
	check(not d.mat_working,"started with back to the gear")
	sight_line();tap(KEY_E)
	check(d.mat_working and not d.pump_active and c.walking,"normal E did not start line tending")
	for i in 120:work_tick()
	var partial:float=d.mat_progress
	check(d.mat_working and partial>0. and partial<1.,"no gradual tending")
	turn_head(Vector2(PI/.00281,0.));check(not d.mat_working,"looking away did not release")
	for i in 20:work_tick()
	check(is_equal_approx(d.mat_progress,partial),"abandoned work advanced itself")
	sight_line();tap(KEY_H);render()
	check(not m.hint.visible,"hidden HUD still shows mat prompt")
	tap(KEY_H);render();chord();check(d.mat_working and m.hint.visible,"controller can't resume")
	if real:
		var before:Vector2=c.walker.feet
		nav.pos+=Vector2(2000,-1000);game.recenter();game.draw_world(0.)
		check(d.mat_working and m.reachable(c) and c.walker.feet==before,"rebase lost station")
	game.action("pause")
	check(not d.mat_working and not c.free_look and not m.hint.visible,"job held in pause")
	game.action("resume");render();sight_line();check(not d.mat_working,"automatic on resume")
	chord();c._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not d.mat_working and not c.free_look,"lost focus kept job")
	tap(KEY_E);check(not d.mat_working,"uncaptured cursor could start")
	c.set_walk_capture(true);render();sight_line();tap(KEY_E)
	c.walker.input=Vector2.LEFT;render();check(not d.mat_working,"walking did not release")
	c.walker.stop();sight_line();tap(KEY_E);chord();check(not d.mat_working,"B+A did not belay unfinished mat")
	sight_line();tap(KEY_E);var ticks:=0
	while d.mat_working and ticks<15000:
		work_tick();ticks+=1
	check(d.mat_progress>=1. and not d.mat_working and not m.gripping,"did not finish from actual player command")
	check(is_equal_approx(d.hull,.42),"mat repaired structural hull")
	c.choose(0);render()
	check(not m.hint.visible and not m.reachable(c) and not d.mat_working,"ghost job from exterior view")
	print("MAT_DECK checks=",checks," failures=",errors," integrated=",real," route_cells=",route.size()," partial=",partial," finishing_ticks=",ticks)
	if not real:ship.free()
	for v in game.sound.voices.values():v.stop()
	game.free();quit(0 if not errors else 1)
