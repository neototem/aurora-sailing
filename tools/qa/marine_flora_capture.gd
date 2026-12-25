extends SceneTree
## Genuine in-engine evidence, not a thumbnail render of a stand-alone model.
## AURORA_CAPTURE_PREFIX=/path/prefix godot --path . --script res://tools/qa/marine_flora_capture.gd -- --qa
func _initialize() -> void:call_deferred("run")
func capture(label_:String,prefix:String)->void:
	for i in 2:
		await process_frame
		await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	assert(img!=null and not img.is_empty())
	assert(img.save_png(prefix+"-"+label_+".png")==OK)
	print("Saved ",label_," ",img.get_size())
func run()->void:
	var prefix:=OS.get_environment("AURORA_CAPTURE_PREFIX")
	if prefix.is_empty():quit(2);return
	change_scene_to_file("res://main.tscn")
	await scene_changed
	var game=current_scene
	game.set_process(false);game.paused=true;game.hidden=true;game.instruments()
	game.quality=2;game.apply_quality()
	game.nav.select_weather(0,true)
	game.nav.time=7.2
	game.water.advance(game.nav.time,game.nav.sea)
	game.nav.buoyancy(0.,game.water.surface)
	game.draw_world(0.)
	var flora=preload("res://code/marine_flora.gd").new()
	game.add_child(flora)
	var site:Array=flora.populate(Vector2i(0,-1))
	var chosen:Vector2=site[0][0]
	for tuft in site:
		if tuft[2]>1.09:
			chosen=tuft[0]
			break
	var h:float=game.water.surface(chosen.x,chosen.y)
	var focus:=Vector3(chosen.x,h,chosen.y)
	var c:Camera3D=game.camera
	c.near=.045;c.fov=51.
	# A macro half a metre up makes the actual stipes and gas vesicles inspectable.
	c.look_at_from_position(focus+Vector3(.47,.63,.59),focus,Vector3.UP)
	game.water.update_view(c,game.nav.pos,game.nav.fwd,game.nav.speed)
	flora.step(game.nav,game.water,c,2)
	await capture("raft",prefix)
	# Second camera is at a person's standing eye height, looking across the real
	# patch with Aurora in the background, not an enlarged isolated asset.
	c.fov=57.
	var away:=Vector3(chosen.x,0.,chosen.y).normalized()
	c.look_at_from_position(focus+away*2.95+Vector3.UP*1.67,focus+Vector3.UP*.43,Vector3.UP)
	game.water.update_view(c,game.nav.pos,game.nav.fwd,game.nav.speed)
	flora.step(game.nav,game.water,c,2)
	await capture("waterline",prefix)
	print("Rendered actual starter encounter, ",flora.count_drawn," submitted tufts. Site: ",chosen)
	quit()
