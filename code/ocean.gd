extends Node3D

const N=[160,160,128]
const FRAMES=[170,102,76]
const SIZE=[208.0,42.0,7.872]
const PERIOD=[36.,12.44,4.97]
const CAP=[3.24,.868,.159]
const WATER=preload("res://shaders/water.gdshader")
const DISP=["swells","chop","ripples"]
const GRAD=["normals_a","normals_b","normals_c"]
# Unlooped deep-water waves beyond the useful low-frequency range of
# the tiled FFT. Each train is wavelength (m), direction, amplitude, phase.
const TRAINS := [
 Vector4(175.4,-.940,.186,1.200), Vector4(136.3,-.535,.157,3.424),
 Vector4(124.4,-.232,.134,5.380), Vector4(238.1, .052,.079,2.724),
 Vector4( 89.3, .795,.096,1.796), Vector4(109.3,1.192,.068,4.957)
]
var phase_shift:=PackedFloat64Array([0.,0.,0.,0.,0.,0.])
var long_waves:=PackedVector4Array()
var mat=ShaderMaterial.new()
var displacement:Array[PackedByteArray]=[]
var plane=MeshInstance3D.new()
var grids={}
var sea_clock=0.
var offsets:Array[Vector2]=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
const SHIFT_UNIFORMS=["shift_a","shift_b","shift_c"]
var amp=Vector3.ONE
var frame_index=Vector3.ZERO
var mirror=SubViewport.new()
var flip=Camera3D.new()
var track=PackedVector4Array()
var last_track=-1.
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

func _init():
 long_waves.resize(TRAINS.size())

func _ready():
 mat.shader=WATER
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
 var p=(pos+offsets[k])*(float(n)/SIZE[k])-Vector2(.5,.5)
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

func roll_height(p:Vector2)->float:
 var lift:=0.
 for shape:Vector4 in long_waves:
  lift+=shape.w*sin(p.x*shape.x+p.y*shape.y+shape.z)
 return lift

func swell_state(time:float,sea:float):
 for i in TRAINS.size():
  var v:Vector4=TRAINS[i]
  var k:=TAU/v.x
  var theta:=v.w+phase_shift[i]-time*sqrt(9.81*k)
  long_waves[i]=Vector4(k*sin(v.y),-k*cos(v.y),fposmod(theta,TAU),v.z*sea)
 mat.set_shader_parameter("long_waves",long_waves)

func surface(x:float,z:float)->float:
 var p=Vector2(x,z)
 var first=sample_layer(p,0)
 var origin=p-Vector2(.828*first.x,.754*first.z)/maxf(1.,amp.x*.694)
 var v=sample_layer(origin,0)
 return v.y+.71*sample_layer(origin,1).y+roll_height(p)

func advance(time:float,sea:float):
 sea_clock=time
 swell_state(time,sea)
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
 var wake_strength=clampf(speed*.205,0.,1.12)
 if last_track<0.:
  for i in 24:
   var age=.54*i
   var pt=center-forward*(8.61+speed*age)
   track[i]=Vector4(pt.x,pt.y,sea_clock-age,wake_strength)
  last_track=sea_clock
 if sea_clock-last_track>.54:
  for i in range(23,0,-1):
   track[i]=track[i-1]
  last_track=sea_clock
 var stern=center-forward*8.61
 track[0]=Vector4(stern.x,stern.y,sea_clock,wake_strength)
 var timed=track.duplicate()
 for i in 24:
  timed[i].z=sea_clock-track[i].z
 mat.set_shader_parameter("stern",timed)
 if quality_level<1:return
 var view_size=get_viewport().get_visible_rect().size
 var w=clampi(roundi(view_size.x*.68),384,1280) if quality_level==2 else 640
 var new_size=Vector2i(w,maxi(64,roundi(w*view_size.y/maxf(view_size.x,1.))))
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

func translate_domain(shift:Vector2):
 for i in TRAINS.size():
  var v:Vector4=TRAINS[i]
  var advance_phase:float=TAU/v.x*(shift.x*sin(v.y)-shift.y*cos(v.y))
  phase_shift[i]=fposmod(phase_shift[i]+advance_phase,TAU)
 swell_state(sea_clock,amp.x)
 for k in 3:
  offsets[k]=(offsets[k]+shift).posmod(SIZE[k])
  mat.set_shader_parameter(SHIFT_UNIFORMS[k],offsets[k])
 for i in track.size():
  var stamp=track[i]
  track[i]=Vector4(stamp.x-shift.x,stamp.y-shift.y,stamp.z,stamp.w)

# Sample closer to the skin than buoyancy does. Invert the same reduced
# horizontal chop used near the hull, with a pressure rise at the entrance.
func skin_height(p:Vector2,plank:Vector3,speed:float)->float:
 var first=sample_layer(p,0)
 var beam=absf(plank.x)
 var compress=.47+.53*smoothstep(2.,7.,beam+maxf(0.,absf(plank.z)-9.))
 var q=p-Vector2(.828*first.x,.754*first.z)*(compress/maxf(1.,amp.x*.694))
 var aft=10.93+plank.z
 var edge=beam-clampf(.318*aft+.33,0.,3.61)
 var vessel=smoothstep(-.21,1.36,aft)*(1.-smoothstep(10.,23.,aft))
 var rise=.39*exp(-edge*edge*.771)*vessel
 return sample_layer(q,0).y+sample_layer(q,1).y+rise*speed+roll_height(p)

# Two gilded stern lamps and screened red/green position lights. Their
# glints on the water follow the pitch and heel of the hull.
func lamp_positions(pose:Transform3D):
 var points:=PackedVector3Array()
 for v in [Vector3(-1.56,3.875,9.843),Vector3(1.56,3.875,9.843),
  Vector3(-3.015,2.814,.578),Vector3(3.015,2.814,.578)]:
  points.push_back(pose*v)
 mat.set_shader_parameter("lamps",points)
