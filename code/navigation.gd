extends RefCounted
## Metres, seconds, radians. Compass north is world -Z. Body-space vectors
## below are (forward, starboard); wind_dir is where the air is travelling.
const WAVE_HEIGHT = [.274, 1.0, 2.34]
const AIR_SPEED = [3.48, 10.67, 20.6]
# Baked design waterline A≈84.96 m², V≈116.68 m³ (tools/qa/loft_hydrostatics.gd).
# Heave omega = sqrt(g*A/[V*(1+.20)]); added mass is an explicit assumption.
const BASIS_FREQ = Vector3(2.44, 2.83, 1.94)
const DAMPING = Vector3(.83, .70, .54)
# A progressive righting arm for this ballasted displacement hull. Linear
# metacentric stiffness dominates small heel; immersed topsides and the
# increasing ballast lever arm add cubic stiffness at moderate heel.
# This game models the pre-capsize regime, not loss of positive stability.
const ROLL_RIGHTING_CUBIC := 1.45 # radians^-2
const ROLL_QUADRATIC_DRAG := .72 # hydrodynamic damping, scaled by roll rate
# Each strip stores longitudinal arm, half-width of the probes (metres)
# and area fraction. Area is proportional to beam times strip length.
# The last, narrow bow strip needs only a centreline sample.
const STRIPS := [
	Vector3(-8.250, 1.55, .1792785),
	Vector3(-4.125, 2.08, .2458474),
	Vector3( 0.000, 2.10, .2521554),
	Vector3( 4.200, 1.63, .2084159),
]
const BOW_ARM := 8.63
const BOW_AREA := .1143028
# First moment of the waterplane (m) and area-normalised second moments
# (m²) about its centre of flotation. These derive from the strips above.
const CENTRE_OF_FLOTATION := -.631388
const PITCH_MOMENT := 28.176113
const ROLL_MOMENT := 3.160096
# Wave orbital velocity contributes to damping, but righting and sail load
# determine equilibrium. A conservative coupling keeps the hull from tracking
# every short chop as though attached to it.
const ENTRAINMENT := Vector3(.46,.34,.22)
# Wave-entry force per mass: 0.5*rho*Cd*effective bow area/displacement.
# Gameplay proxy, not a tank-calibrated coefficient. See docs/wave-resistance.md.
const ENTRY_PRESSURE_PER_M := .028 # m^-1
const ENTRY_FADE_SPEED := 1.0 # m/s; no kick astern at rest
const ENTRY_ACCEL_LIMIT := .45 # m/s²; saturate unresolved steep crests smoothly
var damage = preload("res://code/ship_damage.gd").new()
var _wave_entry_decel := 0.0 # measured this buoyancy step, used next surge step
var previous_plane := Vector3.ZERO
var water_velocity := Vector3.ZERO

var pos := Vector2.ZERO
var heading := .913
var yaw_rate := .0
var rudder := .0
var speed := 5.17
var wind_dir := -.26
var wind := 10.67
var sea := 1.
var storm := 0.
var weather := 1
var miles := 0.
var time := 4.83
var trim := 1.
var canvas := 1.
var lateral := -1. # signed canvas fill, also used by the rig
var boom := -.471  # boom angle from the stern centreline, starboard positive
var flag := -1.54
var attitude := Vector3.ZERO # heave, pitch, roll
var motion := Vector3.ZERO
var impact := 0.
var first := true
var depth_at_stem := 0.
var fwd := Vector2(sin(heading),-cos(heading))
var side := Vector2(-fwd.y,fwd.x)
var log_distance := Vector2i.ZERO
var climate = preload("res://code/passage/climate.gd").new()
var ground_velocity := Vector2.ZERO
var water_miles := 0.0
# The heel and rudder use velocity through water. The log and wind vane
# account for the charted drift of that water mass over the ground.
func absolute_x() -> float:
	return float(log_distance.x)+pos.x
