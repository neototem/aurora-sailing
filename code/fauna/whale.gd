extends Node3D
## A single North Atlantic humpback. Distances are metres in the ship's
## rebased domain. All animation, mist and runoff use simulation seconds.

signal surface_event(where: Vector3, velocity: Vector3, size: float, kind: String)

signal launch(where: Vector3, velocity: Vector3, scale_m: float, effect: String)
var _departed_surface:=false

const MODEL = preload("res://art/fauna/whale.glb")
const HIDE = preload("res://shaders/fauna/whale.gdshader")
const MIST = preload("res://shaders/fauna/whale_blow.gdshader")
const RUNOFF = preload("res://shaders/fauna/whale_runoff.gdshader")
const LENGTH := 14.394
const NOSTRILS := Vector3(0.,1.295,-3.099)
const SWIM_RINGS := 16
const STREAMS := 30
const BEADS := 252
const DROPS := 152
const LAUNCH_SPEED := 8.87
const AIRTIME := 2. * LAUNCH_SPEED / 9.81
const START_DIVE := 12.6

var _ocean
var _animal: Node3D
var _hide := ShaderMaterial.new()
var _mist := ShaderMaterial.new()
var _runoff := ShaderMaterial.new()
var _plume: MultiMeshInstance3D
var _sheet: MultiMeshInstance3D

var _requested := false
var _queued := false
var _seed := 0
var _alive := false
var _retiring := false
var _elapsed := 0.
var _tempo := 1.
var _escape := 0.
var _escape_level := 0.
var _bank := 0.
var _phase := 0.
var _offset := 0.
var _side := 1.
var _pace := 3.
var _cruise := Vector2.ZERO
var _heading := Vector2.ZERO
var _pos := Vector2.ZERO
var _sea_level := 0.
var _gradient := 0.
var _spine := PackedVector3Array()
var _rotation := PackedVector4Array()
var _frames: Array[Quaternion] = []
var _trailing := PackedVector3Array()
var _last := PackedVector3Array()
var _velocity := PackedVector3Array()
var _edge := PackedVector3Array()
var _out_of_water := false
var _fluked := false
var _breach := false
var _impacted := false
var _breaths := 0
var _launch := 4.
var _exhale := Vector3.ZERO
var _mist_age := 10.
var _focus := Vector3.INF

func setup(water) -> void:
	_ocean = water
	if _animal != null:
		return
	_animal = MODEL.instantiate()
	add_child(_animal)
	var skin := _animal.get_child(0) as MeshInstance3D
	_hide.shader = HIDE
	skin.material_override = _hide
	skin.layers = 4
	skin.custom_aabb = AABB(Vector3(-6.,-6.,-8.),Vector3(12.,12.,17.))
	_animal.visible = false
	_frames.resize(SWIM_RINGS)
	_spine.resize(SWIM_RINGS)
	_rotation.resize(SWIM_RINGS)

	_mist.shader = MIST
	_runoff.shader = RUNOFF
	_plume = _spray(QuadMesh.new(), DROPS, _mist)
	var ribbon := PlaneMesh.new()
	ribbon.subdivide_depth = 11
	_sheet = _spray(ribbon, STREAMS+BEADS, _runoff)
	_trailing.resize(STREAMS)
	_velocity.resize(STREAMS)
	_last.resize(STREAMS)
	# Sample the exact scalloped outline baked in tools/whale/humpback.py.
	for i in STREAMS:
		var f := float(i)/(STREAMS-1)*2.-1.
		var t := absf(f)
		var z := 7.37+.051*sin(t*PI*1.5)-.222*exp(-pow(t/.047,2))-.142*sin(t*PI)
		z += .462*pow(t,4.)+.021*sin(91.*t)+.015*sin(61.*t+.33)+.007*sin(197.*t)
		z = maxf(z,6.119+.39*t+1.226*pow(t,1.92))
		_edge.append(Vector3(f*2.274,.19*t*t-.104*sin(PI*t)-.037,z))

