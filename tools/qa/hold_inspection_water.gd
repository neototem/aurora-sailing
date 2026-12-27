extends SceneTree
const W=preload("res://code/hold_inspection_water.gd")
const H=preload("res://tools/qa/hold_liquid_hull.gd")
const O=preload("res://tools/qa/hold_liquid_oracle.gd")
var checks:=0; var failures:=0
var max_vol_delta:=0.; var max_operating_delta:=0.
var max_head_error:=0.; var max_area_rel:=0.; var max_violation:=0.; var max_tris:=0
func ck(v:bool,why:String):
	checks+=1
	if not v:
		failures+=1
		if failures<30: printerr(why)
static func breadth(z:float)->float:
	for j in H.Z.size()-1:
		if z<H.Z[j+1]:
			return H.SCALE*lerpf(H.B[j],H.B[j+1],inverse_lerp(H.Z[j],H.Z[j+1],z))
	return H.B[-1]*H.SCALE
func sample(p:Vector3,n:Vector3,h:float)->void:
	var b:=breadth(p.z); var available:=b*clampf((p.y+1.4)/.7,0.,1.)
	var e:=maxf(absf(p.x)-available,maxf(-1.4-p.y,maxf(p.y-1.05,maxf(-8.7-p.z,p.z-8.1))))
	max_violation=maxf(max_violation,e)
	ck(e<3e-6 and absf(n.dot(p)-h)<2e-6,"escaped hold or plane: %s (%.8f)"%[p,e])
func geometry()->void:
	var ref=JSON.parse_string(FileAccess.get_file_as_string("res://tools/qa/hold_architecture/hold_reference.json"))
	ck(W.Z==ref.z_m and W.B==ref.unscaled_chine_half_breadth_m and W.SCALE==float(ref.half_breadth_factor.numerator)/ref.half_breadth_factor.denominator,"wrong reference stations")
	ck(W.FLOOR_Y==ref.y_invert_m and W.CHINE==ref.y_chine_m and W.TOP==ref.y_roof_m and W.LIMIT==ref.volume_sim_limit_m3,"reference dimensions")
	var geo:=H.sections(48)
	for deg:float in [-179.,-129.,-90.,-60.,-31.,-18.,-.1,0.,.5,12.,17.5,30.,45.,60.,85.,90.,112.,150.,180.]:
		var a:=deg_to_rad(deg); var n:=Vector3(sin(a),cos(a),0.)
		var frame:=O._orient(geo,a)
		for v:float in [.00001,.001,.03,.3,1.,8.,18.55,38.,65.,76.]:
			var h:=W.solve(v,a); var r:=O._fill(frame,v)
			max_head_error=maxf(max_head_error,absf(r[6]-h))
			var independent:=O._integrals(frame.e,h,true)
			var dv:=absf(independent[0]-v)
			max_vol_delta=maxf(dv,max_vol_delta)
			if v>=.03: max_operating_delta=maxf(max_operating_delta,dv/v)
			ck(dv<.00075 and (v<.03 or dv/v<.0014),"independent fixed-volume check V=%s heel=%s delta=%.8f"%[v,deg,dv])
			ck(absf(r[6]-h)<.0015,"head/volume [%s,%s] error %.9f"%[v,deg,h-r[6]])
			var pts:=W.vertices(h,a); var area:=0.
			max_tris=maxi(max_tris,pts.size()/3)
			ck(not pts.is_empty() and pts.size()%3==0,"missing wet patch [%s,%s]"%[v,deg])
			for i in range(0,pts.size(),3):
				var p:=pts[i]; var q:=pts[i+1]; var t:=pts[i+2]
				var face:=(q-p).cross(t-p)
				ck(face.dot(n)<=1e-6,"reversed Godot winding")
				area+=face.length()*.5
				for pt in [p,q,t,(p+q+t)/3.,p.lerp(q,.37),q.lerp(t,.63),t.lerp(p,.5)]: sample(pt,n,h)
			var target:=W._volume(h,sin(a),cos(a)).y
			var rel:=absf(area-target)/maxf(.0001,target)
			max_area_rel=maxf(max_area_rel,rel)
			ck(rel<.025,"undersized footprint V=%s heel=%s area=%.8f expected=%.8f rel=%.7f"%[v,deg,area,target,rel])
