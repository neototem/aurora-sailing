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
const WATERPLANE_M2 := 84.96
const BREAK_LIMIT := .25
var sail := 1.0
var rudder := 1.0
var hull := 1.0
var flood := 0.0
var _rig_pa := 0.0
var _wet_entry := 0.0
var _immersion := 0.0
var _entry_valid := false
var _crest_peak := 0.0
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

func mass_factor() -> float:
	return 1./(1.+MAX_FLOOD_M3*flood/DISPLACEMENT_M3)

func draft_offset() -> float:
	return -MAX_FLOOD_M3*flood/WATERPLANE_M2

func reset() -> void:
	sail=1.;rudder=1.;hull=1.;flood=0.
	_rig_pa=0.;_wet_entry=0.;_immersion=0.;_entry_valid=false
	_crest_peak=0.;_release=0.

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
		var overload:=clampf(ratio*ratio-1.,0.,4.)*smoothstep(-.35,.35,_immersion)*smoothstep(3.2,6.0,speed)
		if overload>_crest_peak:
			hull=_lose(hull,.032*(overload-_crest_peak))
			_crest_peak=overload
		if _wet_entry<1.5:
			_release+=dt
			if _release>=.24: _crest_peak=0.
		else:
			_release=0.
	# Only a material breach below the waterline lets water into the hold;
	# deck spray/overwash alone is not ingress. Bounded vented compartment,
	# constant planform, no automatic repair or ticking damage in sound wood.
	if hull<.65 and flood<1.:
		var breach:float=(.65-hull)/.65
		var area:=.125*breach*breach
		var head:=maxf(0.,(.70+.30*clampf(_immersion,-1.,1.))*(1.-flood))
		var inflow:=.62*area*sqrt(2.*9.81*head)
		flood=minf(1.,flood+dt*inflow/MAX_FLOOD_M3)
	_rig_pa=0.;_wet_entry=0.;_immersion=0.;_entry_valid=false
