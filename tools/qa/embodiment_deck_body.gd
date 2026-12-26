extends SceneTree
## Real boot scene, physically routed deck input; on-headset comfort and GPU pixels are separate checks.
var checks:=0
var failures:=0
var max_drag:=0.
var peak_lift:=0.
var max_sole_error:=0.
var min_clearance:=99.
var support_checks:=0
var right_contacts:=0
var duck_cells:=0
var squeeze_cells:=0
var stress:=0
var max_bone_error:=0.
var left_contacts:=0
const Walker=preload("res://code/deck_walker.gd")
func chk(ok:bool,msg:String):
	checks+=1
	if not ok:
		failures+=1
		if failures<16:printerr("DECK_BODY: ",msg)
func _initialize():call_deferred("run")
func key(k:Key,down:bool):
	var ev:=InputEventKey.new()
	ev.physical_keycode=k;ev.keycode=k;ev.pressed=down
	Input.parse_input_event(ev);Input.flush_buffered_events()
func look(delta:Vector2):
	var ev:=InputEventMouseMotion.new();ev.relative=delta;ev.screen_relative=delta
	Input.parse_input_event(ev);Input.flush_buffered_events()
func sample(g):
	var c=g.camera;var b=c.sailor;var ship=g.ship
	for i in 2:
		var bn:int=b.joints[3+i*3]
		# Read Godot's actual animated skeleton, not controller destinations.
		var tr:Transform3D=ship.global_transform.affine_inverse()*b.skeleton.global_transform*b.skeleton.get_bone_global_pose(bn)
		for sole in [Vector3(0,-.094,.04),Vector3(0,-.092,-.125),Vector3(.041,-.094,.039),Vector3(-.041,-.094,.039)]:
			var v:Vector3=tr*sole
			var d:=v.y-Walker.floor_height(Vector2(v.x,v.z))-float(b.lift[i])
			max_sole_error=maxf(max_sole_error,absf(d))
		peak_lift=maxf(peak_lift,b.lift[i])
	for i in 2:
		var j:=1+i*3
		var h:Vector3=b.skeleton.get_bone_global_pose(b.joints[j]).origin
		var k:Vector3=b.skeleton.get_bone_global_pose(b.joints[j+1]).origin
		var a:Vector3=b.skeleton.get_bone_global_pose(b.joints[j+2]).origin
		max_bone_error=maxf(max_bone_error,maxf(absf(h.distance_to(k)-b.THIGH),absf(k.distance_to(a)-b.SHIN)))
	var pelvis:Vector3=b.mesh_root.to_global(b.skeleton.get_bone_global_pose(b.joints[0])*Vector3(0,.52,0))
	min_clearance=minf(min_clearance,c.global_position.distance_to(pelvis))
func run():
	var g=load("res://main.tscn").instantiate();root.add_child(g);g.set_process(false)
	var c=g.camera;var b=c.sailor;var w=c.walker
	chk(c.view==0 and b.mesh_root==null,"exterior unnecessarily allocated view clothing")
	g.action("camera");g.action("camera");g.draw_world(0)
	g.action("deck_walk");look(Vector2(0,510));g._process(1./60.)
	chk(c.walking and c.free_look and c.pitch< -1.1,"public captured-look route failed")
	chk(is_instance_valid(b.mesh_root) and b.mesh_root.visible and b.skeleton.get_bone_count()==7,"body not instantiated")
	if not is_instance_valid(b.mesh_root):quit(1);return
	chk(b.skin_mesh.layers==4 and (g.water.flip.cull_mask & b.skin_mesh.layers)==0,"ghost body in sea reflection")
	chk(b.skin_mesh.mesh.get_surface_count()==3 and b.skin_mesh.mesh.get_faces().size()/3<=7000,"mesh budget")
	chk(c.is_position_in_frustum(b.mesh_root.to_global(Vector3(.10,.12,-.067))),"toes not visible when looking down")
	var still:Vector2=b.shoes[0];var count:int=w.step_serial
	for i in 121:g._process(1./60.)
	chk(b.shoes[0].distance_to(still)<.0001 and w.step_serial==count,"idle caused foot slip")
	sample(g)
	# A real walkable fore/aft side deck. Only fixture placement is scripted;
	# motion, contact serial and camera respond to normal W down/up.
	var start:=Vector2(1.8,3.7)
	w.board(Vector3(start.x,Walker.floor_height(start)+Walker.EYE,start.y))
	g.draw_world(0);key(KEY_W,true)
	var last_seq:int=w.step_serial
	for i in 240:
		var sup:int=w.step_serial%2
		var prev:Vector2=b.shoes[sup]
		var dist:float=w.distance_walked
		g._process(1./60.);sample(g)
		if w.step_serial!=last_seq:
			if w.step_serial%2==0:left_contacts+=1
			else:right_contacts+=1
			last_seq=w.step_serial
		elif w.distance_walked-dist>.0002 and w.stride_phase>1.8 and w.stride_phase<4.5 and w.distance_walked>1.5:
			max_drag=maxf(max_drag,prev.distance_to(b.shoes[sup]));support_checks+=1
	key(KEY_W,false)
	for i in 60:g._process(1./60.)
	chk(support_checks>12 and max_drag<.003,"support boot slipped during midstance")
	chk(left_contacts>=2 and right_contacts>=2 and peak_lift>.035 and peak_lift<.065,"no bounded alternating steps")
	chk(max_sole_error<.008 and min_clearance>.22,"soles or torso clipped")
	var stopped:Vector2=b.shoes[0];var eye0:Vector3=c.global_position
	c.level_horizon=true;g.draw_world(0);chk(b.shoes[0].distance_to(stopped)<.00001,"comfort changed foot placement")
	g.nav.pos+=Vector2(2000,-1000);g.recenter();g.draw_world(0);sample(g)
	chk(b.shoes[0].distance_to(stopped)<.00005,"floating origin slipped feet")
	# Sample real baked routes including the narrow alleys and low booms.
	var grid=Walker.Grid
	for j in range(4,grid.ROWS.size(),12):
		for i in range(1,grid.ROWS[j].length(),8):
			var p:=Vector2(grid.X+i*grid.STEP,grid.Z+j*grid.STEP)
			if not w.can_stand(p): continue
			w.board(Vector3(p.x,Walker.floor_height(p)+Walker.EYE,p.y))
			if Walker.cell(p)==58:squeeze_cells+=1
			for a in [-1.3,0.,1.3]:
				c.orbit=a;c.tilt=-1.14;g.draw_world(.016);sample(g);stress+=1
				if w.eye_height<1.63:duck_cells+=1
	chk(stress>250 and squeeze_cells>0 and duck_cells>0,"no constrained stance coverage")
	chk(min_clearance>.22 and max_bone_error<.002 and max_sole_error<.009,"contact/IK/eye clearance on real fitted routes")
	c.choose(0);g.draw_world(0);chk(not b.mesh_root.visible,"exterior drew incomplete body")
	print("DECK_BODY checks=",checks," failures=",failures," midstance_probes=",support_checks," slide=",max_drag," max_sole_m=",max_sole_error," min_eye_margin=",min_clearance," lift=",peak_lift," poses=",stress," squeeze=",squeeze_cells," duck=",duck_cells," max_bone_m=",max_bone_error," contacts=",left_contacts,"/",right_contacts)
	g.free();quit(1 if failures else 0)
