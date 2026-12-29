extends RefCounted
## Gameplay structural model of the Aurora schooner; SI inputs, no random rolls.
## A weather preset is NEVER a damage input. A stopped or paused clock does not
## advance fatigue, re-use an impact or fill the hold. See docs/ship-damage.md.
const AIR_DENSITY := 1.225
const WATER_DENSITY := 1025.0
const RIG_ALLOW_PA := 165.0
const RUDDER_ALLOW_PA := 12500.0
const ENTRY_ALLOW_MPS := 5.80
const MAX_FLOOD_M3 := 76.0
const DISPLACEMENT_M3 := 116.68
# Relative transfer correction only. Authored dry yM-yG; no claim to a
# certified stability book or the true absolute period of the schooner.
const DRY_REFERENCE_GM_M := 1.03257
const HATCH = preload("res://code/hatch_downflood.gd")
const HOLD_ROLL = preload("res://code/hold_liquid_roll.gd")
const WATERPLANE_M2 := 84.96
# Effective bow-seam and hold geometry in metres; gameplay assumptions,
# not measured construction scantlings. Both heads use the same opening.
const BREACH_START := .65
const MAX_BREACH_M2 := .125
const SEAM_DEPTH_M := .70
const HOLD_FLOOR_BELOW_SEAM_M := .35
const HOLD_PLAN_M2 := 53.0
const DISCHARGE := .62
const GRAVITY := 9.81
# Single-action hand lift pump: authored geometry and one-person effort,
# not a modern electric pump or a rating for a particular historical vessel.
const PUMP_BORE_M := .10
const PUMP_STROKE_M := .24
const PUMP_DELIVERED_M3 := PI*.25*PUMP_BORE_M*PUMP_BORE_M*PUMP_STROKE_M*.78
const PUMP_MAX_CPS := .65 # 39 complete cycles per minute
const PUMP_SHAFT_W := 38.
const PUMP_EFFICIENCY := .70
const PUMP_FRICTION_J := 9.0
const PUMP_OUTLET_ABOVE_FLOOR_M := 2.85
# A pre-rigged exterior fother on retained hauling lines. These are tuning
# assumptions for the game, not certified working loads or historical ratings.
const MAT_WORK_MPS := 1.5
const MAT_WORK_ENTRY_MPS := 1.5
const MAT_HAUL_SECONDS := 30.
const MAT_PROOF_PA := 6000.
const MAT_EDGE_BYPASS := .08
const BREAK_LIMIT := .25
var sail := 1.0
var rudder := 1.0
var hull := 1.0
var flood := 0.0
# Signed, last positive step: intake is positive, discharge is negative.
var last_breach_flow_m3s := 0.0
var hatch_target := false
var hatch_travel := 0. # linear phase, visual and projected opening use the same smoothstep
var _hatch_sampler
var _hatch_rate := 0.
var _last_hatch_flow := 0.
var last_hatch_flow_m3s:float:
	get:return _last_hatch_flow
# Set only by an operator at the pump station. Phase is cycles in [0,1):
# plunger high at 0, low at .5, lifting/discharging from .5 to 1.
var pump_active := false:
	set(value):
		pump_active=value
		if not value: last_pump_flow_m3s=0.
var pump_phase := 0.
var last_pump_flow_m3s := 0. # nonnegative volume actually delivered / last dt
# Only the nearby operator requests work. The solver can veto it anytime.
var mat_working := false
var mat_progress := 0. # stowed = 0, hauled and made fast = 1
var _mat_conditions_ok := false
var _mat_recovery_s := 0.
var _rig_pa := 0.0
var _wet_entry := 0.0
var _immersion := 0.0
var _entry_valid := false
var _crest_peak := 0.0
var _crest_hull := 1.0
var _release := 0.0

static func stage(retained:float) -> int:
	if retained <= BREAK_LIMIT: return 3
	if retained <= .65: return 2
	if retained <= .90: return 1
	return 0

