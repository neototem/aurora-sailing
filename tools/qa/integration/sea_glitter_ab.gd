extends SceneTree
## Native A/B: launch from a real Forward+ session with -- --qa and set
## AURORA_GLITTER_OUTPUT to an existing directory. Errors/missing GPU are fatal.
## Both frames use the same High-tier material, render settings, simulation and
## legal bow camera; only the solar/moon glitter model changes. No substitute art.
var game
var out_dir: String
var failures := 0

func _initialize() -> void:
 call_deferred("run")

func run() -> void:
 var profile_only:=OS.get_cmdline_user_args().has("--profiles-only")
 if not OS.get_cmdline_user_args().has("--qa") or (not profile_only and (DisplayServer.get_name()=="headless" or RenderingServer.get_rendering_device()==null or RenderingServer.get_current_rendering_method()!="forward_plus")):
  printerr("Real graphical device and -- --qa required; no visual pass.")
  quit(2);return
 out_dir=OS.get_environment("AURORA_GLITTER_OUTPUT")
 if not profile_only and (out_dir.is_empty() or not DirAccess.dir_exists_absolute(out_dir)):
  printerr("AURORA_GLITTER_OUTPUT must be an existing directory.")
  quit(2);return
 change_scene_to_file("res://main.tscn");await scene_changed
 game=current_scene;game.set_process(false);game.hidden=true;game.instruments()
 for tier in [0,1,2,1,0,2]:
  game.quality=tier;game.apply_quality()
  if game.water.mat.get_shader_parameter("spectral_glitter")!=(tier==2):
   printerr("Incorrect glint profile: ",tier);quit(1);return
 if profile_only:
  print("GLITTER_PROFILES_OK: 6 live scene quality switches; no pixels rendered or claimed")
  for player in game.sound.voices.values():player.stop()
  game.queue_free();await process_frame
  quit(0);return
 for scenario in [["calm-dawn",0,0],["breeze-sunset",2,1],["breeze-moon",3,1]]:
  game.light_mode=scenario[1];game.nav.select_weather(scenario[2],true)
  game.camera.choose(1)
  # Point the playable bow camera along the incoming illumination azimuth.
  # Settle from the exact player station, not a synthetic sky/ocean test.
  game.drive(1./60.,0.,0.)
  for i in 90:
   var d:Vector3=game.sky.direction
   game.camera.orbit=wrapf(atan2(d.x,-d.z)-game.nav.heading,-PI,PI)
   game.camera.tilt=-.03
   game.drive(1./60.,0.,0.)
  await pair(scenario[0])
 for player in game.sound.voices.values():player.stop()
 game.queue_free();await process_frame
 print("GLITTER_AB ",RenderingServer.get_video_adapter_name()," failures=",failures)
 quit(0 if failures==0 else 1)

func frame(toggle:bool) -> Image:
 game.water.mat.set_shader_parameter("spectral_glitter",toggle)
 for i in 8:
  await process_frame
  await RenderingServer.frame_post_draw
 return root.get_texture().get_image()

func pair(tag:String) -> void:
 var pose:Transform3D=game.camera.global_transform
 var clock:float=game.nav.time
 var a:=await frame(false);var b:=await frame(true);var repeat:=await frame(false)
 if a==null or a.is_empty() or b==null or b.is_empty() or repeat==null or repeat.is_empty():
  failures+=1;printerr("Missing native readback ",tag);return
 if a.get_size()!=b.get_size() or a.get_size()!=repeat.get_size() or pose!=game.camera.global_transform or clock!=game.nav.time:
  failures+=1;printerr("Mismatched A/B state ",tag);return
 for item in [[a,"legacy"],[b,"spectrum"]]:
  if item[0].save_png(out_dir.path_join(tag+"-"+item[1]+".png"))!=OK:
   failures+=1;printerr("Cannot save native capture ",tag);return
 var changed:=0;var baseline_noise:=0;var samples:=0
 for y in range(0,a.get_height(),3):
  for x in range(0,a.get_width(),3):
   var p:=a.get_pixel(x,y);var q:=b.get_pixel(x,y);var r:=repeat.get_pixel(x,y)
   if maxi(absi(p.r8-q.r8),maxi(absi(p.g8-q.g8),absi(p.b8-q.b8)))>=2:changed+=1
   if maxi(absi(p.r8-r.r8),maxi(absi(p.g8-r.g8),absi(p.b8-r.b8)))>=2:baseline_noise+=1
   samples+=1
 print("GLITTER_AB ",tag," pixels/3x3=",samples," changed=",changed," repeat_noise=",baseline_noise," t=",clock)
 if changed<=baseline_noise+3:
  failures+=1;printerr("No repeatable optical signal above native scene noise: ",tag)