func run()->void:
	geometry()
	var game=load("res://main.tscn").instantiate(); root.add_child(game); game.set_process(false)
	var w:=W.new(); game.ship.add_child(w)
	ck(not w.visible and w.mesh==null and not w.is_processing(),"allocated or ticking while dry")
	w.refresh(0.,.22); ck(w.mesh==null,"allocated on zero water")
	var d=game.nav.damage
	d.hull=.41
	# Seed an already open seam, not the resulting water quantity.
	for i in 180: game.drive(1./60.,0.,0.)
	ck(d.flood>0.,"open seam did not admit seawater")
	present(game,w)
	ck(w.visible and w.mesh.get_surface_count()==1 and w.volume_m3>0.,"flood did not create one surface")
	var shader:=w.material_override as ShaderMaterial
	ck(shader!=null and shader.shader!=null and not shader.shader.code.contains("hint_screen_texture") and not shader.shader.code.contains("hint_depth_texture"),"unexpected scene-buffer read")
	ck(w.get_child_count()==0 and w.get_parent()==game.ship and w.transform==Transform3D.IDENTITY,"unexpected collision child or space")
	var entered:float=d.flood*d.MAX_FLOOD_M3
	d.hull=1.; d.pump_active=true
	for i in 600: d.step(game.nav,1./60.)
	present(game,w)
	var pumped:float=entered-d.flood*d.MAX_FLOOD_M3
	ck(pumped>.003 and w.volume_m3<entered and absf(w.volume_m3-d.flood*d.MAX_FLOOD_M3)<1e-8,"physical pump and water surface disagree")
	game.action("pause"); present(game,w)
	var hold:=w.updates; var h0:=w.head_m; var water:float=d.flood
	for i in 30: game._process(1./60.); present(game,w)
	ck(hold==w.updates and h0==w.head_m and d.flood==water,"paused water moved")
	game.nav.pos+=Vector2(2000,-1000); game.recenter(); game.draw_world(0.); present(game,w)
	ck(w.head_m==h0 and w.updates==hold and w.transform==Transform3D.IDENTITY,"origin shift changed local surface")
	w.conceal(); ck(not w.visible,"shut hatch did not hide")
	present(game,w); ck(w.visible and hold==w.updates,"reopen identical state rebuilt/lost prior surface")
	game.action("repair"); present(game,w); ck(d.flood==0. and not w.visible and w.mesh.get_surface_count()==0,"repair left ghost water")
	print("independent_volume_residual_max_m3=%.9f rel_above_30L=%.9f"%[max_vol_delta,max_operating_delta])
	var times:=PackedInt64Array()
	for i in 240:
		var a:=.35*sin(i/20.); var start:=Time.get_ticks_usec()
		w.refresh(1.+.01*i,a); times.append(Time.get_ticks_usec()-start)
	times.sort()
	print("HOLD_INSPECTION_WATER checks=%d failures=%d head_vs_48slice_max_m=%.8f area_delta_fraction=%.8f wall_violation_m=%.9f max_triangles=%d admitted_m3=%.6f pumped_m3=%.6f warm_cpu_us_p50=%d p95=%d"%[checks,failures,max_head_error,max_area_rel,max_violation,max_tris,entered,pumped,times[120],times[228]])
	for voice in game.sound.voices.values(): voice.stop()
	game.free()
	quit(1 if failures else 0)
func present(game,w)->void:
	var pose:Basis=game.ship.basis
	var h:=atan2(pose.x.y,pose.y.y)
	ck(absf(angle_difference(h,game.nav.attitude.z))<2e-6,"ship pose lost navigation heel")
	w.refresh(game.nav.damage.flood*game.nav.damage.MAX_FLOOD_M3,h)
func _initialize(): call_deferred("run")
