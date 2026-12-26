extends Node3D
## A sparse school of Atlantic mackerel. Fish are .38-.58 metres long.
## Their opaque geometry lives in a small independent world. The ocean shader
## samples its coverage ONLY in transmission, behind reflections and breakers.
const SWIMMERS := 28
const SPAN := 9.75
const ATLAS_SIZES := [192, 320, 544]
const ATLAS_HZ := [12., 19., 26.]
const LIVE_SECONDS := 51.
var capture := SubViewport.new()
var school := MultiMesh.new()
var skin := ShaderMaterial.new()
var center := Vector2.ZERO
var anchor := Vector2.ZERO
var course := Vector2.RIGHT
var avoid := Vector2.ZERO
var shoal_response := Vector2.ZERO
# World-oriented offsets: changing tack cannot swivel a startled fish round the boat.
var scatter := PackedVector2Array()
var dart := PackedVector2Array()
var stimulus := PackedFloat32Array()
var alarm := 0.
var course0 := Vector2.RIGHT
var depth := 1.35
var visibility := 0.
var sequence := -1
var encounter_start := 0.
var next_encounter := 0.
var previous_time := -1.
var last_atlas := -1000.
var active_tier := -1
var groups := PackedVector2Array()
var phase := PackedFloat32Array()
var sizes := PackedFloat32Array()
var water_mat: ShaderMaterial
var last_region:=Vector4.ZERO

func _ready() -> void:
 name="Shoal"
 capture.own_world_3d=true
 capture.transparent_bg=true
 capture.render_target_clear_mode=SubViewport.CLEAR_MODE_ALWAYS
 capture.render_target_update_mode=SubViewport.UPDATE_DISABLED
 capture.positional_shadow_atlas_size=0
 add_child(capture)
 var cam:=Camera3D.new()
 cam.projection=Camera3D.PROJECTION_ORTHOGONAL
 cam.size=SPAN
 cam.near=.1
 cam.far=12.
 capture.add_child(cam)
 cam.look_at_from_position(Vector3(0,5,0),Vector3.ZERO,Vector3.FORWARD)
 cam.current=true
 var body:=MultiMeshInstance3D.new()
 skin.shader=preload("res://shaders/ultimate_marine_fish.gdshader")
 school.transform_format=MultiMesh.TRANSFORM_3D
 school.use_custom_data=true
 school.mesh=make_mesh()
 school.instance_count=SWIMMERS
 school.custom_aabb=AABB(Vector3(-SPAN*.5,-1,-SPAN*.5),Vector3(SPAN,2,SPAN))
 body.multimesh=school
 body.material_override=skin
 body.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 capture.add_child(body)

func step(nav,water,_camera,quality:int) -> void:
 update_school(nav.time,nav.pos,nav.fwd,nav.speed,nav.storm,quality,water.mat)

## Called alongside water.translate_domain in main's kilometre rebase. The
## atlas is local by construction; do not move meshes or restart tail phase.
func translate_domain(shift:Vector2) -> void:
 if sequence<0: return
 anchor-=shift
 center-=shift
 if water_mat!=null and last_region.z>0.:
  # The last rendered atlas may be a fraction of a step behind the simulation.
  # Translate its recorded centre, not the next, still-unrendered pose.
  last_region.x-=shift.x;last_region.y-=shift.y
  water_mat.set_shader_parameter("marine_region",last_region)

func begin(t:float, boat:Vector2, fwd:Vector2) -> void:
 sequence+=1
 var rng:=RandomNumberGenerator.new()
 rng.seed=481931+911*sequence
 var first:=sequence==0
 encounter_start=t-(3. if first else 0.)
 next_encounter=encounter_start+LIVE_SECONDS+rng.randf_range(39.,103.)
 var side:=Vector2(-fwd.y,fwd.x)*(1. if first or rng.randf()>.5 else -1.)
 anchor=boat+side*(7.8 if first else rng.randf_range(8.,17.))+fwd*(13. if first else rng.randf_range(16.,29.))
 course0=(fwd*.67+side*.74).normalized()
 avoid=Vector2.ZERO;shoal_response=Vector2.ZERO;alarm=0.
 scatter.resize(SWIMMERS);scatter.fill(Vector2.ZERO)
 dart.resize(SWIMMERS);dart.fill(Vector2.ZERO)
 stimulus.resize(SWIMMERS);stimulus.fill(0.)
 groups.clear();phase.clear();sizes.clear()
 # Seed an elongated shoal with space for every fish, rather than a grid.
 # Choose the best of several candidates when a region is crowded.
 for i in SWIMMERS:
  var point:=Vector2.ZERO
  var best:=-1.
  for attempt in 24:
   var phi:=rng.randf_range(0.,TAU)
   var u:=sqrt(rng.randf())
   var candidate:=Vector2(1.86*cos(phi),3.42*sin(phi))*u
   candidate.x+=.23*sin(candidate.y*.96)
   var gap:=100.
   for other in groups: gap=minf(gap,other.distance_squared_to(candidate))
   if gap>best: best=gap;point=candidate
   if gap>.61*.61: break
  groups.append(point)
  phase.append(rng.randf_range(0.,TAU))
  sizes.append(rng.randf_range(.38,.58))
  school.set_instance_custom_data(i,Color(phase[i]/TAU,rng.randf(),0,1))

