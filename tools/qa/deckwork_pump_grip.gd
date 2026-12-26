extends "res://tools/qa/seamanship_pump_deck.gd"
## Actual vessel and routed controls. Trace file optional for the offline
## Blender triangle sweep; headless projection alone is not visual QA.
var trace:=[]
var plants:=[0,0]
var low:=INF
var high:=-INF
var worst_joint:=0.
var worst_length:=0.
var visible_samples:=0
func v3(v:Vector3)->Array:return [v.x,v.y,v.z]
func tf(t:Transform3D)->Array:return [v3(t.basis.x),v3(t.basis.y),v3(t.basis.z),v3(t.origin)]
func aim_brake()->void:
	# Set view angles as a player would; do not aim a synthetic disembodied camera.
	var d:Vector3=ship.to_local(ship.to_global(ship.bilge_prompt_point()))-ship.to_local(c.global_position)
	c.orbit=atan2(d.x,-d.z);c.tilt=asin(d.normalized().y);c.eye_bias=0.;render()
func snapshot():
	var h=c.sailor.pump_hands
	var parts:={"BrakeYoke":tf(h.yoke.transform)}
	var gear_t:Transform3D=ship.global_transform.affine_inverse()*ship.pump_gear.global_transform
	for ob in ship.pump_gear.find_children("*","MeshInstance3D",true,false):parts[ob.name]=tf(gear_t*ob.transform)
	for i in 2:
		if not h.contact[i]:continue
		plants[i]+=1
		var hand:MeshInstance3D=h.glove[i]
		var u:MeshInstance3D=h.upper[i]
		var l:MeshInstance3D=h.lower[i]
		for ob in [hand,u,l]:parts[ob.name]=tf(ob.transform)
		var terminal:=hand.transform*Vector3(-.103 if i==0 else .103,-.002,.118)
		worst_joint=maxf(worst_joint,maxf((u.transform*Vector3.UP).distance_to(l.position),(l.transform*Vector3.UP).distance_to(terminal)))
		var target=ship.pump_brake.to_global(Vector3(h.SEATS[i],0.,0.))
		worst_joint=maxf(worst_joint,target.distance_to(hand.global_position))
		worst_length=maxf(worst_length,maxf(absf(u.basis.y.length()-h.UPPER),absf(l.basis.y.length()-h.LOWER)))
		low=minf(low,hand.position.y);high=maxf(high,hand.position.y)
		if c.is_position_in_frustum(hand.global_position):visible_samples+=1
	if OS.get_environment("AURORA_PUMP_TRACE")!="":
		var actor=c.sailor
		var bones:={}
		if actor.skeleton and actor.mesh_root.visible:
			for j in actor.joints:
				bones[actor.skeleton.get_bone_name(j)]=tf(actor.skeleton.get_bone_global_pose(j)*actor.skeleton.get_bone_global_rest(j).affine_inverse())
		trace.append({"body":tf(ship.global_transform.affine_inverse()*actor.mesh_root.global_transform) if actor.mesh_root else [],"bones":bones,"parts":parts,"eye":tf(ship.global_transform.affine_inverse()*c.global_transform),"phase":nav.damage.pump_phase})
func static_neighbourhood()->Array:
	# Local CPU copy of the installed deck/coachroof triangles (full hull
	# AABBs alone would falsely flag any arm standing above the deck).
	var target:=AABB(Vector3(-2.5,1.4,1.4),Vector3(2.5,2.1,1.8))
	var baked:MeshInstance3D=ship._baked_ship
	var tr:Transform3D=ship.global_transform.affine_inverse()*baked.global_transform
	var tris:=baked.mesh.get_faces()
	var result:=[]
	for n in range(0,tris.size(),3):
		var a:=tr*tris[n];var b:=tr*tris[n+1];var d:=tr*tris[n+2]
		var box:=AABB(a,Vector3.ZERO).expand(b).expand(d).grow(.001)
		if box.intersects(target):result.append([v3(a),v3(b),v3(d)])
	return result
