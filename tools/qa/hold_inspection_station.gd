extends "res://tools/qa/seamanship_pump_deck.gd"
## --require-hatch refuses legacy/fake input. --contract-double tests input ONLY.
class ContractDouble extends "res://code/ship.gd":
	var hatch_open:=false
	func hold_inspect_point()->Vector3:return Vector3(.92,preload("res://code/deck_walker.gd").floor_height(Vector2(.92,.77)),.77)
	func hold_inspect_prompt_point()->Vector3:return Vector3(.558,1.769,.77)
	func hold_inspect_obstacle()->Rect2:return Rect2(-.80,.19,1.60,1.31)
	func is_hold_hatch_open()->bool:return hatch_open
	func set_hold_hatch_open(value:bool)->void:hatch_open=value
	func restore_jib_checkpoint(caps:Array,canvas:float)->void:
		super(caps,canvas)
		set_hold_hatch_open(false)
var station
var ticks:=0
var crossed:=false
var walked:=0.
func tick(n:=1):
	for i in n:
		game._process(1./30.);ticks+=1
		if c.walking and c.walker.hatch_obstacle.has_point(c.walker.feet):crossed=true
func stick(axis:JoyAxis,value:float):
	var e:=InputEventJoypadMotion.new()
	e.device=0;e.axis=axis;e.axis_value=value
	Input.parse_input_event(e);Input.flush_buffered_events()
func walk(v:Vector2):
	# Invert only the SDL response. Normal controls.sample/walk_input, traction
	# and actual hull/obstacle collision all still execute on every step.
	v=v.limit_length(1.).rotated(-c.yaw)
	var u:=(-.61+sqrt(.61*.61+4.*.39*v.length()))/(2.*.39)
	var a:=v.normalized()*(.20+.77*u) if not v.is_zero_approx() else Vector2.ZERO
	stick(JOY_AXIS_LEFT_X,a.x);stick(JOY_AXIS_LEFT_Y,a.y)
func clear_line(a:Vector2,b:Vector2)->bool:
	var n:=maxi(1,ceili(a.distance_to(b)/.013))
	for j in range(1,n+1):
		if not c.walker.can_stand(a.lerp(b,j/float(n))):return false
	return true
func pad_walk(way:Array[Vector2])->bool:
	if way.is_empty():return false
	var i:=0
	while i<way.size():
		var far:=i
		while far+1<way.size() and far-i<8 and clear_line(c.walker.feet,way[far+1]):far+=1
		var p:=way[far]
		for j in 120:
			var err:Vector2=p-c.walker.feet
			if err.length()<.013:break
			walk((err*5.3-c.walker.velocity*.22).limit_length(1.));tick()
		if p.distance_to(c.walker.feet)>.024:
			printerr("HATCH_ROUTE blocked ",c.walker.feet," target ",p)
			walk(Vector2.ZERO);tick(5);return false
		i=far+1
	walk(Vector2.ZERO);tick(8)
	return true
func look_to(point:Vector3):
	var vessel:Basis=Basis(Vector3.UP,-nav.heading)*Basis(Vector3.RIGHT,c._pitch_sea*.64*c._hull_follow)*Basis(Vector3.BACK,c.roll*.36*c._hull_follow)
	var d:Vector3=vessel.inverse()*(ship.to_global(point)-c.global_position).normalized()
	var target_pitch:=asin(d.y)+float(c.eye_bias)
	var lo:=-1.14;var hi:=1.354
	for j in 18:
		var mid:=(lo+hi)*.5
		if station.down_pitch(c,mid)<target_pitch:lo=mid
		else:hi=mid
	var e:=InputEventMouseMotion.new()
	e.relative=Vector2(wrapf(atan2(d.x,-d.z)-c.orbit,-PI,PI)/.00281,-(.5*(lo+hi)-c.tilt)/.0029)
	e.screen_relative=e.relative;Input.parse_input_event(e);Input.flush_buffered_events();game.draw_world(0.)
func hit_mesh(part:MeshInstance3D,tri:TriangleMesh,a:Vector3,b:Vector3)->Vector3:
	var xf:Transform3D=ship.global_transform.affine_inverse()*part.global_transform
	var inv:=xf.affine_inverse()
	var hit:=tri.intersect_segment(inv*a,inv*b)
	return xf*Vector3(hit.position) if hit.has("position") else Vector3.INF
