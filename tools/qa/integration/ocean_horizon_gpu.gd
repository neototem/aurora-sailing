extends SceneTree
## Native geometry coverage test, not an artistic screenshot. Draws the actual
## production mesh in a diagnostic colour to distinguish sky from distant water.
## godot --path . --resolution 960x540 --audio-driver Dummy --fixed-fps 60 \
##   --script res://tools/qa/integration/ocean_horizon_gpu.gd -- --qa
const OCEAN=preload("res://code/ocean.gd")
func _initialize():call_deferred("run")
func run():
 if DisplayServer.get_name()=="headless":printerr("Needs graphical renderer");quit(2);return
 change_scene_to_file("res://main.tscn");await scene_changed
 var game=current_scene
 game.set_process(false);game.hidden=true;game.ui.visible=false
 var flag:=StandardMaterial3D.new()
 flag.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 flag.cull_mode=BaseMaterial3D.CULL_DISABLED;flag.albedo_color=Color(1,0,1)
 game.water.plane.material_override=flag
 var camera:Camera3D=game.camera
 camera.fov=18.
 var worst:=0;var cases:=0
 for h:float in [4.,125.,320.]:
  var eye:=Vector3(0.,h,-25.)
  camera.look_at_from_position(eye,eye+Vector3(.4,-.014,-1.),Vector3.UP)
  for i in 3:
   await process_frame;await RenderingServer.frame_post_draw
  var img:=root.get_texture().get_image()
  if img==null or img.is_empty():printerr("No native readback");quit(2);return
  var viewport_size:=root.get_visible_rect().size
  var px:=img.get_size()
  var dip:=sqrt(2.*h/OCEAN.SEA_RADIUS)
  var cols:=[]
  for t:float in [.08,.25,.5,.75,.92]:
   var x:=int(t*px.x);var ideal:=-1;var actual:=-1
   for y in px.y:
    var at:=Vector2((x+.5)/px.x,(y+.5)/px.y)*viewport_size
    var v:=camera.project_ray_normal(at)
    if ideal<0 and -v.y>=dip*Vector2(v.x,v.z).length():ideal=y
    var c:=img.get_pixel(x,y)
    if actual<0 and c.r>.6 and c.b>.6 and c.g<.4:actual=y
   if actual<0 or ideal<0:printerr("No horizon at ",h," m / ",t);quit(1);return
   worst=maxi(worst,absi(actual-ideal));cases+=1;cols.append([ideal,actual])
  print("HORIZON_ROWS eye ",h," m [geometric, raster] ",cols)
 for player in game.sound.voices.values():player.stop()
 game.queue_free();await process_frame
 print("OCEAN_HORIZON_GPU ",cases," columns; maximum pixel error ",worst)
 quit(0 if worst<=2 else 1)
