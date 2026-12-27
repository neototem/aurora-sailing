extends SceneTree
## godot --headless --path . --script res://tools/passage/voyage.gd -- --qa --live
## Exercise both input routes on the actual scene, including a shifted origin,
## truncated writes, old generations and an exact one-second continuation.
var g
var errors:=PackedStringArray()
var count:=0

func check(ok:bool,why:String)->void:
	count+=1
	if not ok:
		errors.append(why)
		print("FAILED ",why)

func press(code:Key)->void:
	var key:=InputEventKey.new()
	key.keycode=code
	key.pressed=true
	g._input(key)

func click(p:Vector2)->void:
	for down in [true,false]:
		var mouse:=InputEventMouseButton.new()
		mouse.button_index=MOUSE_BUTTON_LEFT
		mouse.position=g.chart.get_global_transform_with_canvas()*p
		mouse.pressed=down
		g._input(mouse)

func clean()->void:
	var dir:=DirAccess.open("user://")
	for tail in ["",".bak",".tmp"]:
		if dir.file_exists(g.voyage.file+tail):dir.remove(g.voyage.file+tail)

func _initialize()->void:
	call_deferred("_run")

func _check_fields()->void:
	# Future changes to the steering or wave-entry integrators should not
	# silently discard their new state across a save.
	var src:Dictionary=g.voyage._sources(g)
	var transient:=["damage","climate","pump_active","mat_working","last_pump_flow_m3s"]
	# Accepted voyage restore deliberately seats the inspection lid. Its
	# command/travel, geometry cache and one-tick intake meters are NOT a
	# second saved water store. Retained volume must still round-trip exactly.
	var hatch_transient:=["_hatch_sampler","_hatch_rate","_last_hatch_flow","hatch_target","hatch_travel","last_hatch_flow_m3s"]
	for group in ["nav","weather","damage","pilot","log"]:
		var missing:=PackedStringArray()
		var keys:PackedStringArray=g.voyage.FIELDS[group].split(" ")
		for info in src[group].get_property_list():
			if not (int(info.usage)&PROPERTY_USAGE_SCRIPT_VARIABLE):continue
			if group=="damage" and info.name in hatch_transient:continue
			if info.name not in keys and info.name not in transient:missing.append(info.name)
		check(missing.is_empty(),"untracked "+group+" fields "+str(missing))

func _full_slot()->void:
	# Fill both bounded histories at sub-metre resolution, after a long
	# voyage. Read them with a newly instantiated scene at its start position.
	var n=g.nav
	n.pos+=Vector2(5200000.,-3100000.)
	g.recenter()
	g.sun_clock.days=37
	g.sun_clock.set_fixed(3)
	g.light_mode=3
	n.select_weather(2,true)
	n.set_manual_sheet(true)
	n.damage.sail=.63
	n.damage.rudder=.29
	n.damage.hull=.28
	n.damage.pump_phase=.347
	n.damage.mat_progress=.923
	n.damage.flood=.68
	g.pilot.set_mark(n.absolute_x()+162810.0021,n.absolute_z()-98037.004)
	g.pilot.engage(n)
	g.drive(.53,0.,0.)
	g.logbook.track_x.clear()
	g.logbook.track_z.clear()
	for i in g.logbook.CAP:
		g.logbook.track_x.append(n.absolute_x()-float(i)*.017)
		g.logbook.track_z.append(n.absolute_z()+float(i)*.013)
	g.wildlife.seen.clear()
	for i in 48:
		var k:int=i%g.wildlife.NAMES.size()
		g.wildlife.seen.append({"id":k,"name":g.wildlife.NAMES[k],"time":"23:59","bearing":359,
			"range":120,"x":n.absolute_x()-float(i)*.019,"z":n.absolute_z()+float(i)*.023})
	n.damage.pump_active=true
	n.damage.mat_working=true
	press(KEY_F5)
	var full_size:=FileAccess.get_file_as_bytes("user://"+g.voyage.file).size()
	var snapshot:Dictionary=g.voyage._capture(g).duplicate(true)
	var journal:Array=g.wildlife.seen.duplicate(true)
	var sample:float=g.water.surface(n.pos.x,n.pos.y)
	print("Full checkpoint %d bytes"%full_size)
	check(full_size>131072 and full_size<g.voyage.LIMIT,"full checkpoint within limit")
	g.queue_free()
	await process_frame
	await process_frame
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.start_live()
	press(KEY_F9)
	var state:Dictionary=g.voyage._capture(g)
	for key in snapshot:
		check(snapshot[key]==state[key],"fresh scene "+key)
	check(g.wildlife.seen==journal,"all 48 sightings preserved")
	check(g.water.surface(g.nav.pos.x,g.nav.pos.y)==sample,"fresh scene same ocean")
	check(not g.nav.damage.pump_active and not g.nav.damage.mat_working,"operators released")
	check(g.nav.manual_sheet and g.pilot.active,"manual sheets with automatic course")
	check(g.sun_clock.days==37 and g.sun_clock.current_mode==3 and not g.sun_clock.running,"fixed night")
	g.drive(5.,0.,0.)
	check(g.logbook.track_x.size()<8192 and g.logbook.track_x.size()>6100,"log compaction after load")

