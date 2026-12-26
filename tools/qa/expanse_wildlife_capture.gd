extends SceneTree
## Use the playable bow station and its normal look/zoom range. This follows
## an unsteered straight passage from the stock spawn until a natural breach.
func _initialize()->void:call_deferred("run")
func run()->void:
	var dir:=OS.get_environment("AURORA_WILDLIFE_PROOF")
	if dir.is_empty() or DisplayServer.get_name()=="headless":quit(2);return
	change_scene_to_file("res://main.tscn");await scene_changed
	var g=current_scene;g.set_process(false);g.hidden=true;g.instruments()
	var pod=g.get_node_or_null("PassingDolphins")
	if pod==null:pod=preload("res://code/expanse_wildlife.gd").new();g.add_child(pod)
	g.nav.select_weather(1,true);g.light_mode=1;g.quality=2;g.apply_quality()
	var n=g.nav;var cam=g.camera;cam.choose(1);cam.level_horizon=true
	var events:=0
	for k in range(4800):
		n.advance(1./60.,0.,0.)
		g.water.advance(n.time,n.sea);n.buoyancy(1./60.,g.water.surface)
		if absf(n.pos.x)>768. or absf(n.pos.y)>768.:g.recenter()
		cam.position=Vector3(n.pos.x,4.,n.pos.y) # culling only while fast-forwarding
		pod.step(n,g.water,cam,2)
		if pod.age<4.:continue
		var ix:=-1
		for i in 3:
			if not pod.bodies[i].visible:continue
			var vv:Vector2=pod.loc[i]-(n.pos+n.fwd*8.41+n.side*.592)
			var broadside:=absf(vv.normalized().cross(Vector2(pod.velocity[i]).normalized()))
			if events==0 and pod.relative_y[i]>.76 and broadside>.92:ix=i;break
			if events==1 and pod.relative_y[i]>.65 and pod.age>12.:ix=i;break
		if ix<0:continue
		g.ship.transform=n.pose()
		cam.choose(1);cam.level_horizon=true;cam.zoom=.39
		var eye:Vector3=g.ship.to_global(cam.BOW_EYE)
		var look:Vector3=(pod.bodies[ix].position-eye).normalized()
		var local:Vector3=Basis(Vector3.UP,float(n.heading))*look
		cam.orbit=atan2(local.x,-local.z)
		cam.tilt=clampf(asin(local.y)+.165,-1.14,1.354);cam.snap=true
		g.draw_world(0.);pod.step(n,g.water,cam,2)
		print("DELPHINUS_CAPTURE_READY ",events," t=",n.time," frame=",k)
		for j in 3:
			await process_frame
			await RenderingServer.frame_post_draw
		var img:=root.get_texture().get_image()
		if img==null or img.is_empty() or img.save_png(dir+"/bow-%d.png"%events)!=OK:quit(3);return
		print("DELPHINUS_FRAME ",events," apex=",pod.relative_y[ix]," eye=",eye," dolphin=",pod.bodies[ix].position," natural age=",pod.age," ship time=",n.time)
		events+=1
		if events==2:break
	print("DELPHINUS_ROUTE_END events=",events," voyages=",pod.serial," age=",pod.age," time=",n.time," metres=",n.miles*1852.," speed=",n.speed)
	for player in g.sound.voices.values():player.stop()
	g.queue_free();await process_frame;await create_timer(.1).timeout
	quit(0 if events==2 else 1)
