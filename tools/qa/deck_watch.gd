extends SceneTree
## Actual game scene, keyboard/gamepad events, full walkway and real planks.
const Walker=preload("res://code/deck_walker.gd")
const Grid=preload("res://code/deck_walk_grid.gd")
var checks:=0
var errors:=0
func ck(ok:bool,msg:String):
	checks+=1
	if not ok:
		errors+=1
		if errors<=15: printerr("DECK_WATCH: ",msg)
func key(k:Key,down:bool,meta:=false):
	var e:=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=down;e.meta_pressed=meta
	Input.parse_input_event(e);Input.flush_buffered_events()
func pad(k:JoyButton,down:bool):
	var e:=InputEventJoypadButton.new();e.device=0;e.button_index=k;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events()
func tap(k:Key): key(k,true);key(k,false)
func _initialize():call_deferred("run")
func ij(p:Vector2)->Vector2i:
	return Vector2i(roundi((p.x-Grid.X)/Grid.STEP),roundi((p.y-Grid.Z)/Grid.STEP))
func point(cell:Vector2i)->Vector2:
	return Vector2(Grid.X,Grid.Z)+Vector2(cell)*Grid.STEP
func route(from:Vector2,to:Vector2)->Array[Vector2]:
	var start:=ij(from);var goal:=ij(to)
	var seen:={start:start};var fifo:Array[Vector2i]=[start];var at:=0
	var way:Array[Vector2]=[]
	while at<fifo.size():
		var p:=fifo[at];at+=1
		if p==goal:break
		for delta in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var next:Vector2i=p+delta
			if not seen.has(next) and Walker.is_clear(point(next)):
				seen[next]=p;fifo.append(next)
	if not seen.has(goal):return way
	var pos:=goal
	while pos!=start:way.append(point(pos));pos=seen[pos]
	way.reverse();return way