func absolute_z() -> float:
	return float(log_distance.y)+pos.y
func ground_bearing() -> float:
	return fposmod(atan2(ground_velocity.x,-ground_velocity.y),TAU) if ground_velocity.length_squared()>.0001 else heading


var _sway := 0.0       # through-water sideways speed, m/s
var _boom_rate := 0.0
var _tack := -1.0      # deadband keeps the selected side on a dead run
var _heel := 0.0
var _cloth_load := 1.0 # aerodynamic fill, not the amount of sail hoisted
var _backed := false
# An aggregate sheet for both gaff sails. Its lead sets a maximum opening,
# not an actuator that pushes the boom outward or adds propulsion.
const SHEET_CLOSE := 3.0 * PI / 180.0
const SHEET_EASE := 85.0 * PI / 180.0
const SHEET_RATE := 20.0 * PI / 180.0 # angular-equivalent setting per second
var manual_sheet := false
var sheet_limit := .471 # unsigned; the same line length on either tack
var _sheet_luff := false
var _sheet_stall := false

static func _assisted_limit(awa:float) -> float:
	return clampf((awa-.20)*.65,.052,1.38)

func set_manual_sheet(enabled:bool) -> void:
	if manual_sheet == enabled: return
	if enabled:
		# Pick up the line where the assist was holding it. During a tack
		# the travelling boom angle is not the length of the available sheet.
		var flow := _apparent_flow()
		sheet_limit = clampf(_assisted_limit(atan2(absf(flow.y),-flow.x)),SHEET_CLOSE,SHEET_EASE)
	manual_sheet = enabled
	_sheet_luff = false
	_sheet_stall = false

# (corner-pin area in m², geometric centroid height above DWL in m), measured
# on the seven working sails on ship.gd, every 1/16 of the real hoist travel.
# Zero setting still draws tied-up cloth on the boom, not driving sail.
const SAIL_PLAN := [
	Vector2(5.876,4.249), Vector2(9.046,4.432), Vector2(19.070,4.918),
	Vector2(34.966,5.400), Vector2(56.155,5.952), Vector2(82.827,6.579),
	Vector2(111.719,7.186), Vector2(139.314,7.742), Vector2(164.648,8.238),
	Vector2(189.691,8.644), Vector2(211.060,8.933), Vector2(226.986,9.097),
	Vector2(238.304,9.159), Vector2(253.481,9.378), Vector2(268.536,9.722),
	Vector2(279.988,10.065), Vector2(284.992,10.223)
]

static func _sail_plan(setting:float) -> Vector2:
	var index := clampf(setting,0.,1.)*16.
	var lo := mini(int(index),15)
	return SAIL_PLAN[lo].lerp(SAIL_PLAN[lo+1],index-lo)

func _translation_flow() -> Vector2:
	var rel := wind_dir-heading
	return Vector2(wind*cos(rel)-speed-climate.current.dot(fwd),
		wind*sin(rel)-_sway-climate.current.dot(side))

# Velocity of a representative point on the rig's vertical centreline (forward,
# starboard), relative to the translating waterline origin. Differentiate the
# same yaw*pitch*roll orientation as pose(), including the yaw of a heeled mast.
# No numerical differentiation of position across floating-origin shifts.
func _rig_velocity(h:float) -> Vector2:
	var cr := cos(attitude.z)
	var sr := sin(attitude.z)
	var sp := sin(attitude.y)
	return h*Vector2(sr*motion.z*sp-cr*cos(attitude.y)*motion.y+yaw_rate*sr,
		-cr*motion.z-yaw_rate*cr*sp)

func _apparent_flow() -> Vector2:
	return _translation_flow()-_rig_velocity(_sail_plan(canvas).y)

