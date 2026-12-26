extends Node3D
## Inspect the swimming meshes along the mean refracted sightline. The sea
## shader resolves differences between that ray and the rippled interface.
const SIZES := [0,384,704]
const LAYER := 8
var capture:=SubViewport.new()
var eye:=Camera3D.new()
var material:ShaderMaterial
var region:=Vector4.ZERO
var _tier:=-1
var _last:=-1.
var _active:=false

func setup(water,subjects:Array)->void:
	material=water.mat
	for group in subjects:
		for child in group.find_children("*","MeshInstance3D",true,false):
			var mesh:=child as MeshInstance3D
			if mesh.layers==4:mesh.layers|=LAYER
	capture.name="Refracted silhouettes"
	capture.world_3d=get_world_3d()
	capture.transparent_bg=true
	capture.render_target_update_mode=SubViewport.UPDATE_DISABLED
	capture.positional_shadow_atlas_size=0
	add_child(capture)
	capture.add_child(eye)
	eye.projection=Camera3D.PROJECTION_ORTHOGONAL
	eye.near=.25
	eye.far=160.
	eye.cull_mask=LAYER
	eye.current=true
	eye.environment=Environment.new()
	eye.environment.background_mode=Environment.BG_COLOR
	eye.environment.background_color=Color.BLACK
	eye.environment.ambient_light_source=Environment.AMBIENT_SOURCE_DISABLED
	eye.environment.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
	eye.environment.tonemap_mode=Environment.TONE_MAPPER_LINEAR

func off()->void:
	if not _active:return
	_active=false
	capture.render_target_update_mode=SubViewport.UPDATE_DISABLED
	region=Vector4.ZERO
	material.set_shader_parameter("fauna_region",region)

func translate_domain(shift:Vector2)->void:
	if _active:
		region.x-=shift.x
		region.y-=shift.y
		eye.position-=Vector3(shift.x,0.,shift.y)
		material.set_shader_parameter("fauna_region",region)

func step(time:float,bodies:Array[Vector4],cam:Camera3D,night:float,tier:int)->void:
	if bodies.is_empty() or tier==0 or night>.988:
		off()
		return
	var lower:=Vector2.INF
	var upper:=-Vector2.INF
	var depth:=0.
	var count:=0
	var closest:=1.e6
	var loc:=Vector2(cam.global_position.x,cam.global_position.z)
	for p in bodies:
		var center:=Vector2(p.x,p.z)
		var distance:=loc.distance_to(center)
		if p.y< -9.4 or distance>146. or p.y>maxf(2.,p.w*.33):continue
		var margin:=Vector2.ONE*(p.w*.59+1.92)
		lower=lower.min(center-margin)
		upper=upper.max(center+margin)
		closest=minf(closest,distance)
		depth+=minf(-.15,p.y+.04*p.w)
		count+=1
	if not count:
		off()
		return
	var mid:=(lower+upper)*.5
	var target:=Vector3(mid.x,0.,mid.y)
	var span:=clampf((upper-lower).length()+1.,13.,168.)
	if loc.distance_to(mid)>span*2.7 and cam.global_basis.z.dot((target-cam.global_position).normalized())>.23:
		off()
		return
	if _tier!=tier:
		_tier=tier
		capture.size=Vector2i.ONE*SIZES[tier]
		material.set_shader_parameter("fauna_atlas",capture.get_texture())
	elif _active and _last<time and time-_last<1./(27. if tier==1 else 59.):
		return
	_last=time
	_active=true
	var d:=(target-cam.global_position).normalized()/1.339
	d.y=-sqrt(maxf(.01,1.-d.x*d.x-d.z*d.z))
	eye.size=span
	eye.look_at_from_position(target-d*78.,target,Vector3.FORWARD)
	var strength:=(1.-smoothstep(85.,145.,closest))*(1.-smoothstep(.65,.989,night))
	region=Vector4(mid.x,mid.y,span,strength)
	material.set_shader_parameter("fauna_region",region)
	var x:=eye.global_basis.x
	var y:=-eye.global_basis.y
	material.set_shader_parameter("fauna_axis_x",Vector4(x.x,x.y,x.z,depth/float(count)))
	material.set_shader_parameter("fauna_axis_y",y)
	capture.render_target_update_mode=SubViewport.UPDATE_ONCE
