extends SceneTree
## Standalone component tests; --integrated also requires the Foundation nav/main hooks.
const Damage=preload("res://code/ship_damage.gd")
const DT:=1./60.
class Fixture:
	var speed:=0.
	var rudder:=0.
var failures:=0
var checks:=0
func ck(ok:bool,why:String):
	checks+=1
	if not ok: failures+=1;printerr("DAMAGE: ",why)
func _initialize():call_deferred("run")

func replay(hz:int, seconds:int, expose:float, fill:float, apparent:float, stock:float, surge:float, entry:float):
	var d=Damage.new();var n=Fixture.new();n.speed=surge;n.rudder=stock
	var dt:=1./hz
	for i in hz*seconds:
		var t:=float(i)/hz
		d.sample_rig(expose,apparent,.68,fill,.28)
		d.sample_entry(entry if fmod(t,4.)<.5 else 0.,1.,.50)
		d.step(n,dt)
	return d

func components():
	var calm=replay(60,1800,1.,1.,12.,1.,4.8,2.)
	ck(calm.sail==1. and calm.rudder==1. and calm.hull==1. and calm.flood==0.,"sound 30 minute passage accumulated damage")
	ck(calm.drive_factor()==1. and calm.steering_factor()==1. and calm.mass_factor()==1. and calm.draft_offset()==0.,"sound outputs not unity")
	var reef=replay(60,180,.22,1.,24.,0.,3.0,8.)
	ck(reef.worst_stage()==0 and reef.flood==0.,"reefed, eased-speed passage got damage")
	var slack=replay(60,180,1.,.05,26.,0.,3.,0.)
	ck(slack.sail==1.,"unloaded cloth ruptured")
	var n=Fixture.new();n.speed=8.;n.rudder=1.
	var d=Damage.new();var stages:Array[int]=[0];var first_strained:=-1.
	for i in 60*150:
		d.sample_rig(1.,23.,.6,1.,.2);d.sample_entry(0.,1.,0.);d.step(n,DT)
		var phase:int=d.stage(d.sail)
		if stages[-1]!=phase: stages.append(phase)
		if phase>0 and first_strained<0.:first_strained=i*DT
	ck(stages==[0,1,2,3] and d.drive_factor()==0.,"sail never progressed to genuinely failed")
	ck(d.rudder==0. and d.steering_factor()==0.,"sustained high-speed hard helm retained authority")
	ck(d.hull==1. and d.flood==0.,"rig/stock overload invented a breach")
	var e=Damage.new()
	e.sample_entry(9.,0.,1.);e.step(n,DT);ck(e.hull==1.,"dry bow damaged")
	for i in 420:
		e.sample_entry(9.,1.,.6);e.step(n,DT)
	var one_crest:float=e.hull
	ck(one_crest>.90 and one_crest<.99,"one prolonged crest counted repeatedly")
	for i in 60:
		e.sample_entry(0.,1.,0.);e.step(n,DT)
	e.sample_entry(9.,1.,.6);e.step(n,DT)
	ck(e.hull<one_crest-.03,"second separated slam did not add damage")
	var wave30=replay(30,32,0.,0.,0.,0.,7.,10.)
	var wave60=replay(60,32,0.,0.,0.,0.,7.,10.)
	var wave120=replay(120,32,0.,0.,0.,0.,7.,10.)
	ck(wave60.hull<.65 and wave60.flood>0.,"repeated severe wet slams did not open a breach")
	ck(absf(wave30.hull-wave120.hull)<.001 and absf(wave30.flood-wave120.flood)<.0004,"slam history depends on frame partition")
	ck(wave60.mass_factor()<1. and wave60.draft_offset()<0.,"ingress has no draft or inertia consequence")
	var wave2=replay(60,32,0.,0.,0.,0.,7.,10.)
	ck(wave60.hull==wave2.hull and wave60.flood==wave2.flood,"same forcing is nondeterministic")
	var old:float=wave60.flood
	wave60.step(n,0.)
	ck(wave60.flood==old,"pause pumped or flooded hold")
	wave60.reset()
	ck(wave60.sail==1. and wave60.rudder==1. and wave60.hull==1. and wave60.flood==0. and wave60.draft_offset()==0.,"refit did not restore all components")
	print("COMPONENTS stage_order=",stages," rig_first_strain_s=",first_strained," one_crest_hull=",one_crest," repeated_hull=",wave2.hull," flooded=",wave2.flood," draft_m=",wave2.draft_offset())

