extends SceneTree
## Read-only measurement of the as-authored Aurora, not a ship stability book.
const HULL = preload("res://art/ship.res")
const NAV = preload("res://code/navigation.gd")
const DAMAGE = preload("res://code/ship_damage.gd")
const DT := 1.0 / 60.0
const SPAN := 25.0 # centred midships; same 25 m extent at every resolution
var failures := 0
func check(ok:bool, msg:String) -> void:
	if not ok: failures+=1; printerr(msg)
func _initialize() -> void: call_deferred("run")

# Slice the actual baked starboard hull on a uniform z grid. The symmetric
# outermost half-breadths are the same envelope convention as loft_hydrostatics.
func breadths(y:float, count:int) -> PackedFloat64Array:
	var w:=PackedFloat64Array()
	w.resize(count)
	var dz:=SPAN/count
	for s in HULL.get_surface_count():
		var ar:Array=HULL.surface_get_arrays(s)
		var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
		var ix:PackedInt32Array=ar[Mesh.ARRAY_INDEX]
		for j in range(0,ix.size() if ix.size() else v.size(),3):
			var a:=v[ix[j] if ix.size() else j]
			var b:=v[ix[j+1] if ix.size() else j+1]
			var c:=v[ix[j+2] if ix.size() else j+2]
			if y<minf(a.y,minf(b.y,c.y)) or y>maxf(a.y,maxf(b.y,c.y)) or maxf(a.x,maxf(b.x,c.x))<=0.: continue
			var u:=b-a; var t:=c-a
			var det:=u.y*t.z-u.z*t.y
			if absf(det)<1e-9:continue
			var j0:=clampi(floori((minf(a.z,minf(b.z,c.z))+.5*SPAN)/dz-.5),0,count-1)
			var j1:=clampi(ceili((maxf(a.z,maxf(b.z,c.z))+.5*SPAN)/dz-.5),0,count-1)
			for k in range(j0,j1+1):
				var z:=(k+.5)*dz-.5*SPAN
				var p:=((y-a.y)*t.z-(z-a.z)*t.y)/det
				var q:=(u.y*(z-a.z)-u.z*(y-a.y))/det
				if minf(p,q)>=-1e-6 and p+q<=1.000001:
					w[k]=maxf(w[k],2.*(a.x+p*u.x+q*t.x))
	return w

func envelope(count:int, y:float, area:float) -> Array:
	var width:=breadths(y,count)
	var dz:=SPAN/count
	var outer_a:=0.; var outer_i:=0.;var beam:=0.
	for w in width:
		outer_a+=w*dz;outer_i+=w*w*w*dz/12.;beam=maxf(beam,w)
	# Illustrative symmetric midships opening, 0.10 m clearance each side.
	# Fit ONLY at the sampled level; tank length/subdivisions not in source.
	var a:=0.;var it:=0.;var l:=0.;var max_w:=0.;var double_half_first:=0.
	for i in range(count/2):
		var wp:=maxf(0.,width[count/2+i]-.20)
		var wm:=maxf(0.,width[count/2-1-i]-.20)
		var pair:=wp+wm
		if pair<=0.:continue
		var step:=minf(dz,(area-a)/pair)
		a+=step*pair;it+=step*(wp**3+wm**3)/12.;l+=2.*step
		double_half_first+=step*(wp*wp+wm*wm)/4. # twice first moment of starboard half about keel
		max_w=maxf(max_w,maxf(wp,wm))
		if a>=area-1e-8:break
	check(absf(a-area)<.001,"footprint did not fit")
	var half_centroid:=double_half_first/a
	return [outer_a,outer_i,beam,l,max_w,it, it-a*half_centroid**2]

func geometry() -> void:
	var y:float=-DAMAGE.SEAM_DEPTH_M-DAMAGE.HOLD_FLOOR_BELOW_SEAM_M+.5*DAMAGE.MAX_FLOOD_M3/DAMAGE.HOLD_PLAN_M2
	var fine:=envelope(800,y,DAMAGE.HOLD_PLAN_M2)
	var coarse:=envelope(400,y,DAMAGE.HOLD_PLAN_M2)
	var dwl:=envelope(800,0.,DAMAGE.HOLD_PLAN_M2)
	var disp:float=DAMAGE.DISPLACEMENT_M3+.5*DAMAGE.MAX_FLOOD_M3
	check(fine[6]>0. and fine[6]<fine[5] and fine[5]<DAMAGE.HOLD_PLAN_M2*fine[2]**2/12.,"invalid open/split sensitivity bounds")
	check(absf(fine[5]-coarse[5])<.04,"sampled moment did not converge")
	check(absf(dwl[0]-DAMAGE.WATERPLANE_M2)<.6,"waterplane area differs from game")
	print("HULL design_A/I/B=",dwl.slice(0,3)," half_flood_surface_y=",y," at_level_A/I/B=",fine.slice(0,3))
	print("PROXY fit_area=",DAMAGE.HOLD_PLAN_M2," L/Bmax/I=",fine.slice(3,6)," I_coarse=",coarse[5]," dGM_m_unsplit=",fine[5]/disp," dGM_m_centerline_split=",fine[6]/disp," box_bound_m=",DAMAGE.HOLD_PLAN_M2*fine[2]**2/(12.*disp))

