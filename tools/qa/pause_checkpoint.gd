extends SceneTree
## Routed SDL, keyboard and physical-window mouse events on the actual entry scene.
## --desktop=1280x720/1440x900/1920x1080. Always isolate XDG in the runner.
var g
var face
var errors:=0
var checks:=0
var slot:String

func _initialize():call_deferred("run")

func ck(ok:bool,why:String):
	checks+=1
	if not ok:errors+=1;printerr("CHECKPOINT: ",why)

func send(e:InputEvent):
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func joy(b:JoyButton):
	for down in [true,false]:
		var e:=InputEventJoypadButton.new()
		e.device=0;e.button_index=b;e.pressed=down;send(e)

func key(k:Key):
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=k;e.physical_keycode=k;e.pressed=down;send(e)

func mouse_at(p:Vector2,down:bool):
	var e:=InputEventMouseButton.new()
	e.position=p;e.global_position=p;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down;send(e)

func point(id:String)->Vector2:
	var r:Rect2=face.zones.get(id,Rect2())
	ck(r.has_area(),"missing click target "+id)
	return r.get_center()*Vector2(root.size)/root.get_visible_rect().size

func click(id:String):
	var p:=point(id)
	mouse_at(p,true);mouse_at(p,false)

func layout():
	await process_frame;await process_frame
	var viewport:=Rect2(Vector2.ZERO,face.size)
	var scale:=Vector2(root.size)/root.get_visible_rect().size
	ck(face.zones.size()==face.ITEMS.size(),"stale clickable rows")
	for id in face.ITEMS:
		var r:Rect2=face.zones.get(id,Rect2())
		ck(viewport.encloses(r) and r.has_area() and face._item_at(r.get_center())==face.ITEMS.find(id),"offscreen or blocked "+id)
		if id in ["save","load","load_cancel","load_confirm"]:
			ck(r.size.y*scale.y>=36. and r.size.x*scale.x>=150.,"small target at actual resolution "+id)
		var overlap := false
		for other in face.zones:
			if other!=id and r.intersects(face.zones[other]):overlap=true
		ck(not overlap,"overlapping zone "+id)

func choose_pad(id:String):
	for i in face.ITEMS.size()+1:
		if face.ITEMS[face.choice]==id:return
		joy(JOY_BUTTON_DPAD_DOWN)
	ck(false,"controller cannot reach "+id)

func notice()->String:
	return g.voyage._notice.text if is_instance_valid(g.voyage._notice) else ""

func settings()->Array:
	return [g.preferred_quality,g.quality,g.muted,g.hidden,DisplayServer.window_get_mode(),g.controls.device,
		g.camera.walking,g.camera.view,g.camera.free_look,Input.mouse_mode,g.camera.dragging,g.camera.level_horizon]

func corrupt(path:String):
	var f:=FileAccess.open(path,FileAccess.WRITE);f.store_buffer(PackedByteArray([1,3,7]));f.close()

