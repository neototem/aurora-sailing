extends SceneTree
## Capture live, scheduled wildlife in the schooner's moving frame. Headless only.
## Pass --qa --live --audit-dir=/absolute/new/directory --route=0|1|2.
const HZ := 30
var game
var dir := ""
var route := -1
var out: FileAccess
var rudder_nodes: Array[Node] = []
var held := {}
var wing_gear: Array[Node] = []
var fabrics := {}
var wing_loops := []
var prev_tack := 0.0
var tack_count := 0
var bank_max := 0.0
var accel_max := 0.0
var old_speed := 0.0
var event_count := {}
var escape_ticks := 0


func _initialize():
	call_deferred("go")

func key(k:int,on:bool):
	if held.get(k,false)==on:return
	held[k]=on
	var e:=InputEventKey.new()
	e.keycode=k;e.physical_keycode=k;e.pressed=on
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func step_controls(i:int):
	var t:=float(i)/HZ
	var s:=1 if route==1 else -1
	var turn:=0
	if route!=0:
		if t>=5 and t<23: turn=s
		elif t>=24 and t<44: turn=-s
		elif t>=47 and t<59: turn=s
		elif t>=60 and t<72: turn=-s
		elif t>=77 and t<90: turn=s
	key(KEY_D,turn>0)
	key(KEY_A,turn<0)
	key(KEY_S,route!=0 and t>=10 and t<15)
	key(KEY_W,route!=0 and t>=17 and t<26)

func a3(v:Vector3)->Array:
	return [v.x,v.y,v.z]

func a4(v:Vector4)->Array:
	return [v.x,v.y,v.z,v.w]

func save_mesh(name:String,m:Mesh,tf:Transform3D):
	var f:=FileAccess.open(dir+"/"+name+"_faces.f32",FileAccess.WRITE)
	f.store_buffer((tf*m.get_faces()).to_byte_array())
	f.close()

func animal(kind:String,tag:int,m:MeshInstance3D,bb:AABB,extras:Array=[]):
	if not m.is_visible_in_tree():return
	var xf:Transform3D=game.ship.global_transform.affine_inverse()*m.global_transform
	var p:=xf.origin
	# Sphere round the mesh's local origin, using all eight actual/enlarged corners.
	var r:=0.
	for j in 8:r=maxf(r,(xf.basis*bb.get_endpoint(j)).length())
	var o:=a3(p)+[r]+a3(xf.basis.x)+a3(xf.basis.y)+a3(xf.basis.z)+extras
	entries.append([kind,tag,o])
	
var entries:=[]

func cue(p:Vector3,_v:Vector3,_s:float,k:String):
	event_count[k]=event_count.get(k,0)+1

func dyn_rect(n:MeshInstance3D,ship_inv:Transform3D)->AABB:
	var base:=n.get_aabb()
	# Ship's own custom culling bounds include material-driven rope sag and canvas.
	if n.custom_aabb.has_volume():base=n.custom_aabb
	if fabrics.has(n):
		var mat:ShaderMaterial=fabrics[n]
		base=AABB(mat.get_shader_parameter("tack"),Vector3.ZERO)
		for k in ["clew","throat","peak"]:
			base=base.expand(mat.get_shader_parameter(k))
		# sail_point: bilinear quad + bounded camber, crease and flutter.
		# Worst-case major-axis pad allows maximum belly/pressure/edge twist.
		var pad:=Vector3(2.1*absf(mat.get_shader_parameter("belly"))+1.36,.29,.46)
		base=AABB(base.position-pad,base.size+2.*pad)
	return (ship_inv*n.global_transform)*base