func roll_replay() -> void:
	for s in [-1.,1.]:
		var dry=NAV.new();var wet=NAV.new();wet.damage.flood=.5
		for n in [dry,wet]:
			n.speed=0.;n.heading=0.;n.side=Vector2.RIGHT;n.fwd=Vector2(0.,-1.)
		var max_delta:=0.;var flat:=func(_x,_z):return 0.
		for n in [dry,wet]:n.buoyancy(0.,flat)
		var plane:=func(x,_z):return .16*s*x
		for i in 1800:
			for n in [dry,wet]:
				n._heel=s*.30 if i<900 else -s*.30
				n.buoyancy(DT,plane)
			max_delta=maxf(max_delta,absf(dry.attitude.z-wet.attitude.z))
			if i==899:
				check(absf((wet.attitude.x-dry.attitude.x)-wet.damage.draft_offset())<.0001,"prescribed flood did not settle to expected draft")
				check(signf(dry.attitude.z)==s and wet.attitude.is_finite(),"invalid captive heel")
				print("CAPTIVE side=",s," dry/wet_deg=",rad_to_deg(dry.attitude.z),"/",rad_to_deg(wet.attitude.z)," draft_delta_m=",wet.attitude.x-dry.attitude.x)
		# Baseline diagnostic, not an invariant a future correction must pass.
		print("CAPTIVE identical_forcing_max_roll_delta_deg=",rad_to_deg(max_delta))

# Headless game route, closed seam but retained water prescribed, not a claim
# of naturally shipping 38 tonnes in 180 seconds. The captain holds a reach.
func voyage(canvas:float, fill:float) -> void:
	seed(71203)
	var g=load("res://main.tscn").instantiate()
	root.add_child(g);g.set_process(false)
	var n=g.nav
	n.select_weather(2,true)
	n.trim=canvas;n.canvas=canvas;n.damage.flood=fill
	g.water.advance(n.time,n.sea);n.buoyancy(0.,g.water.surface)
	var peak:=0.;var sq:=0.;var speed:=0.;var samples:=0;var min_draft:=INF
	var changed:=-1.
	for i in 720: # sample every .25 s, not an every-physics-tick peak
		var goal:float=n.wind_dir+PI-1.35
		var helm:=clampf(1.5*angle_difference(n.heading,goal)-3.*n.yaw_rate,-1.,1.)
		g.drive(.25,helm,0.)
		var ang:=rad_to_deg(n.attitude.z)
		peak=maxf(peak,absf(ang));sq+=ang*ang;speed+=n.speed;samples+=1
		min_draft=minf(min_draft,n.damage.draft_offset())
		if changed<0. and n.damage.sail<=n.damage.BREAK_LIMIT:changed=(i+1)*.25
	check(n.attitude.is_finite() and samples==720,"nonfinite or incomplete voyage")
	check(absf(n.damage.flood-fill)<1e-6,"fixture unexpectedly took additional water")
	check(n.damage.sail==1. if canvas<.3 else n.damage.sail==0.,"unexpected gale sail state")
	print("GALE canvas/fill=",canvas,"/",fill," n=",samples," peak_deg=",peak," rms_deg=",sqrt(sq/samples)," mean_speed=",speed/samples," draft_offset=",min_draft," failed_sail_s=",changed)
	for p in g.sound.voices.values():p.stop()
	g.free()

func run() -> void:
	if not ("--qa" in OS.get_cmdline_user_args() and "--live" in OS.get_cmdline_user_args()):
		printerr("Requires -- --qa --live; will not touch a player's voyage."); quit(2);return
	geometry();roll_replay()
	for canvas in [1.,.25]:
		for fill in [0.,.5]:voyage(canvas,fill)
	print("FLOOD_AUDIT failures=",failures)
	quit(0 if failures==0 else 1)
