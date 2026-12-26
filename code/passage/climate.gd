extends RefCounted
## A moving pressure field in metres and simulation seconds. One animation
## minute represents a much longer weather passage. The barometer, forecast,
## surface wind, showers and navigational chart sample this same continuous
## field. Its coordinates never follow the camera or reset on a new tile.
const KNOTS := 3600.0/1852.0
const TIDE := TAU / 44714. # principal lunar semidiurnal tide, real seconds
const TA := 1./397.
const TB := 1./631.
const TC := 1./1117.
const FRESH_AXIS := -.26

var auto_weather := false
var sea_fog := false
var currents := false
var current := Vector2.ZERO
var pressure := 1014.
var tendency := 0.
var rain := 0.
var fog := 0.
var cloud := .0
var wind_target := 10.67
var sea_target := 1.
var front_axis := Vector2(-.766,-.643)
var _last_sample := -100.
var _squall_target := .0
var _fog_target := 0.
var _rain_target := 0.
var _wind_bearing := FRESH_AXIS
var _current_target := Vector2.ZERO
var _front_axis := Vector2(-.766,-.643)

# Analytic streamfunction modes. The derivative across each direction gives
# a current perpendicular to that wave vector (divergence-free horizontally).
# A small lunar tidal ellipse modulates the mean surface drift.
static func drift(x:float,z:float,t:float)->Vector2:
	var jet := .315*cos(.000315*x+.000571*z-.000277*t+.49)
	var eddy := .178*sin(.001114*x-.000846*z+.000185*t+1.14)
	var gyre := .352*cos(.000061*x-.000109*z+.000042*t+1.1)
	return Vector2(.092+.875*jet-.605*eddy-.873*gyre+.185*cos(TIDE*t-.72),
		-.137-.483*jet-.796*eddy-.488*gyre+.154*sin(TIDE*t-.72))

# Two travelling fronts and a broad pressure anomaly. Measured in synthetic
# hPa. They cross at unequal angles and speed; their union is not a loop of
# weather presets. Field and derivative are both inexpensive to sample.
static func pressure_at(x:float,z:float,t:float)->float:
	var north:=TAU*(t*TA+.000057*x+.000109*z)
	var west:=TAU*(t*TB-.000108*x+.000036*z)
	var bank:=TAU*(t*TC+.000038*x-.000057*z)
	return 1012.6+6.95*cos(north+.52*sin(west)+.83)+4.3*sin(west-.97)+2.23*cos(bank+.28)

static func front_at(x:float,z:float,t:float)->Vector4:
	var a:=TAU*(t*TA+.000057*x+.000109*z)
	var b:=TAU*(t*TB-.000108*x+.000036*z)
	var c:=TAU*(t*TC+.000038*x-.000057*z)
	var gradient:=a+.52*sin(b)+.83
	var p:=1012.6+6.95*cos(gradient)+4.3*sin(b-.97)+2.23*cos(c+.28)
	# Wind roughly parallel to the isobars, bent toward lower pressure.
	var g:=-6.95*sin(gradient)
	var w:=.52*cos(b)*g+4.3*cos(b-.97)
	var h:=-2.23*sin(c+.28)
	var dx:=.57*g-1.08*w+.38*h
	var dz:=1.09*g+.36*w-.57*h
	var wind_direction:=FRESH_AXIS-.071*(dx+.45*dz)+.36*sin(c)+.129*sin(.46*a)
	var gradient_speed:=sqrt(dx*dx+dz*dz)
	var low:=1.-smoothstep(1003.1,1013.1,p)
	var speed:=clampf(4.14+.686*gradient_speed+11.1*low+1.1*sin(b+a)-.32*cos(c),2.23,23.3)
	return Vector4(p,speed,wind_direction,low)

