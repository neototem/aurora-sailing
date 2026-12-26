extends Node3D
## Encounters follow simulation time and sea state. No camera command ever
## moves an animal, advances its timeline, or spawns a second pod for a shot.
const NAMES:=["Афаліни","Горбач","Мандрівний альбатрос","Дельфіни-білобочки","Трипалі мартини","Косяк скумбрії"]
const POD:=0
const WHALE:=1
const ALBATROSS:=2
const COMMON:=3
const GULL:=4
const SHOAL:=5
const FIRST:=[6.3,48.8,.11]
const PERIOD:=[147.,188.,122.]
const LENGTH:=[34.,23.,34.]
var pod:=preload("res://code/fauna/dolphins.gd").new()
var whale:=preload("res://code/fauna/whale.gd").new()
var bird:=preload("res://code/fauna/birds.gd").new()
var optics:=preload("res://code/passage/subsurface.gd").new()
var surface:=preload("res://code/passage/surface.gd").new()
var enabled:=false
var subjects:Array=[]
var seen:Array[Dictionary]=[]
var visits:=[0,0,0]
var opportunities:=FIRST.duplicate()
var until:=[-1.,-1.,-1.]
var active:=[false,false,false]
var elapsed:=0.
var _last_seen:=[-100.,-100.,-100.,-100.,-100.,-100.]
var _water
var _common
var _gulls
var _school
var _clock
var _focus:=Vector3.INF
var _eye:=Vector3.INF
var _direction:=Vector2.UP
var _last_pos:=Vector3.INF
var _rng:=RandomNumberGenerator.new()
var _yaw:=0.
var _tilt:=0.
var _drag:=false
var _zoom:=1.
var _dolly:=1.
var _elev:=0.
var _spin:=0.
var _id:=-1
var _hold:=0.
var watching:=false
var alert:=""
var alert_until:=-1.
var bearing:=0.
var range_m:=0.

func setup(water,common,gulls,school,clock,bus:StringName)->void:
	_water=water
	_common=common
	_gulls=gulls
	_school=school
	_clock=clock
	_rng.seed=1901072
	subjects=[pod,whale,bird]
	add_child(surface)
	surface.water=water
	surface.setup(water.mat,bus)
	for body in subjects:
		add_child(body)
		body.setup(water)
		body.surface_event.connect(surface.cue)
	whale.launch.connect(surface.cue)
	add_child(optics)
	optics.setup(water,[pod,whale,common])
	_common.surface_event.connect(_common_crossing)

func _common_crossing(point:Vector3,velocity:Vector3,size_m:float,kind:String)->void:
	if enabled and is_inside_tree():surface.cue(point,velocity,size_m,kind)

func _schedule(dt:float,nav,night:float)->void:
	elapsed+=dt
	for i in 3:
		if active[i]:
			if elapsed>=until[i] or (i==POD and nav.storm>.92):
				active[i]=false
				subjects[i].set_encounter(false,0)
				opportunities[i]=elapsed+PERIOD[i]*_rng.randf_range(.61,1.18)
			continue
		if elapsed<opportunities[i]:continue
		if i==POD and (_common.age>=0. or active[WHALE] or nav.storm>.65 or nav.speed<1.3):continue
		if i==WHALE and (active[POD] or _common.age>=0. or nav.storm>.7 or nav.climate.fog>.74):continue
		if i==ALBATROSS and (night>.65 or nav.storm>.92):continue
		if night>.89 and i!=POD:continue
		var s:int=[471,5,57][i] if visits[i]==0 else _rng.randi_range(10,90000)
		visits[i]+=1
		if i==WHALE and visits[i]==2:s=1
		active[i]=true
		until[i]=elapsed+LENGTH[i]
		subjects[i].set_encounter(true,s)
	# Leave time to swim away before the other species crosses the bow.
	if active[POD] or active[WHALE] or elapsed<70.:
		_common.next_time=maxf(_common.next_time,nav.time+9.)

func translate_domain(shift:Vector2)->void:
	for part in subjects:part.translate_domain(shift)
	optics.translate_domain(shift)
	surface.translate_domain(shift)
	var jump:=Vector3(shift.x,0.,shift.y)
	if _last_pos.is_finite():_last_pos-=jump
	if _eye.is_finite():_eye-=jump
	if _focus.is_finite():_focus-=jump

