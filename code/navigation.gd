extends RefCounted
## All lengths are metres. Compass bearings increase clockwise with north at -Z.
## Driving forces use apparent wind, the polar uses true wind angle.
const WAVE_HEIGHT = [.274, 1.0, 2.34]
const AIR_SPEED = [3.48, 10.67, 20.6]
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
# Response axes are heave, pitch and roll. Natural frequencies in rad/s,
# damping as twice the damping ratio, entrainment as water velocity share.
const BASIS_FREQ := Vector3(3.12, 2.67, 2.12)
const DAMPING := Vector3(2.39, 2.02, 2.32)
const ENTRAINMENT := Vector3(.813, .591, .674)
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
var lateral := -1.
var boom := -.471
var flag := -1.54
var attitude := Vector3.ZERO # heave, pitch, roll
var motion := Vector3.ZERO
var impact := 0.
var first := true
var depth_at_stem := 0.
var fwd := Vector2(sin(heading),-cos(heading))
var side := Vector2(-fwd.y,fwd.x)
var log_distance := Vector2i.ZERO

func air_velocity() -> Vector3:
	return Vector3(sin(wind_dir),0.,-cos(wind_dir))*wind

func select_weather(id:int,instant := false) -> void:
	weather = clampi(id,0,2)
	if instant:
		sea = WAVE_HEIGHT[weather]
		wind = AIR_SPEED[weather]
		storm = float(weather == 2)
		first = true

func advance(dt:float, turn:float, sheet:float) -> void:
	time += dt
	var gust := sin(time*.77+.352*sin(.21*time))*.023+sin(.261*time)*.045
	var air:float = AIR_SPEED[weather]*(1.+gust)
	sea = lerpf(sea,WAVE_HEIGHT[weather],1.-exp(-dt*.368))
	wind = lerpf(wind,air,1.-exp(-dt*.721))
	storm = lerpf(storm,float(weather == 2),1.-exp(-dt*.43))
	wind_dir = -.26+.103*sin(.112*time)+.16*sin(.051*time)+.019*sin(.392*time)
	trim = clampf(trim+sheet*dt*.498,0.,1.)
	canvas = lerpf(canvas,trim,1.-exp(-3.42*dt))
	var rel := wind_dir-heading
	var along := cos(rel)
	var across := sin(rel)
	var apparent := atan2(wind*across,speed-wind*along)
	var sail_polar := smoothstep(-.91,-.61,along)*(.58+.42*smoothstep(-.808,.154,along))*(1.-.208*smoothstep(.32,1.,along))
	var drive := (.503+.497*canvas)*canvas
	# Light steerage in irons allows the player to finish a tack even from rest.
	var target := minf(8.81,1.717*sqrt(wind))*drive*(.064+.936*sail_polar)
	target *= 1.-.216*absf(rudder)
	var rate := .184 if target>speed else (.423 if trim<.21 else .261)
	speed = lerpf(speed,target,1.-exp(-rate*dt))
	rudder = lerpf(rudder,turn,1.-exp(-dt*3.97))
	var yaw := rudder*(.074+.218*smoothstep(.0,4.75,speed))
	yaw_rate = lerpf(yaw_rate,yaw,1.-exp(-dt*2.18))
	heading = fposmod(heading+yaw_rate*dt,TAU)
	fwd = Vector2(sin(heading),-cos(heading))
	side = Vector2(-fwd.y,fwd.x)
	var leeway := (.004+canvas*.017)*wind*across
	var velocity := fwd*speed+side*leeway
	pos += velocity*dt
	miles += dt*velocity.length()/1852.
	# The sails change tack over a short time instead of flipping at the wind axis.
	var side_wind := tanh(sin(apparent)*4.43)
	if absf(across)<.056 and along>0.: side_wind = signf(lateral)*.76
	lateral = lerpf(lateral,side_wind,1.-exp(-dt*2.14))
	flag = lerp_angle(flag,apparent,1.-exp(-dt*4.82))
	boom = lerpf(boom,(.118+.734*smoothstep(-.921,1.12,along))*lateral,1.-exp(-dt*1.97))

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
	# At steep gradients the fine ends lose contact. Limit their leverage
	# smoothly while retaining the fitted slope on ordinary swells.
	var pitch := atan2(slope,sqrt(1.+1.42*slope*slope))
	var level := Vector3(surface_height-CENTRE_OF_FLOTATION*slope,
		pitch,.701*atan(across_moment/ROLL_MOMENT))
	var heel := -lateral*canvas*minf(.229,wind*.0092)+yaw_rate*.237
	if first:
		previous_plane = level
		water_velocity = Vector3.ZERO
		attitude = level+Vector3(0.,0.,heel)
		motion = Vector3.ZERO
		depth_at_stem = bow-attitude.x-BOW_ARM*sin(attitude.y)
		impact = 0.
		first = false
		return
	# Resist motion relative to the moving water, filtering out the short
	# chop. Sail heel belongs to the equilibrium, not to water velocity.
	var rate := (level-previous_plane)/dt
	previous_plane = level
	var filter := Vector3(1.-exp(-15.8*dt),1.-exp(-8.19*dt),1.-exp(-6.83*dt))
	water_velocity += (rate-water_velocity)*filter
	level.z += heel
	var relative := ENTRAINMENT*water_velocity-motion
	var acceleration := BASIS_FREQ*(BASIS_FREQ*(level-attitude)+DAMPING*relative)
	# The falling sea cannot pull the hull downward faster than free fall.
	acceleration.x = maxf(acceleration.x,-9.81)
	motion += dt*acceleration
	attitude += dt*motion
	var now := bow-attitude.x-BOW_ARM*sin(attitude.y)
	var strike := maxf(0.,now-depth_at_stem)/dt
	depth_at_stem = now
	impact = maxf(impact*exp(-dt*5.21),smoothstep(.57,4.36,strike)*smoothstep(-.4,.7,now))

func pose() -> Transform3D:
	var axes := Basis(Vector3.UP,-heading)*Basis(Vector3.RIGHT,attitude.y)*Basis(Vector3.BACK,attitude.z)
	return Transform3D(axes,Vector3(pos.x,attitude.x,pos.y))
