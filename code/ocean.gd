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
# A modulo-10 km translation preserves each detail-texture frequency after
# the 1 km local-origin shift. FFT volumes carry their own independent phases.
var detail_origin:=Vector2.ZERO
# Keep the voyage translation out of float32 Vector2 math. In particular,
# repeatedly rounding the 7.872 m capillary offset accumulates drift.
var domain_x := 0.0
var domain_z := 0.0
var carried_x := 0.
var carried_z := 0.
var track_drift := Vector2.ZERO
const SEA_RADIUS := 6371000.0
const GRID_REACH := 80000.0
const ORIGINAL_REACH := 2664.0
const SHIFT_UNIFORMS=["shift_a","shift_b","shift_c"]
var amp=Vector3.ONE
var frame_index=Vector3.ZERO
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
 var bubbles=Image.create_from_data(768,768,false,Image.FORMAT_RGBA8,FileAccess.get_file_as_bytes("res://art/air_response.bin"))
 bubbles.generate_mipmaps()
 mat.set_shader_parameter("air_response",ImageTexture.create_from_image(bubbles))
 plane.name="Ocean"
 plane.layers=2
 plane.material_override=mat
 plane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 # Include shader-displaced crests as well as the two distant, curved corners.
 var side:=GRID_REACH+16.
 var bottom:=-GRID_REACH*GRID_REACH/SEA_RADIUS-16.
 plane.custom_aabb=AABB(Vector3(-side,bottom,-side),Vector3(2.*side,32.-bottom,2.*side))
 add_child(plane)
 mirror.name="PlanarReflection"
 mirror.world_3d=get_viewport().world_3d
 mirror.transparent_bg=true
 mirror.render_target_update_mode=SubViewport.UPDATE_ALWAYS if quality_level>0 else SubViewport.UPDATE_DISABLED
 mirror.render_target_clear_mode=SubViewport.CLEAR_MODE_ALWAYS
 # A disabled reflection still supplies a valid texture to the water shader.
 mirror.size=Vector2i(960,540) if quality_level>0 else Vector2i(2,2)
 add_child(mirror)
 flip.cull_mask=1
 flip.near=.33
 flip.far=243
 mirror.add_child(flip)
 flip.current=true
 mat.set_shader_parameter("mirror",mirror.get_texture())
 track.resize(24)
 track_uniform.resize(24)
 quality(quality_level)

# A fixed number of nodes, distributed over a moving local tangent plane.
# The original inner lattice (including the flora inverse lookup) is exact;
# only the far 16% per side is stretched, C² at the join. Units: metres.
static func grid_station(u:float) -> float:
 var base:=35.*u+135.*pow(u,3)+314.*pow(u,7)+2180.*pow(u,17)
 var outer:=maxf(0.,(absf(u)-.84)/.16)
 return base+signf(u)*(GRID_REACH-ORIGINAL_REACH)*pow(outer,3.5)

# Tangent-plane sag of the sea; evaluated once when each LOD mesh is made.
# Within the flora/ship operating area retain exactly the local FFT surface.
# This is a visual horizon, not spherical navigation or atmospheric refraction.
static func horizon_height(radius_sq:float) -> float:
 return -radius_sq/(2.*SEA_RADIUS)*smoothstep(256.*256.,512.*512.,radius_sq)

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
  table.append(grid_station(u))
 var idx=0
 for j in width:
  for i in width:
   var a=j*width+i
   positions[a]=Vector3(table[i],horizon_height(table[i]*table[i]+table[j]*table[j]),table[j])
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
 mat.set_shader_parameter("spectral_glitter",level==2)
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

# A smooth offshore water-mass field in absolute metres. Crossed wavelengths
# are 22–33 km; distinct from the short FFT tiles and 10 km foam wrapper.
# Value + derivatives on CPU let the shader place a local colour gradient at
# each vertex, without evaluating trigonometry or growing shader coordinates.
static func water_mass(x:float,z:float) -> Vector3:
 var a:=.000183*x+.000094*z
 var b:=-.000081*x+.000271*z
 var c:=.000119*x-.000147*z
 var da:=.52*cos(a);var db:=.31*cos(b);var dc:=.17*cos(c)
 return Vector3(.52*sin(a)+.31*sin(b)+.17*sin(c),
    da*.000183-db*.000081+dc*.000119,da*.000094+db*.000271-dc*.000147)

func update_view(cam:Camera3D,center:Vector2,forward:Vector2,speed:float):
 plane.position=Vector3(center.x,0.,center.y)
 mat.set_shader_parameter("origin",center)
 mat.set_shader_parameter("offshore_optical_gradient",water_mass(domain_x+center.x,domain_z+center.y))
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

# Move the FFT bands and all six deep-water phases through the local
# frame. Keep geometric curvature and regional optical sampling fixed to
# chart coordinates. Positions stay precise over multi-day voyages.
func advect(delta:Vector2):
 if delta==Vector2.ZERO:return
 carried_x+=delta.x
 carried_z+=delta.y
 track_drift+=delta
 _set_water_origin(-delta)

func translate_domain(shift:Vector2):
 domain_x+=shift.x
 domain_z+=shift.y
 _set_water_origin(shift)
 swell_state(sea_clock,amp.x)
 _move_stations(shift)

