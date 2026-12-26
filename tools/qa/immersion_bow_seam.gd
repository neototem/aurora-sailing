extends SceneTree
## Bow seam, vented hold and fixed-step integration. No weather-ID forcing.
const DAMAGE=preload("res://code/ship_damage.gd")
const DT:=1./60.
var checks:=0
var fail:=0
class Fixture:
	var speed:=0.
	var rudder:=0.
func _initialize():call_deferred("run")
func ck(ok:bool, msg:String):
	checks+=1
	if not ok:fail+=1;printerr("BOW_SEAM: ",msg)
func hold(hull:=0.,f:=0.):
	var d=DAMAGE.new();d.hull=hull;d.flood=f;return d
func stepsea(d,n,e:float,dt:float,entry:=0.):
	d.sample_entry(entry,smoothstep(-1.35,-.25,e),e)
	d.step(n,dt)
func chambers():
	var n=Fixture.new();var lip:float=DAMAGE.HOLD_PLAN_M2*DAMAGE.HOLD_FLOOR_BELOW_SEAM_M/DAMAGE.MAX_FLOOD_M3
	var d=hold();var sealed=hold(.65,.34);var above=hold(.9,.18)
	ck(d.breach_area_m2()==DAMAGE.MAX_BREACH_M2 and hold(.32).breach_area_m2()>hold(.60).breach_area_m2() and sealed.breach_area_m2()==0.,"breach area versus retained wood")
	for j in 120:
		stepsea(d,n,-2.,DT);stepsea(sealed,n,1.,DT);stepsea(above,n,1.,DT)
	ck(d.flood==0. and d.last_breach_flow_m3s==0.,"dry hole took on water")
	ck(sealed.flood==.34 and above.flood==.18,"sealed hull exchanged water")
	var waterfall=hold()
	stepsea(waterfall,n,0.,DT)
	var q:float=DAMAGE.DISCHARGE*DAMAGE.MAX_BREACH_M2*sqrt(2.*DAMAGE.GRAVITY*DAMAGE.SEAM_DEPTH_M)
	ck(absf(waterfall.last_breach_flow_m3s-q)<1e-10,"intake below sill is not one-sided hydrostatic flow")
	var prev:float=waterfall.flood
	waterfall.step(n,40.)
	ck(waterfall.flood==prev and waterfall.last_breach_flow_m3s==0.,"missing fresh water sample reused for intake")
	var primed=hold();stepsea(primed,n,-.85,10000.)
	ck(primed.flood==0.,"emerged opening generated intake")
	var a=hold();var b=hold();var c=hold()
	stepsea(a,n,0.,380.)
	for j in 380:stepsea(b,n,0.,1.)
	for j in 380*30:stepsea(c,n,0.,1./30.)
	ck(absf(a.flood-b.flood)<1e-11 and absf(a.flood-c.flood)<1e-10,"fixed-head inflow partition dependence across sill")
	ck(a.flood>lip and a.last_breach_flow_m3s>0.,"inflow failed to cross sill")
	var eq:float=(DAMAGE.SEAM_DEPTH_M+DAMAGE.HOLD_FLOOR_BELOW_SEAM_M)*DAMAGE.HOLD_PLAN_M2/DAMAGE.MAX_FLOOD_M3
	stepsea(a,n,0.,30000.);ck(absf(a.flood-eq)<1e-12,"above-sill hydrostatic equilibrium incorrect")
	prev=a.flood;stepsea(a,n,0.,5300.)
	ck(absf(prev-a.flood)<1e-13 and absf(a.last_breach_flow_m3s)<1e-12,"equilibrium self-pumped")
	var side1=hold(0.,.9);var side2=hold(0.,.9)
	stepsea(side1,n,-2.,90.)
	for j in 90*120:stepsea(side2,n,-2.,1./120.)
	ck(absf(side1.flood-side2.flood)<1e-10 and side1.flood<.9 and side1.last_breach_flow_m3s<0.,"outflow sign or partition dependence")
	stepsea(side1,n,-2.,30000.)
	ck(absf(side1.flood-lip)<1e-12,"dry seam siphoned hold below sill")
	prev=side1.flood;stepsea(side1,n,-2.,99.)
	ck(absf(prev-side1.flood)<1e-12 and absf(side1.last_breach_flow_m3s)<1e-11,"retained water lost through dry seam")
	stepsea(side1,n,10.,30000.)
	ck(side1.flood==1.,"bounded compartment failed to saturate");stepsea(side1,n,10.,DT)
	ck(side1.flood==1. and side1.last_breach_flow_m3s==0.,"full compartment created additional volume")
	var other=hold(0.,.1);stepsea(other,n,-2.,10000.)
	ck(other.flood==.1,"dry opening pumped water up from below sill")
	other.reset();ck(other.flood==0. and other.hull==1. and other.last_breach_flow_m3s==0. and other.breach_area_m2()==0.,"refit retained hydraulic state")
	print("HOLD full_breach_m2=",d.breach_area_m2()," static_initial_inflow_m3s=",q," calm_equalized_fraction=",eq," dry_retained_fraction=",lip," mass_mult_at_equalization=",a.mass_factor()," draft_m_at_equalization=",a.draft_offset())

