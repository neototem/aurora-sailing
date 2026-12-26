extends Node3D
## A passing flight, not camera ornaments. Positions stay in the local ocean
## frame. Only a new encounter chooses a starting position relative to Aurora.
## Kittiwake-like visual art, not a validated flight-mechanics simulation.
const GULL := preload("res://art/expanse_gull.glb")
const GULL_FAR := preload("res://art/expanse_gull_far.glb")
const FEATHER := preload("res://shaders/expanse_gull.gdshader")
const POOL := 3
const TICK := 1.0/30.0
const SEED := 711313
const BODY_CLEAR := 5.3
const SPAR_ARM := 15.0

class Bird:
	var pivot := Node3D.new()
	var near_mesh:MeshInstance3D
	var far_mesh:MeshInstance3D
	var active := false
	var point := Vector2.ZERO
	var ground := Vector2.ZERO
	var heading := 0.0
	var bearing := 0.0
	var bank := 0.0
	var pitch := 0.0
	var height := 0.0
	var climb := 0.0
	var age := 0.0
	var phase := 0.0
	var seed_phase := 0.0
	var altitude := 0.0
	var air_base := 0.0
	var turn_side := 1.0
	var foraging := false
	var lod := -1
	var flap := 0.0
	var arm := 0.0
	var hand := 0.0
	var sweep := 0.0
	var prev_point := Vector2.ZERO
	var prev_height := 0.0
	var prev_euler := Vector3.ZERO
	var prev_wings := Vector3.ZERO

	func remember()->void:
		prev_point=point;prev_height=height
		prev_euler=Vector3(pitch,-heading,bank)
		prev_wings=Vector3(arm,hand,sweep)

var birds:Array[Bird]=[]
var rng:=RandomNumberGenerator.new()
var last_time:=-1.0
var remainder:=0.0
var until_next:=0.0
var encounters:=0
var passed:=0

func mesh_child(n:Node)->MeshInstance3D:
	if n is MeshInstance3D:return n
	for child in n.get_children():
		var m:=mesh_child(child)
		if m!=null:return m
	return null

func _ready()->void:
	name="PelagicGulls"
	var plumage:=ShaderMaterial.new()
	plumage.shader=FEATHER
	rng.seed=SEED
	for i in POOL:
		var b:=Bird.new()
		add_child(b.pivot)
		for lod in 2:
			var asset:Node3D=(GULL if lod==0 else GULL_FAR).instantiate()
			b.pivot.add_child(asset)
			var mesh:=mesh_child(asset)
			mesh.material_override=plumage
			mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Wing motion is GPU-side. The flat bind-pose bounds cannot safely cull a downstroke.
			mesh.custom_aabb=AABB(Vector3(-.56,-.43,-.25),Vector3(1.12,.93,.50))
			mesh.visible=false
			if lod==0:b.near_mesh=mesh
			else:b.far_mesh=mesh
		b.pivot.visible=false
		birds.append(b)

func translate_domain(shift:Vector2)->void:
	for b in birds:
		if b.active:
			b.point-=shift
			b.prev_point-=shift
			b.pivot.position-=Vector3(shift.x,0.,shift.y)

