extends SceneTree
## Two legal player camera views of the same unmodified, naturally timed flight.
## Run in a rendered checkout with AURORA_GULL_PREFIX=/absolute/path/shot.
func _initialize()->void:call_deferred("run")
func shot(path:String)->void:
	for i in 4:
		await process_frame;await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if img==null or img.is_empty() or img.save_png(path)!=OK:
		push_error("Capture failed: "+path);quit(2);return
	print("Written ",path," ",img.get_size())
func run()->void:
	var prefix:=OS.get_environment("AURORA_GULL_PREFIX")
	if prefix.is_empty():quit(2);return
	change_scene_to_file("res://main.tscn");await scene_changed
	var g=current_scene
	g.set_process(false);g.hidden=true;g.instruments();g.light_mode=1
	if not ("seabirds" in g):push_error("Capture requires integrated Seabirds node");quit(2);return
	var c:Camera3D=g.camera
	for i in 82:g.drive(.15,0.,0.)
	var b=g.seabirds.birds[0]
	print("Encounter ",g.seabirds.encounters," bird ",b.pivot.position," t=",g.nav.time)
	# Same orbit/dolly/tilt limits as playing with the mouse. Do not teleport a bird or place a free camera.
	g.camera.choose(0);g.camera.orbit=-.115;g.camera.zoom=.91;g.camera.tilt=.024;g.camera.snap=true
	g.draw_world(0.)
	print("Crane pixels in design space ",c.unproject_position(b.pivot.position)," range ",c.position.distance_to(b.pivot.position))
	await shot(prefix+"-exterior.png")
	g.camera.choose(1);g.camera.zoom=.39;g.camera.snap=true
	g.draw_world(0.)
	var dest:Vector3=b.pivot.position-c.position
	var az:=atan2(dest.x,-dest.z)
	var elev:=atan2(dest.y,Vector2(dest.x,dest.z).length())
	g.camera.orbit=wrapf(az-float(g.nav.heading)-.085,-PI,PI)
	g.camera.tilt=clampf(elev+.165-.092,-1.14,1.354)
	g.camera.snap=true;g.draw_world(0.)
	print("Bow pixels in design space ",c.unproject_position(b.pivot.position)," range ",c.position.distance_to(b.pivot.position)," FOV ",c.fov)
	await shot(prefix+"-bow.png")
	g.seabirds.visible=false
	await shot(prefix+"-bow-control.png")
	for p in g.sound.voices.values():p.stop()
	g.queue_free();await process_frame;await process_frame;quit()

