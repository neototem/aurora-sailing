extends SceneTree
## Actual game scene and real FFT volumes. Accelerates positions, not 2,560 km
## of elapsed sailing time, and calls the production floating-origin transaction.
## godot --headless --path . --script res://tools/qa/integration/ocean_expanse.gd -- --qa
const OCEAN=preload("res://code/ocean.gd")
var failures:=0
var probes:=0
var worst_height:=0.
var worst_offset:=0.
var worst_angle:=0.

func check(ok:bool,why:String):
 probes+=1
 if not ok:
  if failures<10:printerr(why)
  failures+=1

func _initialize():call_deferred("run")

# The far paraboloid is separable in x/z, so these linear interpolants are
# exactly the height of the two actual triangles, not an analytic ideal.
func sag_axis(x:float,t:PackedFloat64Array) -> float:
 var hi:=clampi(t.bsearch(x),1,t.size()-1)
 var a:=t[hi-1];var b:=t[hi]
 return -lerpf(a*a,b*b,inverse_lerp(a,b,x))/(2.*OCEAN.SEA_RADIUS)

func check_grid(water):
 for res:int in [196,286,420]:
  var mesh:ArrayMesh=water.grid(res)
  check(mesh.surface_get_array_len(0)==(res+1)*(res+1),"grid vertex budget changed")
  check(mesh.surface_get_array_index_len(0)==res*res*6,"grid triangle budget changed")
  var t:=PackedFloat64Array()
  for j in range(res/2+1):
   var u:=float(2*j)/res
   var x:=OCEAN.grid_station(u);t.append(x)
   var old:=35.*u+135.*pow(u,3)+314.*pow(u,7)+2180.*pow(u,17)
   if old<=256.:check(x==old,"near lattice changed")
   if j>0:check(t[j]>t[j-1],"folded outer ocean")
  check(absf(t[-1]-80000.)<.01,"wrong grid radius")
  for h:float in [.82,4.,12.,125.,320.]:
   for heading:float in [.0,.21,.52,PI*.25]:
    var slope:=-INF
    var dx:=cos(heading);var dz:=sin(heading)
    var hit:=0.
    for projection:float in [dx,dz]:
     if projection<1.e-8:continue
     for edge in t:
      var d:=edge/projection
      if d<1000. or d>80000. or d*maxf(dx,dz)>80000.:continue
      var y:=sag_axis(d*dx,t)+sag_axis(d*dz,t)
      var v:=(y-h)/d
      if v>slope:slope=v;hit=d
    var exact:=sqrt(2.*h/OCEAN.SEA_RADIUS)
    var angle:=rad_to_deg(absf(atan(slope)+atan(exact)))
    worst_angle=maxf(worst_angle,angle)
    check(angle<.008 and hit<79000.,"horizon visibly faceted or ends at edge: "+str([h,heading,angle,hit]))

func run():
 change_scene_to_file("res://main.tscn")
 await scene_changed
 var game=current_scene
 game.set_process(false)
 var water=game.water;var nav=game.nav
 check_grid(water)
 check(game.camera.far>=80000. and water.flip.far==243.,"public/mirror clipping")
 var total:=Vector2i.ZERO
 var home:Vector2=nav.pos
 var n:=0
 var min_mass:=1.;var max_mass:=-1.
 for leg:Vector2i in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]:
  for j in (1024 if leg.x else 256):
   n+=1;var shift:=leg*1000
   nav.pos+=Vector2(shift)
   var p:Vector2=nav.pos+Vector2(3.125,-2.375)
   water.advance(0.625*n,.84)
   water.update_wake(nav.pos,Vector2.UP,5.)
   var region:Vector3=water.water_mass(water.domain_x+nav.pos.x,water.domain_z+nav.pos.y)
   min_mass=minf(min_mass,region.x);max_mass=maxf(max_mass,region.x)
   var before:float=water.surface(p.x,p.y)
   var wet:float=water.skin_height(p,Vector3(3.125,0.,-2.375),.91,nav.pos)
   var wake_state:Vector2=water.last_stern
   # Keep encounter coordinates local on each accelerated leg. This exercises
   # an existing school and seeded wrack, not fresh wildlife spawned after shift.
   game.marine.begin(float(n),nav.pos,Vector2.UP)
   var school:Vector2=game.marine.anchor
   var key:Vector2i=game.flora.domain_cell+Vector2i(((nav.pos+game.flora.domain_tail)/game.flora.CELL).floor())
   var site:=[Vector2(19.5,13.25),0.,1.,0,Color.WHITE,key]
   var plant:Vector2=game.flora.site_position(site)
   game.wake.anchor=(nav.pos*4.).round()*.25
   var wake_anchor:Vector2=game.wake.anchor
   game.recenter()
   total+=shift
   check(region.distance_to(water.water_mass(water.domain_x+nav.pos.x,water.domain_z+nav.pos.y))<.000001,"water mass jumped at kilometre shift")
   if n%64==0:
    water.update_view(game.camera,nav.pos,Vector2.UP,5.)
    var published:Vector3=water.mat.get_shader_parameter("offshore_optical_gradient")
    check(published.distance_to(region)<.000001,"public view did not publish the current water province")
   var q:=p-Vector2(shift)
   var error:=maxf(absf(water.surface(q.x,q.y)-before),absf(water.skin_height(q,Vector3(3.125,0.,-2.375),.91,nav.pos)-wet))
   worst_height=maxf(worst_height,error)
   check(error<.002,"FFT surface or wet hull jumped")
   check(nav.log_distance==total and nav.pos.distance_to(home)<.001,"voyage/near coordinate lost")
   check(game.marine.anchor.distance_to(school-Vector2(shift))<.001 and game.flora.site_position(site).distance_to(plant-Vector2(shift))<.001,"wildlife lost local continuity")
   check(water.last_stern.distance_to(wake_state-Vector2(shift))<.001 and game.wake.anchor==wake_anchor-Vector2(shift),"wake address jumped")
   for k in 3:
    var period:float=OCEAN.SIZE[k]
    var ideal:=Vector2(fposmod(float(total.x),period),fposmod(float(total.y),period))
    var err:float=water.offsets[k].distance_to(ideal)
    worst_offset=maxf(worst_offset,err)
    check(err<.0001 and water.mat.get_shader_parameter(OCEAN.SHIFT_UNIFORMS[k])==water.offsets[k],"FFT phase accumulated rounding error")
 check(max_mass-min_mass>1.6 and min_mass>=-1. and max_mass<=1.,"passage lacks bounded water mass variation")
 check(total==Vector2i.ZERO and nav.log_distance==Vector2i.ZERO,"loop did not close")
 for player in game.sound.voices.values():player.stop()
 game.queue_free();await process_frame
 if failures==0:
  print("OCEAN_EXPANSE_OK ",probes," checks; 2560 km accelerated, 2560 signed rebases; 1024 km easting; max contact step ",worst_height," m; FFT reference ",worst_offset," m; max sampled horizon dip error ",worst_angle," degrees; offshore mass range ",min_mass,"..",max_mass)
 quit(0 if failures==0 else 1)