func _spray(mesh: Mesh, count: int, material: ShaderMaterial) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 78527+count
	var instances := MultiMesh.new()
	instances.mesh = mesh
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_custom_data = true
	instances.instance_count = count
	for i in count:
		instances.set_instance_transform(i,Transform3D.IDENTITY)
		instances.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	var node := MultiMeshInstance3D.new()
	node.multimesh = instances
	node.material_override = material
	node.custom_aabb = AABB(Vector3(-36.,-12.,-36.),Vector3(72.,28.,72.))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.layers = 2
	node.visible = false
	add_child(node)
	return node

func set_encounter(active: bool, seed_value: int) -> void:
	if active == _requested:
		return
	_requested = active
	_queued = active
	if active:
		_seed = seed_value
	elif _alive:
		_retiring = true

func target() -> Vector3:
	return _focus if _alive else Vector3.INF

func bodies() -> Array[Vector4]:
	var result: Array[Vector4] = []
	if _alive:
		var p := _animal.global_position
		result.append(Vector4(p.x,p.y,p.z,LENGTH))
	return result

func translate_domain(shift: Vector2) -> void:
	if not _alive:
		return
	var jump := Vector3(shift.x,0.,shift.y)
	_pos -= shift
	_animal.global_position -= jump
	_focus -= jump
	_exhale -= jump
	_plume.global_position -= jump
	_sheet.global_position -= jump
	for i in STREAMS:
		_last[i] -= jump
		_trailing[i] -= jump
	_mist.set_shader_parameter("aperture",_exhale)
	_runoff.set_shader_parameter("trailing",_trailing)

func _arrive(nav) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	_breach = posmod(_seed,5) == 0
	_launch = rng.randf_range(3.86,4.36)
	_tempo = 1. if _breach else rng.randf_range(.947,1.037)
	_phase = rng.randf_range(0.,TAU)
	_offset = rng.randf_range(0.,TAU)
	_pace = rng.randf_range(2.86,3.47)
	_side = -1. if rng.randf() < .5 else 1.
	var lead := clampf(48.+float(nav.speed)*11.,57.,116.)
	var spread := rng.randf_range(32.,45.)-19.*smoothstep(5.,9.,float(nav.speed))
	_pos = nav.pos+nav.fwd*lead+nav.side*_side*spread
	_cruise = (nav.fwd*rng.randf_range(.16,.41)-nav.side*_side).normalized()
	_heading = _cruise
	_sea_level = _ocean.surface(_pos.x,_pos.y)
	_gradient = 0.
	_elapsed = 0.
	_escape = 0.
	_bank = 0.
	_mist_age = 10.
	_queued = false
	_retiring = false
	_out_of_water = false
	_fluked = false
	_impacted = false
	_departed_surface=false
	_breaths = 0
	_alive = true
	_animal.visible = true

func step(dt: float, nav, _cam: Camera3D, night: float, quality: int) -> void:
	if dt <= 0.:
		return
	if not _alive and _queued:
		_arrive(nav)
	if not _alive:
		return
	# Don't step over the short surfacing windows at low frame rates.
	var count := maxi(1,ceili(dt*24.))
	var delta := dt/count
	for i in count:
		_advance(delta,nav)
		if not _alive:
			_animal.visible = false
			_sheet.visible = false
			_plume.visible = false
			return
	_hide.set_shader_parameter("bone_p",_spine)
	_hide.set_shader_parameter("bone_q",_rotation)
	_hide.set_shader_parameter("sea_level",_sea_level)
	_hide.set_shader_parameter("swim_clock",_elapsed)
	_spray_frame(dt,nav,night,quality)