func _run()->void:
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	if not g.testing or not g.voyage.file.begins_with("qa-"):
		quit(2)
		return
	clean()
	g.start_live()
	_check_fields()
	var n=g.nav
	var slot:String="user://"+g.voyage.file
	var initial:float=n.time
	press(KEY_F9)
	check(n.time==initial and not FileAccess.file_exists(slot),"empty avoids mutation")
	g.drive(.10,0.,0.)
	# Begin near the boundary and let the real fixed step perform the rebase.
	n.pos=Vector2(766.,-766.)
	n.damage.sail=.79
	n.damage.hull=.58
	n.damage.rudder=.86
	n.damage.flood=.21
	n.damage.mat_progress=.731
	n.damage.pump_phase=.343
	g.drive(8.006,0.,0.)
	check(n.log_distance==Vector2i(1000,-1000),"kilometre rebase")
	check(g.wildlife.seen.size()>0,"encounter journal populated")
	check(g.water.carried_x!=0. and g.water.carried_z!=0.,"moving surface")
	press(KEY_TAB)
	var point:Vector2=g.chart.plot_center+Vector2(163.,-120.)
	click(point)
	check(g.pilot.marked and g.chart.project(g.pilot.mark_x,g.pilot.mark_z).distance_to(point)<.01,"chart click and absolute projection")
	press(KEY_P)
	check(g.pilot.active,"chart pilot engaged")
	g.drive(.49,0.,0.)
	var at_save:Dictionary=g.voyage._capture(g).duplicate(true)
	var sightings:Array=g.wildlife.seen.duplicate(true)
	var sample:float=g.water.surface(n.pos.x,n.pos.y)
	press(KEY_F5)
	check(FileAccess.file_exists(slot),"chart save created")
	if not FileAccess.file_exists(slot):
		print("NOTICE ",g.voyage._notice.text)
		clean()
		quit(1)
		return
	g.drive(1.,0.,0.)
	var continued:Dictionary=g.voyage._capture(g).duplicate(true)
	press(KEY_TAB)
	press(KEY_5)
	press(KEY_T)
	press(KEY_F)
	g.drive(2.,.55,0.)
	n.damage.reset()
	n.pos+=Vector2(2200.,-3200.)
	g.recenter()
	g.pilot.remove_mark()
	g.wildlife.seen.clear()
	g.logbook.track_x.clear()
	g.logbook.track_z.clear()
	g.wake.inject(Vector2.ZERO,3.,2.)
	g.ship.set_hold_hatch_open(true)
	g.drive(g.FIXED,0.,0.)
	check(g.ship.is_hold_hatch_open(),"outgoing voyage has a worked hatch")
	press(KEY_F9)
	check(not g.ship.is_hold_hatch_open() and not n.damage.hatch_target and n.damage.hatch_travel==0. and n.damage.last_hatch_flow_m3s==0.,"accepted F9 must secure hatch and discard its last flow")
	var restored:Dictionary=g.voyage._capture(g)
	for id in at_save:
		check(at_save[id]==restored[id],"restored "+id)
	check(g.wildlife.seen==sightings and g.chart.life==g.wildlife,"records and chart use restored life")
	check(g.water.surface(n.pos.x,n.pos.y)==sample,"wave elevation at ship")
	check(g.wake.impulses.is_empty() and g.wildlife.surface.rings.is_empty(),"clear pending future spray")
	check(not g.wildlife.watching and g.camera.view==0 and not g.camera.walking,"stern and no station held")
	g.drive(1.,0.,0.)
	var replayed:Dictionary=g.voyage._capture(g)
	for id in ["nav","pilot","clock","weather","damage","ocean","log","drift"]:
		check(replayed[id]==continued[id],"same dynamics one second later "+id)
	press(KEY_F5)
	check(FileAccess.file_exists(slot+".bak"),"rotate backup")
	press(KEY_ESCAPE)
	press(KEY_F9)
	check(n.time==continued.nav.time,"paused F9 ignored")
	press(KEY_ESCAPE)
	press(KEY_TAB)
	var damaged:=FileAccess.get_file_as_bytes(slot)
	damaged[-1]^=1
	var out:=FileAccess.open(slot,FileAccess.WRITE)
	out.store_buffer(damaged)
	out.close()
	press(KEY_F9)
	check(g.chart.visible and g.chart.follow and g.chart.center_x==n.absolute_x(),"chart still open and re-centred")
	check(n.time==at_save.nav.time and g.voyage._notice.text.contains("резервну"),"corruption falls back to valid older generation")
	press(KEY_F5)
	check(FileAccess.file_exists(slot+".bak"),"damaged primary never rotates into fallback")
	out=FileAccess.open(slot,FileAccess.WRITE)
	out.store_8(17)
	out.close()
	out=FileAccess.open(slot+".bak",FileAccess.WRITE)
	out.store_32(g.voyage.MAGIC)
	out.store_32(g.voyage.VERSION+1)
	out.store_buffer(damaged.slice(8))
	out.close()
	g.drive(.576,-.61,0.)
	var before_error:Dictionary=g.voyage._capture(g).duplicate(true)
	press(KEY_F9)
	check(before_error==g.voyage._capture(g),"invalid version and truncated primary leave running world intact")
	var invalid:=before_error.duplicate(true)
	invalid.records=[]
	invalid.nav.weather=127
	check(not g.voyage._valid(invalid,before_error),"reject invalid weather index")
	invalid.nav.weather=1
	invalid.nav.script="user://unexpected"
	check(not g.voyage._valid(invalid,before_error),"reject out-of-schema keys")
	clean()
	await _full_slot()
	clean()
	print("CHECKPOINT %s %d checks  %d bytes  %d sightings  %s"%["PASS" if errors.is_empty() else "FAIL",count,damaged.size(),sightings.size(),str(errors)])
	g.queue_free()
	await process_frame
	await process_frame
	quit(0 if errors.is_empty() else 1)
