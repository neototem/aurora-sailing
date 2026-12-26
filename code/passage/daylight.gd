extends RefCounted
## Daylight progresses by a shipboard minute every second. Accelerate the
## darkest hours a little more. Presets can take over the clock at any time.
const HOURS := [6.47,12.,17.60,0.]
const AIR := [Color("ffe0b1"),Color("fff7e7"),Color("ffcf98"),Color("adcfff")]
var hours := 6.47
var running := false
var night := 0.
var sun_fraction := 1.
var current_mode := 0
var days := 0
var _last_time := -1.
var _last_fog := -1.
var _was_running := false
var _maps := {}
var _last_material:ShaderMaterial
var _last_mode:=-1
var _bounce := .267
var _bearing := Vector2(-.766,-.643)

func set_fixed(id:int)->void:
	hours=HOURS[clampi(id,0,3)]
	running=false
	night=float(id==3)
	current_mode=id
	_last_time=-1.

func set_clock(enabled:bool)->void:
	running=enabled
	_last_time=-1.

func advance(dt:float)->void:
	if not running:return
	var altitude:=.836*sin((hours-6.)*PI/12.)
	hours+=dt*(1.+.82*(1.-smoothstep(-.28,.0,altitude)))/60.
	if hours>=24.:
		hours-=24.
		days+=1
	var e:=.836*sin((hours-6.)*PI/12.)
	night=1.-smoothstep(-.192,.081,e)
	current_mode=3 if e<-.21 else (1 if e>=.52 else (0 if hours<12. else 2))

func clock_text()->String:
	var minutes:=posmod(floori(hours*60.),1440)
	return "%02d:%02d"%[floori(minutes/60.),minutes%60]

func _pair(sky,water:ShaderMaterial,key:StringName,value:Variant)->void:
	sky.sky_material.set_shader_parameter(key,value)
	water.set_shader_parameter(key,value)

func _map(sky,id:int)->Texture2D:
	if not _maps.has(id): _maps[id]=load(sky.SKY_PATHS[id])
	return _maps[id]

func _solar(sky,water:ShaderMaterial,cloud:float)->void:
	var e:=.836*sin((hours-6.)*PI/12.)
	var az:=.383+PI*(hours-6.47)/12.
	var clear:=1.-smoothstep(.05,.97,cloud)
	var primary:=0 if hours<12. else 2
	var day_mix:=smoothstep(.118,.51,e)
	var evening:=float(primary==2)*(1.-day_mix)
	var sun_dir:=Vector3(sin(az)*cos(e),sin(e),-cos(az)*cos(e))
	var me:=.08+.282*maxf(.0,-e)/.836
	var moon_dir:=Vector3(-sin(az)*cos(me),sin(me),cos(az)*cos(me))
	var sky_sun:=Vector3(sin(az)*cos(maxf(.022,e)),sin(maxf(.022,e)),-cos(az)*cos(maxf(.022,e)))
	var direct:=smoothstep(-.012,.096,e)
	var moon_energy:=1.-smoothstep(-.211,-.015,e)
	var obliquity:=smoothstep(.0,.032,absf(e+.012))
	sky.direction=sky_sun if e>=-.012 else moon_dir
	sky.sun.look_at(sky.sun.global_position-sky.direction,Vector3.UP)
	var twilight:=1.-smoothstep(-.186,.056,e)
	var warm:Vector3=sky.WARMTH[primary].lerp(sky.WARMTH[1],day_mix)
	var key_color:=warm.lerp(sky.WARMTH[3],night)
	var clear_light:=lerpf(2.68,3.106,day_mix)*direct+.291*moon_energy
	sky.sun.light_energy=lerpf(lerpf(.24,.079,night),clear_light,clear)*(.576+.424*obliquity)
	sky.sun.light_color=AIR[primary].lerp(AIR[1],day_mix).lerp(AIR[3],night).lerp(Color("b5d2f2"),cloud)
	sky.env.ambient_light_energy=lerpf(lerpf(.645,.81,cloud),lerpf(.48,.389,cloud),night)
	sky.env.ambient_light_sky_contribution=lerpf(.88,.973,night)
	sky.env.tonemap_exposure=lerpf(lerpf(lerpf(.98,.93,day_mix),1.07,cloud),lerpf(1.24,1.47,cloud),night)
	sky.env.adjustment_saturation=lerpf(1.025,1.014,night)
	sky.env.glow_intensity=lerpf(.19,.398,night)
	sky.env.glow_hdr_threshold=lerpf(2.15,1.38,night)
	sky.env.glow_bloom=night*.022
	sun_fraction=direct
	_bounce=lerpf(lerpf(.29,.12,cloud),lerpf(.037,.018,cloud),night)
	# At a panorama switch, the second exposure already contributes 100%.
	var src:=1 if day_mix>.9999 else primary
	var blend:=day_mix if src!=1 else 0.
	if night<.9999:
		_pair(sky,water,&"panorama",_map(sky,src))
		_pair(sky,water,&"power_sky",sky.SKY_ENERGY[src])
		_pair(sky,water,&"rotation_y",sky.SOURCE_AZIMUTH[src]-az)
		_pair(sky,water,&"elevation_bias",maxf(.025,e)-sky.HEIGHT[src])
	if blend>.0:
		_pair(sky,water,&"day_panorama",_map(sky,1))
	if night>.0001:
		if sky.catalog==null:sky.catalog=load("res://art/starmap_2020_4k.exr")
		sky.sky_material.set_shader_parameter("stars",sky.catalog)
	_pair(sky,water,&"solar_path",Vector4(sun_dir.x,sun_dir.y,sun_dir.z,twilight))
	_pair(sky,water,&"lunar_direction",moon_dir)
	_pair(sky,water,&"light_visibility",direct+.98*moon_energy)
	_pair(sky,water,&"moving_day",true)
	_pair(sky,water,&"day_interpolation",Vector4(blend,sky.SOURCE_AZIMUTH[1]-az,
		sky.SKY_ENERGY[1]/sky.SKY_ENERGY[src],maxf(.025,e)-sky.HEIGHT[1]))
	_pair(sky,water,&"evening",evening)
	_pair(sky,water,&"night",night)
	_pair(sky,water,&"to_sun",sky.direction)
	_pair(sky,water,&"sun_color",key_color)
	_pair(sky,water,&"haze",lerpf(sky.SEA_HAZE[primary],sky.SEA_HAZE[1],day_mix))
	_pair(sky,water,&"storm",cloud)