func genuine_sightline(eye:Vector3):
	# From the ACTUAL settled first-person camera; count only visible-frustum
	# rays reaching modeled low timbers without crossing the fitted deck/rim/lid.
	var lid:MeshInstance3D=ship.hold_lid
	var rim:MeshInstance3D=lid.get_parent().get_node("HatchCoaming")
	var lining:MeshInstance3D=ship.hold_lining
	var hull:TriangleMesh=ship.SHIP.generate_triangle_mesh()
	var lt:=lid.mesh.generate_triangle_mesh();var rt:=rim.mesh.generate_triangle_mesh()
	var wt:=lining.mesh.generate_triangle_mesh()
	var seen:=0;var gutter:=0
	for ix in range(-8,9):
		for iz in 9:
			var q:=Vector3(ix*.12,-1.53,.51+.08*iz)
			if not c.is_position_in_frustum(ship.to_global(q)):continue
			if not hull.intersect_segment(eye,q).is_empty() or hit_mesh(lid,lt,eye,q)!=Vector3.INF or hit_mesh(rim,rt,eye,q)!=Vector3.INF:continue
			var hit:=hit_mesh(lining,wt,eye,q)
			if hit!=Vector3.INF and hit.y<-.68:
				seen+=1
				if hit.y< -1.37:gutter+=1
	print("HATCH_RAYS visible_to_v_floor=",seen," low_gutter=",gutter," of 153")
	check(lining.visible and seen>=55 and gutter>=4,"camera could not see actual V lining and low suction gutter")
func finish():
	for suffix in ["",".bak",".tmp"]:
		if FileAccess.file_exists("user://"+game.voyage.file+suffix):DirAccess.remove_absolute("user://"+game.voyage.file+suffix)
	for voice in game.sound.voices.values():voice.stop()
	await create_timer(.16).timeout;game.queue_free();await process_frame;await create_timer(.1).timeout
	print("HATCH_CONTROLS checks=",checks," failures=",errors," ticks=",ticks," entered_keepout=",crossed," wheel_walk_m=",walked)
	quit(0 if errors==0 else 1)
