extends SceneTree
## Boot the complete scene with the actual Mac profile selector. Observe the
## mirror on tree entry, before main.apply_quality() can hide transient work.
## Run Godot 4.7.2 --headless --path . --script res://tools/qa/startup_ocean_profile.gd
var failures:Array[String]=[]
var checks:=0

func _initialize()->void:
	call_deferred("run")

func check(ok:bool, label:String)->void:
	checks+=1
	if not ok: failures.append(label)

func exercise(label:String, saved:int, override_economy:bool, tier:int)->void:
	var game=load("res://main.tscn").instantiate()
	var cfg:=ConfigFile.new()
	if saved>=0: cfg.set_value("display","quality",saved)
	var args:=PackedStringArray()
	if override_economy: args.append("--economy")
	game.choose_startup_quality("macOS",cfg,args)
	check(game.quality==tier,label+": wrong launch profile")
	check(game.preferred_quality==(0 if saved<0 else saved),label+": saved preference was changed")
	var ocean=game.water
	var observed:Dictionary={}
	ocean.mirror.tree_entered.connect(func():
		observed.mode=ocean.mirror.render_target_update_mode
		observed.pixels=ocean.mirror.size)
	ocean.ready.connect(func(): observed.grids=ocean.grids.keys().duplicate())
	root.add_child(game)
	game.set_process(false)
	var res:int=[196,286,420][tier]
	check(observed.get("grids",[])==[res],label+": wrong grid(s) at ocean ready: "+str(observed.get("grids",[])))
	check(ocean.grids.keys()==[res],label+": unused grid retained after startup")
	var enabled:=tier>0
	check(observed.get("mode",-1)==(SubViewport.UPDATE_ALWAYS if enabled else SubViewport.UPDATE_DISABLED),label+": wrong reflection mode at entry")
	if not enabled:
		check(observed.get("pixels",Vector2i.ZERO)==Vector2i(2,2),label+": allocated an unused full-size reflection")
	check(ocean.plane.mesh==ocean.grids[res],label+": active mesh differs from selected grid")
	check(ocean.mat.get_shader_parameter("use_mirror")==enabled,label+": water shader mismatch")
	check(ocean.mat.get_shader_parameter("spectral_glitter")== (tier==2),label+": spectral glitter mismatch")
	var z:float=ocean.surface(3.125,-1.75)
	for next:int in [2,0,1]:
		game.quality=next
		game.apply_quality()
		game.draw_world(0.)
		check(ocean.plane.mesh==ocean.grids[[196,286,420][next]],label+": live grid switch failed")
		check(ocean.mirror.render_target_update_mode==(SubViewport.UPDATE_ALWAYS if next>0 else SubViewport.UPDATE_DISABLED),label+": live reflection switch failed")
		if next>0: check(ocean.mirror.size==ocean.reflection_extent(root.size,next),label+": live reflection dimensions incorrect")
		check(is_equal_approx(ocean.surface(3.125,-1.75),z),label+": physical surface changed on tier switch")
	print("OCEAN_START ",label," tier=",tier," grids=",observed.get("grids",[])," entry_mirror=",observed.get("pixels")," mode=",observed.get("mode"))
	game.queue_free()
	await process_frame
	await process_frame

func run()->void:
	await exercise("Mac fresh",-1,false,0)
	await exercise("Mac saved balanced",1,false,1)
	await exercise("Mac saved high",2,false,2)
	await exercise("Mac high + --economy",2,true,0)
	for failure in failures: printerr(failure)
	print("OCEAN_STARTUP_PROFILE checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
