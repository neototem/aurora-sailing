extends RefCounted
## All lengths are metres. Compass bearings increase clockwise with north at -Z.
## Driving forces use apparent wind, the polar uses true wind angle.
const WAVE_HEIGHT = [.274, 1.0, 2.34]
const AIR_SPEED = [3.48, 10.67, 20.6]
const BASIS_FREQ = Vector3(4.08, 3.27, 2.32)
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
	var v := pos+fwd*8.63
	var bow:float = water.call(v.x,v.y)
	v = pos-fwd*7.97
	var aft:float = water.call(v.x,v.y)
	var mid:float = water.call(pos.x,pos.y)
	var port := .0
	var starboard := .0
	for k in range(-1,2):
		var beam := 2.35 if k==0 else 2.05
		var weight := .47 if k==0 else .265
		v = pos+fwd*(k*5.31)-side*beam
		port += water.call(v.x,v.y)*weight
		v += side*2.*beam
		starboard += water.call(v.x,v.y)*weight
	var heel := -lateral*canvas*minf(.229,wind*.0092)+yaw_rate*.237
	var level := Vector3(.193*(bow+aft)+.162*mid+.226*(port+starboard),
		atan((bow-aft)/16.60),.701*atan((starboard-port)/4.382)+heel)
	if first:
		attitude=level
		motion=Vector3.ZERO
		depth_at_stem=bow-attitude.x-8.63*sin(attitude.y)
		first=false
	var now := bow-attitude.x-8.63*sin(attitude.y)
	var strike := maxf(0.,now-depth_at_stem)/maxf(dt,.0001)
	depth_at_stem=now
	impact = maxf(impact*exp(-dt*5.21),smoothstep(.57,4.36,strike)*smoothstep(-.4,.7,now))
	motion += dt*BASIS_FREQ*(BASIS_FREQ*(level-attitude)-Vector3(1.47,1.39,1.17)*motion)
	attitude += dt*motion

func pose() -> Transform3D:
	var axes := Basis(Vector3.UP,-heading)*Basis(Vector3.RIGHT,attitude.y)*Basis(Vector3.BACK,attitude.z)
	return Transform3D(axes,Vector3(pos.x,attitude.x,pos.y))
