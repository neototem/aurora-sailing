extends Node3D

const N=[160,160,128]
const FRAMES=[170,102,76]
const SIZE=[208.0,42.0,7.872]
const PERIOD=[36.,12.44,4.97]
const CAP=[3.24,.868,.159]
# Two deep-water swell trains break up the periodic FFT tiling. Wave vectors
# are in rad/m; their angular frequencies follow omega^2 = g * |k|.
const CROSS_K0 := Vector2(.016,-.035)
const CROSS_K1 := Vector2(-.043,-.034)
const WATER=preload("res://shaders/water.gdshader")
const DISP=["swells","chop","ripples"]
const GRAD=["normals_a","normals_b","normals_c"]
var mat=ShaderMaterial.new()
var displacement:Array[PackedByteArray]=[]
var plane=MeshInstance3D.new()
var grids={}
var sea_clock=0.
var amp=Vector3.ONE
var frame_index=Vector3.ZERO
var cross_state := Vector4.ZERO # phase0, phase1, amplitude0, amplitude1
var mirror=SubViewport.new()
var flip=Camera3D.new()
var track=PackedVector4Array()
# Slot 0 is live; subsequent stations were deposited at a fixed cadence.
# Keep world positions, not hull-relative offsets, so a tack leaves a curved wake.
const TRACK_INTERVAL := .54
const WAKE_STERN := 9.903 # aft extent of ship.res at its design waterline
var track_uniform := PackedVector4Array()
var last_track := -1.
var last_view_time := -1.
var last_stern := Vector2.ZERO
var last_wake_strength := 0.
var quality_level=2

func volume(bytes:PackedByteArray,n:int,frames:int)->ImageTexture3D:
 var slices:Array[Image]=[]
 var stride=n*n*4
 for i in frames:
  slices.append(Image.create_from_data(n,n,false,Image.FORMAT_RGBA8,bytes.slice(i*stride,(i+1)*stride)))
 var tex=ImageTexture3D.new()
 var err=tex.create(Image.FORMAT_RGBA8,n,n,frames,false,slices)
 if err!=OK: push_error("Volume upload: "+str(err))
 return tex

func _ready():
 mat.shader=WATER
 mat.set_shader_parameter("cross_k",Vector4(CROSS_K0.x,CROSS_K0.y,CROSS_K1.x,CROSS_K1.y))
 for i in 3:
  var file=FileAccess.open("res://art/ocean%d.bin"%i,FileAccess.READ)
  var bytes=N[i]*N[i]*4*FRAMES[i]
  var d=file.get_buffer(bytes)
  displacement.append(d if i<2 else PackedByteArray())
  mat.set_shader_parameter(DISP[i],volume(d,N[i],FRAMES[i]))
  mat.set_shader_parameter(GRAD[i],volume(file.get_buffer(bytes),N[i],FRAMES[i]))
 var detail=Image.create_from_data(768,768,false,Image.FORMAT_RGBA8,FileAccess.get_file_as_bytes("res://art/froth.bin"))
 detail.generate_mipmaps()
 mat.set_shader_parameter("detail",ImageTexture.create_from_image(detail))
 plane.name="Ocean"
 plane.layers=2
 plane.material_override=mat
 plane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 plane.custom_aabb=AABB(Vector3(-3200,-15,-3200),Vector3(6400,34,6400))
 add_child(plane)
 mirror.name="PlanarReflection"
 mirror.world_3d=get_viewport().world_3d
 mirror.transparent_bg=true
 mirror.render_target_update_mode=SubViewport.UPDATE_ALWAYS
 mirror.render_target_clear_mode=SubViewport.CLEAR_MODE_ALWAYS
 mirror.size=Vector2i(960,540)
 add_child(mirror)
 flip.cull_mask=1
 flip.near=.33
 flip.far=243
 mirror.add_child(flip)
 flip.current=true
 mat.set_shader_parameter("mirror",mirror.get_texture())
 track.resize(24)
 track_uniform.resize(24)
 quality(2)

func grid(res:int):
 if grids.has(res): return grids[res]
 var positions=PackedVector3Array()
 var indices=PackedInt32Array()
 var width=res+1
 positions.resize(width*width)
 indices.resize(res*res*6)
 var table=PackedFloat32Array()
 for j in width:
  var u=2.*float(j)/res-1.
  table.append(35.*u+135.*pow(u,3)+314.*pow(u,7)+2180.*pow(u,17))
 var idx=0
 for j in width:
  for i in width:
   var a=j*width+i
   positions[a]=Vector3(table[i],0.,table[j])
   if i<res and j<res:
    indices[idx]=a;indices[idx+1]=a+1;indices[idx+2]=a+width
    indices[idx+3]=a+1;indices[idx+4]=a+1+width;indices[idx+5]=a+width
    idx+=6
 var surface=[]
 surface.resize(Mesh.ARRAY_MAX)
 surface[Mesh.ARRAY_VERTEX]=positions
 surface[Mesh.ARRAY_INDEX]=indices
 var mesh=ArrayMesh.new()
 mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,surface)
 grids[res]=mesh
 return mesh

func quality(level:int):
 quality_level=level
 plane.mesh=grid([196,286,420][level])
 mat.set_shader_parameter("use_mirror",level>0)
 mirror.render_target_update_mode=SubViewport.UPDATE_ALWAYS if level>0 else SubViewport.UPDATE_DISABLED

