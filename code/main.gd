extends Node3D
## This scene owns the simulation clock. Pausing freezes wave phase, sail
## deformation, spray trajectories and the boat without blocking menu events.
const RENDER_QUALITY = preload("res://code/render_quality.gd")
const HUD_STEP := 1.0 / 30.0
# Leave the reflected scene active while incremental sky radiance settles
# after a paused camera/light/quality change, then stop the redundant pass.
const REFLECTION_SETTLE_FRAMES := 24
var reflection_settle_frames := 0
var hud_elapsed := 0.0
var authored_sun_angle := 0.0
var damage_model
var damage_visual:=false
var nav = preload("res://code/navigation.gd").new()
var sun_clock = preload("res://code/passage/daylight.gd").new()
var wildlife=preload("res://code/passage/wildlife.gd").new()
var logbook=preload("res://code/passage/logbook.gd").new()
var chart=preload("res://code/passage/chart.gd").new()
var pilot=preload("res://code/passage/pilot.gd").new()
var water = preload("res://code/ocean.gd").new()
var marine = preload("res://code/marine_life.gd").new()
var flora = preload("res://code/marine_flora.gd").new()
var seabirds = preload("res://code/seabirds.gd").new()
var dolphins = preload("res://code/expanse_wildlife.gd").new()
var waterline = preload("res://code/waterline.gd").new()
var sky = preload("res://code/atmosphere.gd").new()
var ship = preload("res://code/ship.gd").new()
var camera = preload("res://code/camera_rig.gd").new()
var controls = preload("res://code/controls.gd").new()
var spindrift = preload("res://code/spindrift.gd").new()
var lens = preload("res://code/lens_rain.gd").new()
var wake = preload("res://code/wake.gd").new()
var spray = preload("res://code/spray.gd").new()
var ui = preload("res://code/instruments.gd").new()
var sound = preload("res://code/soundscape.gd").new()
var dark := false
var hardware = preload("res://code/fittings.gd").new()
var lamps = preload("res://code/lamps.gd").new()
var light_mode := 0
var quality := 2
var preferred_quality := 2 # only an explicit quality selection persists
var paused := false
var muted := false
var hidden := false
var last_window_mode := DisplayServer.WINDOW_MODE_MAXIMIZED
var settings_path := "user://helm.cfg"
var testing := false
# A window event can arrive while this scene is still wiring its children.
var _world_ready := false
var _restore_fullscreen := false
var voyage
var step_timer := 0.
const FIXED := 1./60.

func _ready() -> void:
	testing = get_tree().current_scene!=self or OS.get_cmdline_user_args().has("--qa")
	voyage=preload("res://code/passage/voyage.gd").new(testing)
	if not testing:
		read_settings()
	if not testing or "--live" in OS.get_cmdline_user_args():
		start_live()
	ship.name="Aurora"
	sky.name="Atmosphere"
	camera.name="View"
	water.name="Water"
	spray.name="Weather"
	ui.name="Instruments"
	# Adding Water synchronously builds its first grid and reflection viewport.
	water.quality_level=quality
	for part in [sky,water,ship,camera,spray,ui]: add_child(part)
	add_child(wake)
	wake.configure(water.mat)
	add_child(marine)
	add_child(flora)
	add_child(seabirds)
	dolphins.name="PassingDolphins"
	add_child(dolphins)
	ui.command.connect(action)
	add_child(controls)
	controls.command.connect(action)
	add_child(spindrift)
	spindrift.setup(water.mat)
	add_child(lens)
	# The updated ship includes a turned helm, binnacle and carved fittings.
	ship.add_child(hardware)
	ship.add_child(lamps)
	ship.add_child(preload("res://art/carvings.glb").instantiate())
	sound.ship=ship
	add_child(sound)
	_setup_encounters()
	ui.add_child(chart)
	chart.setup(nav,pilot,logbook,wildlife,sun_clock)
	logbook.sample(nav)
	damage_model=nav.get("damage")
	damage_visual=damage_model!=null and ship.has_method("apply_damage")
	authored_sun_angle = sky.sun.light_angular_distance
	apply_quality()
	water.advance(nav.time,nav.sea)
	nav.buoyancy(0.,water.surface)
	draw_world(0.)
	instruments()
	get_viewport().size_changed.connect(_on_viewport_size_changed, CONNECT_DEFERRED)
	_world_ready = true
	if not testing and DisplayServer.get_name() != "headless":
		_apply_startup_window.call_deferred()

