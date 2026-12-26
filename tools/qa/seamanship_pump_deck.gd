extends SceneTree
## Interactive station plus old-module compatibility. On a fully integrated
## build this walks to the actual installed pump and discharges actual water.
const Grid=preload("res://code/deck_walk_grid.gd")
const Walker=preload("res://code/deck_walker.gd")
class FixtureShip extends Node3D:
	var masts:=[]
	func bilge_interaction_point()->Vector3:
		return Vector3(-1.43,Walker.floor_height(Vector2(-1.43,2.03)),2.03)
	func bilge_prompt_point()->Vector3:
		return Vector3(-1.17,Walker.floor_height(Vector2(-1.17,2.52))+1.42,2.52)
	func bilge_keepout_rect()->Rect2:return Rect2(-1.76,2.20,1.71,.50)
class FixtureDamage extends RefCounted:
	var pump_active:=false
	var flood:=.03
class FixtureNav extends RefCounted:
	var damage=FixtureDamage.new()
	var heading:=0.
	var yaw_rate:=0.
	var attitude:=Vector3.ZERO
	var speed:=0.
var checks:=0
var errors:=0
var game
var c
var ship
var nav
var real:=false
func check(ok:bool,msg:String):
	checks+=1
	if not ok: errors+=1;printerr("PUMP_DECK: ",msg)
func key(k:Key,down:bool):
	var e:=InputEventKey.new();e.physical_keycode=k;e.keycode=k;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events()
func tap(k:Key):
	key(k,true);key(k,false)
func pad(b:JoyButton,down:bool):
	var e:=InputEventJoypadButton.new();e.device=0;e.button_index=b;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events()
func chord():
	pad(JOY_BUTTON_B,true);pad(JOY_BUTTON_A,true);pad(JOY_BUTTON_A,false);pad(JOY_BUTTON_B,false)
func render(dt:=.016):
	c.place(dt,ship,nav,game.water.surface)
func coords(p:Vector2)->Vector2i:
	return Vector2i(roundi((p.x-Grid.X)/Grid.STEP),roundi((p.y-Grid.Z)/Grid.STEP))
func xy(i:Vector2i)->Vector2:
	return Vector2(Grid.X,Grid.Z)+Vector2(i)*Grid.STEP
func path(start_p:Vector2,end_p:Vector2)->Array[Vector2]:
	var from:=coords(start_p);var end:=coords(end_p)
	var fifo:Array[Vector2i]=[from];var seen:={from:from};var i:=0
	while i<fifo.size():
		var pos:=fifo[i];i+=1
		if pos==end:break
		for delta in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var next=pos+delta
			if not seen.has(next) and c.walker.can_stand(xy(next)):seen[next]=pos;fifo.append(next)
	var route:Array[Vector2]=[]
	if seen.has(end):
		var at:=end
		while at!=from:route.append(xy(at));at=seen[at]
		route.reverse()
	return route
func walk_to(route:Array[Vector2])->bool:
	var w=c.walker
	for p in route:
		for t in 120:
			var err:Vector2=p-w.feet
			if err.length()<.007:break
			w.input=(err*7.-w.velocity*.22).limit_length(1.)
			w.move(1./60.,0.)
		if p.distance_to(w.feet)>.012:return false
	w.stop();render()
	return true
func face():
	c.look_at(ship.to_global(ship.bilge_prompt_point()),Vector3.UP)
	c._refresh_pump()
func _initialize():call_deferred("run")
func run():
	game=load("res://main.tscn").instantiate();root.add_child(game);game.set_process(false)
	c=game.camera
	real=game.ship.has_method("bilge_interaction_point") and "pump_active" in game.nav.damage
	game.action("camera");game.action("camera");game.draw_world(0.)
	check(not c.pump_reach(),"station usable while steering")
	tap(KEY_E)
	if real:ship=game.ship;nav=game.nav
	else:
		ship=FixtureShip.new();root.add_child(ship);nav=FixtureNav.new()
	render()
	var w=c.walker
	var foot:Vector3=ship.bilge_interaction_point();var target:=Vector2(foot.x,foot.z)
	check(w.can_stand(target) and absf(foot.y-Walker.floor_height(target))<.05,"pump stance obstructed or misplaced")
	check(not c.pump_reach() and not nav.damage.pump_active and c.helm_reach(),"remote pump at the wheel")
	var route:=path(w.feet,target)
	check(route.size()>55 and walk_to(route),"no walkable wheel-to-pump approach")
	check(path(Vector2(c.BOW_EYE.x,c.BOW_EYE.z),target).size()>80,"bow cut off by pump")
	check(c.pump_reach() and not c.helm_reach(),"ambiguous station priority")
	# Actual lever sweep is an obstacle even at a diagonal.
	var rect:Rect2=w.station_obstacle
	var before:Vector2=w.feet
	for frame in 150:
		w.input=(rect.get_center()-w.feet).normalized()
		w.move(1./60.,0.)
	check(not rect.has_point(w.feet) and rect.grow(.07).has_point(w.feet),"could enter the pump or did not approach it")
	w.board(Vector3(before.x,Walker.floor_height(before)+Walker.EYE,before.y));render()
	face()
	check(c._pump_label!=null and c._pump_label.visible,"no visible cue at working station")
	c.look_at(c.global_position-(ship.to_global(ship.bilge_prompt_point())-c.global_position),Vector3.UP)
	tap(KEY_E);check(not nav.damage.pump_active,"operated when looking away")
	face();tap(KEY_E)
	check(nav.damage.pump_active and c.walking,"actual E did not engage pump at grip")
	if real:
		# A wet bilge is an explicit fixture; no claim an intact hull floods itself.
		nav.damage.flood=.03
		var initial:float=nav.damage.flood
		var hull:float=nav.damage.hull
		for frame in 240:game.drive(1./60.,0.,0.)
		check(nav.damage.flood>0. and nav.damage.flood<initial and nav.damage.hull==hull,"real pumping did not remove water independently of hull repair")
		var l:Vector2=w.feet
		nav.pos=Vector2(903,891);game.recenter();game.draw_world(0.)
		check(nav.damage.pump_active and c.pump_reach() and w.feet==l,"origin shift lost station")
	face();tap(KEY_H);c._refresh_pump();check(not c._pump_label.visible,"hidden HUD left prompt showing")
	tap(KEY_H);c._refresh_pump();check(c._pump_label.visible,"prompt not restored")
	chord();check(not nav.damage.pump_active and c.walking,"B+A did not release work or left deck")
	face();chord();check(nav.damage.pump_active,"B+A could not start at pump")
	game.action("pause");check(not nav.damage.pump_active and not c.free_look and not c._pump_label.visible,"pause kept pump on")
	game.action("resume");render();face();check(not nav.damage.pump_active,"automatic pumping after resume")
	tap(KEY_E);c._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not nav.damage.pump_active and not c.free_look,"focus loss kept pump on")
	tap(KEY_E);check(not nav.damage.pump_active,"pump started without capture")
	c.set_walk_capture(true);render();face();tap(KEY_E);w.input=Vector2.LEFT;render()
	check(not nav.damage.pump_active,"movement failed to let go")
	w.stop();face();tap(KEY_E);c.choose(0)
	check(not nav.damage.pump_active and not c.walking and not c._pump_label.visible,"station switch retained pumping")
	if not real:ship.queue_free()
	for voice in game.sound.voices.values():voice.stop()
	await create_timer(.2).timeout;game.queue_free();await process_frame;await create_timer(.15).timeout
	print("PUMP_DECK checks=",checks," failures=",errors," integrated=",real," helm_route_cells=",route.size())
	quit(0 if errors==0 else 1)