func apply(sky,water:ShaderMaterial,mode:int,nav,flash:float,azimuth:float)->void:
	var c=nav.climate
	var t:float=nav.time
	var covered:float=nav.storm
	var mist:float=c.fog
	if not running and (current_mode!=mode or _was_running):
		set_fixed(mode)
	var changed:=_was_running!=running or current_mode!=_last_mode
	if changed:
		sky.time_id=-1
		sky.previous_weather=-1.
	# setup() reapplies the nearest preset as the weather changes. Restore
	# the interpolated sun on the same frame to avoid a flash around dusk.
	var old_weather:float=sky.previous_weather
	sky.setup(current_mode,covered,water)
	sky.storm_light(t,covered,flash,azimuth)
	var mat_changed:bool=_last_material!=sky.sky_material
	var update:bool=_last_time<0. or absf(t-_last_time)>.049 or mat_changed or changed or old_weather!=sky.previous_weather
	if update:
		water.set_shader_parameter("precipitation_rate",clampf(c.rain,0.,1.))
		if running:
			_solar(sky,water,covered)
		elif changed or mat_changed:
			_pair(sky,water,&"moving_day",false)
			_pair(sky,water,&"day_interpolation",Vector4.ZERO)
			_pair(sky,water,&"light_visibility",1.)
			sun_fraction=[.816,1.,.683,.0][mode]
		if c.front_axis.distance_to(_bearing)>.003 or changed or mat_changed:
			_bearing=c.front_axis
			_pair(sky,water,&"bank_direction",_bearing)
		var had_mist:=_last_fog>.001
		if absf(mist-_last_fog)>.001 or changed or mat_changed or (mist>.001 and running):
			_last_fog=mist
			var tint:=Vector3(.413,.494,.557).lerp(Vector3(.592,.521,.442),
				clampf(1.-sky.direction.y*3.,0.,1.)*(1.-covered)).lerp(Vector3(.024,.044,.079),night)
			_pair(sky,water,&"fog_color",tint)
			_pair(sky,water,&"sea_fog",mist)
			sky.env.fog_enabled=mist>.012
			sky.env.fog_light_color=Color(tint.x,tint.y,tint.z).linear_to_srgb()
			sky.env.fog_density=.00534*mist*mist
			sky.env.fog_sky_affect=0.
			sky.env.fog_sun_scatter=.063
			sky.env.fog_aerial_perspective=0.
		if mist>.001 or had_mist:
			if not running:
				var daylight:float=[2.847,3.106,2.394,.291][mode]
				sky.sun.light_energy=lerpf(.079 if mode==3 else .24,daylight,1.-smoothstep(.05,.97,covered))
			sky.sun.light_energy*=1.-.76*mist
		_last_time=t
		_last_material=sky.sky_material
		_last_mode=current_mode
		_was_running=running
	if running:
		sky.fill.light_energy=_bounce+maxf(0.,sky.last_flash)*2.73
