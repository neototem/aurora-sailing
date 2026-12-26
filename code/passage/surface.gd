extends Node3D
## Pool impact sprites, moving bubble slicks and sound sources. Impact points
## are left at the crossing, never parented to the moving animal or the hull.
signal pressure_pulse(point:Vector2,radius:float,velocity:float)
const SPRAY=preload("res://shaders/passage/splash.gdshader")
const SHEET=preload("res://shaders/passage/sheet.gdshader")
const WATER=preload("res://art/audio/fauna/splash.wav")
const SLAM=preload("res://art/audio/fauna/breach.wav")
const BLOW=preload("res://art/audio/fauna/breath.wav")
const CALL=preload("res://art/audio/fauna/call.wav")
const POOL:=8
const LIMIT:=12
const CAP:=3680
var water
var pools:Array[MultiMeshInstance3D]=[]
var air:Vector3
var shade:Vector3
var tier:=2
var material:ShaderMaterial
var rings:Array[Vector4]=[]
var row:=PackedVector4Array()
# XZ travel at full momentum transfer, entrainment depth and void fraction.
var packets:Array[Vector4]=[]
var cells:=PackedVector4Array()
var voices:Array[AudioStreamPlayer3D]=[]
var sound_queue:Array[Dictionary]=[]
var _time:=0.
var _cursor:=0
var _uid:=0
var _last_wet:=-1.
var _last_rings:=-1
var _paused:=false
var _listener:Vector3

func setup(sea:ShaderMaterial,bus:StringName)->void:
	material=sea
	var quad:=QuadMesh.new()
	quad.size=Vector2(2.,2.)
	var rim:=PlaneMesh.new()
	rim.subdivide_width=111
	rim.subdivide_depth=13
	row.resize(LIMIT)
	cells.resize(LIMIT)
	var rand:=RandomNumberGenerator.new()
	rand.seed=817623
	for i in POOL:
		var plume:=MultiMeshInstance3D.new()
		var batch:=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.use_custom_data=true
		batch.mesh=quad
		batch.instance_count=CAP
		batch.custom_aabb=AABB(Vector3(-16,-5,-16),Vector3(32,23,32))
		for j in CAP:
			batch.set_instance_transform(j,Transform3D.IDENTITY)
			batch.set_instance_custom_data(j,Color(rand.randf(),rand.randf(),rand.randf(),rand.randf()))
		plume.multimesh=batch
		var mat:=ShaderMaterial.new()
		mat.shader=SPRAY
		mat.set_shader_parameter("foam",sea.get_shader_parameter("detail"))
		plume.material_override=mat
		plume.layers=2
		plume.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plume.visible=false
		pools.append(plume)
		add_child(plume)
		var lip:=MeshInstance3D.new()
		lip.name="Rim"
		lip.mesh=rim
		lip.layers=2
		lip.custom_aabb=batch.custom_aabb
		lip.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var lace:=ShaderMaterial.new()
		lace.shader=SHEET
		lace.set_shader_parameter("foam",sea.get_shader_parameter("detail"))
		lip.material_override=lace
		plume.add_child(lip)
		var voice:=AudioStreamPlayer3D.new()
		voice.bus=bus
		voice.max_db=-3.
		voice.max_distance=220.
		voice.attenuation_filter_cutoff_hz=7400.
		voice.attenuation_filter_db=-7.
		add_child(voice)
		voices.append(voice)

func mute(value:bool)->void:
	if _paused==value:return
	_paused=value
	for voice in voices:voice.stream_paused=value

func cue(point:Vector3,velocity:Vector3,size:float,kind:String)->void:
	_uid+=1
	var whale:=kind=="whale" or kind=="rise"
	var spout:=kind=="blow"
	var bird:=kind=="bird"
	var energy:=clampf(size*.48,.22,3.24)
	if not bird:
		if rings.size()>=LIMIT:
			rings.pop_front()
			packets.pop_front()
		if spout:energy=.42
		rings.append(Vector4(point.x,point.z,.001,energy))
		# An entering body drives air down and forward. An exit tears the
		# surface skin, leaving a smaller, shallower pocket behind it.
		var fraction:=.86 if velocity.y<0. else .39
		var surge:=Vector2(velocity.x,velocity.z).limit_length(9.)*fraction*.296
		var penetration:=clampf(absf(velocity.y)*.182*sqrt(size)*fraction,.12,2.85)
		packets.append(Vector4(surge.x,surge.y,penetration,.065 if spout else fraction))
	if not bird and not spout:
		var pulse:=clampf(size*(.16+.045*absf(velocity.y)),.14,1.9)
		pressure_pulse.emit(Vector2(point.x,point.z),clampf(size*.51,.39,3.2),pulse*(-.68 if velocity.y>.0 else 1.))
		var plume:=pools[_cursor]
		_cursor=(_cursor+1)%POOL
		plume.position=point
		plume.visible=true
		plume.set_meta("when",_time)
		plume.set_meta("life",2.65 if whale else 1.35)
		var lip:=plume.get_node("Rim") as MeshInstance3D
		lip.visible=tier>0
		lip.set_meta("life",.98*sqrt(size) if velocity.y<0. else .6*sqrt(size))
		lip.material_override.set_shader_parameter("heave",.0)
		for mat in [plume.material_override,lip.material_override]:
			mat.set_shader_parameter("source_speed",velocity)
			mat.set_shader_parameter("air",air)
			mat.set_shader_parameter("age",.014)
			mat.set_shader_parameter("sheen",shade)
			mat.set_shader_parameter("size_m",size)
			mat.set_shader_parameter("scatter_seed",_uid*.284)
		plume.multimesh.visible_instance_count=mini(CAP,roundi((758 if not whale else 3552)*[.22,.57,1.][tier]))
	if _paused or kind=="rise":return
	if kind=="dolphin":
		if _time-_last_wet<.22:return
		_last_wet=_time
	var large:=whale and size>3.
	var clip:AudioStream=BLOW if spout else CALL if bird else SLAM if large else WATER
	var level:float=-4.4 if large else -7.3 if spout else -14.2 if bird else -9.6 if whale else -11.2
	if kind=="dolphin" and velocity.y>.0:level-=5.
	var pitch:float=(.78 if whale and not large else 1.)+.103*sin(float(_uid)*12.39)
	var reach:=51. if large or spout else 25. if whale else 18. if bird else 11.
	var delay:=point.distance_to(_listener)/343.
	sound_queue.append({"p":point,"when":_time+delay,"clip":clip,"volume":level,"pitch":pitch,"reach":reach})

