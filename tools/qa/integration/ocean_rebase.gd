extends SceneTree
## Checks the reconciled six-train CPU/FFT contract using the actual ocean assets.
## godot --headless --path . --script res://tools/qa/integration/ocean_rebase.gd
const OCEAN=preload("res://code/ocean.gd")
const WAKE=preload("res://code/wake.gd")
var errors: Array[String]=[]

func check(ok: bool, why: String) -> void:
 if not ok: errors.append(why)

func _initialize():
 call_deferred("run")

func run():
 var ocean=OCEAN.new()
 root.add_child(ocean)
 ocean.advance(5.12,1.1)
 ocean.update_wake(Vector2(753.,25.),Vector2.RIGHT,5.)
 ocean.advance(5.81,1.1)
 var center:=Vector2(756.45,25.)
 ocean.update_wake(center,Vector2.RIGHT,5.)
 var sample: Array[Vector2]=[]
 var h: PackedFloat64Array=[]
 var skin: PackedFloat64Array=[]
 for i in 17:
  for j in 11:
   var p:=center+Vector2(i*1.23-9.2,j*.63-2.7)
   sample.append(p)
   h.append(ocean.surface(p.x,p.y))
   skin.append(ocean.skin_height(p,Vector3(p.y-center.y,0.,center.x-p.x),.91))
 var prev: PackedVector4Array=ocean.track.duplicate()
 var delta:=Vector2(1000.,-1000.)
 var shifts:=0
 var worst_wave:=0.
 var worst_skin:=0.
 # Signed rebases, including repeated modulo wrap and recent wake deposits.
 for rep in 13:
  ocean.translate_domain(delta)
  shifts+=1
  center-=delta
  for i in sample.size():
   var p:=sample[i]-delta*shifts
   var wave:float=ocean.surface(p.x,p.y)
   var wet:float=ocean.skin_height(p,Vector3(p.y-center.y,0.,center.x-p.x),.91)
   worst_wave=maxf(worst_wave,absf(wave-h[i]))
   worst_skin=maxf(worst_skin,absf(wet-skin[i]))
   check(absf(wave-h[i])<.012 and absf(wet-skin[i])<.012,"waterline or ocean jumped on rebase")
  var s:Vector4=ocean.track[2]
  check(s.distance_to(prev[2]-Vector4(delta.x*shifts,delta.y*shifts,0.,0.))<.002,"old track stamp changed during recenter")
  ocean.update_wake(center,Vector2.RIGHT,5.)
  check(ocean.track[2].distance_to(s)<.001,"next draw mistook origin shift for teleport")
  check(ocean.mat.get_shader_parameter("detail_origin")==ocean.detail_origin,"detail uniform not synchronized")
 check(ocean.long_waves.size()==6 and ocean.mat.get_shader_parameter("long_waves")==ocean.long_waves,"CPU/shader long-train contract")
 for i in 3:
  check(ocean.mat.get_shader_parameter(ocean.SHIFT_UNIFORMS[i])==ocean.offsets[i],"FFT phase not synchronized")
 # Keep wake address, state and CPU time intact across a floating-origin shift.
 var wake=WAKE.new()
 wake.material=ocean.mat
 wake.anchor=Vector2(756.5,25.)
 wake.last_pos=Vector2(756.61,25.)
 wake.last_time=5.81
 wake.translate_domain(delta)
 check(wake.anchor==Vector2(-243.5,1025.) and wake.last_pos.distance_to(Vector2(-243.39,1025.))<.001 and wake.last_time==5.81,"Kelvin rebase changed physical state")
 check(ocean.mat.get_shader_parameter("wake_anchor")==wake.anchor,"Kelvin shader address lagged")
 wake.free()
 ocean.queue_free()
 await process_frame
 if errors.is_empty():
  print("OCEAN_REBASE_OK ",sample.size()*shifts," probes across ",shifts," rebases, height max error ",worst_wave,", skin max error ",worst_skin)
  quit(0)
 else:
  printerr(errors.size()," failures; ",errors.slice(0,8))
  quit(1)
