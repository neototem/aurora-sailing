extends SceneTree
## Official Godot 4.7.2: --headless --path . --script res://tools/qa/unified_rig_restore.gd -- --qa --live
## Ordinary storm failure first; controlled hoists then separate otherwise
## indistinguishable histories and exercise checkpoints from the original v1.
var game
var checks:=0
var failures:=0

func _initialize():call_deferred("run")

func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("RIG_CHECKPOINT: ",why)

func scene():
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)

func tap(k:Key)->void:
	for down in [true,false]:
		var ev:=InputEventKey.new()
		ev.keycode=k;ev.physical_keycode=k;ev.pressed=down
		Input.parse_input_event(ev);Input.flush_buffered_events()

func verify(caps:Array,failed:bool,which:String)->void:
	var ship=game.ship
	check(ship.jib_stow_checkpoint()==caps,which+" retained areas")
	for i in ship.jibs.size():
		var j=ship.jibs[i]
		var loose:bool=failed and caps[i]<0.
		check(j.loose_root.visible==loose and j.thimble.visible!=loose,which+" clew "+str(i))
		check(j.sheets[0].visible!=loose and j.sheets[1].visible!=loose,which+" sheets "+str(i))
		if caps[i]>=0.:check(j.last_set<=caps[i],which+" cap actually applied "+str(i))
		if loose:check(j.corner.position.is_finite(),which+" finite torn eye "+str(i))

func rig_fixture(canvas:float,failed:bool)->void:
	var n=game.nav
	n.damage.reset()
	n.trim=canvas;n.canvas=canvas
	game.draw_world(0.)
	if failed:
		n.damage.sail=0.
		game.draw_world(0.)

func legacy_slot()->void:
	var v=game.voyage
	var payload:Dictionary=v._capture(game)
	payload.records=game.wildlife.seen
	# Original v1 writer: there is deliberately no optional rig field.
	var bytes:=var_to_bytes(payload)
	var f:=FileAccess.open("user://"+v.file,FileAccess.WRITE)
	f.store_32(v.MAGIC);f.store_32(1);f.store_buffer(v._digest(bytes));f.store_buffer(bytes);f.close()

func run():
	scene()
	if not game.testing or not game.voyage.file.begins_with("qa-"):
		quit(2);return
	var v=game.voyage
	var n=game.nav
	var d=n.damage
	tap(KEY_3)
	var broke:=-1.
	for sec in 500:
		var goal:float=n.wind_dir+PI-1.35
		var turn:=clampf(1.5*angle_difference(n.heading,goal)-3.*n.yaw_rate,-1.,1.)
		game.drive(1.,turn,0.)
		if d.stage(d.sail)==3:broke=n.time;break
	check(broke>0.,"natural wind did not tear full canvas")
	if broke<0.:game.free();quit(1);return
	for i in 60:game.drive(1./30.,0.,0.)
	var free_caps:=[-1.,-1.,-1.]
	verify(free_caps,true,"actual gale")
	var orig_damage:Dictionary=v._capture(game).damage.duplicate(true)
	var orig_canvas:float=n.canvas
	tap(KEY_F5)
	check(FileAccess.file_exists("user://"+v.file),"F5 saved")
	tap(KEY_1)
	for i in 60:game.drive(.15,0.,-1.)
	tap(KEY_ESCAPE);game.action("repair");tap(KEY_ESCAPE)
	check(d.sail==1. and n.canvas<.01,"ordinary strike and practice repair")
	n.pos+=Vector2(2300.,-3000.);game.recenter();game.draw_world(0.)
	tap(KEY_F9)
	check(v._capture(game).damage==orig_damage and n.canvas==orig_canvas,"no repaired damage after F9")
	verify(free_caps,true,"gale first draw")
	for i in 120:game.drive(1./30.,0.,0.)
	verify(free_caps,true,"gale after four seconds")

	# The first sail was rolled, the second was barely set, and the third
	# was exposed when the fixture tore. Hoist fully AFTER the tear. Saving
	# the current trim alone would release all three on the next F9.
	rig_fixture(.225,true)
	var mixed:Array=game.ship.jib_stow_checkpoint()
	check(mixed[0]==0. and mixed[1]>0. and mixed[1]<.045 and mixed[2]==-1.,"mixed fixture")
	n.trim=1.;n.canvas=1.;game.draw_world(0.)
	verify(mixed,true,"fully hoisted after mixed tear")
	tap(KEY_F5)
	rig_fixture(0.,true)
	verify([0.,0.,0.],true,"all rolled before same-stage restore")
	tap(KEY_F9)
	verify(mixed,true,"same stage, different history")
	var sample:Vector3=game.ship.jibs[2].corner.position
	rig_fixture(1.,true)
	tap(KEY_F9)
	check(game.ship.jibs[2].corner.position.distance_to(sample)<.00001,"rope seed leaked outgoing pose")
	game.queue_free();await process_frame;await process_frame
	scene()
	v=game.voyage;n=game.nav
	tap(KEY_F9)
	verify(mixed,true,"fresh launch")
	check(game.ship.jibs[2].corner.position.distance_to(sample)<.00001,"fresh scene differs from same-process release")

	# Changing a failed ship to intact and back must not leak a previous
	# visual or silently repair structure at the same numerical canvas.
	rig_fixture(.225,false);tap(KEY_F5)
	rig_fixture(.225,true);tap(KEY_F9)
	verify(free_caps,false,"intact")
	rig_fixture(0.,true);n.trim=1.;n.canvas=1.;game.draw_world(0.);tap(KEY_F5)
	rig_fixture(1.,true);tap(KEY_F9)
	verify([0.,0.,0.],true,"all rolled, saved fully hoisted")

	# Older files lack exact tear-time history; choose the saved hoist on
	# both incoming rigs, even when the old and incoming stages are equal.
	rig_fixture(.225,true);legacy_slot()
	rig_fixture(0.,true);tap(KEY_F9);verify(mixed,true,"old v1 from rolled")
	rig_fixture(1.,true);tap(KEY_F9);verify(mixed,true,"old v1 from loose")
	rig_fixture(0.,false);legacy_slot();rig_fixture(1.,true);tap(KEY_F9)
	verify(free_caps,false,"old intact v1")
	var shape:Dictionary=v._capture(game)
	var data:=shape.duplicate(true);data.records=[]
	data.jib_caps=free_caps
	check(not v._valid(data,shape),"intact slot must not carry failed-gear caps")
	data.damage.sail=0.
	for bad in [null,{},PackedFloat32Array([0.,0.,0.]),[],[0.,0.],[0.,0.,0.,0.],[true,0.,0.],[0,0.,0.],[-.1,0.,0.],[-2.,0.,0.],[.045,0.,0.],[1.,0.,0.],[NAN,0.,0.],[INF,0.,0.]]:
		data.jib_caps=bad
		check(not v._valid(data,shape),"invalid caps accepted: "+str(bad))
	data.jib_caps=mixed
	check(v._valid(data,shape),"valid mixed caps")
	data.erase("jib_caps");data.nav.canvas=1.01
	check(not v._valid(data,shape),"invalid legacy hoist rejected before fallback")
	var dir:=DirAccess.open("user://")
	for tail in ["",".bak",".tmp"]:
		if dir.file_exists(v.file+tail):dir.remove(v.file+tail)
	print("RIG_CHECKPOINT: ",checks," checks, ",failures," failures; natural gale at ",snappedf(broke,.01)," s; mixed caps ",mixed)
	game.queue_free();await process_frame;await process_frame;quit(1 if failures else 0)
