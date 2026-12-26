extends SceneTree
# Test actual imported 3D morph coordinates in the shipped scene.
const WALK=preload("res://code/deck_walker.gd")
class Load:
	var sail:=1.
	var mat_progress:=0.
	var area:=.125
	func breach_area_m2()->float:return area
	func stage(_health:float)->int:return 0
	func steering_factor()->float:return 1.
var total:=0;var failed:=0
func check(ok:bool,msg:String)->void:
	total+=1
	if not ok:
		failed+=1
		if failed<12:printerr(msg)
func belay(p:Vector3)->bool:
	for z:float in [-10.77+20.95/24.,-10.77+20.95*4./24.]:
		var f:float=(z+11.32)/21.5
		var b:float=.052+2.879*pow(sin(PI*pow(f,1.068)*.849),.803)
		var h:float=1.821+1.248*(f-.554)*(f-.554)*3.69
		if absf(absf(p.x)-b)<.17 and absf(p.y-h)<.20 and absf(p.z-z)<.12:return true
	return absf(p.z+7.73)<.12 and p.y>2.55 and p.x<-.8
func _initialize():call_deferred("run")
func run()->void:
	var g=load("res://main.tscn").instantiate();root.add_child(g);g.set_process(false)
	var s=g.ship;var d:=Load.new()
	var body:TriangleMesh=s.SHIP.generate_triangle_mesh()
	check(s._apron==null,"allocated while unused")
	var stand:Vector3=s.mat_interaction_point();var foot:=Vector2(stand.x,stand.z)
	check(WALK.is_clear(foot) and absf(stand.y-WALK.floor_height(foot))<.001,"line station inaccessible")
	d.mat_progress=.0001;s.apply_damage(d)
	var inst:MeshInstance3D=s._apron;var mesh:ArrayMesh=inst.mesh
	check(mesh.get_surface_count()==4 and mesh.get_blend_shape_count()==10,"asset import")
	var base:=[];var targets:=[];var surf_indices:=[]
	for i in mesh.get_surface_count():
		var a:=mesh.surface_get_arrays(i)
		base.append(a[Mesh.ARRAY_VERTEX]);surf_indices.append(a[Mesh.ARRAY_INDEX])
		var keyset:=[]
		for key in mesh.surface_get_blend_shape_arrays(i):keyset.append(key[Mesh.ARRAY_VERTEX])
		targets.append(keyset)
	var worst:=Vector3.ZERO;var wr:=Vector3.ZERO;var wstep:=0;var rstep:=0;var mingap:=INF;var maxgap:=0.;var sampled:=0;var crossing:=0;var n_edges:=0
	for step in range(1,81):
		d.mat_progress=float(step)/80.;s.apply_damage(d)
		check(inst.visible and absf(s._bow_open-1.)<.000001,"mat changed physical hull opening")
		var weights:=PackedFloat32Array();var sum:=0.
		for i in 10:
			weights.append(inst.get_blend_shape_value(i));sum+=weights[i]
		check(sum<=1.00001,"nonconvex morph")
		var cloth_pts:=PackedVector3Array()
		for i in mesh.get_surface_count():
			var vs:PackedVector3Array=base[i]
			var local:=PackedVector3Array()
			for j in vs.size():
				var pt:=vs[j]*(1.-sum)
				for k in 10:
					if weights[k]>0.:pt+=Vector3(targets[i][k][j])*weights[k]
				local.append(pt)
				if i!=3:cloth_pts.append(pt)
			# Direct edge/triangle intersection, not a silhouette test: the
			# downhaul can legitimately pass inboard of a suspended anchor.
			if i==3:
				var rope_ix:PackedInt32Array=surf_indices[i]
				for k in range(0,rope_ix.size(),3):
					for e in 3:
						var aa:=local[rope_ix[k+e]];var bb:=local[rope_ix[k+(e+1)%3]]
						if aa.distance_squared_to(bb)<1e-10:continue
						var hit:=body.intersect_segment(aa,bb);n_edges+=1
						if hit.has("position") and not belay(hit.position):
							crossing+=1;wr=hit.position;rstep=step

			# Check actual triangle interiors as well, not just control vertices.
			if i!=3:
				var ix:PackedInt32Array=surf_indices[i]
				for n in range(0,ix.size(),3):
					cloth_pts.append((local[ix[n]]+local[ix[n+1]]+local[ix[n+2]])/3.)
		var lo:=INF;var hi:=-INF;var fwd:=INF;var aft:=-INF
		for pt in cloth_pts:
			var hit:=body.intersect_segment(Vector3(-5.,pt.y,pt.z),Vector3(0.,pt.y,pt.z))
			if hit.has("position"):
				var dx:=float(Vector3(hit.position).x)-pt.x
				if dx<mingap:worst=pt;wstep=step
				mingap=minf(mingap,dx);sampled+=1
				if step==80 and absf(pt.y+.70)<.08:maxgap=maxf(maxgap,dx)
			lo=minf(lo,pt.y);hi=maxf(hi,pt.y);fwd=minf(fwd,pt.z);aft=maxf(aft,pt.z)
		if step==1:check(lo>2.3,"cloth not initially gathered at rail")
		if step==52:check(lo>-.72 and lo<-.48,"lower edge not approaching split at 65pct")
		if step==80:
			check(hi>-.40 and lo< -1.06 and fwd< -9.73 and aft> -7.50,"seated apron misses sprung seam")
			print("SEATED bounds y ",lo,"..",hi," z ",fwd,"..",aft)
	for p in [.91,.65,.33,.12,.0]:
		d.mat_progress=p;s.apply_damage(d)
		check(absf(s._apron_pose-p)<.00001 and inst.visible==(p>0.),"reverse haul/reset")
	check(sampled>50000 and mingap>=-.003,"canvas intersects hull: "+str(mingap))
	check(maxgap<.051,"cloth not seated closely across actual seam: "+str(maxgap))
	check(crossing==0 and n_edges>500000,"unintended rope crossings: "+str(crossing))
	d.area=0.;s.apply_damage(d)
	check(not s._split_shell.visible and not inst.visible,"repairs should hide unused gear")
	print("APRON checks=",total," failed=",failed," fit samples=",sampled," minimum canvas clearance=",mingap," maximum seated gap=",maxgap," tested cord edges=",n_edges," crossings=",crossing)
	print("worst cloth=",worst," step=",wstep," rope=",wr," step=",rstep)
	g.free();quit(1 if failed else 0)