func worst_stage() -> int:
	return maxi(stage(sail),maxi(stage(hull),stage(rudder)))

func drive_factor() -> float:
	if sail >= .90: return 1.
	if sail <= BREAK_LIMIT: return 0.
	return sail/.90

func steering_factor() -> float:
	if rudder >= .90: return 1.
	if rudder <= BREAK_LIMIT: return 0.
	return rudder/.90

func hold_roll_loss(heel:float) -> Vector2:
	return HOLD_ROLL.sample(flood*MAX_FLOOD_M3,heel)/(DISPLACEMENT_M3*DRY_REFERENCE_GM_M)

func mass_factor() -> float:
	return 1./(1.+MAX_FLOOD_M3*flood/DISPLACEMENT_M3)

func draft_offset() -> float:
	return -MAX_FLOOD_M3*flood/WATERPLANE_M2

func set_hatch_target(open:bool) -> void:
	hatch_target=open

func secure_hatch() -> void:
	hatch_target=false;hatch_travel=0.;_hatch_rate=0.;_last_hatch_flow=0.

func sample_hatch(nav,water,ship,dt:float) -> void:
	_hatch_rate=0.
	if dt<=0. or (not hatch_target and hatch_travel<=0.):return
	hatch_travel=move_toward(hatch_travel,1. if hatch_target else 0.,dt/HATCH.TRAVEL_S)
	if hatch_travel<=0.:return
	if _hatch_sampler==null:_hatch_sampler=HATCH.new()
	_hatch_rate=_hatch_sampler.flow(nav,water,ship,hatch_travel,flood*MAX_FLOOD_M3)

func reset() -> void:
	secure_hatch()
	sail=1.;rudder=1.;hull=1.;flood=0.;last_breach_flow_m3s=0.
	pump_active=false;pump_phase=0.;last_pump_flow_m3s=0.
	mat_working=false;mat_progress=0.;_mat_conditions_ok=false;_mat_recovery_s=0.
	_rig_pa=0.;_wet_entry=0.;_immersion=0.;_entry_valid=false
	_crest_peak=0.;_crest_hull=1.;_release=0.

func sample_rig(exposed:float, apparent_speed:float, incidence:float, fill:float, heel:float) -> void:
	# Total rig load as an equivalent pressure on the full design sail plan.
	# Feathered/slack cloth carries little; a wet bare hull cannot rip furled sail.
	_rig_pa=.5*AIR_DENSITY*apparent_speed*apparent_speed*clampf(exposed,0.,1.)*clampf(fill,0.,1.)*minf(1.,2.4*absf(incidence))*maxf(.0,cos(heel))

func sample_entry(entering:float, wet:float, immersion:float) -> void:
	# Actual nine-probe bow re-entry, relative to the moving hull. A wave
	# still below the forefoot cannot be a dangerous slam.
	_wet_entry=maxf(0.,entering)*sqrt(clampf(wet,0.,1.))
	_immersion=immersion
	_entry_valid=true

static func _lose(old:float, amount:float) -> float:
	var next:=maxf(0.,old-maxf(0.,amount))
	# Below residual strength the supporting seam/stock/plank gives way.
	return 0. if next <= BREAK_LIMIT else next

func breach_area_m2() -> float:
	var opening:=clampf((BREACH_START-hull)/BREACH_START,0.,1.)
	return MAX_BREACH_M2*opening*opening

func mat_can_work() -> bool:
	return _mat_conditions_ok and hull<BREACH_START and mat_progress<1.

func effective_breach_area_m2(outward:bool=false) -> float:
	# The torn planks stay torn. Return the aperture *for flow* only.
	var section:=breach_area_m2()
	if mat_progress<=.65:return section # lowering gear, not across seam yet
	var seated:=smoothstep(.65,1.,mat_progress)
	# Exterior pressure holds the dressed cloth against inflow; reverse head
	# can lift its perimeter. Never seal completely or turn it into a check valve.
	return section*lerpf(1.,.55 if outward else MAT_EDGE_BYPASS,seated)