func go():
	var args:=OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--audit-dir="):dir=a.trim_prefix("--audit-dir=")
		if a.begins_with("--route="):route=int(a.trim_prefix("--route="))
	if not dir.is_absolute_path() or route not in [0,1,2] or not args.has("--qa") or not args.has("--live"):
		quit(2);return
	if FileAccess.file_exists(dir+"/trace.jsonl") or DirAccess.make_dir_recursive_absolute(dir)!=OK:
		quit(2);return
	seed(127501)
	game=load("res://main.tscn").instantiate()
	game.quality=0
	root.add_child(game);current_scene=game;game.set_process(false)
	if not game.wildlife.enabled or not game.nav.climate.currents:
		printerr("Not a live voyage");quit(2);return
	var bake:MeshInstance3D=game.ship._baked_ship
	save_mesh("ship",bake.mesh,game.ship.global_transform.affine_inverse()*bake.global_transform)
	var pod=game.wildlife.pod
	var m:Mesh=pod._pod[0].body.mesh
	var arr:=m.surface_get_arrays(0)
	for j in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_INDEX]:
		var f:=FileAccess.open(dir+"/dolphin_"+str(j)+".bin",FileAccess.WRITE)
		f.store_buffer(arr[j].to_byte_array());f.close()
	var rb:Node3D=game.ship.rudder_blade
	rudder_nodes=rb.find_children("*","MeshInstance3D",true,false)
	if rb is MeshInstance3D:rudder_nodes.append(rb)
	for idx in rudder_nodes.size():
		var n:MeshInstance3D=rudder_nodes[idx]
		save_mesh("rudder"+str(idx),n.mesh,rb.global_transform.affine_inverse()*n.global_transform)
	for n in game.ship.find_children("*","MeshInstance3D",true,false):
		if n!=bake and not rb.is_ancestor_of(n) and n!=rb:
			wing_gear.append(n)
	for mast in game.ship.masts:
		for pane in [mast.main,mast.top]:fabrics[pane.mesh]=pane.material
		wing_loops.append(mast)
	for jib in game.ship.jibs:fabrics[jib.sail.mesh]=jib.sail.material
	var hmodel:Mesh=game.wildlife.whale._animal.get_child(0).mesh
	var ha=hmodel.surface_get_arrays(0)
	for j in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_INDEX]:
		var f:=FileAccess.open(dir+"/whale_"+str(j)+".bin",FileAccess.WRITE)
		f.store_buffer(ha[j].to_byte_array());f.close()
	if hmodel.get_surface_count()!=1 or m.get_surface_count()!=1 or rudder_nodes.size()!=1 or not game.wildlife.whale._animal.get_child(0).transform.is_equal_approx(Transform3D.IDENTITY):
		printerr("Asset layout changed; update audit before using its bounds.");quit(2);return
	for part in game.wildlife.subjects:part.surface_event.connect(cue)
	game.wildlife.whale.launch.connect(cue)
	out=FileAccess.open(dir+"/trace.jsonl",FileAccess.WRITE)
	for i in HZ*98:
		step_controls(i)
		game._process(1./HZ)
		bank_max=maxf(bank_max,absf(game.nav.yaw_rate))
		if i>0:accel_max=maxf(accel_max,absf(game.nav.speed-old_speed)*HZ)
		old_speed=game.nav.speed
		if prev_tack!=0 and prev_tack!=game.nav._tack:tack_count+=1
		prev_tack=game.nav._tack
		entries.clear()
		for j in pod._count:
			var s=pod._pod[j]
			# Dummy renderer does not retain instance uniforms. Reconstruct from
			# current production state; matches _pose, not a rest-position fallback.
			var bend:=clampf(.91*s.yaw/maxf(s.v.length(),1.92),-.43,.43)
			var tuck:=clampf(s.arch*4.2+.31*s.effort,0.,1.)
			var spine:=Vector4(.112*sin(s.stroke)*s.effort,.217*sin(s.stroke-.76)*s.effort,-.35*cos(s.stroke-.61)*s.effort,s.arch)
			var posture:=Vector4(bend,.12+.123*tuck+.046*sin(s.stroke*.47),-.29*s.roll,tuck)
			animal("bottlenose",j,s.body,s.body.get_aabb().grow(s.body.extra_cull_margin),a4(spine)+a4(posture))
		var h=game.wildlife.whale
		if h._alive:
			var skin:MeshInstance3D=h._animal.get_child(0)
			var feather:Vector2=h._hide.get_shader_parameter("feather")
			var bones:Array=[feather.x,feather.y]
			for j in 16:bones.append_array(a3(h._spine[j])+a4(h._rotation[j]))
			animal("humpback",0,skin,skin.custom_aabb,bones)
			if h._retiring:escape_ticks+=1
		var bird=game.wildlife.bird
		if bird._airborne:animal("albatross",0,bird._model,bird._model.custom_aabb)
		for j in game.seabirds.birds.size():
			var b=game.seabirds.birds[j]
			for mesh in [b.near_mesh,b.far_mesh]:
				animal("kittiwake",j,mesh,mesh.custom_aabb)
		for j in game.dolphins.bodies.size():
			var n:Node3D=game.dolphins.bodies[j]
			if n.is_visible_in_tree():
				var skin:MeshInstance3D=n.find_children("*","MeshInstance3D",true,false)[0]
				animal("common",j,skin,skin.get_aabb().grow(skin.extra_cull_margin))
		var inv:Transform3D=game.ship.global_transform.affine_inverse()
		# Keep real, live spars and sail shader culling envelopes, apart from the
		# baked hull. Separate per-node bounds avoid treating the air between
		# distant fittings as solid.
		var birds:=[]
		for a in entries:
			if a[0] not in ["albatross","kittiwake"]:continue
			var v:Array=a[2]
			var p:=Vector3(v[0],v[1],v[2])
			var sep:=INF
			var near:=""
			for n in wing_gear:
				if not n.is_visible_in_tree():continue
				var box:=dyn_rect(n,inv)
				var d:=p.distance_to(p.clamp(box.position,box.end))-float(v[3])
				if d<sep:sep=d;near=str(game.ship.get_path_to(n))
			for mast in wing_loops:
				var sh:Transform3D=inv*mast.mount.global_transform
				# Robands and mast hoops are within .5 m of boom/gaff/head
				# and mast axis. Evaluate those lines directly (_lace).
				var b0:Vector3=mast.foot
				var b1:Vector3=mast.boom_mesh.transform*mast.clew
				var g0:Vector3=mast.main.material.get_shader_parameter("throat")
				var g1:Vector3=mast.main.material.get_shader_parameter("peak")
				for l in [[b0,b1],[g0,g1],[Vector3(0,b0.y,0),Vector3(0,g0.y,0)]]:
					var pa:Vector3=sh*l[0];var pb:Vector3=sh*l[1]
					var c:Vector3=pa if pa.distance_squared_to(pb)<1e-12 else Geometry3D.get_closest_point_to_segment(p,pa,pb)
					var d:=c.distance_to(p)-.5-float(v[3])
					if d<sep:sep=d;near="rigging hoops"
			birds.append([a[0],a[1],sep,near])
		var rx:Transform3D=inv*rb.global_transform
		out.store_line(JSON.stringify([i,entries,birds,a3(rx.origin)+a3(rx.basis.x)+a3(rx.basis.y)+a3(rx.basis.z)],"",true,true))
	out.close()
	for k in held.keys():key(k,false)
	var meta:={"route":route,"visits":game.wildlife.visits,"frames":HZ*98,"tack_changes":tack_count,"max_yaw_rad_s":bank_max,"max_accel_m_s2":accel_max,"events":event_count,"retiring_frames":escape_ticks,"rudder_meshes":rudder_nodes.size(),"gear_meshes":wing_gear.size(),"ship_tris":bake.mesh.get_faces().size()/3,"engine":Engine.get_version_info().string}
	var meta_file:=FileAccess.open(dir+"/route.json",FileAccess.WRITE)
	meta_file.store_string(JSON.stringify(meta,"\t"));meta_file.close()
	print("WILDLIFE_ROUTE ",JSON.stringify(meta))
	game.queue_free();await process_frame;quit()
