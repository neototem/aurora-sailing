extends SceneTree
# Independent hydraulic and work-state regression; main.tscn below supplies
# real nine-probe bow samples and the same fixed clock as the player's session.
const D=preload("res://code/ship_damage.gd")
const DT:=1./60.
var checks:=0
var errors:=0
class Vessel:
	var speed:=0.
	var rudder:=0.
func _initialize():call_deferred("run")
func ck(ok:bool,msg:String):
	checks+=1
	if not ok:errors+=1;printerr("FOTHER: ",msg)
func body(retained:float):
	var d=D.new()
	d.hull=retained
	return d
func tick(d,n,dt:float,imm:float=.1,entry:float=0.):
	d.sample_entry(entry,1.,imm);d.step(n,dt)
func haul(n,d,dt:float):
	tick(d,n,dt)
	d.mat_working=true
	for i in ceili(31./dt):tick(d,n,dt)
func tests():
	var n=Vessel.new()
	var intact=body(1.)
	intact.mat_working=true;tick(intact,n,DT)
	ck(not intact.mat_working and not intact.mat_can_work() and intact.mat_progress==0.,"sound hull accepts patch")
	var d=body(.55)
	for i in 1800:tick(d,n,DT)
	ck(d.mat_progress==0. and d.effective_breach_area_m2()==d.breach_area_m2(),"leaking hull self-patched")
	n.speed=-4.;d.mat_working=true;tick(d,n,DT)
	ck(not d.mat_working and not d.mat_can_work() and d.mat_progress==0.,"working while moving astern")
	n.speed=0.;d.mat_working=true;d.step(n,DT)
	ck(not d.mat_can_work() and not d.mat_working,"missing sea samples allowed work")
	d.mat_working=true;tick(d,n,DT,.1,3.)
	ck(not d.mat_working and not d.mat_can_work(),"violent re-entry allowed work")
	tick(d,n,1.5)
	ck(not d.mat_can_work(),"one crest's trough immediately lifted safety gate")
	tick(d,n,.51)
	ck(d.mat_can_work(),"settled bow failed to allow handling")
	d.mat_working=true
	for i in 360:tick(d,n,DT)
	var paid:float=d.mat_progress
	ck(absf(paid-.2)<1e-8 and d.effective_breach_area_m2()==d.breach_area_m2(),"concealed/early overlap sealed hull")
	d.mat_working=false
	for i in 120:tick(d,n,DT)
	ck(d.mat_progress==paid,"unattended mat kept hauling or fell off in calm")
	d.mat_working=true
	d.step(n,0.)
	ck(d.mat_progress==paid,"zero dt progressed mat")
	d.step(n,DT)
	ck(not d.mat_working and d.mat_progress==paid,"missing fresh outside sample retained operator")
	var fresh=body(.55);haul(n,fresh,1./120.);haul(n,d,DT)
	ck(d.mat_progress==1. and fresh.mat_progress==1. and not d.mat_working and not d.mat_can_work(),"made fast state/30s haul")
	ck(d.hull==.55 and absf(d.effective_breach_area_m2()/d.breach_area_m2()-.08)<1e-9,"mat restored hull or sealed perfectly")
	var ineffective=body(.55)
	d.flood=0.;tick(d,n,1.);tick(ineffective,n,1.)
	ck(absf(d.last_breach_flow_m3s/ineffective.last_breach_flow_m3s-.08)<1e-9,"flow not reduced to covered area")
	d.flood=.90;ineffective.flood=.90;tick(d,n,.001,-1.2);tick(ineffective,n,.001,-1.2)
	ck(d.last_breach_flow_m3s<0. and absf(d.last_breach_flow_m3s/ineffective.last_breach_flow_m3s-.55)<1e-6,"return flow not lifting perimeter")
	d.flood=.6;tick(d,n,30000.,-2.)
	ck(absf(d.flood*D.MAX_FLOOD_M3-D.HOLD_FLOOR_BELOW_SEAM_M*D.HOLD_PLAN_M2)<1e-11 and d.mat_progress==1.,"siphoned retained bilge")
	# Even a fast air-exposed mat is not peeled by a fabricated water drag.
	n.speed=8.;tick(d,n,3.,-2.)
	ck(d.mat_progress==1.,"emerged dressing peeled by dry speed")
	tick(d,n,.1,.1)
	ck(d.mat_progress<1. and d.mat_progress>.8,"overload must progressively peel, not teleport")
	var partial:float=d.mat_progress
	n.speed=2.;tick(d,n,30.)
	ck(d.mat_progress==partial and not d.mat_can_work(),"belayed mat lost at safe carrying speed")
	n.speed=8.;tick(d,n,12.)
	ck(d.mat_progress==0. and d.effective_breach_area_m2()==d.breach_area_m2(),"retained aperture after full peel")
	n.speed=0.;haul(n,d,1./30.);tick(d,n,.2,.1,8.)
	ck(d.mat_progress<1. and d.hull==.55,"wave entry alone cannot peel, or magical hull repair")
	d.reset();ck(not d.mat_working and d.mat_progress==0. and not d.mat_can_work(),"reset retained emergency gear state")
	# A moderate seam (~6e-4 m²) overwhelms this single pump with no mat;
	# the exact same hold can be pumped down once the dressing is seated.
	for h:float in [.60,0.]:
		var bare=body(h);var covered=body(h);haul(n,covered,DT)
		bare.flood=.1/D.MAX_FLOOD_M3;covered.flood=bare.flood
		bare.pump_active=true;covered.pump_active=true
		var inlet:=0.;var unmat:=0.;var pumped:=0.;var balance:=0.
		for i in 3600:
			tick(bare,n,DT);tick(covered,n,DT)
			unmat+=bare.last_breach_flow_m3s*DT;inlet+=covered.last_breach_flow_m3s*DT;pumped+=covered.last_pump_flow_m3s*DT
			balance=maxf(balance,absf(covered.flood*D.MAX_FLOOD_M3-(.1+inlet-pumped)))
		print("60s retained_hull=",h," inlet L bare=",unmat*1000.," dressed=",inlet*1000.," pumped L=",pumped*1000.)
		ck(balance<1e-9 and covered.hull==h and covered.flood<bare.flood,"water conservation/hull failure")
		if h==0.:ck(inlet>pumped*10.,"severe breach fully stopped")
		else:ck(inlet<pumped and bare.flood>.1/D.MAX_FLOOD_M3 and covered.flood<.1/D.MAX_FLOOD_M3,"moderate seam not manageable")
