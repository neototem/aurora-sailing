extends SceneTree
## Manual station hydraulics, independent of renderer, input and binding.
const DAMAGE=preload("res://code/ship_damage.gd")
const DT:=1./60.
var checks:=0
var failures:=0
class Fixture:
	var speed:=0.
	var rudder:=0.
func _initialize():call_deferred("run")
func ck(ok:bool,msg:String):
	checks+=1
	if not ok:failures+=1;printerr("PUMP: ",msg)
func fixture(h:float,volume:float,active:bool):
	var d=DAMAGE.new();d.hull=h;d.flood=volume/DAMAGE.MAX_FLOOD_M3;d.pump_active=active;return d
func series(h:float,v:float,wet:bool,active:bool,dt:float,seconds:=60.)->Dictionary:
	var d=fixture(h,v,active);var n=Fixture.new();var b:=0.;var q:=0.;var err:=0.
	for i in roundi(seconds/dt):
		if wet:d.sample_entry(0.,1.,.1)
		d.step(n,dt)
		b+=d.last_breach_flow_m3s*dt;q+=d.last_pump_flow_m3s*dt
		err=maxf(err,absf(d.flood*DAMAGE.MAX_FLOOD_M3-(v+b-q)))
	return {"q":q,"b":b,"state":d,"error":err}
func run():
	var n=Fixture.new();var dry=fixture(1.,0.,true)
	for i in 311:dry.step(n,DT)
	ck(dry.pump_phase>0. and dry.flood==0. and dry.last_pump_flow_m3s==0.,"dry stroke manufactured water")
	var almost=fixture(1.,.000001,true);almost.step(n,4.)
	ck(almost.flood==0. and absf(almost.last_pump_flow_m3s*4.-.000001)<1e-14,"stroke cannot exceed available water")
	var still=fixture(1.,.39,false)
	still.step(n,142.);ck(still.flood==.39/DAMAGE.MAX_FLOOD_M3 and still.pump_phase==0. and still.last_pump_flow_m3s==0.,"untouched inactive bilge")
	still.pump_active=true;still.step(n,.22)
	ck(still.pump_phase>0. and still.pump_phase<.5 and still.flood==.39/DAMAGE.MAX_FLOOD_M3,"downstroke delivered water")
	still.step(n,1.);ck(still.pump_phase>.5 and still.last_pump_flow_m3s>0.,"upstroke did not discharge")
	var phase:float=still.pump_phase;var water:float=still.flood
	still.step(n,0.);ck(phase==still.pump_phase and water==still.flood,"zero time consumed water/phase")
	still.pump_active=false
	ck(still.last_pump_flow_m3s==0.,"leaving operator kept stale discharge")
	still.step(n,30.);ck(still.pump_phase==phase and still.flood==water,"idle operator pumped")
	still.reset();ck(still.pump_phase==0. and not still.pump_active and still.last_pump_flow_m3s==0.,"reset left pump engaged")
	var low=series(1.,.2,false,true,DT);var high=series(1.,76.,false,true,DT)
	ck(low.q>.035 and low.q<.065 and high.q>low.q,"human output bounds / reduced lift at high hold")
	ck(low.error<1e-11 and high.error<1e-9 and high.state.flood<1.,"closed-hold volume conservation")
	var tiny=series(.63,.1,true,true,DT);var severe=series(0.,.1,true,true,DT)
	ck(tiny.q>tiny.b and tiny.state.flood<.1/DAMAGE.MAX_FLOOD_M3 and tiny.state.hull==.63,"minor leak not manageable or hull magically fixed")
	ck(severe.b>100.*severe.q and severe.state.flood>.1/DAMAGE.MAX_FLOOD_M3,"major breach erased by hand pump")
	ck(tiny.error<1e-11 and severe.error<1e-8,"breach/pump flow double counted")
	var slow=series(1.,.2,false,true,1./30.);var fast=series(1.,.2,false,true,1./120.)
	ck(absf(slow.q-fast.q)<1e-7 and absf(slow.state.pump_phase-fast.state.pump_phase)<.00001,"30/120Hz deterministic tolerance")
	var empty=series(.4,.015,false,true,DT)
	ck(empty.state.flood==0. and empty.state.last_breach_flow_m3s==0. and absf(empty.q-.015)<1e-12,"trapped bilge cannot be emptied in dry weather")
	print("PUMP minute lower/upper hold litres=",1000.*low.q,"/",1000.*high.q," minor intake/discharged=",1000.*tiny.b,"/",1000.*tiny.q," major intake/discharged=",1000.*severe.b,"/",1000.*severe.q)
	# Real ordinary game entry point, seed only bilge for reproducible observation.
	var g=load("res://main.tscn").instantiate();root.add_child(g);g.set_process(false)
	var d=g.nav.damage;d.flood=.2/DAMAGE.MAX_FLOOD_M3
	g.drive(1.,0.,0.);ck(d.flood==.2/DAMAGE.MAX_FLOOD_M3 and d.pump_phase==0.,"player starts operating pump remotely")
	d.pump_active=true
	for i in 60:g.drive(.5,0.,0.)
	ck(d.flood>0. and d.flood<.18/DAMAGE.MAX_FLOOD_M3 and d.hull==1.,"production fixed clock failed to lower water")
	water=d.flood;phase=d.pump_phase;g.action("pause");g._process(.12)
	ck(water==d.flood and phase==d.pump_phase,"pause advanced real pump")
	g.action("repair");ck(d.flood==0. and d.pump_phase==0. and not d.pump_active,"practice repair retained pump state")
	for v in g.sound.voices.values():v.stop()
	g.free()
	print("SEAMANSHIP_PUMP checks=",checks," failures=",failures);quit(0 if failures==0 else 1)