func _apply_startup_window() -> void:
	# AppKit can synchronously deliver resize/draw callbacks. Never change
	# window mode until the boat, lighting, water and input are all connected.
	if not _world_ready or not is_inside_tree(): return
	if _restore_fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	var flags := OS.get_cmdline_args()
	if not ("--resolution" in flags or "-w" in flags or "--windowed" in flags or "-f" in flags or "--fullscreen" in flags):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)

func _setup_encounters()->void:
	wildlife.name="LivingSea"
	add_child(wildlife)
	wildlife.setup(water,dolphins,seabirds,marine,sun_clock,sound.mix_bus)
	wildlife.surface.mute(muted)
	wildlife.surface.pressure_pulse.connect(wake.inject)

func restart_encounters()->void:
	var old=wildlife
	wildlife=preload("res://code/passage/wildlife.gd").new()
	wildlife.enabled=old.enabled
	old.optics.off()
	old.surface.mute(true)
	remove_child(old)
	old.queue_free()
	water.mat.set_shader_parameter("impact_count",0)
	_setup_encounters()
	chart.life=wildlife

func start_live()->void:
	wildlife.enabled=true
	nav.climate.currents=true
	nav.climate.set_automatic(true)
	sun_clock.set_clock(true)
	sun_clock.advance(0.)
	light_mode=sun_clock.current_mode

func _on_viewport_size_changed() -> void:
	if not _world_ready or not is_inside_tree(): return
	if paused:
		# The simulation clock is frozen, but the projection/aspect must follow
		# a window resize or fullscreen change, including the planar reflection.
		draw_world(0.)

static func startup_quality(platform:String, cfg:ConfigFile, flags:PackedStringArray)->int:
	# macOS supplies a mix of CPU/GPU identifiers and unified-memory budgets.
	# Begin conservatively on every unsurveyed Mac, including the 8GB Neo;
	# existing player selections override this first-launch default. Other
	# platforms retain the previous High default. --economy is a session override.
	var first:=0 if platform=="macOS" else 2
	var selected:=clampi(int(cfg.get_value("display","quality",first)),0,2)
	return 0 if "--economy" in flags else selected

func choose_startup_quality(platform:String,cfg:ConfigFile,flags:PackedStringArray)->void:
	preferred_quality=startup_quality(platform,cfg,PackedStringArray())
	quality=startup_quality(platform,cfg,flags)

func read_settings() -> void:
	var cfg:=ConfigFile.new()
	var loaded:=cfg.load(settings_path)==OK
	if not loaded: cfg.clear()
	choose_startup_quality(OS.get_name(),cfg,OS.get_cmdline_user_args())
	if loaded:
		muted=bool(cfg.get_value("sound","muted",false))
	_restore_fullscreen = bool(cfg.get_value("display","fullscreen",false))

func save_settings() -> void:
	if testing:return
	var cfg:=ConfigFile.new()
	cfg.set_value("display","quality",preferred_quality)
	cfg.set_value("display","fullscreen",DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN)
	cfg.set_value("sound","muted",muted)
	cfg.save(settings_path)

func apply_quality() -> void:
	if ship.has_method("set_rig_quality"): ship.set_rig_quality(quality)
	water.quality(quality)
	sky.quality(quality)
	RENDER_QUALITY.apply(get_viewport(), sky.sun, quality, authored_sun_angle)
	_refresh_reflection_activity()

func _sync_reflection_activity() -> void:
	var update_mode := SubViewport.UPDATE_ALWAYS if quality > 0 and (not paused or reflection_settle_frames > 0) else SubViewport.UPDATE_DISABLED
	if water.mirror.render_target_update_mode != update_mode:
		water.mirror.render_target_update_mode = update_mode