func target(id:int)->Vector3:
	if id<0:return Vector3.INF
	if id<3:
		var point:Vector3=subjects[id].target()
		if point.y< -7.5:return Vector3.INF
		return point
	if id==COMMON and _common.age>1. and _common.age<28.:
		return _common.bodies[0].position
	if id==GULL:
		for b in _gulls.birds:
			if b.active and b.pivot.visible and b.pivot.scale.x>.32:return b.pivot.global_position
	if id==SHOAL and _school.visibility>.18:
		return Vector3(_school.center.x,-_school.depth,_school.center.y)
	return Vector3.INF

func _report(id:int,nav)->void:
	var pos:=target(id)
	if not pos.is_finite():return
	var line:=Vector2(pos.x,pos.z)-Vector2(nav.pos)
	var distance:=line.length()
	if distance>150. or (id==ALBATROSS and distance>61.) or (id==WHALE and pos.y< -3.1):return
	if elapsed-_last_seen[id]>18.:
		if seen.size()>=48:seen.pop_front()
		var where:=rad_to_deg(fposmod(atan2(line.x,-line.y),TAU))
		seen.append({"id":id,"name":NAMES[id],"time":_clock.clock_text(),"bearing":roundi(where)%360,
			"range":roundi(distance),"x":float(nav.log_distance.x)+pos.x,"z":float(nav.log_distance.y)+pos.z})
		if id<=COMMON:
			alert=NAMES[id]
			alert_until=elapsed+5.7
	_last_seen[id]=elapsed

func toggle()->void:
	if watching:
		stop()
		return
	watching=true
	_choose()
	if _id<0:watching=false

func stop()->void:
	watching=false
	_id=-1
	_drag=false
	_hold=0.

func _choose(cycle:=false)->void:
	var pick:=-1
	if not cycle:
		for i in [WHALE,POD,COMMON,ALBATROSS,GULL,SHOAL]:
			if target(i).is_finite():
				pick=i
				break
	else:
		for offset in NAMES.size():
			var i:=posmod(_id+offset+1,NAMES.size())
			if target(i).is_finite():
				pick=i
				break
	if pick<0:
		stop()
		return
	_id=pick
	_focus=Vector3.INF
	_eye=Vector3.INF
	_last_pos=Vector3.INF
	_tilt=0.
	_yaw=0.
	_spin=0.
	_elev=0.
	_dolly=1.
	_zoom=1.
	_hold=0.

func next()->void:
	if not watching:toggle()
	else:_choose(true)

func subject_name()->String:
	return NAMES[_id] if _id>=0 else ""

func pad_look(dt:float,stick:Vector2,lens:float)->void:
	if not watching:return
	_yaw=wrapf(_yaw-stick.x*dt*1.89*minf(1.,_zoom),-PI,PI)
	_tilt=clampf(_tilt+stick.y*dt*1.22*minf(1.,_zoom),-.34,1.17)
	_zoom=clampf(_zoom*exp(.85*lens*dt),.47,1.85)

func mouse(e:InputEvent)->void:
	if not watching:return
	if e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:_drag=e.pressed
		if e.pressed and e.button_index==MOUSE_BUTTON_WHEEL_UP:_zoom=clampf(_zoom*.895,.47,1.85)
		if e.pressed and e.button_index==MOUSE_BUTTON_WHEEL_DOWN:_zoom=clampf(_zoom/.895,.47,1.85)
	elif e is InputEventMagnifyGesture:
		_zoom=clampf(_zoom/maxf(.1,e.factor),.47,1.85)
	elif e is InputEventMouseMotion and _drag:
		_yaw=wrapf(_yaw-.0041*e.relative.x,-PI,PI)
		_tilt=clampf(_tilt+.00324*e.relative.y,-.34,1.17)