func _handle_mat(speed:float,dt:float) -> void:
	if _entry_valid and _wet_entry>MAT_WORK_ENTRY_MPS:
		_mat_recovery_s=2. # let the overtopping/working bow settle before re-engaging
	else:
		_mat_recovery_s=maxf(0.,_mat_recovery_s-dt)
	_mat_conditions_ok=_entry_valid and absf(speed)<=MAT_WORK_MPS and _mat_recovery_s<=0.
	if not mat_can_work():
		mat_working=false
	if mat_working:
		# Human hauling rate, slowed by near-limit motion. No autonomous
		# deployment, no time accumulation while the operator is absent.
		var effort:=maxf(absf(speed)/MAT_WORK_MPS,_wet_entry/MAT_WORK_ENTRY_MPS)
		mat_progress=minf(1.,mat_progress+(1.-.4*clampf(effort,0.,1.))*dt/MAT_HAUL_SECONDS)
		if mat_progress>=1.-1e-10:mat_progress=1.;mat_working=false
	elif mat_progress>0. and _entry_valid:
		# Retained lines hold in benign conditions. In the water, drag
		# and renewed wave-entry shocks can stream the dressing aft.
		var wet:=smoothstep(-.20,.35,SEAM_DEPTH_M+_immersion)
		var load_pa:=.5*WATER_DENSITY*(speed*speed*wet+_wet_entry*_wet_entry)
		var excess:=clampf(load_pa/MAT_PROOF_PA-1.,0.,6.)
		mat_progress=maxf(0.,mat_progress-dt*.10*excess)

func _exchange_hold(dt:float) -> void:
	# No stale/reconstructed sea plane when paused, between samples, or when
	# this solver runs alone. A dry *bow* does not imply a dry deep seam:
	# the actual local water height relative to the opening makes that call.
	last_breach_flow_m3s=0.
	if not _entry_valid or hull>=BREACH_START: return
	var outside:=maxf(0.,SEAM_DEPTH_M+_immersion)
	var initial:=flood*MAX_FLOOD_M3
	var volume:=initial
	var lip:=HOLD_PLAN_M2*HOLD_FLOOR_BELOW_SEAM_M
	# During a single fixed-head exchange the water level approaches, but
	# never crosses, equilibrium. Its initial direction applies throughout.
	var reverse:=maxf(0.,(volume-lip)/HOLD_PLAN_M2)>outside
	var k:=DISCHARGE*effective_breach_area_m2(reverse)*sqrt(2.*GRAVITY)
	var remaining:=dt
	# Below the opening the vented hold has no water counterpressure. A
	# dry hole cannot empty water below its sill without a bilge pump.
	if volume<lip:
		if outside<=0.: return
		var rate:=k*sqrt(outside)
		var to_lip:=(lip-volume)/rate
		if remaining<to_lip:
			volume+=rate*remaining
			remaining=0.
		else:
			volume=lip
			remaining-=to_lip
	# Above the sill, the opposing water column rises or falls with volume.
	# Analytic Torricelli step for fixed exterior head across one tick. Stop
	# exactly at pressure balance: no crossed levels, sign chatter or drift.
	if remaining>0.:
		var inside:=maxf(0.,(volume-lip)/HOLD_PLAN_M2)
		var gap:=outside-inside
		var root_head:=sqrt(absf(gap))
		var t:=minf(remaining,2.*HOLD_PLAN_M2*root_head/k)
		volume+=signf(gap)*k*t*(root_head-.25*k*t/HOLD_PLAN_M2)
	volume=clampf(volume,0.,MAX_FLOOD_M3)
	flood=volume/MAX_FLOOD_M3
	last_breach_flow_m3s=(volume-initial)/dt

