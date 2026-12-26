extends SceneTree
## Capture real passages via a legal bow camera. Point AURORA_DECK_PROOF at an
## existing output directory. Each dry/wet pair uses the same clock, heading
## input and local lookout; no adjusted wave height or forced ship roll.
func _initialize():call_deferred("run")
func capture(path:String)->bool:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var frame:=root.get_texture().get_image()
	return frame!=null and not frame.is_empty() and frame.save_png(path)==OK
func run():
	var out:=OS.get_environment("AURORA_DECK_PROOF")
	if out.is_empty() or DisplayServer.get_name()=="headless":quit(2);return
	for item in [[0,2381,4,"calm"],[2,2381,4,"storm"],[1,8609,3,"fresh"]]:
		change_scene_to_file("res://main.tscn");await scene_changed
		var g=current_scene;g.set_process(false);g.hidden=true;g.instruments()
		var n=g.nav;var d=g.waterline.deck;g.light_mode=1
		n.select_weather(item[0],true)
		g.water.advance(n.time,n.sea);n.buoyancy(0.,g.water.surface)
		for k in int(item[1])+1:
			n.advance(1./60.,0.,0.)
			g.water.advance(n.time,n.sea);n.buoyancy(1./60.,g.water.surface)
			if maxf(absf(n.pos.x),absf(n.pos.y))>768.:g.recenter()
			if k%6!=5:continue
			g.ship.transform=n.pose()
			d.update(g.ship,g.water,n,clampf(n.speed*.195,0.,1.55),.659)
		var c=g.camera;c.choose(1);c.level_horizon=true;c.zoom=.90
		var p:Vector3=d.rail[item[2]]
		var aim:Vector3=g.ship.to_global(p+Vector3(.32,-.34,0.))
		var eye:Vector3=g.ship.to_global(c.BOW_EYE)
		var local:=Basis(Vector3.UP,float(n.heading))*(aim-eye).normalized()
		c.orbit=atan2(local.x,-local.z);c.tilt=clampf(asin(local.y)+.165,-1.14,1.354);c.snap=true
		g.draw_world(0.)
		print("OVERWASH_FRAME ",item[3]," time=",n.time," port film=",d.film[item[2]]," damp=",d.damp[item[2]])
		if not await capture(out+"/"+item[3]+".png"):quit(3);return
		if d.active:
			# A/B changes only this new material contribution, not wet weather
			# or sea phase, camera, simulation, lights, terrain or geometry.
			g.ship.finishes[9].set_shader_parameter("deck_wash_active",false)
			if not await capture(out+"/"+item[3]+"-no-salt.png"):quit(3);return
		for player in g.sound.voices.values():player.stop()
	quit(0)