func _start(nav,night:bool)->void:
	encounters+=1
	# Encounters last tens of seconds, separated by long stretches of empty sky.
	until_next=rng.randf_range(105.,208.)*(1.+.65*float(nav.storm)+.85*float(night))
	if (night and rng.randf()<.82) or (nav.storm>.78 and rng.randf()<.49):return
	var count:=2 if encounters==1 else rng.randi_range(1,3)
	var wind3:Vector3=nav.air_velocity()
	var wind:=Vector2(wind3.x,wind3.z)*.67
	var wd:=wind.normalized()
	if wd.length_squared()<.5:wd=Vector2.UP
	var side:=1.0 if encounters==1 or rng.randf()>.5 else -1.0
	var across:=wd.orthogonal()*side
	var side_ship:Vector2=nav.side
	var intercept:Vector2=nav.pos+nav.fwd*float(nav.speed)*11.5+side_ship*(15. if encounters==1 else rng.randf_range(-62.,62.))
	var heading:=atan2(across.x,-across.y)+rng.randf_range(-.13,.13)
	for i in count:
		var b:=birds[i]
		b.active=true;b.lod=-1;b.arm=.093;b.hand=-.108;b.sweep=.012
		b.age=0.;b.bank=0.;b.climb=0.;b.pitch=0.
		b.air_base=rng.randf_range(10.9,13.5)
		b.seed_phase=rng.randf_range(0.,TAU)
		b.phase=b.seed_phase
		b.heading=heading+rng.randf_range(-.07,.07);b.bearing=b.heading
		b.foraging=(i==0 and encounters%3==1) or rng.randf()<.28
		b.turn_side=side
		b.altitude=rng.randf_range(6.7,15.5)+2.2*i+3.*float(nav.storm)
		b.height=b.altitude
		var air:=Vector2(sin(b.heading),-cos(b.heading))
		b.ground=air*b.air_base+wind
		b.point=intercept-b.ground*(11.5+.7*i)+across*(3.4*i)+wd*(2.9*i)
		b.remember()
		passed+=1

func _advance(b:Bird,dt:float,nav,water,camera:Camera3D)->void:
	b.remember()
	b.age+=dt
	var p:=b.seed_phase
	var wind3:Vector3=nav.air_velocity()
	var wind:=Vector2(wind3.x,wind3.z)*.67
	var heading_target:=b.bearing+.077*sin(b.age*.43+p)+.19*sin(b.age*.115+p)
	# Some birds make a broad foraging turn AFTER crossing; others commute on.
	# The air mass advects the entire flight path instead of locking it to the boat.
	if b.foraging:
		var t:=clampf(b.age-13.-1.3*sin(p),0.,19.)
		heading_target+=b.turn_side*(.257*t-.35*sin(t*.257))
	var delta:=angle_difference(b.heading,heading_target)
	var angular:=clampf(delta*1.9,-.49,.49)
	b.heading=wrapf(b.heading+angular*dt,-PI,PI)
	var dir:=Vector2(sin(b.heading),-cos(b.heading))
	# Birds increase airspeed into a headwind; the distinct ground velocity
	# governs the trajectory, while the bird's long axis follows the air.
	var headwind:=-dir.dot(wind)
	var airspeed:=clampf(b.air_base+.20*headwind,8.4,16.4)
	b.ground=dir*airspeed+wind
	b.bank=lerpf(b.bank,clampf(-atan2(airspeed*angular,9.81),-.59,.59),1.-exp(-2.6*dt))
	b.point+=b.ground*dt
	# Reserve a padded capsule containing the masts, sails and both spars.
	# A short look-ahead creates a gradual side-step before the hard safety floor.
	if b.height<27.:
		var rel:Vector2=b.point-nav.pos
		var arm:=clampf(rel.dot(nav.fwd),-SPAR_ARM,SPAR_ARM)
		var clear:Vector2=rel-nav.fwd*arm
		var predict:Vector2=rel+(b.ground-nav.fwd*float(nav.speed))*.92
		var future:Vector2=predict-nav.fwd*clampf(predict.dot(nav.fwd),-SPAR_ARM,SPAR_ARM)
		if future.length_squared()<12.*12. and rel.length_squared()<38.*38.:
			var avoid:Vector2=clear.normalized() if clear.length_squared()>.001 else nav.side
			b.point+=avoid*(1.-smoothstep(BODY_CLEAR,12.,future.length()))*6.4*dt
		rel=b.point-nav.pos
		clear=rel-nav.fwd*clampf(rel.dot(nav.fwd),-SPAR_ARM,SPAR_ARM)
		if clear.length_squared()<BODY_CLEAR*BODY_CLEAR:
			var out:Vector2=clear.normalized() if clear.length_squared()>.001 else nav.side
			b.point+=out*(BODY_CLEAR-clear.length())
	var cp:=Vector2(camera.position.x,camera.position.z)
	var close:=cp.distance_squared_to(b.point)<90.*90.
	var sea_floor:=2.8+float(nav.sea)
	if close:sea_floor=float(water.surface(b.point.x,b.point.y))+2.9
	var aim_y:=maxf(sea_floor+.7,b.altitude+2.5*sin(.18*b.age+p)+1.35*sin(.45*b.age+p*.62))
	b.climb=lerpf(b.climb,clampf((aim_y-b.height)*1.15,-2.7,2.7),1.-exp(-1.63*dt))
	b.height=maxf(sea_floor,b.height+b.climb*dt)
	b.pitch=lerpf(b.pitch,clampf(atan2(b.climb,airspeed),-.18,.20),1.-exp(-3.*dt))
	# Bouts ease continuously into glides. The hand lags and folds on recovery.
	var duty:=(.24+.10*sin(p)+.18*clampf(headwind/10.,0.,1.)+.09*maxf(b.climb,0.)/2.7)
	var bout:=cos(.86*b.age+p)+.18*cos(1.72*b.age+p*.38)
	b.flap=smoothstep(1.-2.*duty-.17,1.-2.*duty+.17,bout)
	b.phase=fmod(b.phase+TAU*(3.5+.36*sin(p)+.14*clampf(headwind/10.,0.,1.))*dt,TAU)
	b.arm=lerpf(.093+.019*sin(.67*b.age+p),.095+.615*sin(b.phase),b.flap)
	b.hand=lerpf(-.108+.014*sin(.83*b.age+p),-.16+.29*sin(b.phase-1.13),b.flap)
	b.sweep=lerpf(.012,.038+.19*(.5+.5*cos(b.phase)),b.flap)
	if b.age>57. or (b.age>20. and cp.distance_squared_to(b.point)>245.*245.):
		b.active=false;b.pivot.visible=false;b.lod=-1

