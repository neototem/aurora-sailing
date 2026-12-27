extends SceneTree
## Physical coupons, independently integrated volume, plus real FFT samples and origin shifts.
const Damage=preload("res://code/ship_damage.gd")
const H=preload("res://code/hatch_downflood.gd")
const DT:=1./60.
class Nav:
	var pos:=Vector2.ZERO
	var fwd:=Vector2.UP
	var rudder:=0.
	var speed:=0.
	func pose()->Transform3D:return Transform3D(Basis.IDENTITY,Vector3(pos.x,0.,pos.y))
class Rail:
	func _rail(z:float,sign_x:float)->Vector3:return Vector3(sign_x*2.85,1.821,z)
class Sea:
	var depth:=2.32
	var rails_wet:=true
	var bridge_wet:=true
	var aperture_wet:=true
	var partial_crest:=false
	var disjoint:=false
	var calls:=0
	func skin_height(_p:Vector2,l:Vector3,_speed:float,_ctr:Vector2,_fwd:Vector2)->float:
		calls+=1
		if absf(l.x)>2.:return depth if rails_wet and (not disjoint or l.z<H.ZC) else 0.
		if absf(l.x)>.50:return depth if bridge_wet else 0.
		if not aperture_wet or (partial_crest and l.z<H.ZC):return 0.
		return depth
var checks:=0;var errors:=0
func ck(ok:bool,msg:String):
	checks+=1
	if not ok:errors+=1;printerr("HATCH_FLOW: ",msg)
func _initialize():call_deferred("run")
func coupon(hz:int)->Array:
	var n:=Nav.new();var r:=Rail.new();var w:=Sea.new();var d:=Damage.new();var integral:=0.;var residual:=0.
	var peak:=0.;var half:=0.;var closed:=0.;var opening_samples:=0;var tick:=0;var accumulator:=0.
	for frame in hz*7:
		var t:=float(frame)/hz
		if t==1.:d.set_hatch_target(true)
		if t==3.:d.set_hatch_target(false)
		if t==4.:d.pump_active=true
		accumulator+=1./hz
		while accumulator>=DT-1e-12:
			accumulator-=DT
			d.sample_hatch(n,w,r,DT);d.step(n,DT)
			integral+=(d.last_hatch_flow_m3s-d.last_pump_flow_m3s+d.last_breach_flow_m3s)*DT
			residual=maxf(residual,absf(integral-d.flood*d.MAX_FLOOD_M3))
			if tick==82:half=d.last_hatch_flow_m3s
			if tick==239:closed=d.flood*d.MAX_FLOOD_M3
			peak=maxf(peak,d.last_hatch_flow_m3s)
			opening_samples+=int(d.last_hatch_flow_m3s>0.)
			tick+=1
	ck(d.hull==1. and d.sail==1. and d.rudder==1.,"hatch water created structural damage")
	ck(half>0. and half<peak and opening_samples>100,"partial opening/closure failed")
	ck(residual<1e-11 and d.flood*d.MAX_FLOOD_M3<closed and d.last_hatch_flow_m3s==0.,"balance, pump or closure failed")
	return [integral,peak,half,residual,tick]