func live():
	var g=load("res://main.tscn").instantiate();root.add_child(g);g.set_process(false)
	# Only the initial damage is seeded; then use ordinary helm/hoist/time.
	# Caller stands in for the foredeck deck worker on this independent branch.
	var n=g.nav;var d=n.damage;d.hull=.57
	g.action("weather0")
	var started:=-1;var finished:=-1
	var highest:=0.
	for sec in 360:
		g.drive(1.,0.,-1.)
		if d.mat_can_work() and not d.mat_working:
			if started<0:started=sec+1
			d.mat_working=true
		highest=maxf(highest,d.mat_progress)
		if d.mat_progress==1.:finished=sec+1;break
	ck(started>0 and finished>started and highest==1. and d.hull==.57,"real world helm/hoist path failed to enable and seat mat")
	var area:float=d.breach_area_m2();var q:float=d.effective_breach_area_m2()
	g.action("pause");var f:float=d.flood;g._process(.05)
	ck(d.mat_progress==1. and d.flood==f and area>q and q>0.,"paused scene changed covered hole")
	g.action("repair");ck(d.mat_progress==0. and d.hull==1. and d.flood==0.,"practice refit failed")
	print("LIVE start_s=",started," full_s=",finished," final_mps=",n.speed," raw_m2=",area," covered_m2=",q)
	for p in g.sound.voices.values():p.stop()
	g.free()
func voyage():
	# No damage or velocity injected: leave port state under full canvas,
	# sail into head seas, then strike sail and wait for workable water.
	var g=load("res://main.tscn").instantiate();root.add_child(g);g.set_process(false)
	var n=g.nav;var d=n.damage;g.action("weather2")
	var leak:=-1;var begin:=-1;var secured:=-1;var busted:=-1.
	for sec in 360:
		if leak<0:
			var target:float=n.wind_dir+PI-.70
			var turn:=clampf(1.5*angle_difference(n.heading,target)-3.*n.yaw_rate,-1.,1.)
			g.drive(1.,turn,0.)
			if d.breach_area_m2()>0.:
				leak=sec+1;g.action("weather0")
		else:
			g.drive(1.,0.,-1.)
			if d.mat_can_work() and not d.mat_working:
				if begin<0:begin=sec+1;busted=d.hull
				d.mat_working=true
			if d.mat_progress==1.:secured=sec+1;break
	ck(leak>0 and begin>leak and secured>begin,"natural storm damage + recovery did not reach secured state")
	ck(d.hull<=busted and d.flood>0. and d.effective_breach_area_m2()<d.breach_area_m2(),"work healed timbers or removed water")
	print("VOYAGE initial_intact=yes first_leak_s=",leak," can_handle_s=",begin," secured_s=",secured," remaining_hull=",d.hull," flood_m3=",d.flood*D.MAX_FLOOD_M3)
	for p in g.sound.voices.values():p.stop()
	g.free()
func run():
	tests();live();voyage()
	print("DAMAGECONTROL_FOTHER checks=",checks," failures=",errors)
	quit(0 if errors==0 else 1)