func _draw(b:Bird,camera:Camera3D,quality:int)->void:
	if not b.active:return
	# Interpolate between solved states (one bounded simulation tick of latency),
	# rather than extrapolating into a mast or stepping a wing at 30 Hz.
	var f:=clampf(remainder/TICK,0.,1.)
	var p:=b.prev_point.lerp(b.point,f)
	var pos:=Vector3(p.x,lerpf(b.prev_height,b.height,f),p.y)
	var joints:=b.prev_wings.lerp(Vector3(b.arm,b.hand,b.sweep),f)
	var dist:=pos.distance_to(camera.position)
	var far_range:=174. if quality>0 else 125.
	var detailed:=39. if quality>0 else 24.
	# Six-metre hysteresis avoids flicker at the geometry transition.
	var tier:=0 if dist<(detailed+3. if b.lod==0 else detailed-3.) else 1
	if dist>far_range:tier=-1
	b.lod=tier
	b.pivot.position=pos
	b.pivot.rotation=Vector3(lerpf(b.prev_euler.x,b.pitch,f),lerp_angle(b.prev_euler.y,-b.heading,f),lerpf(b.prev_euler.z,b.bank,f))
	b.pivot.visible=tier>=0
	if tier<0:return
	b.near_mesh.visible=tier==0;b.far_mesh.visible=tier==1
	var strength:=smoothstep(0.,1.4,b.age)*(1.-smoothstep(far_range-22.,far_range,dist))*(1.-smoothstep(53.,57.,b.age))
	b.pivot.scale=Vector3.ONE*maxf(.005,strength)
	var mesh:=b.near_mesh if tier==0 else b.far_mesh
	mesh.set_instance_shader_parameter("arm_angle",joints.x)
	mesh.set_instance_shader_parameter("hand_angle",joints.y)
	mesh.set_instance_shader_parameter("sweep_angle",joints.z)

func step(nav,water,camera:Camera3D,quality:int,night:bool)->void:
	var now:float=nav.time
	if last_time<0. or now<last_time:
		rng.seed=SEED;encounters=0;passed=0;until_next=0.;remainder=0.
		for b in birds:
			b.active=false;b.pivot.visible=false;b.lod=-1
		_start(nav,night)
		last_time=now
	remainder+=clampf(now-last_time,0.,.25)
	last_time=now
	while remainder>=TICK-.00000001:
		remainder-=TICK
		until_next-=TICK
		if until_next<=0.:_start(nav,night)
		for b in birds:
			if b.active:_advance(b,TICK,nav,water,camera)
	for b in birds:_draw(b,camera,quality)

