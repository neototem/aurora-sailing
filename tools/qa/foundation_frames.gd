extends SceneTree
## Native fixed-work player-camera benchmark. Launch via foundation_perf.py.
## --route-only is a separate CPU test: it never creates frame/performance evidence.
var target_fps := 30
var frame_dt := 1.0 / 30.0
const WARM := 90
const SAMPLES := 240
const ROUTES := [
	["day-hull", 0, 1, 0],
	["dawn-glitter-from-bow", 1, 0, 1],
	["shoal-from-bow", 0, 1, 1],
	["squall-at-helm", 2, 2, 2],
	["lanterns-at-night", 1, 3, 2],
]
var game
var result := {}
var issues: Array[String] = []
var route_only := false
var out := ""
var tier := 2

func _initialize() -> void: call_deferred("run")

func check(ok:bool, why:String) -> void:
	if not ok and not issues.has(why):
		issues.append(why)
		printerr("FOUNDATION_FAIL ",why)

func key(k:Key, down:bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode=k; e.keycode=k; e.pressed=down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func tap(k:Key) -> void:
	key(k,true); key(k,false)

func aim_at_fish() -> void:
	var p:Vector2=game.marine.center
	var target:=Vector3(p.x,game.water.surface(p.x,p.y)-float(game.marine.depth),p.y)
	var eye:Vector3=game.ship.to_global(game.camera.BOW_EYE)
	var direction:Vector3=Basis(Vector3.UP,float(game.nav.heading))*(target-eye).normalized()
	game.camera.orbit=atan2(direction.x,-direction.z)
	game.camera.tilt=clampf(asin(direction.y)+.165,-1.14,1.354)

func step(route:String, tick:int) -> void:
	if route=="shoal-from-bow": aim_at_fish()
	if route=="dawn-glitter-from-bow":
		var local:Vector3=Basis(Vector3.UP,float(game.nav.heading))*Vector3(game.sky.direction.x,0.,game.sky.direction.z)
		game.camera.orbit=atan2(local.x,-local.z)
		game.camera.tilt=.12; game.camera.level_horizon=true
	if route=="squall-at-helm":
		# Actual bound keys; the HUD, canvas and boom see the production state.
		match tick:
			12: key(KEY_K,true)
			48:
				key(KEY_K,false)
				check(game.nav.manual_sheet,"K did not take the sheet")
				game.set_meta("eased_limit",float(game.nav.sheet_limit))
			56: key(KEY_J,true)
			82:
				key(KEY_J,false)
				check(float(game.nav.sheet_limit)<float(game.get_meta("eased_limit",0.)),"J did not haul")
			110: key(KEY_D,true)
			140: key(KEY_D,false)
			190:
				tap(KEY_V)
				check(not game.nav.manual_sheet,"V did not restore assistance")
	game._process(frame_dt)

func snapshot(tag:String) -> void:
	# Never read GPU pixels or write files inside the timing window.
	var im:=root.get_texture().get_image()
	if im==null or im.is_empty():
		check(false,"empty player view: "+tag); return
	check(im.save_png(out.path_join(tag+".png"))==OK,"cannot save "+tag)
	# A blank allocation is not successful graphical evidence.
	var low:=1.0; var high:=0.0
	for y in range(0,im.get_height(),maxi(1,im.get_height()/31)):
		for x in range(0,im.get_width(),maxi(1,im.get_width()/41)):
			var l:=im.get_pixel(x,y).get_luminance()
			low=minf(low,l); high=maxf(high,l)
	check(high-low>.025,"no visible range in "+tag)

func sample_route(spec:Array) -> Dictionary:
	var tag:String=spec[0]
	seed(127501)
	game=load("res://main.tscn").instantiate()
	game.quality=tier # Select the requested initial tier before the real _ready allocates resources.
	root.add_child(game)
	current_scene=game
	game.set_process(false)
	game.light_mode=spec[2]; game.nav.select_weather(spec[1],true)
	for i in int(spec[3]): tap(KEY_C)
	check(game.camera.view==spec[3] and root.get_camera_3d()==game.camera,"wrong station "+tag)
	if tag=="shoal-from-bow":
		game.camera.zoom=.51; game.camera.level_horizon=true
	if tag=="squall-at-helm": game.camera.orbit=-.22
	game.camera.snap=true
	game.draw_world(0.); game.instruments()
	var wall:=PackedFloat64Array()
	var cpu:=PackedFloat64Array()
	var gpu:=PackedFloat64Array()
	var viewport:=root.get_viewport_rid()
	if not route_only: RenderingServer.viewport_set_measure_render_time(viewport,true)
	var t0:float=game.nav.time
	var last:int=0
	for tick in WARM+SAMPLES:
		step(tag,tick)
		if not route_only:
			await process_frame
			await RenderingServer.frame_post_draw
			if tag=="squall-at-helm" and tick==60: snapshot("manual-sheet-HUD")
			var stamp:=Time.get_ticks_usec()
			if tick>=WARM:
				wall.append((stamp-last)*.001)
				cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
				gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
			last=stamp
	var n=game.nav
	var drawable:=root.get_texture().get_size()
	if result.viewport_px.is_empty(): result.viewport_px=[int(drawable.x),int(drawable.y)]
	else: check(result.viewport_px==[int(drawable.x),int(drawable.y)],"drawable size changed during benchmark")
	check(absf(float(n.time)-t0-frame_dt*(WARM+SAMPLES))<.00002,"simulation clock drift "+tag)
	check(game.camera.global_transform.is_finite() and n.pose().is_finite(),"nonfinite view "+tag)
	if tag=="lanterns-at-night": check(game.dark,"night rig not active")
	if tag=="shoal-from-bow":
		var p:Vector2=game.marine.center
		check(game.marine.visibility>.2,"no natural shoal at checkpoint")
		check(game.camera.is_position_in_frustum(Vector3(p.x,game.water.surface(p.x,p.y)-float(game.marine.depth),p.y)),"shoal outside player view")
	if tier==0 and "allocation_requested" in game.wake:
		check(not game.wake.allocation_requested and not game.wake.kernel.is_valid() and not game.wake.fields[0].is_valid() and not game.wake.fields[1].is_valid(),"Economy allocated a dormant wake: "+tag)
	if not route_only:
		check(bool(game.wake.active)==(tier>0),"unexpected compute/fallback wake for "+tag)
		snapshot(tag)
		if tag=="shoal-from-bow":
			# Same boat, camera, simulation time and water. A/A indicates native noise.
			for i in 4:
				await process_frame; await RenderingServer.frame_post_draw
			snapshot("shoal-frozen-on")
			game.water.mat.set_shader_parameter("marine_visibility",0.)
			for i in 4:
				await process_frame; await RenderingServer.frame_post_draw
			snapshot("shoal-frozen-off")
	var row:={"route":tag,"station":int(game.camera.view),"weather":int(n.weather),
		"clock_s":float(n.time),"heading_rad":float(n.heading),"speed_mps":float(n.speed),
		"fish_visibility":float(game.marine.visibility),"fish_depth_m":float(game.marine.depth),
		"allocation_requested":game.wake.get("allocation_requested") if "allocation_requested" in game.wake else null,
		"compute_wake_active":bool(game.wake.active),"view_scaling":root.scaling_3d_scale,
		"nominal_3d_px":[roundi(root.get_texture().get_width()*root.scaling_3d_scale),roundi(root.get_texture().get_height()*root.scaling_3d_scale)]}
	if not route_only:
		row.merge({"frame_ms":Array(wall),"root_view_cpu_ms":Array(cpu),"root_view_gpu_ms":Array(gpu),
			"renderer_memory_snapshot_bytes":{
				"total":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
				"textures":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED),
				"buffers":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)}})
	for v in game.sound.voices.values(): v.stop()
	game.queue_free(); await process_frame
	game=null
	return row

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	route_only=args.has("--route-only")
	if not args.has("--qa"):
		printerr("Required: -- --qa"); quit(2); return
	for arg in args:
		if arg.begins_with("--tier="): tier=arg.trim_prefix("--tier=").to_int()
		if arg.begins_with("--target-fps="): target_fps=arg.trim_prefix("--target-fps=").to_int()
	if target_fps not in [30,60]: printerr("Target FPS must be 30 or 60"); quit(2); return
	frame_dt=1./float(target_fps)
	if tier<0 or tier>2: printerr("Tier must be 0, 1 or 2"); quit(2); return
	out=OS.get_environment("AURORA_FOUNDATION_OUT")
	if out.is_empty() or not DirAccess.dir_exists_absolute(out):
		printerr("AURORA_FOUNDATION_OUT must be an existing directory"); quit(2); return
	if not route_only:
		if DisplayServer.get_name()=="headless" or RenderingServer.get_rendering_device()==null or RenderingServer.get_current_rendering_method()!="forward_plus":
			printerr("FOUNDATION_NO_NATIVE: requires a drawable Forward+ RenderingDevice, not headless or compatibility"); quit(2); return
		var kind:=RenderingServer.get_video_adapter_type()
		if kind not in [RenderingDevice.DEVICE_TYPE_DISCRETE_GPU,RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU]:
			printerr("FOUNDATION_NO_HARDWARE: physical integrated or discrete GPU required: ",RenderingServer.get_video_adapter_name()); quit(2); return
	result={"mode":"route-only" if route_only else "native-fixed-work", "engine":Engine.get_version_info().string,
		"tier":tier,"os":OS.get_name(),"os_version":OS.get_version(),"cpu":OS.get_processor_name(),
		"target_fps":target_fps,"sim_dt":frame_dt,
		"system_physical_memory_bytes":int(OS.get_memory_info().get("physical",-1)),
		"viewport_px":[],"warmup_frames":WARM,"sample_frames":SAMPLES,
		"routes":[]}
	if not route_only:
		result.merge({"adapter":RenderingServer.get_video_adapter_name(),"adapter_vendor":RenderingServer.get_video_adapter_vendor(),
			"api_version":RenderingServer.get_video_adapter_api_version(),"driver":RenderingServer.get_current_rendering_driver_name(),
			"renderer":RenderingServer.get_current_rendering_method(),"display":DisplayServer.get_name(),
			"vsync_mode":DisplayServer.window_get_vsync_mode(),"max_fps":Engine.max_fps})
	for spec in ROUTES:
		var row:Dictionary=await sample_route(spec)
		result.routes.append(row)
	result["issues"]=issues
	var f:=FileAccess.open(out.path_join("routes.json"),FileAccess.WRITE)
	if f==null: printerr("Cannot write route report"); quit(1); return
	f.store_string(JSON.stringify(result,"\t")); f.close()
	print("FOUNDATION_ROUTE_ONLY" if route_only else "FOUNDATION_NATIVE_RECORDED", " routes=",ROUTES.size()," issues=",issues.size())
	quit(0 if issues.is_empty() else 1)