func run():
	game=load("res://main.tscn").instantiate();root.add_child(game);game.set_process(false)
	c=game.camera;ship=game.ship;nav=game.nav
	var h=c.sailor.pump_hands
	check(h.root==null and c.view==0,"allocated outside")
	tap(KEY_C);tap(KEY_C);game.draw_world(0.)
	check(c.sailor.helm_hands.contact==[true,true] and h.root==null,"wheel not working")
	tap(KEY_E);render()
	var w=c.walker;var here:Vector3=ship.bilge_interaction_point()
	var route:=path(w.feet,Vector2(here.x,here.z))
	check(route.size()>55 and walk_to(route),"helm-to-pump route blocked")
	aim_brake()
	nav.damage.pump_active=true;render()
	check(h.root==null,"remote pump spun up first-person hands");nav.damage.pump_active=false
	tap(KEY_E)
	check(c._working_pump and nav.damage.pump_active,"E could not start at installed pump")
	if not c._working_pump:quit(1);return
	nav.damage.flood=.035
	var prev:float=nav.damage.flood
	for i in 241:
		game.drive(1./60.,0.,0.);game.draw_world(1./60.);snapshot()
	check(plants==[241,241],"both complete strokes not reachable at actual stance: "+str(plants)+" "+str(w.feet)+" eye "+str(ship.to_local(c.global_position)))
	check(visible_samples>200,"both hands out of frame throughout while watching brake")
	check(high-low>.38 and nav.damage.flood<prev,"no real stroke/discharge")
	check(worst_joint<.001 and worst_length<.0001,"stretched arms or slipping wrist")
	check(not c.sailor.helm_hands.root.visible,"wheel arms remained at the pump")
	for ob in h.root.find_children("*","MeshInstance3D",true,false):
		check(ob.layers==4 and (game.water.flip.cull_mask & ob.layers)==0 and ob.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"reflection ghost")
	var fixed= h.glove[0].transform
	nav.pos+=Vector2(1050.,956.);game.recenter();game.draw_world(0.)
	check(h.contact==[true,true] and fixed.origin.distance_to(h.glove[0].position)<.001,"rebase lost hands")
	c.orbit+=PI;render();check(h.contact==[true,true],"head turn moved arms")
	game.wildlife.watching=true;render();check(not h.root.visible,"animal viewpoint got crew hands")
	game.wildlife.watching=false;aim_brake()
	chord();render();check(not nav.damage.pump_active and not h.root.visible,"pad did not release")
	chord();render();check(h.contact==[true,true],"pad did not grip")
	game.action("pause");game.draw_world(0.);check(not h.root.visible,"menu kept arms")
	game.action("resume");c.set_walk_capture(true);aim_brake();tap(KEY_E);render()
	check(h.contact==[true,true],"failed to resume grip")
	c._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT);render();check(not h.root.visible,"focus lost with arms on brake")
	c.set_walk_capture(true);aim_brake();tap(KEY_E);w.input=Vector2.LEFT;render();w.stop()
	check(not nav.damage.pump_active and not h.root.visible,"movement retained arms")
	# Deliberately operate from the forgiving far end. Mechanical input may be
	# accepted but a human arm cannot wrap the wood for the entire downstroke.
	var far:=Vector2(here.x,here.z-.39)
	if w.board(Vector3(far.x,Walker.floor_height(far)+Walker.EYE,far.y)):
		render();aim_brake();tap(KEY_E);render()
		check(c._working_pump and h.contact==[false,false],"forgiving remote stance stretched arms")
		if c._working_pump:tap(KEY_E)
	else:check(false,"unreachable test fixture itself blocked")
	c.choose(0);game.draw_world(0.);check(not h.root.visible,"exterior showed arms")
	c.choose(2);game.draw_world(0.);check(c.sailor.helm_hands.contact==[true,true] and not h.root.visible,"helm transition")
	if OS.get_environment("AURORA_PUMP_TRACE")!="":
		var f:=FileAccess.open(OS.get_environment("AURORA_PUMP_TRACE"),FileAccess.WRITE);f.store_string(JSON.stringify({"poses":trace,"static_triangles":static_neighbourhood()}));f.close()
	for voice in game.sound.voices.values():voice.stop()
	game.queue_free();await process_frame;await create_timer(.15).timeout
	print("DECKWORK_PUMP_GRIP checks=",checks," failures=",errors," plants=",plants," visible=",visible_samples," span_m=",high-low," max_joint_m=",worst_joint," max_length_error_m=",worst_length)
	quit(0 if errors==0 else 1)