static func _delivered_cycles(turns:float) -> float:
	# Integral of the positive plunger travel only, valid over any wrap count.
	# A downstroke fills the barrel; that same water is not counted twice.
	var whole:=floorf(turns)
	var f:=turns-whole
	if f<=.5: return whole
	return whole+.5*(1.+cos(TAU*f))

func _pump_bilge(dt:float) -> void:
	if not pump_active: return
	var volume:=flood*MAX_FLOOD_M3
	# Effective lift to the spout decreases as the internal free surface rises.
	var head:=maxf(.1,PUMP_OUTLET_ABOVE_FLOOR_M-volume/HOLD_PLAN_M2)
	var work:=PUMP_FRICTION_J+WATER_DENSITY*GRAVITY*head*PUMP_DELIVERED_M3/PUMP_EFFICIENCY
	var cadence:=PUMP_MAX_CPS if volume<=0. else minf(PUMP_MAX_CPS,PUMP_SHAFT_W/work)
	var end:=pump_phase+cadence*dt
	var delivered:=minf(volume,PUMP_DELIVERED_M3*maxf(0.,_delivered_cycles(end)-_delivered_cycles(pump_phase)))
	pump_phase=fposmod(end,1.)
	last_pump_flow_m3s=delivered/dt
	if delivered>0.: flood=(volume-delivered)/MAX_FLOOD_M3

func step(nav,dt:float) -> void:
	if dt <= 0.: return
	var above:=clampf(_rig_pa/RIG_ALLOW_PA-1.,0.,3.)
	if above>0. and sail>0.:
		sail=_lose(sail,.027*above*above*dt)
	# Equivalent stock load from water speed and the deflected blade. A
	# centred helm has no commanded transverse force, even in the storm.
	var speed:float=nav.speed
	var helm:float=nav.rudder
	var stock:=.5*WATER_DENSITY*speed*speed*absf(sin(.61*helm))*steering_factor()
	var residual:=maxf(BREAK_LIMIT,rudder)
	var steer_excess:=clampf(stock/(RUDDER_ALLOW_PA*residual)-1.,0.,3.)
	if steer_excess>0. and rudder>0.:
		# Remaining stock also carries less load as the blade loses travel.
		# A cracked stock has less residual capacity, not an immortal equilibrium.
		rudder=_lose(rudder,.019*steer_excess/residual*dt)
	if _entry_valid:
		# Count each severe crest once. A broad plateau of high entry speed
		# isn't one impact per frame; only the excess above that crest's peak
		# contributes. Moderate sea or heaving-to below steerage adds no damage.
		var ratio:=_wet_entry/ENTRY_ALLOW_MPS
		# A working seam loses proof pressure as support is lost. Freeze
		# that capacity for each encounter; damage within a single crest
		# must not recursively amplify the same unchanged pressure.
		if _crest_peak==0.: _crest_hull=hull
		var residual_plank:=lerpf(.65,1.,clampf((_crest_hull-BREAK_LIMIT)/(1.-BREAK_LIMIT),0.,1.))
		var overload:=clampf(ratio*ratio/residual_plank-1.,0.,4.)*smoothstep(-.35,.35,_immersion)*smoothstep(3.2,6.0,speed)
		if overload>_crest_peak:
			hull=_lose(hull,.032*(overload-_crest_peak))
			_crest_peak=overload
		if _wet_entry<1.5:
			_release+=dt
			if _release>=.24: _crest_peak=0.
		else:
			_release=0.
	_handle_mat(speed,dt)
	_exchange_hold(dt)
	_last_hatch_flow=0.
	if _hatch_rate>0.:
		var volume:=flood*MAX_FLOOD_M3
		var entered:=minf(_hatch_rate*dt,maxf(0.,MAX_FLOOD_M3-volume))
		if entered>0.:flood=(volume+entered)/MAX_FLOOD_M3
		_last_hatch_flow=entered/dt
	_hatch_rate=0. # a crest sample cannot be re-used on a later tick
	_pump_bilge(dt)
	_rig_pa=0.;_wet_entry=0.;_immersion=0.;_entry_valid=false
