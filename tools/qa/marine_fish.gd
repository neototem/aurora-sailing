extends SceneTree
## Run: godot --headless --path . --script res://tools/qa/marine_fish.gd
## Or render the actual integrated main scene: set AURORA_MARINE_CAPTURE to a
## local image prefix, omit --headless and use the game's Forward+ renderer.
const Fish=preload("res://code/marine_life.gd")
var errors:=0
func _initialize() -> void:
 call_deferred("start")
func check(ok:bool,msg:String) -> void:
 if not ok: push_error(msg);errors+=1
func start() -> void:
 var fish:=Fish.new()
 root.add_child(fish)
 var m:=ShaderMaterial.new()
 m.shader=load("res://shaders/water.gdshader")
 var boat:=Vector2.ZERO;var fwd:=Vector2(0,-1)
 fish.update_school(4.83,boat,fwd,5.,0.,2,m)
 check(fish.school.visible_instance_count==28,"Ultra school count")
 check(fish.school.mesh.get_surface_count()==1,"one surface/draw")
 check(fish.school.mesh.surface_get_array_len(0)>420,"real annuli & fins")
 check(fish.visibility>.95 and fish.depth>1.0,"initial school beneath water")
 var cen:=fish.center;var a:=fish.anchor
 var rel:=fish.school.get_instance_transform(1)
 fish.update_school(4.83,boat+Vector2(14,2),-fwd,6.,0.,2,m)
 check(fish.center==cen and fish.school.get_instance_transform(1)==rel,"pause froze fish")
 fish.update_school(5.,boat,-fwd,6.,0.,2,m)
 check(fish.anchor==a and fish.center.distance_to(cen)<.24,"turn did not tether school to boat")
 fish.update_school(5.1,boat,fwd,5.,0.,0,m)
 check(fish.capture.size.x==192 and fish.school.visible_instance_count==18,"economy budget")
 fish.update_school(6.,boat,fwd,5.,1.,0,m)
 check(fish.visibility<.001,"squall hid deep shoal")
 fish.update_school(68.,boat,fwd,5.,0.,1,m)
 check(fish.visibility<.001 and fish.sequence==0,"real gap between encounters")
 fish.update_school(201.,boat+Vector2(20.,-98.),fwd,5.,0.,1,m)
 check(fish.sequence==1 and fish.anchor.distance_to(a)>70.,"new independent school")
 fish.free()
 if errors:
  quit(2);return
 print("MARINE PASS: 8 scenarios; geometry, pause, hull independence, capture budget, storm, sparse respawn")
 var prefix:=OS.get_environment("AURORA_MARINE_CAPTURE")
 if prefix=="": quit();return
 change_scene_to_file("res://main.tscn")
 await scene_changed
 var game=current_scene
 game.set_process(false);game.hidden=true;game.instruments()
 var shoal=game.get_node_or_null("Shoal")
 if shoal==null: push_error("Include the main.gd and water hooks before image QA");quit(2);return
 game.nav.select_weather(0,true)
 game.drive(.033,0.,0.)
 var middle:=Vector3(shoal.center.x,-.75,shoal.center.y)
 # Deck-height witness lens beside the ship, not a fish-specific emissive mask.
 game.camera.fov=53.
 game.camera.look_at_from_position(middle+Vector3(1.1,4.5,3.3),middle,Vector3.UP)
 game.water.update_view(game.camera,game.nav.pos,game.nav.fwd,game.nav.speed)
 for i in 5:
  await process_frame;await RenderingServer.frame_post_draw
 var atlas_img:Image=shoal.capture.get_texture().get_image()
 var rc:=atlas_img.save_png(prefix+"-atlas.png")
 check(rc==OK and not atlas_img.is_empty(),"atlas captured")
 await snap(prefix+"-water-on.png")
 game.water.mat.set_shader_parameter("marine_visibility",0.)
 await snap(prefix+"-water-off.png")
 quit(2 if errors else 0)
func snap(path:String) -> void:
 for i in 3:
  await process_frame;await RenderingServer.frame_post_draw
 var img:=root.get_texture().get_image()
 check(img!=null and not img.is_empty() and img.save_png(path)==OK,"capture "+path)
 print("MARINE CAPTURE ",path)
