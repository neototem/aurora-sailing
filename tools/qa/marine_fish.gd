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
 var shift:=Vector2(1000.,-1000.)
 fish.update_school(203.,boat+Vector2(20.,-98.),fwd,5.,0.,1,m)
 var before:=fish.center
 var old_anchor:=fish.anchor
 var region:Vector4=m.get_shader_parameter("marine_region")
 var snapshot:=fish.school.get_instance_transform(0)
 fish.translate_domain(shift)
 var rebased:Vector4=m.get_shader_parameter("marine_region")
 check(fish.center.is_equal_approx(before-shift) and fish.anchor.is_equal_approx(old_anchor-shift),"subtract kilometre from the live school")
 check(Vector2(rebased.x,rebased.y).is_equal_approx(Vector2(region.x,region.y)-shift),"matching optics rebase without frame delay")
 check(snapshot==fish.school.get_instance_transform(0),"rebase preserves the captured geometry")
 fish.free()
 if errors:
  quit(2);return
 print("MARINE PASS: geometry, pause, hull independence, capture budget, storm, sparse respawn, floating origin")
 var prefix:=OS.get_environment("AURORA_MARINE_CAPTURE")
 if prefix=="": quit();return
 change_scene_to_file("res://main.tscn")
 await scene_changed
 var game=current_scene
 game.set_process(false);game.hidden=true;game.instruments();game.ui.visible=false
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
 var coverage:=0
 for y in atlas_img.get_height():
  for x in atlas_img.get_width():
   if atlas_img.get_pixel(x,y).a>.25: coverage+=1
 var filled:=float(coverage)/(atlas_img.get_width()*atlas_img.get_height())
 check(filled>.001 and filled<.06,"isolated transparent shoal coverage: "+str(filled))
 var on:=await snap(prefix+"-water-on.png")
 game.water.mat.set_shader_parameter("marine_visibility",0.)
 var off:=await snap(prefix+"-water-off.png")
 var changed:=0
 for y in on.get_height():
  for x in on.get_width():
   var col:=on.get_pixel(x,y);var ref:=off.get_pixel(x,y)
   if maxf(absf(col.r-ref.r),maxf(absf(col.g-ref.g),absf(col.b-ref.b)))>.024: changed+=1
 print("MARINE OPTICAL WITNESS ",coverage," occupied atlas pixels; ",changed," RGB deltas >6/255")
 check(changed>16,"fish must be visible through real water")
 game.water.mat.set_shader_parameter("marine_visibility",shoal.visibility)
 # Genuine player-reachable deck station and lens settings. Only choose the
 # initial mouse look here; subsequent camera placement is the actual game rig.
 var bow_eye:Vector3=game.ship.to_global(game.camera.BOW_EYE)
 var target:Vector3=middle-bow_eye
 game.camera.choose(1)
 game.camera.orbit=wrapf(atan2(target.x,-target.z)-game.nav.heading,-PI,PI)
 game.camera.tilt=clampf(atan2(target.y,Vector2(target.x,target.z).length())+.165,-1.14,1.35)
 game.camera.zoom=.58
 game.camera.place(0.,game.ship,game.nav,game.water.surface)
 game.water.update_view(game.camera,game.nav.pos,game.nav.fwd,game.nav.speed)
 await snap(prefix+"-bow-station.png")
 quit(2 if errors else 0)
func snap(path:String) -> Image:
 for i in 3:
  await process_frame;await RenderingServer.frame_post_draw
 var img:=root.get_texture().get_image()
 check(img!=null and not img.is_empty() and img.save_png(path)==OK,"capture "+path)
 print("MARINE CAPTURE ",path)
 return img
