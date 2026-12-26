extends Node3D
## A passing group of short-beaked common dolphins. The schooner can draw
## their interest briefly; it does not own their positions or carry them as
## children. Crossings are measured relative to the local free surface, at
## the simulation rate, regardless of camera distance and draw frequency.
signal surface_event(point:Vector3,speed:Vector3,scale_m:float,kind:String)
const DOLPHIN := preload("res://art/expanse_wildlife_dolphin.glb")
const SKIN := preload("res://shaders/expanse_wildlife_skin.gdshader")
const TICK := 1.0/30.0
const SPACING := [0.0, 2.9, -3.2]
const AHEAD := [0.0, -4.4, 2.1]
const LENGTH := [1.0, .91, .96]
const HIDDEN_DEPTH := -1.65
const BACK_DEPTH := -.144
var bodies:Array[Node3D]=[]
var skins:Array[ShaderMaterial]=[]
var loc:Array[Vector2]=[]
var velocity:Array[Vector2]=[]
var relative_y:Array[float]=[]
var rise_rate:Array[float]=[]
var ages:Array[float]=[]
var splash: Array[Dictionary]=[]
var age:float=-1.0
var clock:=0.0
var last_t:float=-1.0
var next_time:=32.0
var next_m:=145.0
var serial:=0
var closed:=false
var exit_axis:=Vector2.UP
var side_sign:=1.0
var base_phase:=0.0
var last_pos:=Vector2.ZERO
var last_forward:=Vector2.UP
var last_metres:=0.0
var last_speed:=0.0
var last_storm:=0.0

func _ready()->void:
	name="PassingDolphins"
	for i in 3:
		var body:Node3D=DOLPHIN.instantiate()
		var mesh:MeshInstance3D=body.find_children("*","MeshInstance3D",true,false)[0]
		var mat:=ShaderMaterial.new()
		mat.shader=SKIN
		mesh.material_override=mat
		mesh.layers=4 # The refraction pass adds layer 8 when it is present.
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.extra_cull_margin=.5
		body.name="Delphinus%d"%(i+1)
		add_child(body)
		body.visible=false
		bodies.append(body); skins.append(mat)
		loc.append(Vector2.ZERO); velocity.append(Vector2.ZERO)
		relative_y.append(-2.); rise_rate.append(0.); ages.append(0.)
# A stable, repeatable sequence, independent of the engine/global RNG.
static func unit(n:int)->float:
	var a:int=posmod(n,2147483647)
	a=(a*48271+83173)%2147483647
	a=(a*48271+83173)%2147483647
	return float(a)/2147483647.

func translate_domain(shift:Vector2)->void:
	last_pos-=shift
	for i in loc.size():
		loc[i]-=shift
		bodies[i].position-=Vector3(shift.x,0.,shift.y)
	for fx in splash:
		fx["p"]=Vector2(fx.p)-shift

func _open(p:Vector2,heading:Vector2,speed:float)->void:
	serial+=1; age=0.; closed=false
	side_sign=1. if (serial%2)==1 else -1.
	base_phase=unit(serial*715)*TAU
	var side:=Vector2(-heading.y,heading.x)*side_sign
	# Spawn only at depth. The group arrives on a crossing course; no
	# visible animal teleports to the bow when the player changes course.
	exit_axis=(heading*.81+side*.64).normalized()
	for i in 3:
		loc[i]=p+heading*(22.+AHEAD[i])+side*(24.+SPACING[i])
		velocity[i]=(heading*.78-side*.60).normalized()*clampf(speed+1.,3.8,8.2)
		ages[i]=0.; relative_y[i]=HIDDEN_DEPTH; rise_rate[i]=0.

func _finish(t:float,metres:float)->void:
	age=-1.; closed=false
	next_time=t+180.+unit(317*serial)*170.
	next_m=metres+650.+unit(777*serial)*700.
	for body in bodies:body.visible=false
	splash.clear()

static func arc(t:float,phase:float,index:int)->Vector2:
	# C1 pulse: finite entry/dive rate and zero slope at full depth and
	# at the apex. A quieter breath alternates with a travelling breach.
	var period:float=[5.45,6.17,5.83][index]
	var cycle:=floori((t+phase)/period)
	var x:=fposmod(t+phase,period)
	var width:=1.76 if cycle%3!=1 else 2.10
	if x>=width:return Vector2(HIDDEN_DEPTH,0.)
	var u:=PI*x/width
	var amplitude:=2.00 if cycle%3!=1 else 2.50
	return Vector2(HIDDEN_DEPTH+amplitude*pow(sin(u),2.),amplitude*PI/width*sin(2.*u))