func run():
	var desktop:=Vector2i(1280,720)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--desktop="):
			var parts:=arg.trim_prefix("--desktop=").split("x");desktop=Vector2i(int(parts[0]),int(parts[1]))
	root.size=desktop;await process_frame
	change_scene_to_file("res://main.tscn");await scene_changed
	g=current_scene;g.set_process(false);face=g.ui._face
	# Never read or rotate the user's voyage, even if launched without isolation.
	g.voyage.file="qa-menu-checkpoint-%d.aur"%OS.get_process_id()
	slot="user://"+g.voyage.file
	if FileAccess.file_exists(slot) or FileAccess.file_exists(slot+".bak"):
		printerr("Refusing an existing checkpoint fixture");quit(2);return
	ck(root.size==desktop and not g.paused,"wrong scene/window or initial pause")
	var n=g.nav
	var d=n.damage
	# Controller-only path: Home -> mark -> B -> pause -> missing slot -> save.
	joy(JOY_BUTTON_BACK);joy(JOY_BUTTON_A);joy(JOY_BUTTON_B)
	ck(g.pilot.marked and not g.chart.visible,"controller chart route not set")
	n.damage.hull=.42;n.damage.rudder=.61;n.damage.flood=.07;n.canvas=.01
	g.draw_world(0.);d.sail=.12;g.drive(.15,0.,0.);g.draw_world(0.)
	joy(JOY_BUTTON_START);ck(g.paused and face.gamepad,"controller did not open pause")
	await layout()
	var old_load:Rect2=face.zones.load
	choose_pad("load");joy(JOY_BUTTON_A);await layout()
	ck(not old_load.intersects(face.zones.load_confirm),"double-click could confirm in place")
	ck(face._width("Незбережені зміни цього плавання буде втрачено.",17)<face.INNER,"confirmation copy exceeds panel")
	ck(face.confirming_load and face.ITEMS[face.choice]=="load_cancel","load did not open safe confirmation")
	joy(JOY_BUTTON_DPAD_RIGHT);joy(JOY_BUTTON_A)
	ck(notice().contains("немає") and not FileAccess.file_exists(slot) and g.paused,"missing slot")
	choose_pad("save")
	var a:Dictionary=g.voyage._capture(g).duplicate(true)
	var caps:Array=g.ship.jib_stow_checkpoint()
	var preferences:=settings()
	joy(JOY_BUTTON_A)
	ck(notice().contains("збережено") and FileAccess.file_exists(slot),"controller could not save")
	for i in 60:g._process(1./60.)
	ck(g.paused and preferences==settings() and g.voyage._capture(g)==a,"save changed time, input, settings or voyage")
	# Install a genuinely different outgoing course + damage with a worked hatch.
	joy(JOY_BUTTON_B);joy(JOY_BUTTON_BACK);joy(JOY_BUTTON_X);joy(JOY_BUTTON_B)
	ck(not g.pilot.marked,"outgoing course did not change")
	d.reset();g.ship.set_hold_hatch_open(true);g.drive(.7,.4,0.);g.draw_world(0.)
	ck(g.ship.is_hold_hatch_open() and d.hatch_travel>0.,"outgoing hatch did not move")
	joy(JOY_BUTTON_START);choose_pad("load");joy(JOY_BUTTON_A)
	var outgoing:Dictionary=g.voyage._capture(g).duplicate(true)
	joy(JOY_BUTTON_B)
	ck(not face.confirming_load and g.paused and g.voyage._capture(g)==outgoing and g.ship.is_hold_hatch_open(),"B cancelled but mutated state")
	joy(JOY_BUTTON_A);joy(JOY_BUTTON_A)
	ck(not face.confirming_load and not g.pilot.marked,"double A loaded the default selection")
	joy(JOY_BUTTON_A);joy(JOY_BUTTON_DPAD_RIGHT)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	joy(JOY_BUTTON_DPAD_RIGHT);joy(JOY_BUTTON_A)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	joy(JOY_BUTTON_A)
	ck(g.voyage._capture(g)==outgoing and not face.confirming_load,"focus recapture confirmed destructive load")
	joy(JOY_BUTTON_A);joy(JOY_BUTTON_DPAD_RIGHT);joy(JOY_BUTTON_A)
	ck(g.paused and notice()=="Перехід відновлено" and g.voyage._capture(g)==a,"controller did not restore exact saved voyage while paused")
	ck(g.pilot.marked and not g.ship.is_hold_hatch_open() and d.hatch_travel==0. and not d.pump_active and not d.mat_working and g.ship.jib_stow_checkpoint()==caps,"restored course/rig or hatch/station mismatch")
	# Paused hotkeys, backup rotation, and the physically scaled mouse route.
	key(KEY_F9);key(KEY_F9)
	ck(face.confirming_load and face.ITEMS[face.choice]=="load_cancel","repeated F9 confirmed")
	key(KEY_ESCAPE);ck(g.paused and not face.confirming_load,"Esc resumed instead of cancelling")
	key(KEY_F9);key(KEY_RIGHT);key(KEY_ENTER)
	ck(g.paused and not face.confirming_load and g.voyage._capture(g)==a,"keyboard confirmation")
	key(KEY_ESCAPE);g.drive(.37,-.3,0.);key(KEY_ESCAPE)
	var second_time:float=n.time
	key(KEY_F5)
	ck(notice().contains("збережено") and FileAccess.file_exists(slot+".bak") and is_equal_approx(second_time,n.time),"paused F5/rotation")
	await layout()
	click("load");await layout();click("load_cancel")
	ck(g.paused and not face.confirming_load and n.time==second_time,"physical cancel")
	await layout();click("load");await layout()
	var p:=point("load_confirm")
	mouse_at(p,true);key(KEY_ESCAPE);mouse_at(p,false)
	ck(not face.confirming_load and g.paused and n.time==second_time,"stale pressed mouse released across pages")
	await layout();click("save");ck(notice().contains("збережено"),"physical mouse save")
	corrupt(slot);click("load");await layout();click("load_confirm")
	ck(notice().contains("резервну") and g.paused and n.time==second_time,"mouse confirmation did not recover backup")
	corrupt(slot+".bak")
	var safe:Dictionary=g.voyage._capture(g).duplicate(true)
	await layout();click("load");await layout();click("load_confirm")
	ck(notice().contains("Не вдалося") and g.paused and g.voyage._capture(g)==safe,"invalid generations mutated voyage or failed silently")
	# A valid previous generation may still be loaded directly at sea and chart as before.
	key(KEY_ESCAPE);key(KEY_F5);g.drive(.25,0.,0.);key(KEY_F9)
	ck(not g.paused and not face.confirming_load and n.time==second_time,"sea hotkeys lost original semantics")
	key(KEY_TAB);key(KEY_F5);g.drive(.25,0.,0.);key(KEY_F9)
	ck(g.chart.visible and not face.confirming_load and n.time==second_time,"chart hotkeys changed")
	key(KEY_TAB)
	for suffix in ["",".bak",".tmp"]:
		if FileAccess.file_exists(slot+suffix):DirAccess.remove_absolute(slot+suffix)
	for voice in g.sound.voices.values():voice.stop()
	print("PAUSE_CHECKPOINT root=",root.size," canvas=",face.size," fresh_entry=",not g.testing," checks=",checks," failures=",errors)
	await create_timer(.12).timeout;g.queue_free();await process_frame;await create_timer(.15).timeout
	quit(0 if errors==0 else 1)