func run():
	var n:=Nav.new();var r:=Rail.new();var w:=Sea.new();var d:=Damage.new()
	for i in 180:d.sample_hatch(n,w,r,DT);d.step(n,DT)
	ck(w.calls==0 and d._hatch_sampler==null and d.flood==0.,"closed hull sampled waves or allocated")
	d.set_hatch_target(true)
	for i in 47:d.sample_hatch(n,w,r,DT);d.step(n,DT)
	var peak:=d.last_hatch_flow_m3s
	ck(d.hatch_travel==1. and H.opening_left(1.)==-H.HALF and peak>0.,"open under crest did not admit")
	var supply:=2.*(2./3.)*H.CD*(H.Z1-H.Z0)*sqrt(2.*H.G)*pow(2.32-1.821-H.CAP,1.5)
	var upper:=H.CD*(H.Z1-H.Z0)*2.*H.HALF*sqrt(2.*H.G*(2.32-H.LIP))
	ck(absf(peak-minf(supply,upper))<2e-6,"independent square-head or supply limit")
	w.depth=3.6
	d.sample_hatch(n,w,r,DT);d.step(n,DT);var before:=d.last_hatch_flow_m3s
	w.partial_crest=true
	d.sample_hatch(n,w,r,DT);d.step(n,DT)
	ck(absf(d.last_hatch_flow_m3s-.5*before)<2e-6,"localized crest not integrated only across wet cells")
	w.disjoint=true;d.sample_hatch(n,w,r,DT);d.step(n,DT)
	ck(d.last_hatch_flow_m3s==0.,"disconnected fore/aft strips supplied one another")
	w.partial_crest=false;w.disjoint=false
	for mode in 3:
		w.rails_wet=mode!=0;w.bridge_wet=mode!=1;w.aperture_wet=mode!=2
		d.sample_hatch(n,w,r,DT);d.step(n,DT)
		ck(d.last_hatch_flow_m3s==0.,"intake with missing over-cap, deck or lip connection")
	w.rails_wet=true;w.bridge_wet=true;w.aperture_wet=true
	d.flood=1.-1e-7;var room:=d.MAX_FLOOD_M3*(1.-d.flood)
	d.sample_hatch(n,w,r,DT);d.step(n,DT)
	ck(is_equal_approx(d.flood,1.) and absf(d.last_hatch_flow_m3s*DT-room)<1e-12,"cap overflow / metered unaccepted water")
	d.flood=.01; d.hull=.42;d.sample_entry(0.,1.,.20)
	var init:=d.flood*d.MAX_FLOOD_M3
	d.sample_hatch(n,w,r,DT);d.step(n,DT)
	ck(d.last_hatch_flow_m3s>0. and d.last_breach_flow_m3s>0. and absf((d.flood*d.MAX_FLOOD_M3-init)-(d.last_hatch_flow_m3s+d.last_breach_flow_m3s)*DT)<1e-11,"mixed seam/hatch streams not independent")
	d.step(n,DT);ck(d.last_hatch_flow_m3s==0.,"stale crest repeated")
	d.secure_hatch();ck(not d.hatch_target and d.hatch_travel==0. and d.last_hatch_flow_m3s==0.,"secure retained motion/flow")
	var a:=coupon(30);var b:=coupon(60);var c:=coupon(120)
	ck(a==b and b==c,"30/60/120 fixed-tick replays diverged")
	print("HATCH_FLOW coupon=",b," peak_supply_m3s=",peak," area_m2=",(H.Z1-H.Z0)*2.*H.HALF)
	var game=load("res://main.tscn").instantiate();root.add_child(game);game.set_process(false)
	game.action("weather0");d=game.damage_model;d.set_hatch_target(true)
	for sec in 60:game.drive(1.,0.,0.)
	ck(d.hatch_travel==1. and d.flood==0. and d.hull==1.,"calm 60 s sailing admitted water")
	# Actual FFT rather than a Weather enum or a plane: place the measuring fixture
	# below a specific wave. Do not claim that this forced immersion is a natural event.
	var real_nav=game.nav;real_nav.attitude=Vector3(-3.,.11,.23)
	d.sample_hatch(real_nav,game.water,game.ship,DT);d.step(real_nav,DT)
	var initial_rate:=d.last_hatch_flow_m3s;ck(initial_rate>.05,"real FFT crest/tilted lip never connected")
	var pos:Vector2=real_nav.pos
	var shift:=Vector2(1000.,-1000.);real_nav.pos-=shift;game.water.translate_domain(shift)
	d.sample_hatch(real_nav,game.water,game.ship,DT);d.step(real_nav,DT)
	ck(absf(initial_rate-d.last_hatch_flow_m3s)<.002,"actual 1 km domain shift changed hatch head")
	print("HATCH_FLOW real FFT controlled immersion ",initial_rate," vs ",d.last_hatch_flow_m3s," m3/s pos=",pos)
	for voice in game.sound.voices.values():voice.stop()
	game.queue_free();await process_frame;await create_timer(.12).timeout
	print("HATCH_FLOW checks=",checks," errors=",errors);quit(int(errors>0))