## The vane points to the wind source. Screen space is (starboard, astern);
## this uses the same air and through-water velocities as the rig.
func helm_readings() -> Dictionary:
	var flow := _apparent_flow()
	var vane := Vector2(-flow.y,flow.x)
	return {"wind_from":vane, "angle":atan2(vane.x,-vane.y), "load":_cloth_load,
		"canvas":canvas, "backed":_backed, "rudder":rudder,
		"leeway":atan2(_sway,maxf(speed,.01)), "manual_sheet":manual_sheet,
		"boom_angle":absf(boom), "sheet_limit":sheet_limit, "luff":_sheet_luff, "stall":_sheet_stall}

func air_velocity() -> Vector3:
	return Vector3(sin(wind_dir),0.,-cos(wind_dir))*wind

# Full-wheel yaw rate, shared by the physical helm and the pilot. At slow
# speed a loaded rig can help complete a tack. Torn cloth loses that moment
# in the same proportion as sail drive, without disabling a coasting rudder.
func helm_rate() -> float:
	var steerage := speed/(speed+1.45)
	var rig_assist := .024*canvas*float(damage.drive_factor())*smoothstep(1.,7.,wind)*(1.-steerage)
	var rudder_rate := .047*speed*lerpf(.53,1.,steerage)
	return (rudder_rate+rig_assist)*float(damage.steering_factor())

func select_weather(id:int,instant := false) -> void:
	climate.set_automatic(false)
	weather = clampi(id,0,2)
	if instant:
		sea = WAVE_HEIGHT[weather]
		wind = AIR_SPEED[weather]
		storm = float(weather == 2)
		climate.rain = storm
		climate.cloud = storm
		climate.fog = 0.
		first = true
		_wave_entry_decel = 0.0