func _refresh_reflection_activity() -> void:
	reflection_settle_frames = REFLECTION_SETTLE_FRAMES if paused and quality > 0 else 0
	_sync_reflection_activity()

func action(cmd:String) -> void:
	if cmd in ["camera","reset","deck_walk"]:wildlife.stop()
	match cmd:
		"resume": paused=false
		"pause": paused=not paused
		"quit":
			save_settings()
			get_tree().quit()
			return
		"camera": camera.choose((camera.view+1)%3)
		"reset": camera.choose(0)
		"chart":
			if paused:return
			if chart.visible:chart.close()
			else:chart.open(controls.device if ui._face.gamepad else -1)
			if camera.walking:camera.set_walk_capture(not chart.visible)
		"save","load","pause_load":
			# Only the pause panel's explicit confirmation can replace a paused voyage.
			# Saving does not reset camera input or advance the scene.
			if paused:
				if cmd == "load":return
				voyage.command(self,"load" if cmd == "pause_load" else "save")
				if cmd == "pause_load":
					instruments()
				return
			if cmd == "pause_load":return
			voyage.command(self,cmd)
		"pilot":
			if not paused:pilot.toggle(nav)
		"observe","species":
			if not paused:
				var previous:=bool(wildlife.watching)
				if cmd=="observe":wildlife.toggle()
				else:wildlife.next()
				if wildlife.watching:
					if camera.walking:camera.choose(0)
				elif not previous:
					ui.status("Поруч поки немає тварин")
		"repair":
			# Explicit practice reset only. Changing weather/quality or opening
			# a menu must never heal the boat.
			if not paused or damage_model==null:return
			if minf(damage_model.sail,minf(damage_model.rudder,damage_model.hull))>=.999 and damage_model.flood<=.001:return
			damage_model.reset()
		"deck_walk":
			if paused or not controls.focused:return
			camera.deck_interact()
		"sheet_mode":
			if not paused: nav.set_manual_sheet(not nav.manual_sheet)
		"horizon":
			if camera.view!=0: camera.level_horizon=not camera.level_horizon
		"light":
			light_mode=(light_mode+1)%4
			sun_clock.set_fixed(light_mode)
		"clock":
			if sun_clock.running:
				sun_clock.set_fixed(light_mode)
			else:
				sun_clock.set_clock(true)
				sun_clock.advance(0.)
		"weather3": nav.climate.set_automatic(true)
		"weather4":
			nav.select_weather(0)
			nav.climate.set_fog()
		"weather0","weather1","weather2": nav.select_weather(cmd.right(1).to_int())
		"mute":
			muted=not muted
			save_settings()
		"quality":
			quality=(quality+1)%3
			preferred_quality=quality
			apply_quality()
			save_settings()
		"fullscreen":
			var mode:=DisplayServer.window_get_mode()
			if mode==DisplayServer.WINDOW_MODE_FULLSCREEN:
				DisplayServer.window_set_mode(last_window_mode)
			else:
				last_window_mode=mode
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			save_settings()
		"hide": hidden=not hidden
	wildlife.surface.mute(muted or paused)
	if cmd in ["pause","resume"] and camera.walking:
		camera.set_walk_capture(not paused)
	camera.dragging=false
	if paused: draw_world(0.)
	else: _sync_reflection_activity()
	instruments()

