extends SceneTree
## Real GPU proof from the playable scene, not a mock. Run with -- --qa.
## Optional AURORA_CAPTURE_PREFIX specifies an existing output directory + basename.
## godot --path . --resolution 960x540 --fixed-fps 60 --audio-driver Dummy --script res://tools/qa/integration/ocean_frames.gd -- --qa

var game
var prefix := ""

func _initialize() -> void:
 call_deferred("run")

func snap(tag: String) -> bool:
 for i in 4:
  await process_frame
  await RenderingServer.frame_post_draw
 var image:=root.get_texture().get_image()
 if image==null or image.is_empty():
  printerr("No viewport readback: ",tag)
  return false
 var path:=prefix+"-"+tag+".png"
 if image.save_png(path)!=OK:
  printerr("Cannot write water frame: ",path)
  return false
 print("OCEAN_FRAME ",ProjectSettings.globalize_path(path)," ",image.get_size()," mirror ",game.water.mirror.size)
 return true

func run() -> void:
 if not OS.get_cmdline_user_args().has("--qa") or DisplayServer.get_name()=="headless":
  printerr("Ocean frames require a real display/rendering device and -- --qa")
  quit(2)
  return
 prefix=OS.get_environment("AURORA_CAPTURE_PREFIX")
 if prefix.is_empty(): prefix="user://ocean-proof"
 change_scene_to_file("res://main.tscn")
 await scene_changed
 game=current_scene
 game.set_process(false)
 game.hidden=true
 game.instruments()
 for i in 120: game.drive(1./60.,0.,0.)
 if not await snap("morning-exterior"):
  quit(1)
  return
 # Keep the camera's acceleration/state identical to the original deck shot,
 # even though this targeted pass captures only the subsequent heavy water.
 game.light_mode=1
 game.camera.choose(2)
 game.camera.orbit=-.22
 game.camera.tilt=.12
 game.camera.zoom=1.10
 for i in 120: game.drive(1./60.,0.,0.)
 game.light_mode=2
 game.nav.select_weather(2)
 game.camera.choose(0)
 game.camera.orbit=.06
 for i in 600: game.drive(1./60.,0.,0.)
 game.sky.storm_light(game.nav.time,game.nav.storm,0.,0.)
 var ok: bool=await snap("storm-exterior")
 quit(0 if ok else 1)