func advance(dt:float, turn:float, hoist:float, ease:float = 0.) -> void:
	if dt <= 0.0:
		return
	time += dt
	climate.apply(self,dt)
	trim = clampf(trim+clampf(hoist,-1.,1.)*dt*.498,0.,1.)
	canvas = lerpf(canvas,trim,1.-exp(-3.42*dt))
	rudder = lerpf(rudder,clampf(turn,-1.,1.),1.-exp(-dt*3.97))

	# Apparent airflow includes the vessel's forward AND lateral velocity.
	var plan := _sail_plan(canvas)
	var exposed := (plan.x-SAIL_PLAN[0].x)/(SAIL_PLAN[16].x-SAIL_PLAN[0].x)
	var hull_flow := _translation_flow()
	var flow := hull_flow-_rig_velocity(plan.y)
	var apparent_speed := flow.length()
	var unit := flow / maxf(apparent_speed,.001)
	var awa := atan2(absf(flow.y),-flow.x) # 0 = head to wind, PI = dead run
	if absf(flow.y) > maxf(.22,.07*apparent_speed):
		_tack = signf(flow.y)
	var set_angle := _assisted_limit(awa)
	if not is_zero_approx(ease):
		set_manual_sheet(true)
		sheet_limit = clampf(sheet_limit + clampf(ease,-1.,1.)*dt*SHEET_RATE,SHEET_CLOSE,SHEET_EASE)
	if manual_sheet:
		# With surplus sheet the sail streams along the apparent wind. The
		# sheet constrains its leeward travel; it cannot back it through the wind.
		set_angle = minf(sheet_limit,awa)
	var desired_boom := _tack * set_angle * smoothstep(.0,.38,canvas)
	# Damped boom inertia; old-tack canvas can briefly backwind before it fills.
	_boom_rate = (_boom_rate+dt*8.6*(desired_boom-boom))/(1.+4.7*dt+8.6*dt*dt)
	boom += dt*_boom_rate
	# Ensign is on the aft deck, not at the working sail centroid.
	var ensign_flow := hull_flow-_rig_velocity(4.0)
	if ensign_flow.length_squared() > .0225:
		flag = lerp_angle(flag,atan2(ensign_flow.y,-ensign_flow.x),1.-exp(-dt*4.82))

	# Resolve lift and drag into hull coordinates. Attached lift fades into
	# broadside pressure at high incidence; a following wind still drives by drag.
	var chord := Vector2(-cos(boom),sin(boom))
	var normal := Vector2(chord.y,-chord.x)
	var incidence := unit.dot(normal)
	var along_cloth := unit.dot(chord)
	var separation := smoothstep(.23,.76,absf(incidence))
	if along_cloth < 0.:
		separation = 1.
	var lift := lerpf(clampf(4.6*incidence,-1.22,1.22),1.72*incidence*along_cloth,separation)
	var drag := .045+.085*lift*lift+1.68*incidence*incidence*separation
	# When the bow crosses the wind the luff flutters before pressure
	# rebuilds. A gybing boom can still be held on the previous side.
	# Keep some drag on slack cloth, never delay bare-pole windage.
	var old_side := smoothstep(.04,.64,-boom*_tack)
	_backed = old_side > .20
	var load_target := smoothstep(.10,.49,awa)*(1.0-.8*old_side)
	# If paid out to the apparent airflow the sail luffs even on a reach.
	# Do not turn this into a speed multiplier: pressure is still resolved
	# below from the actual inertial boom, cloth and relative wind.
	_sheet_luff = manual_sheet and along_cloth > 0. and absf(incidence) < .11
	_sheet_stall = manual_sheet and awa < PI*.5 and along_cloth > 0. and separation > .90
	if manual_sheet and along_cloth > 0.:
		load_target *= smoothstep(.025,.18,absf(incidence))
	var fill_rate := 3.8 if load_target < _cloth_load else 1.18
	_cloth_load = lerpf(_cloth_load,load_target,1.-exp(-dt*fill_rate))
	lift *= _cloth_load
	drag = lerpf(.045,drag,.25+.75*_cloth_load)
	# Rolled rig presents less lateral sail area to the horizontal wind.
	var heel_projection := lerpf(1.,cos(attitude.z),absf(unit.y))
	damage.sample_rig(exposed,apparent_speed,incidence,_cloth_load,attitude.z)
	# Torn canvas reduces the loaded area, not the apparent wind or bare-pole drag.
	var pressure := .0053*apparent_speed*apparent_speed*exposed*clampf(heel_projection,0.,1.)*float(damage.drive_factor())
	var force := (Vector2(unit.y,-unit.x)*lift + unit*drag)*pressure
	# Small bare-pole windage remains when the player strikes the sail.
	var windage := hull_flow*(.00024*hull_flow.length())
	var heel_moment := force.y*(plan.y/SAIL_PLAN[16].y) + windage.y
	force += windage
	var fill := smoothstep(.035,.39,absf(incidence))*smoothstep(.13,.56,awa)
	lateral = lerpf(lateral,signf(incidence)*fill*_cloth_load,1.-exp(-dt*2.8))
	_heel = -atan(heel_moment*1.13) * .67 # righting arm increases with heel

	# Keel resists side-slip much harder than forward motion. Quadratic form
	# drag and a smooth wave-drag rise near hull speed replace a speed target.
	var wave_drag := maxf(0.,speed-5.0)
	var surge_drag := .012+.0105*speed+.021*wave_drag*wave_drag
	# Distinct from the flat-water wave-making hump above: a bow meeting
	# oncoming crests does work even at a fixed speed. A smooth low-speed
	# factor keeps a vertical wave impulse from reversing a stopped vessel.
	surge_drag += _wave_entry_decel / sqrt(speed*speed+ENTRY_FADE_SPEED*ENTRY_FADE_SPEED)
	var rudder_condition:float = damage.steering_factor()
	surge_drag += .039*absf(rudder)*smoothstep(.2,3.8,speed)*rudder_condition
	# Extra floodwater changes acceleration under sail AND under the same water
	# drag. This is a lumped surge/sway mass, not an artificial speed ceiling.
	var inertial_step:float = dt*damage.mass_factor()
	speed = maxf(0.,(speed+inertial_step*force.x)/(1.+inertial_step*surge_drag))
	_sway = (_sway+inertial_step*force.y)/(1.+inertial_step*(.42+.15*speed+1.18*absf(_sway)))

	# The steering stock and rig condition affect commanded yaw. The
	# residual weather helm still comes from the actual lateral force.
	var steerage := speed/(speed+1.45)
	var commanded_yaw := rudder*helm_rate()
	var weather_helm := -.018*clampf(force.y,-1.,1.)*steerage
	yaw_rate = lerpf(yaw_rate,commanded_yaw+weather_helm,1.-exp(-dt*(.72+.19*speed)))
	var yaw_step := yaw_rate*dt
	heading = fposmod(heading+yaw_step,TAU)
	fwd = Vector2(sin(heading),-cos(heading))
	side = Vector2(-fwd.y,fwd.x)
	# Momentum does not instantly rotate with the hull. Resolve it into
	# the new frame; the keel, not the heading setter, bends the trajectory.
	var previous_speed := speed
	speed = maxf(0.,speed*cos(yaw_step)+_sway*sin(yaw_step))
	_sway = _sway*cos(yaw_step)-previous_speed*sin(yaw_step)
	var velocity := fwd*speed+side*_sway
	water_miles += dt*velocity.length()/1852.
	ground_velocity = velocity+climate.current
	pos += ground_velocity*dt
	miles += dt*ground_velocity.length()/1852.