func _input(event:InputEvent) -> void:
	if not _world_ready or not is_inside_tree(): return
	if chart.visible:
		var cmd:String=chart.handle(event)
		if not cmd.is_empty():action(cmd)
		get_viewport().set_input_as_handled()
		return
	if not paused and event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_BACK:
		controls.device=event.device
		chart.open(event.device)
		if camera.walking:camera.set_walk_capture(false)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		# Leave system shortcuts (e.g. Command-Q/H/M) to the OS.
		if event.meta_pressed:return
		var k:int=event.physical_keycode if event.physical_keycode else event.keycode
		if k==KEY_ESCAPE: action("pause")
		elif k==KEY_F11: action("fullscreen")
		elif not paused:
			match k:
				KEY_F5: action("save")
				KEY_F9: action("load")
				KEY_E:
					if not event.ctrl_pressed and not event.alt_pressed: action("deck_walk")
				KEY_C: action("camera")
				KEY_F: action("observe")
				KEY_TAB: action("chart")
				KEY_G: action("species")
				KEY_P: action("pilot")
				KEY_T: action("light")
				KEY_Y: action("clock")
				KEY_R: action("reset")
				KEY_M: action("mute")
				KEY_Q: action("quality")
				KEY_H: action("hide")
				KEY_V:
					if not event.ctrl_pressed and not event.alt_pressed: action("sheet_mode")
				KEY_1,KEY_KP_1: action("weather0")
				KEY_2,KEY_KP_2: action("weather1")
				KEY_3,KEY_KP_3: action("weather2")
				KEY_4,KEY_KP_4: action("weather3")
				KEY_5,KEY_KP_5: action("weather4")
	elif not paused and (event is InputEventMouse or event is InputEventMagnifyGesture):
		if wildlife.watching:wildlife.mouse(event)
		else:camera.mouse(event)

func drive(dt:float,turn:float,hoist:float,ease:float = 0.) -> void:
	step_timer+=dt
	while step_timer>=FIXED-.00000001:
		var rudder:float=pilot.steer(nav,FIXED,turn)
		var halyard:float=pilot.reef(nav,hoist)
		nav.advance(FIXED,rudder,halyard,ease)
		sun_clock.advance(FIXED)
		if sun_clock.running:light_mode=sun_clock.current_mode
		if nav.climate.currents:
			var current_step:Vector2=nav.climate.current*FIXED
			water.advect(current_step)
			wake.advect(current_step)
		if maxf(absf(nav.pos.x),absf(nav.pos.y))>768.:
			recenter()
		water.advance(nav.time,nav.sea)
		nav.buoyancy(FIXED,water.surface)
		if damage_model!=null:
			damage_model.sample_hatch(nav,water,ship,FIXED)
			damage_model.step(nav,FIXED)
		logbook.sample(nav)
		step_timer-=FIXED
	draw_world(dt)

func draw_world(dt:float) -> void:
	sun_clock.apply(sky,water.mat,light_mode,nav,sound.flash,sound.flash_azimuth)
	ship.transform=nav.pose()
	hardware.update_hardware(dt,nav.heading,nav.rudder,nav.storm)
	if damage_visual: ship.apply_damage(damage_model)
	ship.update_ship(nav.time,nav.canvas,nav.lateral,nav.boom,nav.flag,nav.rudder,nav.storm)
	var fuel:float=sun_clock.night
	lamps.update_lamps(nav.time,fuel,nav.storm)
	if dark!=(fuel>.5):
		dark=fuel>.5
		spray.set_night(dark)
	ship.finishes[2].set_shader_parameter("lanterns",fuel)
	ship.finishes[7].set_shader_parameter("lanterns",fuel)
	if fuel>.001:
		for lamp in ship.lanterns: lamp.light_energy*=1.+fuel*1.58
		water.lamp_positions(ship.transform)
	waterline.update(ship,water,nav,sun_clock.sun_fraction*(1.-nav.storm)*(1.-.82*nav.climate.fog),quality)
	camera.place(dt,ship,nav,water.surface)
	dolphins.step(nav,water,camera,quality)
	wildlife.step(dt,nav,camera,sun_clock.night,quality)
	wake.simulate(nav.time,nav.pos,nav.fwd,nav.speed,nav.impact,nav.yaw_rate,quality)
	water.update_view(camera,nav.pos,nav.fwd,nav.speed)
	marine.step(nav,water,camera,quality)
	flora.step(nav,water,camera,quality)
	seabirds.step(nav,water,camera,quality,dark)
	spindrift.update_spindrift(dt,nav.time,nav.sea,nav.storm,nav.air_velocity(),camera,quality)
	lens.update_lens(dt,nav.time,nav.climate.rain,nav.air_velocity(),camera,nav.impact,quality)
	spray.update_spray(dt,nav.time,ship,nav.speed,nav.climate.rain,nav.air_velocity(),camera,water.surface)
	_refresh_reflection_activity()

