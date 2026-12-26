extends SceneTree
## Deterministic route, submergence, lifetimes, monotonic clock, pause,
## hull clearance, culling and floating-origin invariants. No special
## gameplay trigger is used. Run the additional capture for visual proof.
const Pod := preload("res://code/expanse_wildlife.gd")
class Vessel:
	var time:=4.83
	var pos:=Vector2.ZERO
	var fwd:=Vector2.UP
	var miles:=0.
	var speed:=5.4
	var storm:=0.
class Surface:
	var shift:=Vector2.ZERO
	func skin_height(p:Vector2,_a:Vector3,_b:float,_c:Vector2,_d:Vector2)->float:
		var g:=p+shift
		return .34*sin(g.x*.18+g.y*.05)
var failed:=0
func ok(check:bool,what:String)->void:
	if not check:failed+=1;printerr("FAIL ",what)
func _initialize()->void:call_deferred("run")
func run()->void:
	var cam:=Camera3D.new();root.add_child(cam)
	var a:=Pod.new();var b:=Pod.new();root.add_child(a);root.add_child(b)
	var n:=Vessel.new();var n2:=Vessel.new();var surf:=Surface.new();var s2:=Surface.new()
	var events_a:Array[Vector4]=[]
	var events_b:Array[Vector4]=[]
	a.surface_event.connect(func(point:Vector3,v:Vector3,size_m:float,tag:String):
		ok(point.is_finite() and v.is_finite() and tag=="dolphin" and size_m>0.,"valid event")
		events_a.append(Vector4(point.x+surf.shift.x,point.y,point.z+surf.shift.y,signf(v.y))))
	b.surface_event.connect(func(point:Vector3,v:Vector3,_size_m:float,_tag:String):
		events_b.append(Vector4(point.x,point.y,point.z,signf(v.y))))
	a.step(n,surf,cam,2);b.step(n2,s2,cam,2)
	var frames_up:=0;var peak:=-99.;var clear:=INF;var initial:=-1.;var max_rate:=0.;var origin_ok:=false;var pause_ok:=false;var lod_ok:=false
	var repath:=Vector2.ZERO
	for k in range(1,2701):
		var t:=k/30.; n.time=4.83+t; n.pos=Vector2.UP*5.4*t-repath;n.miles=5.4*t/1852.
		cam.position=Vector3(n.pos.x,4.,n.pos.y)
		a.step(n,surf,cam,2)
		for j in range(1,5):
			var subt:=(k-1.+j*.25)/30.
			n2.time=4.83+subt;n2.pos=Vector2.UP*5.4*subt;n2.miles=5.4*subt/1852.
			b.step(n2,s2,cam,2)
		if a.age>=0.:
			if initial<0.:initial=t
			for i in 3:
				max_rate=maxf(max_rate,(a.loc[i]+repath).distance_to(b.loc[i]))
				peak=maxf(peak,a.relative_y[i])
				if a.relative_y[i]>-.2 and absf((a.loc[i]-n.pos).dot(n.fwd))<12.:
					clear=minf(clear,absf((a.loc[i]-n.pos).x))
				if a.bodies[i].visible and a.relative_y[i]>.05:frames_up+=1
		if a.age>5.2 and not origin_ok:
			var prev=a.loc.duplicate();var shift:=Vector2(1000.,-1000.)
			a.translate_domain(shift);n.pos-=shift;repath=shift;surf.shift+=shift
			cam.position-=Vector3(shift.x,0.,shift.y);a.step(n,surf,cam,2)
			origin_ok=true
			for i in 3:ok((a.loc[i]+shift).distance_to(prev[i])<.0002,"local coordinate continuity")
		if a.age>7. and not pause_ok:
			var pose=a.bodies[0].transform;var p=a.loc.duplicate();var age=a.age
			for j in 18:a.step(n,surf,cam,2)
			ok(a.age==age and p==a.loc and pose.is_equal_approx(a.bodies[0].transform),"paused draw")
			pause_ok=true
		if a.age>8. and not lod_ok:
			var old:=cam.position;cam.position+=Vector3(280.,0.,0.);a.step(n,surf,cam,0)
			for o in a.bodies:ok(not o.visible,"far-LOD body cull")
			cam.position=old;lod_ok=true
	ok(events_a.size()>=16 and events_a.size()==events_b.size(),"surface-event count independent of refresh rate")
	var polarity:=0.
	for i in mini(events_a.size(),events_b.size()):
		var hit:=events_a[i]
		polarity+=hit.w
		ok(hit.w!=0. and hit.distance_to(events_b[i])<.025,"same contact after rebase and pause")
		ok(absf(hit.y-.34*sin(hit.x*.18+hit.z*.05))<.0001,"crossing anchored to local surface")
	ok(polarity==0.,"every emergence paired with one re-entry")
	print("Common dolphin wet/dry crossings ",events_a.size()," at 30 Hz and ",events_b.size()," at 120 Hz")
	ok(initial>=31.9 and initial<33.,"natural first encounter")
	ok(peak>.6 and peak<1.0 and frames_up>35,"breach resolved for multiple frames")
	ok(clear>4.5,"hull clearance at surface")
	ok(max_rate<.014,"30 vs 120 Hz and origin-shift path: %f"%max_rate)
	ok(a.serial==1 and a.age<0. and a.splash.is_empty(),"passing encounter ended")
	for body in a.bodies:ok(not body.visible,"no persistent vessel followers")
	ok(origin_ok and pause_ok and lod_ok,"exercise active group")
	# A stationary boat cannot repeatedly summon dolphins by waiting.
	for i in 900:
		n.time+=.5;n.speed=0.;a.step(n,surf,cam,0)
	ok(a.serial==1,"time alone did not spawn")
	print("wildlife start=%.2fs, visible-breach animal frames=%d, apex=%.3fm, min shoulder clearance=%.3fm, max 30/120Hz + 1km shift mismatch=%.5fm, failures=%d"%[initial,frames_up,peak,clear,max_rate,failed])
	a.free();b.free();cam.free();quit(1 if failed else 0)