func _advance(dt: float, nav) -> void:
	_elapsed += dt
	_mist_age += dt
	var t := _elapsed*_tempo
	var flight := t-_launch
	var dive := maxf(0.,t-START_DIVE)
	var speed := _pace*(1.+.041*sin(_phase-.52))
	var airborne := _breach and _escape <= .0 and flight > -.9 and flight < AIRTIME+.29
	if _breach:
		var burst := smoothstep(-2.61,-.68,flight)*(1.-smoothstep(AIRTIME,AIRTIME+1.53,flight))
		speed = lerpf(speed,4.48,burst)
	speed *= cos(1.12*smoothstep(.25,5.45,dive))
	_bank = lerpf(_bank,_steer(dt,nav,speed,airborne),1.-exp(-2.69*dt))
	if _retiring and not airborne:
		if _escape <= .0:
			_escape_level = _animal.global_position.y-_sea_level
		_escape += dt
	speed *= 1.-.41*smoothstep(.1,1.26,_escape)
	_phase += dt*(1.31+.289*speed)
	_pos += _heading*speed*dt

	var ahead := _pos+_heading*3.1
	var neck: float = _ocean.surface(ahead.x,ahead.y)
	var level: float = _ocean.surface(_pos.x,_pos.y)
	# Follow the long swell with inertia. Keep the ballistic arc in
	# inertial space from take-off to splashdown.
	if not airborne:
		var swell := lerpf(_sea_level,.34*neck+.66*level,1.-exp(-4.2*dt))
		_sea_level = move_toward(_sea_level,swell,dt*2.28)
		_gradient = lerpf(_gradient,clampf((neck-level)/3.1,-.185,.185),1.-exp(-3.7*dt))
	var depth := -5.65-4.6*(1.-smoothstep(-.78,2.88,t))+4.83*smoothstep(-.37,4.32,t)-1.96*smoothstep(4.57,7.93,t)
	var pitch := .301*(1.-smoothstep(1.8,4.76,t))
	pitch -= .197*smoothstep(4.,6.,t)*(1.-smoothstep(6.,8.7,t))
	var roll := .087*sin(_phase*.394+_offset)+.14*_bank
	if _breach:
		var rise := maxf(-LAUNCH_SPEED/3.15,flight)
		if flight <= .0:
			depth = -.12+LAUNCH_SPEED*rise+1.575*rise*rise
		elif flight <= AIRTIME:
			depth = -.12+LAUNCH_SPEED*flight-4.905*flight*flight
		else:
			depth = -.12-4.2*(1.-exp(-(flight-AIRTIME)*2.1))
		pitch = .994*smoothstep(-2.8,-.287,flight)-1.29*smoothstep(.33,2.31,flight)
		pitch += .296*smoothstep(2.51,4.5,flight)
		roll += _side*1.4*smoothstep(-.5,1.79,flight)*(1.-smoothstep(2.46,4.654,flight))
	depth += (3.70 if _breach else 2.16)*smoothstep(7.92,11.83,t)
	pitch += .167*smoothstep(7.2,9.,t)*(1.-smoothstep(10.,12.,t))
	var buoyancy := 1.
	if _breach:
		buoyancy -= smoothstep(-1.43,-.75,flight)*(1.-smoothstep(AIRTIME-.02,AIRTIME+.67,flight))
	pitch += _gradient*.82*(1.-smoothstep(1.,2.9,dive))*buoyancy

	# Integrate a progressive downward acceleration so the animal arches
	# through the surface, then descends behind a nearly vertical tail.
	depth -= .125*dive+3.10*_integral(1.24,6.16,dive)
	pitch -= 1.12*smoothstep(.4,5.45,dive)
	pitch = lerpf(pitch,-.49,smoothstep(.0,2.14,_escape))
	if _escape > .0:
		var retreat := _escape_level-3.89*_integral(.0,1.57,_escape)
		depth = lerpf(depth,retreat,smoothstep(.0,.86,_escape))
		roll = lerpf(roll,.088*sin(_phase),smoothstep(.0,1.34,_escape))
	_swim(_bank,depth,dive,flight,roll)
	var yaw := atan2(-_heading.x,-_heading.y)
	var basis_world := Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,pitch)*Basis(Vector3.BACK,roll)
	_animal.global_transform = Transform3D(basis_world, Vector3(_pos.x,_sea_level+depth,_pos.y))
	var head := _point(NOSTRILS)
	var tail := _point(Vector3(0.,-.027,7.175))
	_focus = _animal.global_position.lerp(head,.383).lerp(tail,smoothstep(.16,3.,dive))
	_surface(t,flight,head,tail,speed,level,nav)
	if (dive > 1. or _escape > .01) and depth < -21.:
		_alive = false