func instruments() -> void:
	var condition:Dictionary={}
	if damage_model!=null:
		condition={"sail":damage_model.sail,"hull":damage_model.hull,"rudder":damage_model.rudder,
			"flood":damage_model.flood,"stage":damage_model.worst_stage()}
	ui.display_state({"clock":sun_clock.clock_text(),"dynamic":sun_clock.running,
		"auto_weather":nav.climate.auto_weather,"fog":nav.climate.sea_fog,"weather_name":nav.climate.description(),
		"pilot":pilot.active,"mode_text":pilot.description(),"ordered":pilot.ordered,"pressure":nav.climate.pressure,
		"subject":wildlife.subject_name(),"distance_m":wildlife.range_m,"watching":wildlife.watching,
		"glimpse":wildlife.alert if wildlife.alert_until>wildlife.elapsed else "",
		"damage":condition,"heading":nav.heading,"speed":nav.speed,"wind_dir":nav.wind_dir,
		"wind":nav.wind,"helm":nav.helm_readings(),"trim":nav.trim,"miles":nav.miles,"weather":nav.weather,
		"light":light_mode,"camera":camera.view,"horizon":camera.level_horizon,"paused":paused,"muted":muted,
		"hidden":hidden,"quality":quality,"walking":camera.walking,"wheel_reach":camera.helm_reach()})

func _process(dt:float) -> void:
	if not _world_ready or not is_inside_tree(): return
	dt=minf(.16667,dt)
	var pad:Vector2=controls.sample(dt,paused or chart.visible,camera,wildlife)
	if not paused:
		var turn:=float(Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT))-float(Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
		var hoist:=float(Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))-float(Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN))
		if chart.visible:
			drive(dt,0.,0.,0.)
		elif camera.walking:
			# An unattended wheel returns amidships; walking is not remote steering.
			camera.walker.input=controls.walk_input()
			drive(dt,0.,0.,camera.sheet_ease(controls))
		else:
			drive(dt,turn if turn!=0. else pad.x,hoist if hoist!=0. else pad.y,controls.sheet_input(paused))
	if paused and reflection_settle_frames > 0:
		reflection_settle_frames -= 1
		if reflection_settle_frames == 0:
			_sync_reflection_activity()
	if sound!=null:
		sound.update_sound(dt,nav.time,nav.speed,nav.wind,nav.climate.rain,nav.canvas,nav.attitude.z,nav.impact,camera.view!=0,muted,paused)
	# Helm digits need not rebuild every render frame. Discrete controls still
	# refresh immediately via action(), including while paused.
	if not paused and not hidden:
		hud_elapsed += dt
		if hud_elapsed >= HUD_STEP:
			hud_elapsed = fmod(hud_elapsed, HUD_STEP)
			instruments()

func recenter() -> void:
	# Keep positions within one kilometre of the local origin. This preserves
	# submillimetre detail while a voyage and its log can run indefinitely.
	var shift:Vector2=(nav.pos/1000.).round()*1000.
	nav.pos-=shift
	nav.log_distance+=Vector2i(shift)
	water.translate_domain(shift)
	marine.translate_domain(shift)
	flora.translate_domain(shift)
	seabirds.translate_domain(shift)
	dolphins.translate_domain(shift)
	wildlife.translate_domain(shift)
	spray.translate_domain(shift)
	wake.translate_domain(shift)

static func _drain_jobs() -> void:
	pass

func _exit_tree() -> void:
	# Godot 4.7.2 can wait for an already idle worker when a queue of low-
	# priority jobs survives shutdown (godotengine/godot#126038). Submit a
	# low-priority fence after releasing the render targets, then join it.
	RenderingServer.force_sync()
	var fence:=WorkerThreadPool.add_task(_drain_jobs,false,"Aurora shutdown fence")
	WorkerThreadPool.wait_for_task_completion(fence)
