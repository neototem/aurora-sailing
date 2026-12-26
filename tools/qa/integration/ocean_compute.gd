extends SceneTree
## GPU-only integration for the original 512x512 Kelvin compute tank.
## Requires Forward+/Vulkan, never invokes GPU readback from production code.
## godot --path . --resolution 640x360 --audio-driver Dummy --script res://tools/qa/integration/ocean_compute.gd
const OCEAN=preload("res://code/ocean.gd")
const WAKE=preload("res://code/wake.gd")
var water
var wake
var cam: Camera3D
var data: PackedByteArray
var errors: Array[String]=[]

func check(ok: bool, why: String) -> void:
 if not ok: errors.append(why)

func _initialize():
 call_deferred("run")

func frame():
 await process_frame
 await RenderingServer.frame_post_draw

func _read(index: int):
 data=wake.rd.texture_get_data(wake.fields[index],0)

func snapshot() -> PackedByteArray:
 RenderingServer.call_on_render_thread(_read.bind(wake.cursor))
 RenderingServer.force_sync()
 return data

func draw(t: float, center: Vector2, fwd: Vector2, speed: float, quality: int):
 wave_parameters(center,fwd)
 water.advance(t,1.)
 wake.simulate(t,center,fwd,speed,.28,.11,quality)
 water.update_view(cam,center,fwd,speed)

func wave_parameters(center: Vector2,fwd: Vector2):
 cam.position=Vector3(center.x,7.6,center.y)+Vector3(-fwd.x*24.,0.,-fwd.y*24.)
 cam.look_at(Vector3(center.x,0.,center.y),Vector3.UP)

func run():
 if RenderingServer.get_rendering_device()==null:
  printerr("Kelvin test needs a real RenderingDevice")
  quit(2)
  return
 var world:=Node3D.new()
 root.add_child(world)
 water=OCEAN.new()
 world.add_child(water)
 water.quality(1)
 wake=WAKE.new()
 world.add_child(wake)
 wake.configure(water.mat)
 var source:RDShaderSPIRV=wake.SOLVER.get_spirv()
 check(source.compile_error_compute.is_empty(),"Kelvin SPIR-V failed")
 var sun:=DirectionalLight3D.new()
 world.add_child(sun)
 sun.rotation_degrees=Vector3(-52.,-40.,0.)
 cam=Camera3D.new()
 world.add_child(cam)
 cam.current=true
 cam.far=3000.
 water.mat.set_shader_parameter("panorama",load("res://art/kloofendal_48d_partly_cloudy_puresky.hdr"))
 water.mat.set_shader_parameter("squall_clouds",load("res://art/squall.hdr"))
 water.mat.set_shader_parameter("to_sun",Vector3(.49,.81,.31).normalized())
 water.mat.set_shader_parameter("sun_color",Vector3(1.2,1.12,1.))
 water.mat.set_shader_parameter("use_mirror",false)
 water.mirror.render_target_update_mode=SubViewport.UPDATE_DISABLED
 # Start the real drawable in Economy. No field, pipeline or hidden attempt.
 for i in 4:
  draw(4.8+i/60.,Vector2.ZERO,Vector2.UP,0.,0)
  await frame()
 check(not wake.allocation_requested and not wake.prepared and not wake.active,"Economy requested a GPU wake")
 check(not wake.kernel.is_valid() and not wake.fields[0].is_valid() and not wake.fields[1].is_valid(),"Economy allocated a dormant tank")
 draw(4.95,Vector2.ZERO,Vector2.UP,0.,1)
 for i in 4: await frame()
 check(wake.allocation_requested,"quality promotion did not request a compute tank")
 if not wake.prepared:
  printerr("Kelvin GPU pipeline did not prepare")
  quit(1)
  return
 var p:=Vector2.ZERO
 for i in 12:
  var t:=5.+i/60.
  var fwd:=Vector2(.11*i/12.,-1.).normalized()
  p+=fwd*(5./60.)
  draw(t,p,fwd,5.,1)
 await frame()
 check(wake.active and water.mat.get_shader_parameter("wake_on")==true,"compute not active")
 var before:=snapshot().duplicate()
 check(before.size()==512*512*8,"unexpected GPU data size")
 var peak_h:=0.
 var peak_foam:=0.
 var peak_air:=0.
 var wet_cells:=0
 if before.size()==512*512*8:
  for i in range(0,before.size(),8):
   var h:=before.decode_half(i)
   var v:=before.decode_half(i+2)
   var foam:=before.decode_half(i+4)
   var air:=before.decode_half(i+6)
   if not (is_finite(h) and is_finite(v) and is_finite(foam) and is_finite(air)):
    check(false,"nonfinite Kelvin field")
    break
   peak_h=maxf(peak_h,absf(h))
   peak_foam=maxf(peak_foam,foam)
   peak_air=maxf(peak_air,air)
   if foam>.05: wet_cells+=1
 check(peak_h>.015 and peak_foam>.08 and peak_air>.08 and wet_cells>100,"empty computed wake")
 var last:float=wake.last_time
 var stage:float=wake.stage
 var active_field:int=wake.cursor
 var old_anchor:Vector2=wake.anchor
 var shift:=Vector2(1000.,-1000.)
 water.translate_domain(shift)
 wake.translate_domain(shift)
 p-=shift
 check(wake.anchor==old_anchor-shift and water.mat.get_shader_parameter("wake_anchor")==wake.anchor,"visible compute texture address rebase")
 check(snapshot()==before,"rebase mutated computed wake texels")
 # No dispatch/decay while clock is paused.
 wake.simulate(last,p,wake.last_forward,5.,.28,.11,1)
 check(wake.cursor==active_field and wake.stage==stage,"paused wake dispatched")
 draw(last+1./60.,p+wake.last_forward/12.,wake.last_forward,5.,1)
 await frame()
 check(wake.stage>stage and wake.stage<stage+.05 and wake.cursor!=active_field,"post-rebase compute tank reset or stopped")
 check(snapshot()!=before,"moving solver no longer updates")
 # Economy uses the deterministic analytic fallback. Wake rendering can
 # be re-enabled without a stale sampler or dispatch.
 wake.simulate(last+1./60.,p,wake.last_forward,5.,0.,0.,0)
 check(not wake.active and water.mat.get_shader_parameter("wake_on")==false,"economy failed to use fallback")
 wake.simulate(last+2./60.,p,wake.last_forward,5.,0.,0.,1)
 await frame()
 check(wake.active and water.mat.get_shader_parameter("wake_on")==true,"compute wake failed to recover")
 print("KELVIN_GPU ",RenderingServer.get_video_adapter_name()," peaks H/foam/air=",peak_h,"/",peak_foam,"/",peak_air," wet cells=",wet_cells," stage=",stage," mirror=",water.mirror.size)
 var prefix:=OS.get_environment("AURORA_CAPTURE_PREFIX")
 if not prefix.is_empty():
  var im:=root.get_texture().get_image()
  if im!=null and not im.is_empty(): im.save_png(prefix+"-compute.png")
 world.queue_free()
 await process_frame
 await create_timer(.2).timeout
 if errors.is_empty():
  print("OCEAN_COMPUTE_OK zero-allocation Economy startup, promoted, dispatched, finite, rebase, pause, economy, restart")
  quit(0)
 else:
  printerr(errors)
  quit(1)