# Metres in the water frame. This is a behavioural cue, not a pressure
# measurement or a GPU wake readback. The two arms open at the same 0.33
# slope as ocean.skin_height. A stationary hull still has a close safety zone,
# but no advancing shoulder/wake. Use soft radial ends rather than a rectangle.
static func disturbance(r:Vector2,fwd:Vector2,side:Vector2,drive:float)->Vector2:
 var axial:=r.dot(fwd)
 var signed_beam:=r.dot(side)
 var outward:=side*signed_beam+fwd*(axial-clampf(axial,-8.25,8.63))
 var distance:=outward.length()
 var close:=(1.-smoothstep(2.5,6.3,distance))*.43
 var moving:=(1.-smoothstep(3.,12.3,distance))*drive
 var aft:=10.93-axial
 var arm:=(1.-smoothstep(.8,4.9,absf(absf(signed_beam)-aft*.33)))
 arm*=smoothstep(8.,17.,aft)*(1.-smoothstep(23.,47.,aft))*.55*drive
 if arm>maxf(close,moving):
  # React across the nearby arm rather than pointing along the ship's track.
  outward=side*(1. if signed_beam>=0. else -1.)
  return outward*arm
 var dir:=outward/maxf(2.6,distance)
 return dir*maxf(close,moving)