func run():
	var game=load("res://main.tscn").instantiate()
	root.add_child(game);game.set_process(false)
	var c=game.camera;var w=c.walker;var n=game.nav
	game.action("camera");game.action("camera");game.drive(0.,0.,0.)
	var old_local:Vector3=game.ship.to_local(c.global_position)
	key(KEY_E,true,true);key(KEY_E,false,true)
	ck(not c.walking,"Command-E entered walking")
	tap(KEY_E);game.drive(0.,0.,0.)
	ck(c.walking and c.free_look,"E failed to leave wheel")
	ck(old_local.distance_to(game.ship.to_local(c.global_position))<.0001,"entering on deck teleported eye")
	var motion:=InputEventMouseMotion.new();motion.relative=Vector2(43,-19);motion.screen_relative=motion.relative
	c.mouse(motion);ck(c.orbit>0. and c.tilt>0. and not c.dragging,"walking requires dragging or wrong look sign")
	var old:Vector2=w.feet
	key(KEY_D,true);game._process(.14);game._process(.14);key(KEY_D,false)
	ck(w.feet.distance_to(old)>.075 and n.rudder==0.,"WASD did not walk independently of helm")
	var wheel_local:Vector3=game.ship.to_local(game.hardware.helm.global_position)
	ck(absf(c.HELM_EYE.z-wheel_local.z)<.7 and absf(c.HELM_EYE.x-wheel_local.x)<.4,"wheel station out of reach of fitted wheel")
	var before:float=n.trim
	key(KEY_S,true);game._process(.1);key(KEY_S,false)
	ck(n.trim==before,"walking reefed the sails")
	game.action("pause");var frozen:Vector2=w.feet;var t:float=n.time
	key(KEY_W,true);game._process(.16);key(KEY_W,false);tap(KEY_E)
	ck(c.walking and not c.free_look and n.time==t and w.feet==frozen,"pause moved legs/clock or captured mouse")
	game.action("resume");ck(c.free_look,"resume did not restore mouse look")
	game.controls.focused=false
	key(KEY_W,true);game._process(.12);key(KEY_W,false)
	ck(w.feet.distance_to(frozen)<.002,"unfocused input moved feet")
	game.controls.focused=true
	c._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	ck(not c.free_look,"lost focus did not release mouse")
	var mouse:=InputEventMouseButton.new();mouse.button_index=MOUSE_BUTTON_LEFT;mouse.pressed=true;c.mouse(mouse)
	ck(c.free_look,"click did not reclaim freelook")
	var p1:Vector2=w.feet
	if c.helm_reach():
		tap(KEY_E);game.drive(0.,0.,0.)
		ck(not c.walking and p1.distance_to(Vector2(c.helm_eye.x,c.helm_eye.z))<.001,"regripping wheel snapped to a marker")
	pad(JOY_BUTTON_B,true);pad(JOY_BUTTON_A,true);pad(JOY_BUTTON_A,false);pad(JOY_BUTTON_B,false)
	ck(c.walking and not c.level_horizon,"B+A fired horizon or failed to leave wheel")
	# Existing fixed stations and comfort commands still work.
	game.action("camera");ck(c.view==0 and not c.walking and not c.free_look,"C/Y failed to exit to crane")
	game.action("deck_walk");game.drive(0.,0.,0.)
	ck(c.walking and c.view==2,"jumping into first-person from the crane failed")
	var local_before:Vector3=game.ship.to_local(c.global_position)
	n.pos=Vector2(824,-812);game.drive(0.,0.,0.);game.recenter();game.drive(0.,0.,0.)
	ck(local_before.distance_to(game.ship.to_local(c.global_position))<.0002,"floating origin moved local eyes")
	ck(not Walker.is_clear(Vector2(0,-5.35)) and not Walker.is_clear(Vector2(0,1.72)) and not Walker.is_clear(Vector2(0,4.82)) and not Walker.is_clear(Vector2(3,0.)),"mast/cabin/sea are walkable")
	var target:=Vector2(c.BOW_EYE.x,c.BOW_EYE.z)
	var path:=route(w.feet,target)
	ck(path.size()>300 and path.size()<850,"unable to lay a real wheel-to-bow route")
	var dist:=0.;var steps:=0;var tight:=0
	var ducked:=0
	for opening:float in [-1.18,-.72,.72,1.18]:
		game.ship.update_ship(19.,1.,signf(opening),opening,0.,0.,0.)
		var fore=game.ship.masts[1]
		var tr:Transform3D=fore.mount.transform*fore.boom_mesh.transform
		var a:Vector3=tr*Vector3(0,fore.foot.y-.12,0)
		var b:Vector3=tr*(fore.clew+Vector3(0,-.08,.46))
		for k in range(1,20):
			var axis:=a.lerp(b,k/20.)
			var feet:=Vector2(axis.x,axis.z)
			if not Walker.is_clear(feet) or axis.y-Walker.floor_height(feet)>1.9:continue
			var probe=Walker.new()
			probe.board(Vector3(feet.x,Walker.floor_height(feet)+Walker.EYE,feet.y))
			for frame in 30:probe.local_eye(game.ship,1./60.)
			var eye:Vector3=probe.local_eye(game.ship,0.)
			ck(eye.y<axis.y-.26,"walking eye/head entered a real swung foreboom")
			ducked+=1
	ck(ducked>0,"no physical boom ducking cases tested")
	for p in path:
		for tick in 120:
			var d:Vector2=p-w.feet
			if d.length()<.009:break
			w.input=(d*7.-w.velocity*.22).limit_length(1.)
			var last:Vector2=w.feet;w.move(1./60.,0.);steps+=1;dist+=w.feet.distance_to(last)
			if not Walker.is_clear(w.feet):ck(false,"walk entered a blocked cell")
		ck(w.feet.distance_to(p)<.012,"physical walker failed to pass planned cell")
		if Walker.cell(w.feet)==58:tight+=1
	w.stop();game.draw_world(0.)
	ck(w.feet.distance_to(target)<.07 and tight>6,"walk never passed vents and reached the bow")
	tap(KEY_E);ck(c.walking,"remote wheel grabbed from bow")
	pad(JOY_BUTTON_A,true);pad(JOY_BUTTON_A,false);ck(c.level_horizon,"unmodified A no longer toggles comfort")
	# Compare analytic feet to the real baked planks at covered locations.
	var hit_body:=StaticBody3D.new();var col:=CollisionShape3D.new()
	col.shape=preload("res://art/ship.res").create_trimesh_shape();hit_body.add_child(col);root.add_child(hit_body)
	await physics_frame;await physics_frame
	var hits:=0;var max_error:=0.
	for i in range(1,path.size(),7):
		var p:=path[i];var y:=Walker.floor_height(p)
		var a:=Vector3(p.x,y+.026,p.y)
		var hit:=root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,a-Vector3.UP*.052))
		if hit.has("position"):
			hits+=1
			max_error=maxf(max_error,absf(y-hit.position.y))
	ck(hits>30 and max_error<.026,"deck floor disagrees with rendered hull planks")
	hit_body.queue_free()
	# Actual moving hull, 15-minute passage in three sea states including
	# floating-origin shifts, with walker stationary and free-look in storm.
	var hops:=0;var origin:Vector2i=n.log_distance;var sea_feet:Vector2=w.feet;var start:float=n.miles
	for sec in 900:
		if sec%300==0:n.select_weather(sec/300,true)
		var aim:float=n.wind_dir+1.65
		var steer:=clampf(1.4*angle_difference(n.heading,aim)-2.3*n.yaw_rate,-1.,1.)
		game.drive(.5,steer,0.);game.drive(.5,steer,0.)
		if n.log_distance!=origin:hops+=1;origin=n.log_distance
		var local:Vector3=game.ship.to_local(c.global_position)
		ck(Vector2(local.x,local.z).distance_to(sea_feet)<.001 and local.y-Walker.floor_height(sea_feet)>.95 and local.y-Walker.floor_height(sea_feet)<1.73,"deck eye detached from moving hull")
	ck(hops>0 and n.miles-start>.5,"long passage never crossed local origin")
	if game.damage_model!=null:
		# Runs on the combined candidate when the independently owned structural
		# model is present; no phantom damage controls on a standalone build.
		var d=game.damage_model;d.sail=.48;d.flood=.1
		game.action("repair");ck(d.sail==.48,"underway repair healed ship")
		game.action("pause")
		var face=game.ui._face
		ck(face._repair_available() and face.state.damage.stage>=2,"missing damaged rig feedback")
		face.choice=face.ITEMS.find("repair")
		tap(KEY_ENTER);ck(d.sail==1. and d.flood==0. and game.paused,"explicit paused repair failed")
		game.action("resume")
	else:
		ck(not game.ui._face._repair_available(),"standalone candidate advertises unavailable repair")
	print("DECK_WATCH route_cells=",path.size()," turns/squeeze_cells=",tight," walk_m=",dist," walked_ticks=",steps," duck_cases=",ducked," plank_hits=",hits," max_plank_error_m=",max_error," ocean_m=",(n.miles-start)*1852.," rebases=",hops)
	for player in game.sound.voices.values():player.stop()
	await create_timer(.25).timeout
	game.queue_free();await process_frame;await create_timer(.15).timeout
	print("DECK_WATCH checks=",checks," failures=",errors);quit(0 if errors==0 else 1)
