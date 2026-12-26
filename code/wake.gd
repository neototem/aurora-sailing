extends Node
## Persistent wake, updated on the render thread without CPU readback.
## The origin of the computational domain is quantized to 25 cm, so motion
## of the tracking camera never re-samples the wave height or velocity fields.
const SOLVER = preload("res://shaders/kelvin.glsl")
const SIZE = 512
const DX = .25
const TIMESTEP = 1./60.
var rd:RenderingDevice
var program:RID
var kernel:RID
var linear:RID
var fields:Array[RID]=[RID(),RID()]
var bindings:Array[RID]=[RID(),RID()]
var views:Array[Texture2DRD]=[]
var active := false
var prepared := false
# Written on the game thread before queueing the one render-thread attempt.
# A failed allocation or --analytic-wake may not retry every frame.
var allocation_requested := false
var cursor := 0
var anchor := Vector2.ZERO
var cell_drift := Vector2.ZERO
var last_pos := Vector2.ZERO
var last_forward := Vector2.UP
var last_time := -1.
var stage := 0.
var material:ShaderMaterial
var impulses:Array[Vector4]=[]

# Transmit one impulse per crossing only. The compact cloud of entrained
# air and the free wave then evolve with the same lattice as the bow wake.
func inject(point:Vector2,radius:float,velocity:float)->void:
	if not active or impulses.size()>=8:return
	if point.distance_squared_to(anchor)>8192.:return
	impulses.append(Vector4(point.x,point.y,radius,velocity))

func configure(m:ShaderMaterial):
	material=m
	material.set_shader_parameter("wake_on",false)
	# Keep the full graphics profile while troubleshooting only compute.
	if OS.get_cmdline_user_args().has("--analytic-wake"):return
	rd=RenderingServer.get_rendering_device()
	# The real initial profile is known at the first simulate() call. Economy
	# never needs the two RGBA16F fields or their storage/compute pipeline.

func _allocate():
	# Publish the two fields only as a complete pair. Partial allocations
	# must never turn off the water shader's analytic Kelvin wake.
	if not _try_allocate():
		_dispose()
		push_warning("GPU wake unavailable; using the analytic wake.")
		return
	prepared=true

func _try_allocate() -> bool:
	if not SOLVER.base_error.is_empty() or not SOLVER.get_version_list().has(&""):return false
	var spirv:RDShaderSPIRV=SOLVER.get_spirv()
	if spirv==null or not spirv.compile_error_compute.is_empty() or spirv.bytecode_compute.is_empty():return false
	var texture_format:=RDTextureFormat.new()
	texture_format.texture_type=RenderingDevice.TEXTURE_TYPE_2D
	texture_format.format=RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	texture_format.width=SIZE
	texture_format.height=SIZE
	texture_format.usage_bits=RenderingDevice.TEXTURE_USAGE_STORAGE_BIT|RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT|RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT|RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	if not rd.texture_is_format_supported_for_usage(texture_format.format,texture_format.usage_bits):return false
	if not rd.sampler_is_format_supported_for_filter(texture_format.format,RenderingDevice.SAMPLER_FILTER_LINEAR):return false
	program=rd.shader_create_from_spirv(spirv,"Aurora / vessel wake")
	if not program.is_valid():return false
	kernel=rd.compute_pipeline_create(program)
	if not kernel.is_valid() or not rd.compute_pipeline_is_valid(kernel):return false
	var sampling:=RDSamplerState.new()
	sampling.mag_filter=RenderingDevice.SAMPLER_FILTER_LINEAR
	sampling.min_filter=RenderingDevice.SAMPLER_FILTER_LINEAR
	sampling.repeat_u=RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	sampling.repeat_v=RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	linear=rd.sampler_create(sampling)
	if not linear.is_valid():return false
	for i in 2:
		fields[i]=rd.texture_create(texture_format,RDTextureView.new())
		if not fields[i].is_valid():return false
		if rd.texture_clear(fields[i],Color(0,0,0,0),0,1,0,1)!=OK:return false
	for i in 2:
		var input:=RDUniform.new()
		input.binding=0
		input.uniform_type=RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		input.add_id(linear)
		input.add_id(fields[1-i])
		var output:=RDUniform.new()
		output.binding=1
		output.uniform_type=RenderingDevice.UNIFORM_TYPE_IMAGE
		output.add_id(fields[i])
		bindings[i]=rd.uniform_set_create([input,output],program,0)
		if not bindings[i].is_valid():return false
	return true