static func prediction(x:float,z:float,t:float)->Dictionary:
	var profile:=front_at(x,z,t)
	var p:=profile.x
	var shower:=.5+.28*sin(x*.00331+z*.00214+t*.099)+.22*sin(.131*t-z*.00257+x*.000928)
	var low_cloud:=smoothstep(.04,.72,profile.w)
	var cloudiness:=clampf(.04+.058*shower+.78*low_cloud+.186*profile.w-.098*smoothstep(1014.,1019.,p),0.,1.)
	var precipitation:=smoothstep(.31,.996,cloudiness)*(.675+.325*shower)
	var bank:=.5+.5*sin(x*.00079-z*.00123+t*.0181-1.31)
	var mist:=(1.-smoothstep(6.,10.2,profile.y))*smoothstep(.16,.955,bank)*(1.-low_cloud)
	var swell:=clampf(.228+.0538*profile.y+.00228*profile.y*profile.y+.064*sin(.013*t),.28,2.56)
	var dx:=pressure_at(x+125.,z,t)-pressure_at(x-125.,z,t)
	var dz:=pressure_at(x,z+125.,t)-pressure_at(x,z-125.,t)
	return {"pressure":p,"wind":profile.y,"bearing":profile.z,"sea":swell,
		"rain":precipitation,"fog":mist,"cloud":cloudiness,
		"tendency":pressure_at(x,z,t+20.)-p,
		"axis":(-Vector2(dx,dz)).normalized() if dx*dx+dz*dz>.000001 else Vector2.UP}

func set_automatic(enabled:bool)->void:
	auto_weather=enabled
	sea_fog=false
	_last_sample=-100.

func set_fog()->void:
	set_automatic(false)
	sea_fog=true

func sample(x:float,z:float,t:float)->void:
	_last_sample=t
	_current_target=drift(x,z,t) if currents else Vector2.ZERO
	if auto_weather:
		var weather:=prediction(x,z,t)
		pressure=weather.pressure
		tendency=weather.tendency
		wind_target=weather.wind
		sea_target=weather.sea
		_squall_target=weather.cloud
		_fog_target=weather.fog
		_rain_target=weather.rain
		_front_axis=weather.axis
		_wind_bearing=weather.bearing

func apply(nav,dt:float)->void:
	var t:float=nav.time
	if t-_last_sample>.24 or t<_last_sample:
		sample(float(nav.log_distance.x)+nav.pos.x,float(nav.log_distance.y)+nav.pos.y,t)
	if currents:
		current=current.lerp(_current_target,1.-exp(-dt*.49))
	else:
		current=Vector2.ZERO
	var ripple:=sin(t*.77+.352*sin(.21*t))*.023+sin(.261*t)*.045
	var gust:=sin(.379*t+.57*sin(t*.177))*.059+.049*sin(1.221*t+.43*sin(.338*t))
	if auto_weather:
		# The local wind responds first. The sea builds over many wave
		# periods and relaxes more slowly than the pressure field.
		nav.wind=lerpf(nav.wind,wind_target*(1.+ripple+.77*gust),1.-exp(-dt*.497))
		nav.wind_dir=lerp_angle(nav.wind_dir,_wind_bearing+.045*sin(t*.179)+.024*sin(.53*t),1.-exp(-dt*.194))
		nav.sea=lerpf(nav.sea,sea_target,1.-exp(-dt*(.043 if sea_target>nav.sea else .023)))
		nav.storm=lerpf(nav.storm,_squall_target,1.-exp(-dt*.113))
		rain=lerpf(rain,_rain_target,1.-exp(-dt*.22))
		fog=lerpf(fog,_fog_target,1.-exp(-dt*.092))
		var a:=lerp_angle(front_axis.angle(),_front_axis.angle(),1.-exp(-dt*.104))
		front_axis=Vector2.from_angle(a)
	else:
		var id:int=nav.weather
		wind_target=nav.AIR_SPEED[id]
		sea_target=nav.WAVE_HEIGHT[id]
		nav.wind=lerpf(nav.wind,wind_target*(1.+ripple),1.-exp(-dt*.721))
		nav.sea=lerpf(nav.sea,sea_target,1.-exp(-dt*.368))
		nav.storm=lerpf(nav.storm,float(id==2),1.-exp(-dt*.43))
		var axis:=-.26+.103*sin(.112*t)+.16*sin(.051*t)+.019*sin(.392*t)
		nav.wind_dir=lerp_angle(nav.wind_dir,axis,1.-exp(-dt*1.75)) if currents else axis
		front_axis=Vector2(-.766,-.643)
		pressure=lerpf(pressure,[1021.4,1014.6,998.3][id],1.-exp(-dt*.39))
		tendency=0.
		rain=nav.storm
		fog=lerpf(fog,float(sea_fog),1.-exp(-dt*.42))
	cloud=nav.storm

func description()->String:
	if fog>.54:return "Морський туман"
	if rain>.73:return "Шквал"
	if rain>.24:return "Злива"
	if cloud>.35:return "Хмарно"
	if wind_target>11.6:return "Сильний вітер"
	if wind_target>7.2:return "Свіжий вітер"
	return "Легкий вітер"