func _sounds()->void:
	for i in range(sound_queue.size()-1,-1,-1):
		var cue_data:=sound_queue[i]
		if cue_data.when>_time:continue
		sound_queue.remove_at(i)
		if _paused:continue
		for voice in voices:
			if voice.playing:continue
			voice.position=cue_data.p
			voice.stream=cue_data.clip
			voice.unit_size=cue_data.reach
			voice.volume_db=cue_data.volume
			voice.pitch_scale=cue_data.pitch
			voice.play()
			break

func translate_domain(shift:Vector2)->void:
	var jump:=Vector3(shift.x,.0,shift.y)
	for i in rings.size():
		rings[i]-=Vector4(shift.x,shift.y,0.,0.)
	for plume in pools:
		if plume.visible:plume.position-=jump
	for voice in voices:
		if voice.playing:voice.position-=jump
	for snd in sound_queue:snd.p-=jump
	_listener-=jump

func step(dt:float,nav,camera:Camera3D,night:float,quality:int)->void:
	tier=quality
	_time+=dt
	air=nav.air_velocity()
	_listener=camera.global_position
	shade=Vector3(.94,1.09,1.16).lerp(Vector3(.048,.093,.164),night)*(1.-.39*float(nav.storm))
	for plume in pools:
		if not plume.visible:continue
		var t:=_time-float(plume.get_meta("when"))
		if t>float(plume.get_meta("life")):
			plume.visible=false
		else:
			plume.material_override.set_shader_parameter("age",t)
			plume.material_override.set_shader_parameter("sheen",shade)
			var lip:=plume.get_node("Rim") as MeshInstance3D
			lip.visible=tier>0 and t<float(lip.get_meta("life"))
			if lip.visible:
				lip.material_override.set_shader_parameter("age",t)
				lip.material_override.set_shader_parameter("sheen",shade)
				if water!=null:
					var p:=plume.position
					var dy:=clampf(water.surface(p.x,p.z)-p.y,-.64,.64)
					lip.material_override.set_shader_parameter("heave",dy)
	_sounds()
	if rings.is_empty() and _last_rings==0:return
	var flow:Vector2=nav.climate.current*dt
	var lower:=Vector2.INF
	var upper:=-Vector2.INF
	for i in range(rings.size()-1,-1,-1):
		var v:=rings[i]
		v.z+=dt/(1.72+1.66*v.w)
		if v.z>=1.:
			rings.remove_at(i)
			packets.remove_at(i)
			continue
		v.x+=flow.x
		v.y+=flow.y
		rings[i]=v
		var size:=Vector2.ONE*(4.4*v.w+2.7)
		lower=lower.min(Vector2(v.x,v.y)-size)
		upper=upper.max(Vector2(v.x,v.y)+size)
	if rings.size()!=_last_rings:
		_last_rings=rings.size()
		material.set_shader_parameter("impact_count",_last_rings)
	if rings.size():
		for i in rings.size():
			row[i]=rings[i]
			var p:=packets[i]
			var age:=rings[i].z*(1.72+1.66*rings[i].w)
			# Drag stops the penetrating jet; millimetre-scale bubbles
			# detach and rise. Deep pockets remain after the crest dies.
			var spread:=1.-exp(-3.56*age)
			var depth:=maxf(.023,p.z*(1.-exp(-5.46*age))-.215*maxf(.0,age-.245))
			var gas:=p.w*(1.-smoothstep(.36,1.,rings[i].z))*smoothstep(.0,.118,age)
			cells[i]=Vector4(p.x*spread,p.y*spread,depth,gas)
		material.set_shader_parameter("gas_packets",cells)
		material.set_shader_parameter("impact_rings",row)
		var mid:=(lower+upper)*.5
		var half:=(upper-lower)*.5
		material.set_shader_parameter("impact_region",Vector4(mid.x,mid.y,half.x,half.y))