func _tick(dt:float,p:Vector2,heading:Vector2,speed:float,storm:float,metres:float)->void:
	if age<0.:
		if clock>=next_time and metres>=next_m and speed>=2.0 and storm<.82:
			_open(p,heading,speed)
		return
	age+=dt
	if age>31.:
		_finish(clock,metres); return
	if age>18.5 or speed<1.4 or storm>.89:closed=true
	var side:=Vector2(-heading.y,heading.x)*side_sign
	for i in 3:
		var rel:=loc[i]-p
		var desired:Vector2
		# Bow pressure is just outside the shoulder. Even on a hard change
		# of heading the animal accelerates/turns, never translates with it.
		if not closed:
			var target:Vector2=p+heading*(13.8+AHEAD[i]+.9*sin(age*.51+i))+side*(7.9+SPACING[i])
			var correction:Vector2=(target-loc[i])*.49
			desired=heading*speed+correction.limit_length(6.4)
		else:desired=exit_axis*(6.3+.55*i)
		# A turning hull can sweep across the original intercept. Reject
		# its waterplane ahead of time and dive when the clearance is tight.
		var front:=rel.dot(heading)
		var beam:=rel.dot(side)
		var near_stem:=1.-smoothstep(10.,17.,absf(front))
		if absf(beam)<5.7 and near_stem>.01:
			desired+=side*(1. if beam>=0. else -1.)*(5.7-absf(beam))*1.8*near_stem
		velocity[i]=velocity[i].move_toward(desired.limit_length(9.4),3.7*dt)
		loc[i]+=velocity[i]*dt
		ages[i]+=dt
		var phase:=base_phase*.45+float(i)*.92
		var stroke:=arc(ages[i],phase,i)
		var envelope:=smoothstep(.7,2.4,age)*(1.-smoothstep(26.,29.4,age))
		var clearance:=1.-(1.-smoothstep(3.8,5.9,absf(beam)))*near_stem
		var y:=lerpf(HIDDEN_DEPTH,stroke.x,envelope*clearance)
		# Interpolate the dorsal waterline crossing, never a window of
		# consecutive poses. A dive close to the hull can skip a breath.
		var old:=relative_y[i]
		rise_rate[i]=(y-old)/dt
		var cut:=BACK_DEPTH*float(LENGTH[i])
		if (old<cut)!=(y<cut):
			var f:=(cut-old)/(y-old)
			var horizontal:=velocity[i]
			var hit:=loc[i]-horizontal*(dt*(1.-f))
			var strength:=clampf(absf(rise_rate[i])*.28+.51,.53,1.44)
			splash.append({"p":hit,"speed":Vector3(horizontal.x,rise_rate[i],horizontal.y),
					"size":strength*(.62 if y>old else 1.)*float(LENGTH[i])})
		relative_y[i]=y

func _height(water,p:Vector2,nav)->float:
	return water.skin_height(p,Vector3.ZERO,clampf(float(nav.speed)*.195,0.,1.55),nav.pos,nav.fwd)

func _show(nav,water,cam:Camera3D,q:int)->void:
	if age<0.:return
	var eye:=Vector2(cam.global_position.x,cam.global_position.z)
	for i in 3:
		var remainder:=clampf(float(nav.time)-clock,0.,TICK)
		var p:=loc[i]+velocity[i]*remainder
		var y:=relative_y[i]+rise_rate[i]*remainder
		var can_draw:bool=(q>0 or y>-.97) and eye.distance_squared_to(p)<[8100.,14400.,22500.][q]
		var b:=bodies[i]
		b.visible=can_draw
		if not can_draw:continue
		var surface:=_height(water,p,nav)
		var axis:=velocity[i].normalized()
		var slope:=clampf(rise_rate[i]/maxf(velocity[i].length(),3.4),-.82,.82)
		var forward:=Vector3(axis.x,slope,axis.y).normalized()
		var base:=Basis.looking_at(forward,Vector3.UP)
		b.transform=Transform3D(base.scaled_local(Vector3.ONE*float(LENGTH[i])),Vector3(p.x,surface+y,p.y))
		skins[i].set_shader_parameter("stroke",(ages[i]+remainder)*(7.4+.15*i)+base_phase+i)
		skins[i].set_shader_parameter("drive",1.-.70*smoothstep(-.28,.65,y))

func _emit(water,nav)->void:
	for fx in splash:
		var p:Vector2=fx.p
		var hit:=Vector3(p.x,_height(water,p,nav),p.y)
		surface_event.emit(hit,fx.speed,fx.size,"dolphin")
	splash.clear()

func silhouettes()->Array[Vector4]:
	var result:Array[Vector4]=[]
	if age>=0.:
		for i in bodies.size():
			if not bodies[i].visible:continue
			var pos:=bodies[i].position
			result.append(Vector4(pos.x,pos.y,pos.z,2.28*float(LENGTH[i])))
	return result

func step(nav,water,cam:Camera3D,quality:int)->void:
	var now:=float(nav.time)
	var p:Vector2=nav.pos
	var axis:Vector2=nav.fwd
	var metres:=float(nav.miles)*1852.
	if last_t<0. or now<last_t:
		age=-1.; clock=now; next_time=now+32.; next_m=metres+145.; serial=0
		splash.clear()
		for b in bodies:b.visible=false
		last_t=now;last_pos=p;last_forward=axis;last_speed=nav.speed;last_storm=nav.storm;last_metres=metres
	if now-clock>2.0:
		# An explicit debug/time seek is not 10,000 missed simulation ticks.
		clock=now; _finish(now,metres)
	while clock+TICK<=now+.000001:
		clock+=TICK
		var f:=clampf((clock-last_t)/maxf(.000001,now-last_t),0.,1.)
		_tick(TICK,last_pos.lerp(p,f),last_forward.slerp(axis,f),lerpf(last_speed,nav.speed,f),lerpf(last_storm,nav.storm,f),lerpf(last_metres,metres,f))
	last_t=now;last_pos=p;last_forward=axis;last_speed=nav.speed;last_storm=nav.storm;last_metres=metres
	var q:=clampi(quality,0,2)
	_show(nav,water,cam,q)
	if not splash.is_empty():_emit(water,nav)