func _observe(dt:float,nav,cam:Camera3D)->void:
	var pos:=target(_id)
	if not pos.is_finite():
		_hold+=dt
		if _hold>.61 or not _focus.is_finite():
			stop()
			return
		pos=_last_pos
	else:_hold=0.
	var first:=not _focus.is_finite()
	var flying:=_id==ALBATROSS or _id==GULL
	var fish:=_id==SHOAL
	var big:=_id==WHALE
	var point:=Vector2(pos.x,pos.z)
	var line:=point-Vector2(nav.pos)
	bearing=fposmod(atan2(line.x,-line.y),TAU)
	range_m=line.length()
	var h:float=_water.surface(point.x,point.y) if not flying else pos.y
	if first:
		_direction=nav.fwd
		if big:_direction=Vector2(nav.side)*(-1. if line.dot(nav.side)>0. else 1.)
		if flying:
			var axis:Vector3=-bird._model.global_basis.z if _id==ALBATROSS else Vector3(nav.fwd.x,0.,nav.fwd.y)
			_direction=Vector2(axis.x,axis.z).normalized()
	elif dt>.0:
		var dp:=point-Vector2(_last_pos.x,_last_pos.z)
		# Blows and flukes move around on the body, independently of
		# its course. Keep that movement out of the camera azimuth.
		if big:dp=whale._heading*dt*3.
		if dp.length()>dt*.81 and dp.length()<dt*52.:
			var axis:=dp.normalized()
			_direction=_direction.rotated(_direction.angle_to(axis)*(1.-exp(-dt*(1.24 if big else 3.25))))
	_last_pos=pos
	var a:=1. if first else 1.-exp(-dt*9.82)
	_spin=lerp_angle(_spin,_yaw,a)
	_elev=lerpf(_elev,_tilt,a)
	_dolly=lerpf(_dolly,_zoom,a)
	var lead:=Vector3(_direction.x,0.,_direction.y)
	# Maintain room for a jump above the waterline and room ahead of
	# a moving bird. Never follow a diving animal below the surface.
	var look:=pos
	var arm:float=[8.4,23.5,8.2,8.6,5.7,9.9][_id]
	var angle:float=[1.18,1.26,-1.02,1.03,-.84,1.34][_id]
	var elev:float=[.312,.226,.138,.31,.21,1.13][_id]
	if big:
		look.y=maxf(h+.87,h*.6+pos.y*.4+.81)
		look-=lead*1.04
	elif not flying and not fish:
		look.y=lerpf(h+.16,maxf(h-1.,pos.y),.39)
	elif flying:look+=lead*.71
	var gain:=1. if first else 1.-exp(-dt*(9.75 if flying else 6.9))
	var followed:=look
	if not first:
		_focus+=Vector3(look.x-_focus.x,0.,look.z-_focus.z)*gain
		_focus.y=lerpf(_focus.y,look.y,1.-exp(-dt*(4.18 if flying else 3.33)))
		followed=_focus
	else:_focus=look
	var around:=_direction.rotated(_spin+angle)
	var rise:=clampf(elev+_elev,-.24 if flying else .076,1.436)
	var loc:=followed+Vector3(around.x*cos(rise),sin(rise),around.y*cos(rise))*arm
	# Clamp to the navigable side of the bulwark when a swimmer crosses
	# near the stem. A following eye cannot pass through the schooner.
	var d:=Vector2(loc.x,loc.z)-Vector2(nav.pos)
	var u:float=d.dot(nav.fwd)
	var v:float=d.dot(nav.side)
	if absf(u)<14.3 and absf(v)<4.8:
		if absf(u)>10.7:
			d+=Vector2(nav.fwd)*(14.31*signf(u)-u)
		else:d+=Vector2(nav.side)*(4.81*(1. if v>=0. else -1.)-v)
		loc.x=nav.pos.x+d.x
		loc.z=nav.pos.y+d.y
	_eye=loc if first else _eye.lerp(loc,1.-exp(-dt*(12.8 if flying else 7.9)))
	_eye.y=maxf(_eye.y,_water.surface(_eye.x,_eye.z)+.96)
	if _eye.distance_squared_to(followed)<.12:return
	cam.near=.09
	cam.fov=clampf((34. if big else 35.)*_dolly,16.,65.)
	cam.look_at_from_position(_eye,followed,Vector3.UP)

func step(dt:float,nav,cam:Camera3D,night:float,quality:int)->void:
	if not enabled:return
	if dt>0.:_schedule(dt,nav,night)
	for body in subjects:body.step(dt,nav,cam,night,quality)
	if dt>0.:
		for i in NAMES.size():_report(i,nav)
	if watching:_observe(dt,nav,cam)
	var shapes:Array[Vector4]=pod.bodies()
	shapes.append_array(whale.bodies())
	if _common.age>=0.:shapes.append_array(_common.silhouettes())
	optics.step(nav.time,shapes,cam,night,quality)
	surface.step(dt,nav,cam,night,quality)