func seams():
	var n=Fixture.new();n.speed=7.
	var intact=hold(1.);var cracked=hold(.58)
	var low:=5.60
	stepsea(intact,n,.50,DT,low);stepsea(cracked,n,.50,DT,low)
	ck(intact.hull==1. and cracked.hull<.58 and cracked.hull>.50,"measured load below sound limit should work a weak seam only")
	var once:float=cracked.hull
	for i in 900:stepsea(cracked,n,.50,DT,low)
	ck(cracked.hull==once,"one prolonged crest degraded its own reference strength")
	for i in 5:stepsea(cracked,n,.50,DT)
	stepsea(cracked,n,.50,DT,low)
	ck(cracked.hull==once,"sub-quarter-second relief counted a second impact")
	for i in 30:stepsea(cracked,n,.50,DT)
	stepsea(cracked,n,.50,DT,low)
	ck(cracked.hull<once,"second separated crest did not work the damaged joint")
	print("SEAM below_sound_entry_mps=",low," sound_hull=",intact.hull," weak_first=",once," weak_second=",cracked.hull)

func live():
	# Run in the real game through its production main.drive path. Prescribe a
	# single existing breach (not a claim of a hatch opening in calm conditions)
	# and track actual bow-water head plus ship heave/flood over a sea passage.
	var game=load("res://main.tscn").instantiate()
	root.add_child(game);game.set_process(false)
	var n=game.nav;var d=n.damage
	game.action("weather2");n.select_weather(2,true);d.hull=0.;d.flood=.66
	var pos:=0;var neg:=0;var low:=1.;var high:=0.;var smallest:=INF;var biggest:=-INF
	for j in 1800:
		game.drive(1./30.,0.,0.)
		var flow:float=d.last_breach_flow_m3s
		pos+=int(flow>.0001);neg+=int(flow<-.0001)
		low=minf(low,d.flood);high=maxf(high,d.flood);smallest=minf(smallest,flow);biggest=maxf(biggest,flow)
	ck(pos>30 and neg>30,"real waves failed to reverse the pressure across damaged bow")
	ck(low>0. and high<1. and absf(high-low)>.001,"no physical flooding range on actual game route")
	ck(d.mass_factor()<1. and d.draft_offset()<0.,"water mass/draft disconnected")
	var saved:float=d.flood;game.action("pause")
	game._process(.03);ck(d.flood==saved,"paused game changed flooding")
	game.action("repair");ck(d.hull==1. and d.flood==0. and d.breach_area_m2()==0.,"practice repair did not close seam and restore bilge")
	game.action("resume")
	for j in 60:game.drive(1./30.,0.,0.)
	ck(d.flood==0.,"undamaged refitted hull flooded")
	print("SCENE 60s Economy positive_flow_frames=",pos," negative_flow_frames=",neg," fraction_range=",low,"..",high," m3/s_range=",smallest,"..",biggest)
	for p in game.sound.voices.values():p.stop()
	game.free()
func helmed_passage(reef:bool):
	# Ordinary launch, same weather button and heading control, then either
	# carry all cloth or use the sheet/hoist control to reduce it. No damage,
	# wave, speed or wind state is injected into either vessel.
	var g=load("res://main.tscn").instantiate();root.add_child(g);g.set_process(false)
	var n=g.nav;g.action("weather2")
	var opened:=-1;var max_speed:=0.;var maximum:=0.
	for sec in 360:
		var target:float=n.wind_dir+PI-.70
		var turn:=clampf(1.5*angle_difference(n.heading,target)-3.*n.yaw_rate,-1.,1.)
		g.drive(1.,turn,-1. if reef and n.trim>.25 else 0.)
		max_speed=maxf(max_speed,n.speed);maximum=maxf(maximum,n.damage.flood)
		if opened<0 and n.damage.breach_area_m2()>0.:opened=sec+1
	if reef:
		ck(opened<0 and n.damage.flood==0. and n.damage.sail==1.,"promptly reefed passage opened a seam or lost cloth")
	else:
		ck(opened>0 and opened<120,"intact vessel under actual sustained pounding never sprung its seam")
		ck(maximum>.50 and n.damage.draft_offset()<-.4 and n.damage.mass_factor()<.8,"natural breach did not change operating displacement")
	print("HELMED 360s starting_sound=yes manual_weather=yes reef=",reef," first_leak_s=",opened," retained_hull=",n.damage.hull," hold_fraction=",n.damage.flood," mps_peak=",max_speed," draft_offset_m=",n.damage.draft_offset())
	for p in g.sound.voices.values():p.stop()
	g.free()

func run():
	chambers();seams();live();helmed_passage(false);helmed_passage(true)
	print("IMMERSION_BOW_SEAM checks=",checks," failures=",fail)
	quit(0 if fail==0 else 1)