func passage(w:int, canvas:float, secs:int, key:String, hold_reach:=false):
	var game=load("res://main.tscn").instantiate()
	root.add_child(game);game.set_process(false)
	var n=game.nav
	if not ("damage" in n):
		ck(false,"--integrated requires actual ship damage navigation/drive hooks")
		game.free();return []
	n.select_weather(w,true);n.trim=canvas;n.canvas=canvas
	game.water.advance(n.time,n.sea);n.buoyancy(0.,game.water.surface)
	var trace:Array=[];var changed:=-1;var torn:=-1;var failed:=-1
	for i in secs:
		# One renderer update per second; drive still runs sixty actual
		# navigation, wave, buoyancy and damage steps before drawing.
		var helm:=0.
		if hold_reach:
			var goal:float=n.wind_dir+PI-1.35
			helm=clampf(1.5*angle_difference(n.heading,goal)-3.*n.yaw_rate,-1.,1.)
		game.drive(1.,helm,0.)
		var stage:int=n.damage.stage(n.damage.sail)
		if changed<0 and stage>0:changed=i+1
		if torn<0 and stage>1:torn=i+1
		if failed<0 and stage>2:failed=i+1
		if (i+1)%30==0:trace.append([n.damage.sail,n.damage.rudder,n.damage.hull,n.damage.flood])
	var d=n.damage
	if w<2:ck(d.sail==1. and d.hull==1. and d.rudder==1. and d.flood==0.,"ordinary sea caused damage")
	elif canvas>.9:ck(torn>0 and d.drive_factor()<.80,"severe uncompensated full cloth showed no operational damage")
	else:ck(d.sail==1.,"reefed storm tore the rig")
	if hold_reach:ck(failed>0 and d.drive_factor()==0.,"sustained over-canvassed reach did not lose sail")
	var before:=[d.sail,d.rudder,d.hull,d.flood]
	game.action("pause");game._process(.1);game._process(.1)
	ck(before==[d.sail,d.rudder,d.hull,d.flood],"paused game changed integrity")
	n.pos+=Vector2(1000.,-1000.);game.recenter()
	ck(before==[d.sail,d.rudder,d.hull,d.flood],"floating-origin shift changed integrity")
	game.action("weather0")
	ck(before==[d.sail,d.rudder,d.hull,d.flood],"manual preset magically repaired damage")
	print("VOYAGE ",key," secs=",secs," strain/tear/failure_s=",changed,"/",torn,"/",failed," sail=",d.sail," rudder=",d.rudder," hull=",d.hull," flood=",d.flood," drive=",d.drive_factor()," min_draft_m=",d.draft_offset()," samples30s=",trace)
	for p in game.sound.voices.values():p.stop()
	game.free()
	return trace

func handling():
	var nav=load("res://code/navigation.gd")
	var intact=nav.new();var failed=nav.new()
	if not ("damage" in intact):ck(false,"missing damage physics hooks");return
	# Captive flat-water reach. The same cloth, wind and initial water speed;
	# broken sail can only drift under bare-pole windage.
	failed.damage.sail=0.
	for n in [intact,failed]:
		n.select_weather(1,true);n.speed=2.;n.heading=n.wind_dir+1.9
		for j in 300:
			n.heading=n.wind_dir+1.9
			n.advance(DT,0.,0.)
	ck(intact.speed>failed.speed+.5,"failed sail did not lose actual drive")
	var good=nav.new();var bad=nav.new();bad.damage.rudder=0.
	for n in [good,bad]:
		n.canvas=0.;n.trim=0.;n.speed=5.
		for j in 120:n.advance(DT,1.,0.)
	ck(absf(good.yaw_rate)>.10 and absf(bad.yaw_rate)<.01,"broken stock still steered")
	var loaded=nav.new();var empty=nav.new()
	# No burst of sea spray can do this: only a sustained breach/explicit fixture.
	var badly=replay(60,420,0.,0.,0.,0.,7.,10.)
	loaded.damage.flood=badly.flood
	for n in [loaded,empty]:n.buoyancy(0.,func(_x,_z):return 0.)
	ck(badly.flood>.75 and loaded.attitude.x<empty.attitude.x-.60,"full compartment did not visibly reduce freeboard")
	ck(loaded.damage.mass_factor()<.68,"floodwater did not add meaningful inertia")
	print("HANDLING intact/broken speed=",intact.speed,"/",failed.speed," yaw_rate=",good.yaw_rate,"/",bad.yaw_rate," hold_fraction=",badly.flood," draft_m=",loaded.attitude.x," inertia_mult=",loaded.damage.mass_factor())

func run():
	components()
	if "--integrated" in OS.get_cmdline_user_args():
		handling()
		passage(0,1.,180,"light")
		passage(1,1.,180,"fresh")
		var gale=passage(2,1.,180,"gale")
		var repeat=passage(2,1.,180,"gale_repeat")
		ck(not gale.is_empty() and gale==repeat,"actual game replay differed")
		passage(2,.25,180,"gale_reefed")
		passage(2,1.,180,"gale_held_reach",true)
	print("FOUNDATION_DAMAGE checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
