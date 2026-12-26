extends SceneTree
# Projection of the *deformed asset triangles*, not a second hull-shape proxy.
var checks:=0
var errors:=0
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		errors+=1
		if errors<12:printerr(msg)
func _initialize():call_deferred("run")

func shell(mesh:ArrayMesh,phase:float)->PackedVector3Array:
	var tris:=PackedVector3Array()
	for surface in mesh.get_surface_count():
		var vs:PackedVector3Array=mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		var moves:PackedVector3Array=mesh.surface_get_blend_shape_arrays(surface)[0][Mesh.ARRAY_VERTEX]
		for i in vs.size():tris.append(vs[i].lerp(moves[i],phase))
	return tris

func gap(tris:PackedVector3Array,z:float)->float:
	# Intersect each *port* triangle with the constant-station plane;
	# projected occupied y intervals include the through-thickness reveal.
	var spans:=[]
	for i in range(0,tris.size(),3):
		var a:=tris[i];var b:=tris[i+1];var c:=tris[i+2]
		if maxf(a.x,maxf(b.x,c.x))>=0. or minf(a.z,minf(b.z,c.z))>=z or maxf(a.z,maxf(b.z,c.z))<=z:continue
		var ends:=[]
		for j in 3:
			var p:=tris[i+j];var q:=tris[i+((j+1)%3)]
			if (p.z-z)*(q.z-z)<0.:ends.append(lerpf(p.y,q.y,inverse_lerp(p.z,q.z,z)))
		if ends.size()==2:spans.append(Vector2(minf(ends[0],ends[1]),maxf(ends[0],ends[1])))
	spans.sort_custom(func(a,b):return a.x<b.x)
	var edge:=-2.
	var aperture:=0.
	for span:Vector2 in spans:
		if span.x>edge+.00001 and edge> -1.2 and span.x<-.35:aperture+=span.x-edge
		edge=maxf(edge,span.y)
	return aperture

func measure(mesh:ArrayMesh,phase:float)->float:
	var tris:=shell(mesh,phase)
	var area:=0.
	for j in 89:
		var z:=-9.68+2.10*(j+.5)/89.
		area+=gap(tris,z)*2.10/89.
	return area

func run()->void:
	var g=load("res://main.tscn").instantiate();root.add_child(g);g.set_process(false)
	var s=g.ship;var d=g.nav.damage
	var original=s._baked_ship.mesh
	var slot:int=original.surface_find_by_name("6")
	var mats:=[]
	for i in original.get_surface_count():mats.append(s._baked_ship.get_surface_override_material(i))
	check(s._split_shell==null,"intact ship allocated alternate mesh")
	for h in [1.,.95,.72,.65]:
		d.hull=h;s.apply_damage(d)
		check(s._split_shell==null,"structural wear without an opening should not alter skin")
	for h in [.60,.45,.25,0.]:
		d.hull=h;s.apply_damage(d)
		var w:float=s._split_shell.get_blend_shape_value(0)
		check(s._split_shell.visible and absf(w-d.breach_area_m2()/.125)<.000001,"hydraulic ratio mismatch")
		check(s._split_shell.mesh.get_surface_count()==2 and s._split_shell.get_surface_override_material(0)==mats[slot] and s._split_shell.get_surface_override_material(1)==s.finishes[0],"wrong shell material")
		for i in original.get_surface_count():
			if i!=slot:check(s._baked_ship.get_surface_override_material(i)==mats[i],"unrelated terrain or rig remapped")
		var a:=measure(s._split_shell.mesh,w)
		print("retained=",h," hydraulic=",d.breach_area_m2()," mesh lateral open area=",a)
		check(absf(a-d.breach_area_m2())<.00012,"projected lip aperture diverges from flow solver")
	var mesh:ArrayMesh=s._split_shell.mesh
	var pts:PackedVector3Array=shell(mesh,1.)
	check(absf(gap(pts,-8.63)-.083)<.007,"aperture not near sampled bow station/depth")
	check(gap(pts,-10.)<.0001 and gap(pts,-7.40)<.0001,"leak outside two tapered ends")
	var max_delta:=0.;var moved:=0
	for i in mesh.get_surface_count():
		var base:PackedVector3Array=mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
		var goal:PackedVector3Array=mesh.surface_get_blend_shape_arrays(i)[0][Mesh.ARRAY_VERTEX]
		var normal:PackedVector3Array=mesh.surface_get_arrays(i)[Mesh.ARRAY_NORMAL]
		var goal_n:PackedVector3Array=mesh.surface_get_blend_shape_arrays(i)[0][Mesh.ARRAY_NORMAL]
		for t in range(0,base.size(),3):
			var a:=goal[t];var b:=goal[t+1];var c:=goal[t+2]
			if maxf(a.distance_to(base[t]),maxf(b.distance_to(base[t+1]),c.distance_to(base[t+2])))<.000001:
				check(normal[t].dot(goal_n[t])>.99999,"unchanged hull acquired a lighting seam")
			else:
				check(absf((b-a).cross(c-a).normalized().dot(goal_n[t]))>.995,"lip normal does not follow bent timber")
		for j in base.size():
			var dist:=goal[j].distance_to(base[j])
			if dist<.000001:continue
			moved+=1;max_delta=maxf(max_delta,dist)
			check(base[j].x<0. and base[j].z>=-9.681 and base[j].z<=-7.579 and absf(base[j].y+.70)<.28,"motion outside seeded pressure seam")
	check(moved>100 and max_delta<.09,"unexpected opening runout")
	for tier in [0,2]:
		s.set_rig_quality(tier);check(s._split_shell.visible and s._split_shell.mesh==mesh,"Economy/High leaked or disabled the seam")
	g.action("pause");g.action("repair");g.action("resume");g.drive(1./30.,0.,0.)
	check(s._baked_ship.mesh==original and not s._split_shell.visible and d.hull==1. and d.flood==0.,"repair failed to restore original shell")
	for i in original.get_surface_count():check(s._baked_ship.get_surface_override_material(i)==mats[i],"repair left an override")
	var intact=g.ship._split_shell
	g.action("weather2")
	var opened:=-1;var largest:=0.
	for sec in 140:
		var n=g.nav;var target:float=n.wind_dir+PI-.70
		var turn:=clampf(1.5*angle_difference(n.heading,target)-3.*n.yaw_rate,-1.,1.)
		g.drive(1.,turn,0.)
		if s._split_shell.visible and opened<0:opened=sec+1
		largest=maxf(largest,float(s._bow_open))
		check(absf(float(s._bow_open)*.125-d.breach_area_m2())<1e-7,"live sea and visible opening diverged")
	check(opened>0 and largest>.6 and d.flood>0. and intact==s._split_shell,"actual pounding didn't open/cached wrong hull")
	print("BOW SHELL checks=",checks," errors=",errors," moved=",moved," max displacement_m=",max_delta," natural leak_s=",opened," max fraction=",largest)
	for p in g.sound.voices.values():p.stop()
	g.free();quit(1 if errors else 0)