func run():
	game=load("res://main.tscn").instantiate()
	var fake:=OS.get_cmdline_user_args().has("--contract-double")
	if fake:game.ship.free();game.ship=ContractDouble.new()
	root.add_child(game);game.set_process(false)
	c=game.camera;ship=game.ship;nav=game.nav;station=c.hold_inspection
	game.voyage.file="qa-hold-hatch-%d.aur"%OS.get_process_id()
	var strict:=OS.get_cmdline_user_args().has("--require-hatch")
	check(not(strict and fake),"strict real-hatch run cannot use a contract double")
	if not ship.has_method("hold_inspect_point"):
		check(not strict,"actual hatch not installed: strict test cannot pass")
		tap(KEY_E);tick()
		check(not station.usable and station.hint==null and not c.walker.hatch_obstacle.has_area(),"legacy vessel exposed phantom cue/obstacle")
		check(c.walking and c.helm_reach(),"legacy helm E changed")
		print("HATCH_SOURCE legacy_no_model")
		await finish();return
	print("HATCH_SOURCE ",("test_double_no_geometry" if fake else "installed_model"))
	var catch_at:Vector3=ship.hold_inspect_prompt_point()
	var keep:Rect2=ship.hold_inspect_obstacle()
	check(station.usable and not ship.is_hold_hatch_open() and not station.available(c) and station.hint==null,"invalid initial state")
	check(keep.has_area() and c.walker.hatch_obstacle==keep,"ship keepout not installed before first boarding")
	var f:Vector3=ship.hold_inspect_point()
	check(c.walker.can_stand(Vector2(f.x,f.z)) and not c.walker.can_stand(keep.get_center()),"unsafe hold or obstructed stance")
	tap(KEY_E);tick();check(c.helm_reach() and c.walking and not ship.is_hold_hatch_open() and not station.at_sill(c),"remote opening")
	tap(KEY_E);check(not c.walking and c.view==2,"priority stole wheel")
	tap(KEY_E);tick()
	var route:=path(c.walker.feet,Vector2(f.x,f.z));var start:float=c.walker.distance_walked
	var reached:=pad_walk(route)
	check(reached and station.at_sill(c),"no genuinely routed wheel-to-hatch approach")
	if not reached:await finish();return
	walked=c.walker.distance_walked-start
	look_to(catch_at)
	check(walked>7. and station.available(c) and station.hint!=null and station.hint.visible and station.hint.layers==4,"no latch cue after approach")
	if not station.available(c):await finish();return
	check(not c.pump_reach() and not c.helm_reach() and not c.sheet_station.reachable(c) and not c.mat_station.reachable(c),"ambiguous fitting")
	tap(KEY_H);game.draw_world(0.);check(not station.hint.visible,"H left cue");tap(KEY_H);game.draw_world(0.)
	# Same live neck range on a controller, not a mouse-only inspection mode.
	stick(JOY_AXIS_RIGHT_Y,-1.);tick(38);stick(JOY_AXIS_RIGHT_Y,0.);chord()
	check(not ship.is_hold_hatch_open() and not station.available(c),"pad looking toward horizon operated the lid")
	look_to(catch_at);stick(JOY_AXIS_RIGHT_Y,1.);tick(14);stick(JOY_AXIS_RIGHT_Y,0.)
	check(c.tilt< -1.13 and station.available(c),"right stick could not aim at the low latch")
	var eye:Vector3=ship.to_local(c.global_position)
	look_to(eye+(eye-catch_at));tap(KEY_E)
	check(not ship.is_hold_hatch_open() and not station.hint.visible,"blind opening")
	look_to(catch_at)
	var feet:Vector2=c.walker.feet;var origin:Vector3=c.global_position
	var flood:float=nav.damage.flood;var damage:=Vector3(nav.damage.sail,nav.damage.rudder,nav.damage.hull)
	tap(KEY_E);game.draw_world(0.)
	check(ship.is_hold_hatch_open() and c.walking and c.view==2 and station.hint.text.contains("Закрити"),"E did not open hatch")
	check(c.global_position.distance_to(origin)<.0002 and c.walker.feet==feet,"activation jumped eyes/feet")
	check(nav.damage.flood==flood and Vector3(nav.damage.sail,nav.damage.rudder,nav.damage.hull)==damage,"activation wrote damage")
	tick(30);look_to(catch_at);tick(8)
	var shifted:Vector3=ship.to_local(c.global_position)
	var dxz:=Vector2(shifted.x,shifted.z).distance_to(feet)
	check(dxz>.16 and dxz<=.251 and c.walker.feet==feet,"no bounded planted lean")
	for boot:Vector2 in c.sailor.shoes:check(not keep.has_point(boot),"shoe inside keepout")
	check(shifted.y-Walker.floor_height(feet)>1.25,"eye entered hold")
	print("HATCH_POSE stance=",feet," eye=",shifted," lean_m=",dxz," yaw/pitch=",Vector2(c.yaw,c.pitch)," dir=",ship.global_basis.inverse()*(-c.global_basis.z)," target=", (catch_at-shifted).normalized()," available=",station.available(c))
	if not fake:genuine_sightline(shifted)
	nav.pos+=Vector2(1025,-1007);game.recenter();game.draw_world(0.)
	check(ship.is_hold_hatch_open() and c.walker.feet==feet and station.available(c),"rebase detached station/cue")
	chord();tick(34)
	check(not ship.is_hold_hatch_open() and c.walking and not c.level_horizon and station.lean<.002,"B+A close or lean after close")
	look_to(catch_at);chord();check(ship.is_hold_hatch_open(),"B+A did not open")
	tap(KEY_ESCAPE);tap(KEY_E)
	check(game.paused and not c.free_look and not station.hint.visible and ship.is_hold_hatch_open(),"pause input")
	tap(KEY_ESCAPE);tick();look_to(catch_at);tap(KEY_TAB);tap(KEY_E)
	check(game.chart.visible and not c.free_look and ship.is_hold_hatch_open(),"chart input")
	tap(KEY_TAB);tick();c._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT);tap(KEY_E)
	check(not c.free_look and not station.hint.visible and ship.is_hold_hatch_open(),"unfocused input")
	c.set_walk_capture(true);tick();look_to(catch_at)
	walk((keep.get_center()-c.walker.feet).normalized());tick(6);tap(KEY_E);tick(84)
	walk(Vector2.ZERO);tick(8)
	check(ship.is_hold_hatch_open() and not crossed and keep.grow(.075).has_point(c.walker.feet),"walking operated lid or crossed/missed edge")
	var saved:float=nav.damage.flood
	tap(KEY_F5);check(FileAccess.file_exists("user://"+game.voyage.file),"F5 did not save voyage")
	tap(KEY_C);tick();tap(KEY_E);tick()
	check(ship.is_hold_hatch_open() and c.helm_reach() and not station.available(c),"remote key/camera manipulated hatch")
	tap(KEY_F9);tick()
	check(not c.walking and not ship.is_hold_hatch_open() and is_equal_approx(nav.damage.flood,saved),"F9 did not secure hatch / changed flood")
	await finish()
