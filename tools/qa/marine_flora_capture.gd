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
	game.set_process(false);game.paused=false;game.hidden=true;game.instruments()
	game.quality=2;game.apply_quality();game.light_mode=1
	game.nav.select_weather(0,true)
	game.nav.time=7.2
	game.water.advance(game.nav.time,game.nav.sea)
	game.nav.buoyancy(0.,game.water.surface)
	game.draw_world(0.)
	# Inspect the live patch; a second identical batch would z-fight and double the draw.
	var flora=game.flora
	var site:Array=flora.populate(Vector2i(0,-1))
	var chosen:Vector2=flora.site_position(site[0])
	var best:=-1.
	for tuft in site:
		var c0:Vector2=flora.site_position(tuft)
		var density:=float(tuft[2])
		for neighbor in site:
			density+=.9*float(neighbor[2])*exp(-2.*c0.distance_squared_to(flora.site_position(neighbor)))
		if density>best:
			best=density
			chosen=c0
	# Sites are in wave/material coordinates. Aim the lens at the advected
	# position rather than its flat-map coordinate, a visible difference in macro.
	var d:Vector3=game.water.sample_layer(chosen,0)+game.water.sample_layer(chosen,1)
	chosen+=Vector2(.828*d.x,.754*d.z)/maxf(1.,game.water.amp.x*.694)
	var h:float=game.water.surface(chosen.x,chosen.y)
	var focus:=Vector3(chosen.x,h,chosen.y)
	var c:Camera3D=game.camera
	c.near=.045;c.fov=51.
	# A macro half a metre up makes the actual stipes and gas vesicles inspectable.
	c.look_at_from_position(focus+Vector3(.58,.88,.73),focus,Vector3.UP)
	game.water.update_view(c,game.nav.pos,game.nav.fwd,game.nav.speed)
	flora.step(game.nav,game.water,c,2)
	await capture("raft",prefix)
	# Second camera is at a person's standing eye height, looking across the real
	# patch with Aurora in the background, not an enlarged isolated asset.
	c.fov=57.
	var away:=Vector3(chosen.x,0.,chosen.y).normalized()
	c.look_at_from_position(focus+away*2.95+Vector3.UP*1.67,focus+Vector3.UP*.30,Vector3.UP)
	game.water.update_view(c,game.nav.pos,game.nav.fwd,game.nav.speed)
	flora.step(game.nav,game.water,c,2)
	await capture("waterline",prefix)
	print("Rendered actual starter encounter, ",flora.count_drawn," submitted tufts. Site: ",chosen)
	for player in game.sound.voices.values():player.stop()
	await process_frame
	game.queue_free()
	await process_frame
	await create_timer(.10).timeout
	quit()
