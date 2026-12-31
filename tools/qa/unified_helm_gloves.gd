extends SceneTree
## Full game, actual rotating TurnedHelm mesh, routed input and camera stations.
var checks:=0
var failures:=0
var max_error:=0.
var max_joint:=0.
var max_step:=0.
var missing:=0
var plants:=0
var transfers:=0
var opened:=0
var old:=[]
var ids:=[99,99]
var frames:=0
var poses_json:Array=[]
var pause_delta:=0.
func chk(ok:bool,desc:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("HELM_GRIP: ",desc)
func key(k:Key,down:bool)->void:
	var ev:=InputEventKey.new()
	ev.physical_keycode=k;ev.keycode=k;ev.pressed=down
	Input.parse_input_event(ev);Input.flush_buffered_events()
func tap(k:Key)->void:
	key(k,true);key(k,false)
func vec(v:Vector3)->Array:return [v.x,v.y,v.z]
func sample(g)->void:
	var h=g.camera.sailor.helm_hands
	var cur:=[]
	var row={"wheel":g.hardware.helm.rotation.z,"hands":[]}
	for side in 2:
		var hand:MeshInstance3D=h.glove[side]
		cur.append(hand.position)
		missing+=int(not hand.visible)
		if not old.is_empty():max_step=maxf(max_step,hand.position.distance_to(old[side]))
		if h.contact[side]:
			plants+=1
			if ids[side]!=99 and ids[side]!=h.peg[side]:transfers+=1
			ids[side]=h.peg[side]
			var a:float=h.peg[side]*h.PITCH
			var pt:Vector3=h.wheel.to_global(Vector3(sin(a),cos(a),0)*h.R)
			max_error=maxf(max_error,pt.distance_to(hand.global_position))
		if hand.get_blend_shape_value(0)>.80:opened+=1
		var u:MeshInstance3D=h.upper[side];var l:MeshInstance3D=h.lower[side]
		max_joint=maxf(max_joint,(u.transform*Vector3.UP).distance_to(l.position))
		var wrist:Vector3=hand.transform*Vector3(-.103 if side==0 else .103,-.002,.118)
		max_joint=maxf(max_joint,(l.transform*Vector3.UP).distance_to(wrist))
		row.hands.append([vec(hand.position),atan2(hand.basis.y.x,hand.basis.y.y),hand.get_blend_shape_value(0),vec(u.position),vec(l.position),vec(wrist)])
	old=cur;frames+=1
	if OS.get_environment("AURORA_GRIP_STUDY")!="":poses_json.append(row)

func _initialize():call_deferred("run")
func run()->void:
	var g=load("res://main.tscn").instantiate();root.add_child(g);g.set_process(false)
	var c=g.camera;var h=c.sailor.helm_hands
	chk(c.view==0 and h.root==null,"allocated while cruising outside")
	tap(KEY_C);tap(KEY_C);g.draw_world(0)
	chk(h.root!=null and h.root.visible,"helm did not show hands")
	if h.root==null:quit(1);return
	chk(h.contact[0] and h.contact[1],"did not take two handles at neutral")
	chk(h.glove[0].get_blend_shape_count()==1 and h.glove[1].get_blend_shape_count()==1,"no open grips")
	for ob in h.root.find_children("*","MeshInstance3D",true,false):
		chk(ob.layers==4 and (g.water.flip.cull_mask&ob.layers)==0 and ob.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"exterior reflection ghost")
	sample(g)
	# Gentle changes of heading and three full simulated one-key hard-over reversals.
	for step in 541:
		g.nav.rudder=.999*sin(step*TAU/540.)
		g.draw_world(1./60.);sample(g)
	for k in [KEY_A,KEY_D,KEY_A]:
		key(k,true)
		for i in 100:
			g._process(1./60.);sample(g)
			if i==2:
				var lp:Vector3=h.glove[0].position;var rp:Vector3=h.glove[1].position
				var lf:float=h.last_open[0];var rf:float=h.last_open[1]
				g.draw_world(0.)
				pause_delta=maxf(pause_delta,maxf(lp.distance_to(h.glove[0].position),rp.distance_to(h.glove[1].position)))
				pause_delta=maxf(pause_delta,maxf(absf(lf-h.last_open[0]),absf(rf-h.last_open[1])))
		key(k,false)
	for i in 180:g._process(1./60.);sample(g)
	chk(frames>1000 and missing==0,"lost a physically reachable glove")
	chk(plants>800 and transfers>=8 and opened>60,"full signed sweep did not release and recapture")
	chk(max_error<.00015 and max_joint<.0001,"pose moved off peg or sleeve")
	chk(max_step<.041,"hand popped between spokes")
	chk(pause_delta<.00001,"paused redraw snapped a transferring hand")
	chk(h.contact[0] and h.contact[1],"did not settle with both grips at rest")
	g.nav.pos+=Vector2(-2000,3000);g.recenter();g.draw_world(0);sample(g)
	chk(max_error<.0002 and h.root.visible,"lost registration on rebase")
	# F/G observation overlays reuse the same camera AFTER cam.place().
	g.marine.visibility=.9 # one observable, deterministic shoal
	tap(KEY_F);g.draw_world(0);chk(g.wildlife.watching and not h.root.visible,"F observation displayed gloves")
	g.marine.visibility=.9;tap(KEY_G);g.draw_world(0);chk(g.wildlife.watching and not h.root.visible,"G species view displayed gloves")
	tap(KEY_F);g.draw_world(0);chk(not g.wildlife.watching and h.root.visible,"did not resume after leaving observation")
	tap(KEY_E);g.draw_world(0);chk(c.walking and not h.root.visible,"walking kept helm grip")
	c.choose(1);g.draw_world(0);chk(not h.root.visible,"bow station kept hands")
	c.choose(2);g.draw_world(0);tap(KEY_F5);tap(KEY_F9);g.draw_world(0)
	chk(c.view==0 and not h.root.visible,"load left orphaned hands")
	if OS.get_environment("AURORA_GRIP_STUDY")!="":
		var f:=FileAccess.open(OS.get_environment("AURORA_GRIP_STUDY"),FileAccess.WRITE)
		f.store_string(JSON.stringify(poses_json));f.close()
	print("HELM_GRIP checks=",checks," failures=",failures," frames=",frames," missing=",missing," plants=",plants," transfers=",transfers," open=",opened," max_peg_m=",max_error," max_joint_m=",max_joint," max_step_m=",max_step)
	g.free();quit(1 if failures else 0)
