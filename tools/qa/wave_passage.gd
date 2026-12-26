extends SceneTree
## Long passage using the real scene, its ocean volumes, floating origin, fixed
## 60 Hz clock, render-side draw_world wiring and the same game.drive as input.
var failures := 0

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.camera.choose(0)
	for weather in 3:
		game.nav.select_weather(weather,true)
		var start:float=game.nav.miles
		var peak_speed:=0.0
		var peak_heel:=0.0
		var clearance:=INF
		var rebase_count:=0
		var before_origin:Vector2i=game.nav.log_distance
		for frame in 360*15:
			# Maintain a reach, first broad then progressively close after 180s.
			var phase:=smoothstep(165.0,205.0,frame/15.0)
			var heading:float=game.nav.wind_dir+lerpf(1.10,2.04,phase)
			var error:float=angle_difference(game.nav.heading,heading)
			var helm:=clampf(1.4*error-2.3*game.nav.yaw_rate,-1.0,1.0)
			game.drive(1.0/15.0,helm,0.0)
			var n=game.nav
			peak_speed=maxf(peak_speed,n.speed)
			peak_heel=maxf(peak_heel,absf(rad_to_deg(n.attitude.z)))
			var eye:Vector3=game.camera.global_position
			clearance=minf(clearance,eye.y-game.water.surface(eye.x,eye.z))
			if n.log_distance!=before_origin:
				rebase_count+=1
				before_origin=n.log_distance
			if not (n.pose().is_finite() and n.motion.is_finite() and n.speed>=0.0 and n.speed<13.0): failures+=1
		var distance:float=(game.nav.miles-start)*1852.0
		print("PASSAGE weather=%d metres=%.1f peak_mps=%.3f heel_deg=%.2f exterior_clearance_m=%.2f origin_changes=%d" % [weather,distance,peak_speed,peak_heel,clearance,rebase_count])
		if distance<360.0 or peak_heel>=65.0 or clearance<0.72: failures+=1
	for player in game.sound.voices.values(): player.stop()
	await create_timer(.25).timeout
	game.queue_free()
	await process_frame
	await create_timer(.15).timeout
	print("PASSAGE simulated_s=1080 fixed_steps=64800 failures=",failures)
	quit(0 if failures==0 else 1)