# Integral of smoothstep(a,b,x), including the constant tail past b.
static func _integral(a: float,b: float,x: float) -> float:
	var u := clampf((x-a)/(b-a),.0,1.)
	return (b-a)*u*u*u*(1.-.5*u)+maxf(0.,x-b)

func _steer(dt: float, nav, speed: float, airborne: bool) -> float:
	# Closest point of approach to the moving boat, not its current bow.
	var rel: Vector2 = _pos-nav.pos
	var vel: Vector2 = _heading*speed-nav.fwd*nav.speed
	var seconds := clampf(-rel.dot(vel)/maxf(.01,vel.length_squared()),0.,7.)
	var closest := rel+vel*seconds
	var separation := closest.length()
	if (seconds < 4.65 and separation < 23.) or rel.length_squared() < 29.*29.:
		_retiring = true
	if airborne:
		return 0.
	var away := closest.normalized()
	var avoid := 1.-smoothstep(24.,42.,separation)
	var desired := _cruise.rotated(.119*sin(_elapsed*.209+_offset))
	var bend := _heading.angle_to(desired.lerp(away,avoid))
	var step_angle := clampf(bend,-.26*dt,.26*dt)
	_heading = _heading.rotated(step_angle).normalized()
	return step_angle/(.26*dt)

func _swim(course: float,depth: float,dive: float,flight: float,roll: float) -> void:
	# Propulsion travels from the trunk to the caudal peduncle. Each
	# vertebra owns a unit segment so the centreline cannot stretch.
	var fluking := smoothstep(.35,2.62,dive)*(1.-smoothstep(5.34,7.83,dive))
	var flight_hold := 0.
	if _breach:
		flight_hold = smoothstep(-.68,.16,flight)*(1.-smoothstep(1.86,2.96,flight))
	var amplitude := lerpf(.183,.417,smoothstep(1.43,4.24,-depth))
	amplitude *= 1.-.81*maxf(fluking,flight_hold)
	var tuck := .144*fluking-.185*flight_hold
	var stroke := .122*sin(_phase*.562+_offset)-tuck
	var bank := clampf(.13*roll+.062*course,-.19,.19)
	_hide.set_shader_parameter("feather",Vector2(stroke+bank,stroke-bank+.033*sin(_phase)))
	var prev := Vector3.ZERO
	for i in SWIM_RINGS:
		var z := float(i-7)
		var mobile := smoothstep(-1.2,5.43,z)
		var fluke := smoothstep(5.26,7.,z)
		var bend := amplitude*mobile*sin(_phase-.493*z)
		bend -= amplitude*fluke*.67*sin(_phase-.493*z+.69)
		# The blades feather as they emerge, then cup into the downstroke.
		bend += fluking*(.144*mobile-.52*fluke)
		var turn := (.24*course+.038*sin(.67*_phase-z*.37))*mobile
		var q := Quaternion(Vector3.UP,turn)*Quaternion(Vector3.RIGHT,bend)
		_frames[i] = q
		_rotation[i] = Vector4(q.x,q.y,q.z,q.w)
		var tangent := q*Vector3.BACK
		if i > 0:
			_spine[i] = _spine[i-1]+(prev+tangent)*.5
		else:
			_spine[i] = Vector3.ZERO
		prev = tangent
	var center := _spine[7]
	for i in SWIM_RINGS:
		_spine[i] -= center

# Same cubic Hermite centreline and unit quaternion interpolation as the
# vertex shader. Blowholes and drip points stay attached at every pitch.
func _point(local: Vector3) -> Vector3:
	var k := clampi(floori(local.z)+7,0,14)
	var f := local.z+7.-k
	var q0 := _frames[k]
	var q1 := _frames[k+1]
	var frame := (q0*(1.-f)+q1*f).normalized()
	var p := _spine[k].lerp(_spine[k+1],f*f*(3.-2.*f))
	p += f*(1.-f)*((1.-f)*(q0*Vector3.BACK)-f*(q1*Vector3.BACK))
	return _animal.global_transform*(p+frame*Vector3(local.x,local.y,0.))

