extends SceneTree
## A displacement hull retains momentum after striking sail. The previous
## game's speed-target model stopped almost instantly; under the force-based
## model, drag bleeds speed and bare poles can still drift in a following wind.
## Test deceleration, slow drift and re-hoisting rather than an arbitrary stop
## deadline. No wave energy injection in this propulsion-only fixture.
const NAV = preload("res://code/navigation.gd")
const STEP := 1./60.
var errors := 0
func _initialize():call_deferred("_run")
func check(ok:bool,why:String):
	if not ok:
		errors+=1
		printerr(why)
func flat(_x:float,_z:float) -> float: return 0.
func step(n,seconds:float,trim:float) -> void:
	for i in roundi(seconds/STEP):
		n.advance(STEP,0.,trim)
		n.buoyancy(STEP,flat)
func _run():
	var n=NAV.new()
	n.select_weather(1,true)
	# Reach away from the wind, so a little forward bare-pole drift remains.
	step(n,20.,0.)
	var start:float=n.speed
	step(n,11.6,-1.)
	var coast:float=n.speed
	check(n.canvas<.001 and n.trim==0.,"Sails did not fully furl")
	check(coast<start*.8 and coast>0.,"No measurable momentum decay, or artificial instant stop")
	step(n,48.4,0.)
	var later:float=n.speed
	step(n,60.,0.)
	var drift:float=n.speed
	check(later<coast*.6 and drift<coast*.6,"Bare-pole windage impedes coast settling")
	check(n.miles>0. and is_finite(n.speed),"Invalid distance or speed")
	step(n,12.2,1.)
	check(n.canvas>.999 and n.speed>3.5,"Hull did not return to sailing speed")
	print("COASTING start=",start," 11.6s=",coast," 60s=",later," 120s=",drift," rehoist=",n.speed," failures=",errors)
	quit(0 if errors==0 else 1)