func update_school(t:float,boat:Vector2,fwd:Vector2,speed:float,storm:float,
  quality:int,mat:ShaderMaterial) -> void:
 var tier:=clampi(quality,0,2)
 var force:=tier!=active_tier or mat!=water_mat
 if tier!=active_tier:
  active_tier=tier
  capture.size=Vector2i.ONE*ATLAS_SIZES[tier]
  capture.msaa_3d=Viewport.MSAA_2X if tier==2 else Viewport.MSAA_DISABLED
  # A single draw call at every quality. Subsample the whole shoal.
  school.visible_instance_count=([18,24,SWIMMERS] as Array)[tier]
 if mat!=water_mat:
  water_mat=mat
  water_mat.set_shader_parameter("marine_atlas",capture.get_texture())
 if is_equal_approx(t,previous_time) and not force: return
 if previous_time>t:
  sequence=-1
  last_atlas=-1000.
 if sequence<0 or t>=next_encounter: begin(t,boat,fwd.normalized())
 var dt:=clampf(t-previous_time,0.,.15) if previous_time>=0. else 0.
 previous_time=t
 var age:=t-encounter_start
 if age>=LIVE_SECONDS:
  # Empty sea between encounters: no stimulus/geometry work for the pool.
  visibility=0.
  water_mat.set_shader_parameter("marine_visibility",0.)
  return
 var bend:=sin(age*.134+sequence)*.28
 course=course0.rotated(bend)
 var star:=Vector2(-course0.y,course0.x)
 var path:=anchor+course0*(age*.91)+star*(1.82*sin(age*.134+sequence))
 # Shoal opens away from the vessel's swept waterline, and sounds deeper.
 # The escape offset has inertia; a heading change never rotates the school
 # around the ship nor does a school follow a departing hull.
 var ship_side:=Vector2(-fwd.y,fwd.x)
 var drive:=smoothstep(.35,7.0,speed)
 var cue:=disturbance(path+avoid-boat,fwd,ship_side,drive)
 # The school can carry some displacement beyond the disturbance. Both the
 # collective turn and individual motions ease; flipping helm is not a snap.
 shoal_response=shoal_response.lerp(cue,1.-exp(-2.1*dt))
 avoid+=shoal_response*(.66+.045*clampf(speed,0.,12.))*dt
 course=(course*.91+shoal_response*.49).normalized()
 center=path+avoid
 var lateral:=Vector2(-course.y,course.x)
 var mean_cue:=0.
 var nearest_keel_sq:=1.e9
 var near_ship:=center.distance_squared_to(boat)<56.*56.
 # The response is updated at simulation time for ALL fish, not atlas refresh
 # or visible-instance frequency. A quality switch must not change behaviour.
 for i in SWIMMERS:
  var slot:=lateral*groups[i].x+course*groups[i].y
  var r:=center-boat+slot+scatter[i]
  var local_cue:=Vector2.ZERO
  if near_ship:
   local_cue=disturbance(r,fwd,ship_side,drive)
   var near_axis:=r-fwd*clampf(r.dot(fwd),-10.96,10.93)
   nearest_keel_sq=minf(nearest_keel_sq,near_axis.length_squared())
  var level:=local_cue.length()
  mean_cue+=level
  var rate:=2.25 if level>stimulus[i] else .59
  var gain:=1.-exp(-rate*dt)
  stimulus[i]=lerpf(stimulus[i],level,gain)
  # Near-side animals break formation first. Neighbours keep their own
  # bearing, then regain spacing more slowly once the disturbance passes.
  var goal:=local_cue*(1.10+.37*sizes[i]/.58)
  var next:=scatter[i].lerp(goal,gain)
  if dt>.000001:
   dart[i]=dart[i].lerp((next-scatter[i])/dt,1.-exp(-4.8*dt))
  scatter[i]=next
 alarm=lerpf(alarm,mean_cue/float(SWIMMERS),1.-exp(-dt*(2.1 if mean_cue>alarm*SWIMMERS else .65)))
 # The atlas has one optical depth, not 28 free-roaming physics bodies.
 # Sound before the school crosses the design waterplane: ship.res reaches
 # -2.66 m upright. Reserve 3.24 m at the keel, ease across the approach.
 var quiet_depth:=1.31+.22*sin(age*.16+sequence)
 var keel:=1.-smoothstep(3.6,9.6,sqrt(nearest_keel_sq))
 depth=maxf(quiet_depth+.78*alarm,lerpf(quiet_depth,3.24,keel))+.70*storm
 visibility=smoothstep(0.,2.,age)*(1.-smoothstep(LIVE_SECONDS-4.,LIVE_SECONDS,age))
 visibility*=1.-smoothstep(28.,48.,center.distance_to(boat))
 visibility*=1.-smoothstep(.69,.94,storm)
 if visibility<.001:
  water_mat.set_shader_parameter("marine_visibility",0.)
  return
 if not force and t-last_atlas<1./ATLAS_HZ[tier]: return
 last_atlas=t
 var school_bank:=.33*sin(age*.82+.6*sin(age*.25))
 for i in school.visible_instance_count:
  var q:=groups[i]
  var p:=phase[i]
  var ahead:=q.y+.20*sin(age*.44+p)
  var across:=q.x*(1.+.13*sin(age*.66))+.43*sin(.77*age+.38*q.y)+.11*sin(age*.92+p)
  var offset:=(lateral*across+course*ahead+scatter[i]).limit_length(SPAN*.5-.34)
  var turn:=.17*cos(.77*age+.38*q.y)+.055*cos(age*.92+p)
  var heading:=(course.rotated(turn)*.91+dart[i].limit_length(.72)).normalized()
  var bank:=school_bank+.22*sin(age*1.43+p)+.11*q.x
  var pose:=Basis(Vector3.UP,atan2(-heading.x,-heading.y))*Basis(Vector3.FORWARD,bank)
  pose=pose.scaled(Vector3.ONE*sizes[i])
  school.set_instance_transform(i,Transform3D(pose,Vector3(offset.x,.14*sin(p+age*.48),offset.y)))
 skin.set_shader_parameter("school_clock",t)
 last_region=Vector4(center.x,center.y,SPAN,depth)
 water_mat.set_shader_parameter("marine_region",last_region)
 water_mat.set_shader_parameter("marine_visibility",visibility)
 capture.render_target_update_mode=SubViewport.UPDATE_ONCE

