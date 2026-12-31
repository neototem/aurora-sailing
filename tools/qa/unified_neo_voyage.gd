extends SceneTree
## Independent unified-voyage workload. No changes to game files, preferences or saves.
## See docs/unified-neo-voyage.md. Headless is route evidence, never FPS.
const DT := 1.0 / 30.0
const STEPS := 2100
var game
var errors: Array[String] = []
var headless_route := false
var shell_us := Time.get_ticks_usec()
var segments := {}
var samples := {}
var captures := {}
var report := {}
var viewport_size := Vector2.ZERO
var asked_pod := false
var asked_whale := false

func _initialize() -> void:
	call_deferred("run")

func require(ok: bool, message: String) -> void:
	if not ok and not errors.has(message):
		errors.append(message)
		printerr("NEO_ERROR ",message)

func tap(key: Key) -> void:
	for pressed in [true,false]:
		var event := InputEventKey.new()
		event.keycode=key; event.physical_keycode=key; event.pressed=pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func counters() -> Dictionary:
	var surface=game.wildlife.surface
	var n:=0
	var capacity:=0
	var transforms:=0
	for p in surface.pools:
		var b:MultiMesh=p.multimesh
		capacity+=b.instance_count
		if p.is_visible_in_tree():
			n+=1
			transforms+=b.visible_instance_count if b.visible_instance_count>=0 else b.instance_count
	var extent:Vector2=root.get_texture().get_size()
	var scale:=root.scaling_3d_scale
	var row:={"sim_s":game.wildlife.elapsed,"tier":game.quality,"chart":game.chart.visible,
		"observing":game.wildlife.subject_name(),"visits":game.wildlife.visits.duplicate(),
		"drawable_px":null if headless_route else [int(extent.x),int(extent.y)],
		"nominal_3d_px":null if headless_route else [roundi(extent.x*scale),roundi(extent.y*scale)],
		"impact_pools":surface.pools.size(),"impact_capacity":capacity,"active_pools":n,
		"visible_impact_instances":transforms,"nodes":get_node_count()}
	if not headless_route:
		row["root_visible_calls"]=root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		row["root_visible_primitives"]=root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
		row["renderer_memory_bytes"]=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	return row