# Linear space/time interpolation of the exact same samples as the vertex shader.
func sample_layer(pos:Vector2,k:int)->Vector3:
 var n:int=N[k]
 var data=displacement[k]
 var p=pos*(float(n)/SIZE[k])-Vector2(.5,.5)
 var x=posmod(floori(p.x),n)
 var y=posmod(floori(p.y),n)
 var f=frame_index[k]
 var t=floori(f)
 var u=Vector2(p.x-floorf(p.x),p.y-floorf(p.y))
 var val=Vector3.ZERO
 for l in 2:
  var base=((t+l)%FRAMES[k])*n
  var wt=f-t if l else 1.-(f-t)
  for j in 2:
   var row=(base+(y+j)%n)*n
   var w=wt*(u.y if j else 1.-u.y)
   var a=4*(row+x)
   var b=4*(row+((x+1)%n))
   var d=Vector3(data[a],data[a+1],data[a+2])
   var e=Vector3(data[b],data[b+1],data[b+2])
   val+=d.lerp(e,u.x)*w
 return (val/255.-Vector3(.5,.5,.5))*2.*CAP[k]*amp[k]

func surface(x:float,z:float)->float:
 var p=Vector2(x,z)
 var first=sample_layer(p,0)
 var origin=p-Vector2(.828*first.x,.754*first.z)/maxf(1.,amp.x*.694)
 var v=sample_layer(origin,0)
 # The shader adds these swells *after* horizontal FFT displacement, so
 # buoyancy samples their height in the same final world-space coordinates.
 var cross_height := cross_state.z*sin(p.dot(CROSS_K0)+cross_state.x)
 cross_height += cross_state.w*sin(p.dot(CROSS_K1)+cross_state.y)
 return v.y+.71*sample_layer(origin,1).y+cross_height

func advance(time:float,sea:float):
 sea_clock=time
 cross_state=Vector4(fposmod(-.61444*time,TAU),fposmod(1.71-.73332*time,TAU),.22*sea,.12*sea)
 mat.set_shader_parameter("cross_state",cross_state)
 amp=Vector3(sea, .18+.797*pow(sea,.862),.11+.774*sqrt(sea))
 var phase=Vector3.ZERO
 for k in 3:
  frame_index[k]=fposmod(time/PERIOD[k],1.)*FRAMES[k]
  phase[k]=(frame_index[k]+.5)/FRAMES[k]
 mat.set_shader_parameter("clock",time)
 mat.set_shader_parameter("phase",phase)
 mat.set_shader_parameter("intensity",amp)

func update_view(cam:Camera3D,center:Vector2,forward:Vector2,speed:float):
 plane.position=Vector3(center.x,0.,center.y)
 mat.set_shader_parameter("origin",center)
 mat.set_shader_parameter("heading",forward)
 mat.set_shader_parameter("boat_speed",speed)
 update_wake(center,forward,speed)
 if quality_level<1:return
 # canvas_items reports design coordinates (e.g. 1600 at a real 960 px).
 # Allocate reflection pixels against the rendered target, not UI layout units.
 var viewport:=get_viewport()
 var pixel_extent:=Vector2i(viewport.get_visible_rect().size)
 if viewport is Window: pixel_extent=(viewport as Window).size
 elif viewport is SubViewport: pixel_extent=(viewport as SubViewport).size
 var new_size:=reflection_extent(pixel_extent,quality_level)
 if mirror.size!=new_size:mirror.size=new_size
 var eye=cam.global_position
 var axis=cam.global_basis
 var aim=-axis.z
 var top=axis.y
 eye.y=-eye.y
 aim.y=-aim.y
 top.x=-top.x
 top.z=-top.z
 flip.fov=cam.fov
 flip.global_position=eye
 flip.look_at(eye+aim,top)
 var projection=flip.get_camera_projection()*Projection(flip.global_transform.affine_inverse())
 mat.set_shader_parameter("reflected_clip",projection)


static func reflection_extent(pixel_extent:Vector2i,quality_id:int)->Vector2i:
 var width:=clampi(roundi(pixel_extent.x*.68),384,1280) if quality_id==2 else 640
 return Vector2i(width,maxi(64,roundi(width*float(pixel_extent.y)/maxf(pixel_extent.x,1.))))

func update_wake(center:Vector2,forward:Vector2,speed:float):
 var tip := center-forward*WAKE_STERN
 var strength := clampf(speed*.205,0.,1.12)
 var dt: float = sea_clock-last_view_time
 if last_view_time<0.:
  # Initial scene is already moving; seed the water behind the stern.
  for i in 24:
   var age := TRACK_INTERVAL*maxi(0,i-1)
   var pt := tip-forward*maxf(speed,0.)*age
   track[i]=Vector4(pt.x,pt.y,sea_clock-age,strength)
  last_track=sea_clock
 elif dt<-.0001 or dt>1.5 or last_stern.distance_squared_to(tip)>144.:
  # Do not draw a ribbon across a reset/teleport, nor invent foam before it.
  for i in 24: track[i]=Vector4(tip.x,tip.y,sea_clock,0.)
  last_track=sea_clock
 elif dt>.00001:
  while sea_clock-last_track>=TRACK_INTERVAL:
   last_track+=TRACK_INTERVAL
   var t := clampf((last_track-last_view_time)/dt,0.,1.)
   var pt := last_stern.lerp(tip,t)
   for i in range(23,1,-1): track[i]=track[i-1]
   track[1]=Vector4(pt.x,pt.y,last_track,lerpf(last_wake_strength,strength,t))
 track[0]=Vector4(tip.x,tip.y,sea_clock,strength)
 for i in 24:
  var sample: Vector4 = track[i]
  track_uniform[i]=Vector4(sample.x,sample.y,maxf(0.,sea_clock-sample.z),sample.w)
 mat.set_shader_parameter("stern",track_uniform)
 last_stern=tip
 last_view_time=sea_clock
 last_wake_strength=strength