# Curved fusiform body with a narrow caudal peduncle, a symmetrical
# forked vertical caudal, paired pectorals, two dorsals, anal fin
# and tiny finlets. Authored in body-length units; the fish points toward -Z.
static func make_mesh() -> ArrayMesh:
 var b:=SurfaceTool.new()
 b.begin(Mesh.PRIMITIVE_TRIANGLES)
 var sections:=[[-.49,.012,.022],[-.42,.048,.064],[-.30,.082,.110],
  [-.14,.091,.125],[.035,.077,.108],[.21,.047,.071],[.35,.021,.032],[.425,.012,.018]]
 for j in sections.size()-1:
  for k in 12:
   var pts:Array[Vector3]=[]
   var cs:Array[Color]=[]
   for corner in [[j,k],[j,k+1],[j+1,k+1],[j+1,k]]:
    var sec:Array=sections[corner[0]]
    var a:=TAU*float(corner[1])/12.
    var h:=sin(a)
    pts.append(Vector3(cos(a)*float(sec[1]),h*float(sec[2]),float(sec[0])))
    var c:=Color(.34,.49,.51).lerp(Color(.10,.25,.30),smoothstep(-.2,.72,h))
    if h>.40:
     var stripe:=.5+.5*sin(float(sec[0])*74.+a*2.1)
     c=c.lerp(Color(.025,.095,.12),stripe*.73)
    cs.append(c)
   tri(b,pts[0],pts[1],pts[2],cs[0],cs[1],cs[2])
   tri(b,pts[0],pts[2],pts[3],cs[0],cs[2],cs[3])
 # End caps and pigmented caudal lobes. Fork notch is a real empty space.
 for cap in [0,sections.size()-1]:
  var sec:Array=sections[cap]
  for k in 12:
   var a:=TAU*k/12.;var z:=float(sec[0])
   var p:=Vector3(cos(a)*float(sec[1]),sin(a)*float(sec[2]),z)
   a+=TAU/12.
   var q:=Vector3(cos(a)*float(sec[1]),sin(a)*float(sec[2]),z)
   fin(b,Vector3(0,0,z),p,q,Color(.12,.24,.26))
 var fin_col:=Color(.105,.225,.25)
 for sign_y in [-1.,1.]:
  var yy:=float(sign_y)
  var joint:=Vector3(0,.013*yy,.37)
  var tip:=Vector3(0,.151*yy,.553)
  var notch:=Vector3(0,.041*yy,.464)
  fin(b,joint,tip,notch,fin_col)
  fin(b,joint,notch,Vector3(0,0,.411),fin_col)
 for side in [-1.,1.]:
  var x:=float(side)
  fin(b,Vector3(x*.077,.005,-.27),Vector3(x*.172,-.035,-.109),Vector3(x*.079,-.025,-.16),fin_col)
  # Side-set eyes: slightly convex silver limbus and black pupil.
  var eye:=Vector3(x*.060,.021,-.375)
  for j in 8:
   var ang:=TAU*j/8.
   var n:=Vector3(0,.017*cos(ang),.018*sin(ang))
   ang+=TAU/8.
   var n2:=Vector3(0,.017*cos(ang),.018*sin(ang))
   fin(b,eye+n,eye+n2,eye+Vector3(x*.007,0,0),Color(.41,.46,.38))
   var pupil:=eye+Vector3(x*.008,0,-.002)
   fin(b,pupil+n*.63,pupil+n2*.63,pupil+Vector3(x*.001,0,0),Color(.008,.018,.021))
 for f in [[-.17,.105,-.113,.205,.014,.095],[.132,.079,.176,.138,.244,.059],[.112,-.079,.174,-.127,.248,-.052]]:
  fin(b,Vector3(0,f[1],f[0]),Vector3(0,f[3],f[2]),Vector3(0,f[5],f[4]),fin_col)
 for i in 4:
  var z:=.241+.031*i
  var h:=.059-.009*i
  for side in [-1.,1.]:
   fin(b,Vector3(0,side*h,z),Vector3(0,side*(h+.019),z+.008),Vector3(0,side*(h-.003),z+.027),fin_col)
 return b.commit()

static func tri(b:SurfaceTool,a:Vector3,c:Vector3,d:Vector3,ca:Color,cc:Color,cd:Color) -> void:
 var n:=(c-a).cross(d-a).normalized()
 for pair in [[a,ca],[c,cc],[d,cd]]:
  b.set_normal(n);b.set_color(pair[1]);b.add_vertex(pair[0])

static func fin(b:SurfaceTool,a:Vector3,c:Vector3,d:Vector3,col:Color) -> void:
 tri(b,a,c,d,col,col,col)