# Follow the current by carrying the simulation lattice, never by filtering
# the wave-height texture a fraction of a texel on every physics tick.
func advect(delta:Vector2)->void:
	if not active or delta==Vector2.ZERO:return
	cell_drift=(cell_drift+delta).posmod(DX)
	for i in impulses.size():impulses[i]+=Vector4(delta.x,delta.y,.0,.0)
	anchor+=delta
	last_pos+=delta

func simulate(t:float,p:Vector2,fwd:Vector2,speed:float,impact:float,turn:float,quality:int):
	if quality>0 and rd!=null and not allocation_requested:
		allocation_requested=true
		RenderingServer.call_on_render_thread(_allocate)
	if not prepared or quality==0:
		impulses.clear()
		if active:material.set_shader_parameter("wake_on",false)
		active=false
		last_time=-1.
		return
	if views.is_empty():
		for i in 2:
			var v:=Texture2DRD.new()
			v.texture_rd_rid=fields[i]
			views.append(v)
	var reset:=last_time<0. or last_time>t or t-last_time>.32 or p.distance_squared_to(last_pos)>100.
	if reset:
		last_time=t-TIMESTEP
		last_pos=p
		last_forward=fwd
		cell_drift=Vector2.ZERO
		anchor=(p/DX).round()*DX
		stage=0.
	var count:=clampi(floori((t-last_time)/TIMESTEP+.000001),0,20)
	if count==0:return
	var constants:Array[PackedByteArray]=[]
	var start:=cursor
	var freq:=TIMESTEP
	for i in count:
		var f:=float(i+1)/count
		var position:=last_pos.lerp(p,f)
		var direction:=last_forward.lerp(fwd,f).normalized()
		var next:=((position-cell_drift)/DX).round()*DX+cell_drift
		var move:=((next-anchor)/DX).round()
		var offset:=position-next
		last_time+=freq
		var pc:=PackedFloat32Array([move.x,move.y,offset.x,offset.y,
			direction.x,direction.y,speed,freq,last_time,impact,turn,float(reset and i==0)])
		# Push constants are 112 bytes, below the Vulkan minimum of 128.
		# The solver consumes each crossing once, even at 120 fps.
		pc.resize(28)
		if not impulses.is_empty():
			for j in mini(4,impulses.size()):
				var pulse:Vector4=impulses.pop_front()
				pc[12+4*j]=pulse.x-next.x
				pc[13+4*j]=pulse.y-next.y
				pc[14+4*j]=pulse.z
				pc[15+4*j]=pulse.w
		constants.append(pc.to_byte_array())
		anchor=next
		cursor=1-cursor
		stage+=freq
	RenderingServer.call_on_render_thread(_dispatch.bind(start,constants))
	active=true
	last_pos=p
	last_forward=fwd
	material.set_shader_parameter("wake_field",views[cursor])
	material.set_shader_parameter("wake_anchor",anchor)
	material.set_shader_parameter("wake_on",true)

# A floating-origin shift changes only the world address of the same
# texture. Its texels, velocity and persistent foam must not be reset.
func translate_domain(shift:Vector2) -> void:
	anchor-=shift
	for i in impulses.size():impulses[i]-=Vector4(shift.x,shift.y,0.,0.)
	last_pos-=shift
	if is_instance_valid(material):
		material.set_shader_parameter("wake_anchor",anchor)

func _dispatch(index:int,constants:Array[PackedByteArray]):
	if not kernel.is_valid():return
	var cmd:=rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cmd,kernel)
	for i in constants.size():
		if i>0:rd.compute_list_add_barrier(cmd)
		index=1-index
		rd.compute_list_bind_uniform_set(cmd,bindings[index],0)
		rd.compute_list_set_push_constant(cmd,constants[i],constants[i].size())
		rd.compute_list_dispatch(cmd,SIZE/8,SIZE/8,1)
	rd.compute_list_end()

func _exit_tree():
	if rd==null or not allocation_requested:return
	if is_instance_valid(material):
		material.set_shader_parameter("wake_field",null)
	for texture in views:
		texture.texture_rd_rid=RID()
	RenderingServer.call_on_render_thread(_dispose)

func _dispose():
	for item in bindings:
		if item.is_valid() and rd.uniform_set_is_valid(item):rd.free_rid(item)
	for item in fields:
		if item.is_valid():rd.free_rid(item)
	if linear.is_valid():rd.free_rid(linear)
	if kernel.is_valid():rd.free_rid(kernel)
	if program.is_valid():rd.free_rid(program)
	# Also safe on shutdown after a partial initialization failure.
	bindings.fill(RID())
	fields.fill(RID())
	linear=RID()
	kernel=RID()
	program=RID()
