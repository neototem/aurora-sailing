extends SceneTree
## Matched numerical towing tank. No renderer needed. The tow fixture holds
## forward speed/course only; the nine-probe buoyancy model remains free.
const NAV = preload("res://code/navigation.gd")
const TOW_SPEED := 5.0
const WAVELENGTH := 27.0
var failures := 0
var amplitude := 0.0
var wave_direction := 1.0 # +1: travels with northbound hull; -1: head sea
var clock := 0.0
var queries := 0

func _initialize() -> void: call_deferred("_run")

func check(ok:bool, why:String) -> void:
	if not ok:
		failures += 1
		printerr(why)

func surface(_x:float,z:float) -> float:
	queries += 1
	var k := TAU / WAVELENGTH
	return amplitude * sin(-wave_direction*k*z-sqrt(9.81*k)*clock)

func captive(a:float, direction:float, hz:int) -> float:
	amplitude=a; wave_direction=direction; clock=0.0; queries=0
	var n = NAV.new()
	n.canvas=0.0; n.trim=0.0; n.select_weather(1,true)
	var dt := 1.0/hz
	var sum := 0.0
	for i in 110*hz:
		var t := i*dt
		n.heading=0.0; n.fwd=Vector2.UP; n.side=Vector2.RIGHT
		n.speed=TOW_SPEED; n._sway=0.0; n.yaw_rate=0.0
		n.pos = Vector2(0.0,-TOW_SPEED*t)
		n.advance(dt,0.0,0.0)
		if i>=10*hz: sum += (TOW_SPEED-n.speed)/dt
		clock=t+dt
		# Prevent sub-centimetric heading/sway differences between cases.
		n.pos=Vector2(0.0,-TOW_SPEED*clock)
		n.fwd=Vector2.UP; n.side=Vector2.RIGHT
		n.buoyancy(dt,surface)
	check(queries==110*hz*9,"Probe count changed: %d" % queries)
	return sum/(100.0*hz)

func guardrails() -> void:
	var n = NAV.new()
	n.buoyancy(0.0,func(_x,_z):return 0.0)
	# Both extremes use the real probe path, not a helper that bypasses it.
	n.buoyancy(1.0/60.0,func(_x,_z):return 30.0)
	check(n._wave_entry_decel>0.0 and n._wave_entry_decel<=n.ENTRY_ACCEL_LIMIT,"Unbounded impulse")
	n.attitude.x=20.0; n.motion.x=-6.0; n.depth_at_stem=-21.0
	n.buoyancy(1.0/60.0,func(_x,_z):return 0.0)
	check(is_zero_approx(n._wave_entry_decel),"Dry bow received a water impulse")
	n._wave_entry_decel=n.ENTRY_ACCEL_LIMIT
	n.select_weather(2,true)
	check(is_zero_approx(n._wave_entry_decel),"Weather reset carried a stale bow impulse")

func _run() -> void:
	var flat := captive(0.0,1.0,60)
	var mild := captive(0.15,-1.0,60)-flat
	var mild_double := captive(0.30,-1.0,60)-flat
	var head_half := captive(0.45,-1.0,60)-flat
	var head := captive(0.90,-1.0,60)-flat
	var follow := captive(0.90,1.0,60)-flat
	var head30 := captive(0.90,-1.0,30)-captive(0.0,1.0,30)
	var head120 := captive(0.90,-1.0,120)-captive(0.0,1.0,120)
	print("TOW 5m/s mean resistance per mass (m/s²): flat=%.6f head(A=.45)=+%.6f head(A=.90)=+%.6f following(A=.90)=+%.6f head30=%.6f head120=%.6f" % [flat,head_half,head,follow,head30,head120])
	check(head_half>0.001,"Waves do not resist forward progress")
	print("MILD head(A=.15)=+%.6f head(A=.30)=+%.6f ratio=%.3f" % [mild,mild_double,mild_double/maxf(mild,.0000001)])
	check(mild>0 and mild_double>3.4*mild and mild_double<4.5*mild,"Small-amplitude wave loss did not grow with wave energy")
	check(head>1.8*head_half and head<4.5*head_half,"Steeper waves did not produce bounded increasing loss")
	check(follow>=-0.00001 and head>4.0*follow,"Encounter direction is ignored")
	check(head<flat*.5,"Additional resistance dominates even this moderate regular wave")
	check(absf(head120-head30)<maxf(.0005,.1*head),"Excessive timestep sensitivity")
	if "_wave_entry_decel" in NAV.new(): guardrails()
	print("WAVE_RESISTANCE failures=",failures)
	quit(0 if failures==0 else 1)
