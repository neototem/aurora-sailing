extends SceneTree
## Real Forward+ regression for a rapid weather/time transition at the helm.
## godot --path . --resolution 768x432 --fixed-fps 60 --audio-driver Dummy \
##   --script res://tools/qa/integration/night_probe.gd -- --qa
## Optional AURORA_NIGHT_CAPTURE: absolute filename prefix for proof PNGs.
var game
var failures: Array[String] = []
var prefix := OS.get_environment("AURORA_NIGHT_CAPTURE")

func _initialize() -> void: call_deferred("run")

func frames(n:int) -> void:
 for i in n:
  await process_frame
  await RenderingServer.frame_post_draw

func tick(seconds:float) -> void:
 for i in roundi(seconds*15.): game.drive(1./15.,0.,0.)

func measure(label_:String,n:int) -> float:
 await frames(n)
 var im:=root.get_texture().get_image()
 if im==null or im.is_empty():
  failures.append("Missing frame: "+label_)
  return -1.
 if not prefix.is_empty() and im.save_png(prefix+"-"+label_+".png")!=OK:
  failures.append("Could not save "+label_)
 # The upper-left canvas is far from the oil lamps. Its indirect light
 # should not suddenly collapse while the same frozen moonlit view settles.
 var v:=0.
 var count:=0
 for y in range(roundi(.02*im.get_height()),roundi(.20*im.get_height()),3):
  for x in range(roundi(.02*im.get_width()),roundi(.37*im.get_width()),3):
   v+=im.get_pixel(x,y).get_luminance()
   count+=1
 return v/maxi(count,1)

func run() -> void:
 if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
  printerr("Night probe requires a drawable Forward+ viewport, not headless.")
  quit(2);return
 change_scene_to_file("res://main.tscn")
 await scene_changed
 game=current_scene
 game.set_process(false);game.paused=false;game.hidden=true;game.instruments();game.ui.visible=false
 game.light_mode=1;game.nav.select_weather(0,true);game.drive(.067,0.,0.)
 await frames(10)
 game.light_mode=0;game.nav.select_weather(1,true);game.camera.choose(0)
 tick(.66);await measure("dawn-exterior",3)
 game.light_mode=1;game.camera.choose(2)
 game.camera.orbit=-.22;game.camera.tilt=.12;game.camera.zoom=1.10
 tick(.40);await measure("day-deck",3)
 game.light_mode=3;game.nav.select_weather(0,true);game.camera.choose(2)
 game.camera.orbit=-.17;game.camera.tilt=.04;game.camera.zoom=.96
 tick(.27)
 var early:=await measure("night4",4)
 var settled:=await measure("night16",12)
 if settled<=.015 or absf(early-settled)>.075:
  failures.append("Moonlit canvas retained day irradiance or went black.")
 game.nav.select_weather(2,true);game.camera.choose(2)
 game.camera.orbit=-.17;game.camera.tilt=.04;game.camera.zoom=.96
 tick(.60)
 game.sky.storm_light(game.nav.time,game.nav.storm,0.,0.)
 var squall:=await measure("night-storm",10)
 game.sky.storm_light(game.nav.time,game.nav.storm,.70,game.nav.heading+.3)
 var flash:=await measure("night-flash",3)
 if flash<squall+.04:
  failures.append("Squall lightning no longer lights the sail.")
 # Returning to the dormant night material at a frozen simulation time
 # must restore its sky clock/flash and preserve the one real star atlas.
 var star_atlas:Texture2D=game.sky.catalog
 game.light_mode=1;game.draw_world(0.);game.light_mode=3;game.draw_world(0.)
 if game.sky.sky_material.get_shader_parameter("stars")!=star_atlas or not game.dark:
  failures.append("Night re-entry lost lamps or star atlas.")
 for player in game.sound.voices.values():player.stop()
 print("NIGHT_PROBE early=%.4f settled=%.4f squall=%.4f flash=%.4f" % [early,settled,squall,flash])
 game.queue_free()
 await process_frame
 await create_timer(.15).timeout
 for failure in failures: printerr(failure)
 quit(0 if failures.is_empty() else 1)
