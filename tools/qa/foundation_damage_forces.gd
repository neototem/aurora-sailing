extends SceneTree
## Force-path tests for final integration; initial damage states intentionally
## prescribed to isolate hull/rig response from fatigue threshold tuning.
const NAV=preload("res://code/navigation.gd")
const DT:=1./60.
var failures:=0
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,s:String):
	checks+=1
	if not ok:failures+=1;printerr(s)
func flat(_x:float,_z:float)->float:return .0
func fixture(condition:float,can:float,steering:float,helm:float,flood:float):
	var n=NAV.new()
	n.speed=4.;n.trim=can;n.canvas=can;n.heading=n.wind_dir+PI-1.2;n.boom=-.47
	n.damage.sail=condition;n.damage.rudder=steering;n.damage.flood=flood
	n.rudder=helm
	return n
func run():
	var full=fixture(1.,1.,1.,0.,0.)
	var ripped=fixture(.45,1.,1.,0.,0.)
	var broken=fixture(0.,1.,1.,0.,0.)
	var bare=fixture(1.,0.,1.,0.,0.)
	for n in [full,ripped,broken,bare]:n.advance(DT,0.,0.)
	var spread:float=full.speed-broken.speed
	var half:float=(ripped.speed-broken.speed)/spread
	ck(spread>0.001,"no observable sail drive")
	ck(absf(half-.5)<.002,"tear did not change physical sail force")
	ck(broken.speed==bare.speed and broken._sway==bare._sway and broken._heel==bare._heel,"failed sail altered bare-pole response")
	ck(absf(full._heel-bare._heel)>absf(ripped._heel-bare._heel) and absf(ripped._heel-bare._heel)>.0001,"tearing cloth did not release its heeling moment")
	var rud=fixture(1.,0.,1.,1.,0.)
	var lost=fixture(1.,0.,0.,1.,0.)
	var centred=fixture(1.,0.,0.,0.,0.)
	for i in 120:
		rud.advance(DT,1.,0.);lost.advance(DT,1.,0.);centred.advance(DT,0.,0.)
	ck(absf(angle_difference(lost.heading,centred.heading))<.00001,"lost stock still steers")
	ck(absf(angle_difference(lost.heading,rud.heading))>deg_to_rad(3.),"sound stock indistinguishable from failed stock")
	ck(lost.rudder>.99,"steering wheel demand erased instead of authority")
	var dry=fixture(1.,0.,1.,0.,0.)
	var wet=fixture(1.,0.,1.,0.,.5)
	dry.advance(DT,0.,0.);wet.advance(DT,0.,0.)
	var inertia:float=(4.-wet.speed)/(4.-dry.speed)
	ck(absf(inertia-wet.damage.mass_factor())<.002,"geometric water mass did not change hull inertia")
	var sink=fixture(1.,0.,1.,0.,0.)
	sink.buoyancy(0.,flat)
	sink.damage.flood=.5
	sink.buoyancy(DT,flat)
	ck(sink.attitude.x<0. and sink.attitude.x>-.02,"flooding teleported hull or didn't enter heave")
	var immediate:float=sink.attitude.x
	for i in 1200:sink.buoyancy(DT,flat)
	ck(absf(sink.attitude.x-sink.damage.draft_offset())<.0001,"wrong new waterline")
	ck(sink.water_velocity.length_squared()<.000001 and absf(sink.attitude.z)<.00001,"symmetric hold invented surface speed or heel")
	var breeze=NAV.new()
	breeze.select_weather(0,true)
	for i in 7200:
		breeze.advance(DT,0.,0.);breeze.buoyancy(DT,flat);breeze.damage.step(breeze,DT)
	ck(breeze.damage.sail==1. and breeze.damage.rudder==1. and breeze.damage.hull==1. and breeze.damage.flood==0.,"unknown passive damage over calm reach")
	print("DAMAGE_FORCE partial_sail_delta_ratio=%.4f broken_vs_bare_speed=%.9f helm_delta_deg_2s=%.3f half_flood_accel_ratio=%.4f draft_1tick_m=%.6f draft_settled_m=%.4f"%[half,broken.speed-bare.speed,rad_to_deg(angle_difference(lost.heading,rud.heading)),inertia,immediate,sink.attitude.x])
	print("DAMAGE_NAV checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