func _equilibrium_roll(load_angle:float) -> float:
	# Solve load = theta + c*theta^3 at initial immersion. This avoids a
	# sudden snap to an exaggerated wave slope when weather is selected.
	var theta := load_angle / (1. + .5 * absf(load_angle))
	for i in 5:
		var theta2 := theta * theta
		if damage.flood>0.:
			var loss:Vector2=damage.hold_roll_loss(theta)
			theta -= (theta*(1.+ROLL_RIGHTING_CUBIC*theta2)-loss.x-load_angle)/(1.+3.*ROLL_RIGHTING_CUBIC*theta2-loss.y)
		else:
			theta -= (theta * (1. + ROLL_RIGHTING_CUBIC * theta2) - load_angle) / (1. + 3. * ROLL_RIGHTING_CUBIC * theta2)
	return theta

func buoyancy(dt:float, water:Callable) -> void:
	if dt<=.0 and not first: return
	# Fit one hydrostatic plane to nine samples. Integrating first moments
	# across the hull keeps a single steep crest from dictating its pitch.
	var stem := pos+fwd*BOW_ARM
	var bow:float = water.call(stem.x,stem.y)
	var surface_height := BOW_AREA*bow
	var fore_moment := BOW_ARM*surface_height
	var across_moment := 0.
	for patch:Vector3 in STRIPS:
		var centre := pos+fwd*patch.x
		var beam := side*patch.y
		var port:float = water.call(centre.x-beam.x,centre.y-beam.y)
		var starboard:float = water.call(centre.x+beam.x,centre.y+beam.y)
		var lift := (port+starboard)*.5*patch.z
		surface_height += lift
		fore_moment += patch.x*lift
		across_moment += patch.y*(starboard-port)*.5*patch.z
	var slope := (fore_moment-CENTRE_OF_FLOTATION*surface_height)/PITCH_MOMENT
	var pitch := atan(slope)
	# The ballasted hull is less compliant in roll than a free waterplane:
	# retain the measured small-wave coupling from the original strip model.
	var roll := .701*atan((across_moment/ROLL_MOMENT)*cos(pitch))
	var plane := Vector3(surface_height-CENTRE_OF_FLOTATION*slope,pitch,roll)
	var turn_heel := atan(speed*yaw_rate/9.81)
	var roll_load := roll + _heel + turn_heel
	# A symmetric flooded compartment shifts the heave equilibrium, NOT the
	# water observation. Motion is still integrated; no teleport or forced list.
	var level := Vector3(plane.x+float(damage.draft_offset()),plane.y,roll_load)
	if first:
		previous_plane = plane
		water_velocity = Vector3.ZERO
		attitude = Vector3(level.x,level.y,_equilibrium_roll(roll_load))
		motion = Vector3.ZERO
		depth_at_stem = bow-attitude.x-BOW_ARM*sin(attitude.y)
		impact = 0.
		_wave_entry_decel = 0.0
		first = false
	if dt <= 0.:
		return
	var rate := (plane-previous_plane)/dt
	previous_plane = plane
	var filter := Vector3(1.-exp(-15.8*dt),1.-exp(-8.19*dt),1.-exp(-6.83*dt))
	water_velocity += (rate-water_velocity)*filter
	# Stable implicit spring for heave, pitch and roll (different periods
	# and damping); it does not gain energy after a dropped frame.
	var k := BASIS_FREQ*BASIS_FREQ
	var roll_rate := motion.z
	var theta := attitude.z
	var theta2 := theta * theta
	var restoring := theta * (1. + ROLL_RIGHTING_CUBIC * theta2)
	var stiffness := 1. + 3. * ROLL_RIGHTING_CUBIC * theta2
	# Extra gravitational moment of a partially filled hold. This is a
	# relative mobile-versus-frozen load correction; leave stock dry dynamics intact.
	if damage.flood>0.:
		var loss:Vector2=damage.hold_roll_loss(theta)
		restoring-=loss.x
		stiffness-=loss.y
	var drag := 2. * DAMPING.z * BASIS_FREQ.z + ROLL_QUADRATIC_DRAG * absf(roll_rate)
	var old_heave_rate := motion.x
	var entrained := ENTRAINMENT*water_velocity
	motion = (motion+dt*(k*(level-attitude)+2.*DAMPING*BASIS_FREQ*entrained))/(Vector3.ONE+dt*(2.*DAMPING*BASIS_FREQ+dt*k))
	# Linearize the progressive righting arm about the current angle and
	# include its tangent stiffness in the implicit step. No angle clamp,
	# pose reset, or discontinuous torque at a chosen heel threshold.
	motion.z = (roll_rate + dt * (k.z * (roll_load - restoring)+2.*DAMPING.z*BASIS_FREQ.z*entrained.z)) / (1. + dt * (drag + dt * k.z * stiffness))
	# Water cannot pull a detached hull down faster than free fall.
	motion.x = maxf(motion.x,old_heave_rate-9.81*dt)
	attitude += dt*motion
	var immersion := bow-attitude.x-BOW_ARM*sin(attitude.y)
	var entry_rate := (immersion-depth_at_stem)/dt
	# The encounter is measured relative to the heaving/pitching bow, not
	# the weather preset. Suppress pressure when the forward section is dry;
	# count only water re-entry, never give a propulsion credit on emergence.
	var wet := smoothstep(-1.35,-.25,immersion)
	var entering := maxf(entry_rate,0.0)
	damage.sample_entry(entering,wet,immersion)
	var pressure_decel := ENTRY_PRESSURE_PER_M * entering * entering * wet
	_wave_entry_decel = pressure_decel / sqrt(1.0 + (pressure_decel/ENTRY_ACCEL_LIMIT)**2)
	impact = maxf(impact*exp(-dt*5.21),smoothstep(.57,4.36,entry_rate)*smoothstep(-.4,.7,immersion))
	depth_at_stem = immersion

func pose() -> Transform3D:
	var axes := Basis(Vector3.UP,-heading)*Basis(Vector3.RIGHT,attitude.y)*Basis(Vector3.BACK,attitude.z)
	return Transform3D(axes,Vector3(pos.x,attitude.x,pos.y))
