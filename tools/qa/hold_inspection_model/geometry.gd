extends SceneTree
const STOCK=preload("res://art/ship.res")
const WALK=preload("res://code/deck_walker.gd")
var errors:=0
var n:=0
func check(ok:bool,note:String)->void:
	n+=1
	if not ok:errors+=1;if errors<=12:printerr("FAIL ",note)
func cast_mesh(m:MeshInstance3D,tri:TriangleMesh,p:Vector3,q:Vector3,ship:Node3D)->Vector3:
	var xf:=ship.global_transform.affine_inverse()*m.global_transform
	var r:=tri.intersect_segment(xf.affine_inverse()*p,xf.affine_inverse()*q)
	return xf*Vector3(r["position"]) if r.has("position") else Vector3.INF
func _initialize():call_deferred("run")
func run():
	var g=load("res://main.tscn").instantiate();root.add_child(g);g.set_process(false);var s=g.ship
	var stock:Array=STOCK.get("_surfaces");var mod:Array=s.SHIP.get("_surfaces")
	for j in stock.size():
		for key in stock[j]:
			if key in ["index_data","index_count"] and j in [0,9]:continue
			check(stock[j][key]==mod[j][key],"changed packed "+str([j,key]))
		if j in [0,9]:
			var src:PackedInt32Array=STOCK.surface_get_arrays(j)[Mesh.ARRAY_INDEX]
			var dst:PackedInt32Array=s.SHIP.surface_get_arrays(j)[Mesh.ARRAY_INDEX]
			var pos:PackedVector3Array=STOCK.surface_get_arrays(j)[Mesh.ARRAY_VERTEX]
			var k:=0;var dropped:=0
			for t in range(0,src.size(),3):
				if k<dst.size() and src[t]==dst[k] and src[t+1]==dst[k+1] and src[t+2]==dst[k+2]:k+=3
				else:
					var m:Vector3=(pos[src[t]]+pos[src[t+1]]+pos[src[t+2]])/3.
					check(absf(m.x)<.5162 and m.y>1.60 and m.y<1.69 and m.z>.4441 and m.z<1.2555,"removed triangle beyond aperture")
					dropped+=1
			check(k==dst.size() and dropped==(381 if j==0 else 24),"indices no longer ordered subsequence")
	var old:=STOCK.generate_triangle_mesh();var hull:TriangleMesh=s.SHIP.generate_triangle_mesh()
	var lid:MeshInstance3D=s.hold_lid;var rim:MeshInstance3D=lid.get_parent().get_node("HatchCoaming")
	var lining:MeshInstance3D=s.hold_lining
	var ld:=lid.mesh.generate_triangle_mesh();var rm:=rim.mesh.generate_triangle_mesh();var ln:=lining.mesh.generate_triangle_mesh()
	check(lid.get_parent().get_child_count()==3 and not lining.visible and s._hold_water==null,"idle allocations")
	var p:Vector3=s.hold_inspect_point()
	check(WALK.is_clear(Vector2(p.x,p.z)) and not s.hold_inspect_obstacle().has_point(Vector2(p.x,p.z)),"usable stance")
	check(absf(WALK.floor_height(Vector2(p.x,p.z))-p.y)<.01,"stance floor")
	var old_cov:=0;var cover:=0
	for x in range(15):
		for z in range(13):
			var a:=Vector3(lerpf(-.47,.47,float(x)/14.),2.95,lerpf(.49,1.21,float(z)/12.))
			var b:=Vector3(a.x,.98,a.z)
			if not old.intersect_segment(a,b).is_empty():old_cov+=1
			if cast_mesh(lid,ld,a,b,s)!=Vector3.INF:cover+=1
			check(hull.intersect_segment(a,b).is_empty(),"stock planks remain behind lid")
	print("Closed rays old=",old_cov," lid=",cover)
	check(old_cov==195 and cover==195,"unsealed hatch")
	s.set_hold_hatch_open(true)
	for i in 60:s._step_hold_hatch((i+1)/60.)
	print("hatch ",s._hold_command," travel=",s._hold_travel," rot=",lid.rotation," basis=",lid.basis, " visible=",lining.visible)
	check(lining.visible and absf(lid.rotation.z-PI*.5)<.0001,"travel did not finish")
	var pin:Vector3=lid.position
	check(pin.distance_to(Vector3(-.543,1.764,(-11.32+30.*21.5/53.)))<.0001,"hinge moved")
	var eye:=Vector3(.680,3.19,.77);var nvisible:=0;var nwall:=0;var left_x:=INF;var right_x:=-INF
	for x in range(-8,9):
		for z in range(9):
			var target:=Vector3(x*.12,-1.53,.51+z*.08)
			if not hull.intersect_segment(eye,target).is_empty():continue
			if cast_mesh(lid,ld,eye,target,s)!=Vector3.INF:continue
			if cast_mesh(rim,rm,eye,target,s)!=Vector3.INF:continue
			var hit:=cast_mesh(lining,ln,eye,target,s)
			if hit!=Vector3.INF and hit.y<-.68:
				nvisible+=1;left_x=minf(left_x,hit.x);right_x=maxf(right_x,hit.x)
				if hit.y< -1.37:nwall+=1
	print("Lean rays reach actual V: ",nvisible," gutter=",nwall," x from ",left_x," to ",right_x)
	check(nvisible>=55 and nwall>=4,"not possible to see actual suction gutter")
	for x in [-.85,-.70,.69,.83]:
		for z in [.39,.77,1.27]:
			var a:=Vector3(x,2.9,z);var b:=Vector3(x,.95,z)
			var o:=old.intersect_segment(a,b);var now:=hull.intersect_segment(a,b)
			check(o.has("position") and now.has("position") and Vector3(o.position).distance_to(now.position)<.00002,"adjacent plank changed")
	s._open_bow(.60);check(s._split_shell.visible and s._bow_open==.60,"independent breach mesh lost")
	s.restore_jib_checkpoint([],1.)
	check(not s.is_hold_hatch_open() and not lining.visible and lid.rotation.z==0.,"valid restore did not secure")
	print("HOLD GEOMETRY ",n," checks; ",errors," failures")
	g.free();quit(1 if errors else 0)