func _set_water_origin(shift:Vector2):
 detail_origin=Vector2(fposmod(domain_x-carried_x,10000.),fposmod(domain_z-carried_z,10000.))
 mat.set_shader_parameter("detail_origin",detail_origin)
 for i in TRAINS.size():
  var v:Vector4=TRAINS[i]
  var advance_phase:float=TAU/v.x*(shift.x*sin(v.y)-shift.y*cos(v.y))
  phase_shift[i]=fposmod(phase_shift[i]+advance_phase,TAU)
 for k in 3:
  offsets[k]=Vector2(fposmod(domain_x-carried_x,SIZE[k]),fposmod(domain_z-carried_z,SIZE[k]))
  mat.set_shader_parameter(SHIFT_UNIFORMS[k],offsets[k])

func _move_stations(shift:Vector2):
 for i in track.size():
  var stamp=track[i]
  track[i]=Vector4(stamp.x-shift.x,stamp.y-shift.y,stamp.z,stamp.w)
  var shown: Vector4=track_uniform[i]
  track_uniform[i]=Vector4(shown.x-shift.x,shown.y-shift.y,shown.z,shown.w)
 # The next update interpolates from this last frame in the same local domain.
 last_stern-=shift
 mat.set_shader_parameter("stern",track_uniform)

# The skin's final lookup only needs elevation. Bilinear in two slices,
# lerped in time exactly as sample_layer; do not read the unused X/Z lanes.
func _skin_swell_y(pos:Vector2)->float:
 var n:int=N[0]
 var point:Vector2=(pos+offsets[0])*(float(n)/SIZE[0])-Vector2(.5,.5)
 var ix:=floori(point.x)
 var iy:=floori(point.y)
 var x:=posmod(ix,n)
 var y:=posmod(iy,n)
 var x1:=(x+1)%n
 var y1:=(y+1)%n
 var u:=point.x-ix
 var v:=point.y-iy
 var frame:=floori(frame_index.x)
 var frac:float=frame_index.x-frame
 var data:=displacement[0]
 var total:=0.
 for j in 2:
  var base:=((frame+j)%int(FRAMES[0]))*n*n
  var row:=base+y*n
  var next:=base+y1*n
  var a:=lerpf(data[(row+x)*4+1],data[(row+x1)*4+1],u)
  var b:=lerpf(data[(next+x)*4+1],data[(next+x1)*4+1],u)
  total+=lerpf(a,b,v)*(frac if j else 1.-frac)
 return (total/255.-.5)*2.*float(CAP[0])*amp.x

# Sample wet paint at the displaced world contact, not on the upright hull
# plan. Keep all three existing FFT reads: the medium band's horizontal
# drift also changes where the large swell must be sampled. No GPU readback.
func skin_height(p:Vector2,plank:Vector3,speed:float,center:Vector2=Vector2.INF,forward:Vector2=Vector2.UP,analytic_share:float=1.)->float:
 var across:=Vector2(-forward.y,forward.x)
 var r:=p-center if center!=Vector2.INF else Vector2(plank.x,plank.z)
 var along:=r.dot(forward)
 var beam:=absf(r.dot(across))
 var compress:=.47+.53*smoothstep(2.,7.,beam+maxf(0.,absf(along)-9.))
 var scale:=Vector2(.828,.754)*(compress/maxf(1.,amp.x*.694))
 var first:=sample_layer(p,0)
 var drift:=Vector2(first.x,first.z)*scale
 var chop:=sample_layer(p-drift,1)
 drift+=Vector2(chop.x,chop.z)*scale
 var grid_point:=p-drift
 var qr:=r-drift
 var aft:=10.93-qr.dot(forward)
 beam=absf(qr.dot(across))
 var edge:=beam-clampf(.318*aft+.33,0.,3.61)
 var vessel:=smoothstep(-.21,1.36,aft)*(1.-smoothstep(10.,23.,aft))
 var pressure:=.39*exp(-edge*edge*.771)*vessel
 var kelvin:=beam-aft*.33
 var arm:=exp(-.127*kelvin*kelvin)*smoothstep(.5,9.,aft)*(1.-smoothstep(14.,58.,aft))
 var interference:=arm*(.16*cos(kelvin*2.3)-.061*cos(aft*.87+kelvin*1.42))
 # The GPU supplies its own near-hull lift on top of the reduced analytic
 # term. Keep the full pressure envelope as the CPU contact proxy; applying
 # the shader's reduction to both terms leaves a dry stripe at the entrance.
 return _skin_swell_y(grid_point)+chop.y+(pressure+interference*analytic_share)*speed+roll_height(p)

# Two gilded stern lamps and screened red/green position lights. Their
# glints on the water follow the pitch and heel of the hull.
func lamp_positions(pose:Transform3D):
 var points:=PackedVector3Array()
 for v in [Vector3(-1.56,3.875,9.843),Vector3(1.56,3.875,9.843),
  Vector3(-3.015,2.814,.578),Vector3(3.015,2.814,.578)]:
  points.push_back(pose*v)
 mat.set_shader_parameter("lamps",points)


static func reflection_extent(pixel_extent:Vector2i,quality_id:int)->Vector2i:
 var width:=clampi(roundi(pixel_extent.x*.68),384,1280) if quality_id==2 else 640
 return Vector2i(width,maxi(64,roundi(width*float(pixel_extent.y)/maxf(pixel_extent.x,1.))))

func update_wake(center:Vector2,forward:Vector2,speed:float):
 if track_drift!=Vector2.ZERO:
  _move_stations(-track_drift)
  track_drift=Vector2.ZERO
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