func summary(values:Array) -> Dictionary:
	var ordered:=values.duplicate()
	ordered.sort()
	var n:=ordered.size()
	return {"n":n,"first_ms":values[0],"p50_ms":ordered[ceili(n*.50)-1],"p95_ms":ordered[ceili(n*.95)-1],"p99_ms":ordered[ceili(n*.99)-1],
		"screen_p95_33ms":ordered[ceili(n*.95)-1]<=1000./30.,"screen_p99_50ms":ordered[ceili(n*.99)-1]<=50.,
		"max_ms":ordered[-1],"over_33_33_ms":values.filter(func(x):return x>1000./30.).size()}

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	headless_route=args.has("--route-only")
	var output:=""
	for arg in args:
		if arg.begins_with("--neo-report="):output=arg.trim_prefix("--neo-report=")
	if not args.has("--qa") or not args.has("--live") or not output.is_absolute_path():
		printerr("Required user args: --qa --live --neo-report=<absolute new JSON filename>, optionally --route-only.");quit(2);return
	if FileAccess.file_exists(output):
		printerr("Refusing to overwrite ",output);quit(2);return
	if not headless_route and (DisplayServer.get_name()=="headless" or RenderingServer.get_rendering_device()==null or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_video_adapter_type() not in [RenderingDevice.DEVICE_TYPE_DISCRETE_GPU,RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU]):
		printerr("NEO_NO_HARDWARE: use a physical GPU for timing, or --route-only for simulation evidence.");quit(2);return
	seed(127501)
	var before:=Time.get_ticks_usec()
	var scene:=load("res://main.tscn") as PackedScene
	game=scene.instantiate()
	game.quality=0
	var after_load:=Time.get_ticks_usec()
	root.add_child(game)
	current_scene=game
	game.set_process(false)
	viewport_size=root.get_texture().get_size()
	var after_ready:=Time.get_ticks_usec()
	require(game.testing and game.wildlife.enabled and game.nav.climate.currents,"Not the live voyage in isolated test mode")
	require(game.quality==0 and root.get_camera_3d()==game.camera,"No Economy game camera")
	if not headless_route:
		await process_frame
		await RenderingServer.frame_post_draw
	var last:=Time.get_ticks_usec()
	report={"mode":"headless-live-route" if headless_route else "native-live-fixed-work","engine":Engine.get_version_info().string,
		"os":OS.get_name(),"processor":OS.get_processor_name(),"adapter":null if headless_route else RenderingServer.get_video_adapter_name(),
		"renderer":null if headless_route else RenderingServer.get_current_rendering_method(),"display":DisplayServer.get_name(),
		"render_driver":null if headless_route else RenderingServer.get_current_rendering_driver_name(),"os_version":OS.get_version(),
		"system_memory_bytes":int(OS.get_memory_info().get("physical",-1)),
		"vsync_mode":null if headless_route else DisplayServer.window_get_vsync_mode(),"max_fps":Engine.max_fps,
		"game_sim_hz":30,"warmup_discarded":0,
		"scene_load_instantiate_ms":(after_load-before)*.001,"scene_ready_ms":(after_ready-after_load)*.001,
		"harness_to_first_draw_ms":null if headless_route else (last-shell_us)*.001}
	captures["first"]=counters()
	var max_visible:=0
	var chart_ticks:=0
	var peak_objects:=0
	var pod_ticks:=0
	var whale_ticks:=0
	var initial_time:float=game.nav.time
	for i in STEPS:
		var section:="sailing"
		if i==60 or i==150:tap(KEY_TAB)
		if i>=200 and not asked_pod and game.wildlife.target(0).is_finite():
			tap(KEY_F)
			asked_pod=true
		if i==600 and game.wildlife.watching:tap(KEY_F)
		if i>=1450 and not asked_whale and game.wildlife.target(1).is_finite():
			if game.wildlife.watching:tap(KEY_F)
			tap(KEY_F)
			asked_whale=true
		game._process(DT)
		if game.chart.visible:
			section="chart";chart_ticks+=1
		elif game.wildlife.watching:
			if game.wildlife._id==0:section="pod";pod_ticks+=1
			if game.wildlife._id==1:section="whale";whale_ticks+=1
		if not segments.has(section):segments[section]=0
		segments[section]+=1
		if not headless_route:
			await process_frame
			await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			if not samples.has(section):samples[section]=[]
			samples[section].append((now-last)*.001)
			last=now
		# Coarse counters only. Do not trigger a GPU image readback in the run.
		if i%30==0 or not captures.has(section):
			var c:=counters()
			max_visible=maxi(max_visible,c.visible_impact_instances)
			peak_objects=maxi(peak_objects,c.nodes)
			require(root.get_texture().get_size()==viewport_size,"Drawable changed while profiling")
			if not captures.has(section):captures[section]=c
	require(chart_ticks==90 and not game.chart.visible,"Chart did not open for exactly 90 live simulation frames")
	require(pod_ticks>2 and whale_ticks>2,"Expected natural pod and whale observation windows missing")
	require(game.wildlife.visits[0]>=1 and game.wildlife.visits[1]>=1 and game.wildlife.visits[2]>=1,"Missing natural encounter")
	require(absf(game.nav.time-initial_time-STEPS*DT)<.0001,"Clock mismatch")
	captures["last"]=counters()
	report["route_frames"]=segments;report["checkpoints"]=captures
	report["peak_visible_at_checkpoints"]=max_visible
	report["peak_nodes_at_checkpoints"]=peak_objects
	report["wall_intervals_by_view"]={} if not headless_route else null
	for section in samples:
		report.wall_intervals_by_view[section]=summary(samples[section])
	report["issues"]=errors
	var f:=FileAccess.open(output,FileAccess.WRITE)
	if f==null:printerr("Cannot create ",output);quit(1);return
	f.store_string(JSON.stringify(report,"\t"));f.close()
	print("NEO_UNIFIED_LIVE ",JSON.stringify(segments)," issues=",errors.size()," report=",output)
	game.queue_free();await process_frame
	quit(0 if errors.is_empty() else 1)