func _surface(t: float,flight: float,head: Vector3,tail: Vector3,speed: float,level: float,nav) -> void:
	var surge := Vector3(_heading.x,0.,_heading.y)
	var contact := _animal.global_position.y-level < .52 or flight > AIRTIME+.24
	if _breach and not _departed_surface and flight>=-.21 and _escape<=.0:
		_departed_surface=true
		var exit_point:=_animal.global_position
		exit_point.y=level
		launch.emit(exit_point,surge*speed+Vector3.UP*LAUNCH_SPEED,4.21,"rise")
	if _breach and not _impacted and flight > AIRTIME*.57 and contact:
		_impacted = true
		if _escape < .4:
			var splash := _animal.global_position
			splash.y = level
			surface_event.emit(splash,surge*speed-Vector3.UP*8.4,5.85,"whale")

	var first := not _breach and _breaths == 0 and t >= 2.99 and t < 5.34
	var second := _breaths < 2 and t >= 10.26 and t < 12.71
	if not _retiring and (first or second):
		if head.y > float(_ocean.surface(head.x,head.z))+.065:
			_breaths = 1 if first else 2
			_exhale = head
			_mist_age = .0
			_plume.global_position = head
			_mist.set_shader_parameter("aperture",head)
			_mist.set_shader_parameter("motion",surge*speed+Vector3.UP*.381)
			_mist.set_shader_parameter("surge",surge)
			_mist.set_shader_parameter("cross_axis",Vector3(-surge.z,0.,surge.x))
			_mist.set_shader_parameter("breeze",nav.air_velocity())
			_mist.set_shader_parameter("variation",_phase)
			_mist.set_shader_parameter("gain",1. if first else .89)
			surface_event.emit(head,surge*speed,1.16,"blow")
	if t > START_DIVE and not _fluked:
		var water: float = _ocean.surface(tail.x,tail.z)
		if tail.y > water+.88:
			_out_of_water = true
		elif _out_of_water and (t > START_DIVE+3.61 or _retiring) and tail.y < water+.015:
			_fluked = true
			tail.y = water
			surface_event.emit(tail,surge*speed-Vector3.UP*2.73,2.64,"whale")

func _spray_frame(dt: float,nav,night: float,quality: int) -> void:
	var color := Vector3(.99,1.14,1.27).lerp(Vector3(.032,.075,.138),night)
	color *= 1.-.4*float(nav.storm)
	_plume.visible = _mist_age < 3.47
	if _plume.visible:
		_plume.multimesh.visible_instance_count = DROPS if quality > 0 else 93
		_mist.set_shader_parameter("illumination",color)
		_mist.set_shader_parameter("age",_mist_age)
	var x := _elapsed*_tempo-START_DIVE
	var flow := smoothstep(1.3,2.45,x)*(1.-smoothstep(3.6,5.45,x))
	if flow <= .0 or _fluked:
		_sheet.visible = false
		return
	for i in STREAMS:
		var p := _point(_edge[i])
		var v := ((p-_last[i])/dt).limit_length(7.5)
		_velocity[i] = _velocity[i].lerp(v,1.-exp(-12.*dt)) if _sheet.visible else Vector3.ZERO
		_last[i] = p
		_trailing[i] = p
	_sheet.visible = true
	_sheet.multimesh.visible_instance_count = STREAMS+BEADS if quality > 0 else STREAMS+81
	_sheet.global_position = _animal.global_position
	_runoff.set_shader_parameter("trailing",_trailing)
	_runoff.set_shader_parameter("speed",_velocity)
	_runoff.set_shader_parameter("flow",flow)
	_runoff.set_shader_parameter("age",_elapsed)
	_runoff.set_shader_parameter("wind",nav.air_velocity())
	_runoff.set_shader_parameter("tint",color)
