extends SceneTree
## Test real pause menu inputs and deterministic platform defaults. No local
## player settings are read/written or hardware performance claims inferred.
const Main=preload("res://code/main.gd")
var checks:=0
var errors:=0
func _initialize(): call_deferred("run")
func ck(ok:bool, why:String):
	checks+=1
	if not ok: errors+=1; printerr("MENU_STARTUP: ",why)

func tap(k:Key) -> void:
	var e:=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=true
	Input.parse_input_event(e);Input.flush_buffered_events()
	e=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=false
	Input.parse_input_event(e);Input.flush_buffered_events()

func joy(k:JoyButton) -> void:
	var e:=InputEventJoypadButton.new();e.device=0;e.button_index=k;e.pressed=true
	Input.parse_input_event(e);Input.flush_buffered_events()
	e=InputEventJoypadButton.new();e.device=0;e.button_index=k;e.pressed=false
	Input.parse_input_event(e);Input.flush_buffered_events()

func startup_defaults():
	var cfg:=ConfigFile.new()
	var flags:=PackedStringArray()
	ck(Main.startup_quality("macOS",cfg,flags)==0,"fresh Mac did not start Economy")
	for platform in ["Windows","Linux"]:
		ck(Main.startup_quality(platform,cfg,flags)==2,"desktop High default changed")
	cfg.set_value("sound","muted",true)
	ck(Main.startup_quality("macOS",cfg,flags)==0,"partial saved preferences forced High")
	for tier in [0,1,2]:
		cfg.set_value("display","quality",tier)
		for platform in ["macOS","Windows","Linux"]:
			ck(Main.startup_quality(platform,cfg,flags)==tier,"saved explicit tier ignored")
			ck(Main.startup_quality(platform,cfg,PackedStringArray(["--economy"]))==0,"documented economy CLI ignored")
	cfg.set_value("display","quality",99)
	ck(Main.startup_quality("macOS",cfg,flags)==2,"corrupt tier not clamped")
	cfg.set_value("display","quality",-9)
	ck(Main.startup_quality("Windows",cfg,flags)==0,"negative tier not clamped")

func preference_roundtrip(game):
	# Use a new scratch config, never the player's actual user://helm.cfg.
	var old_path:String=game.settings_path;var old_testing:bool=game.testing
	var original:int=game.quality
	game.settings_path="user://quality-roundtrip-%d.cfg"%Time.get_ticks_usec()
	game.testing=false
	var cfg:=ConfigFile.new()
	cfg.set_value("display","quality",2)
	game.choose_startup_quality("macOS",cfg,PackedStringArray(["--economy"]))
	ck(game.quality==0 and game.preferred_quality==2,"CLI did not preserve actual preference separately")
	game.save_settings()
	var readback:=ConfigFile.new()
	ck(readback.load(game.settings_path)==OK and readback.get_value("display","quality")==2,"session CLI override overwrote chosen tier")
	game.action("quality")
	ck(readback.load(game.settings_path)==OK and readback.get_value("display","quality")==1,"new explicit Q tier not persisted")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.settings_path))
	game.settings_path=old_path;game.testing=old_testing
	game.quality=original;game.preferred_quality=original
	game.apply_quality();game.instruments()

func selected(face)->String:
	return face.ITEMS[face.choice]

func targets(face,label:String)->void:
	# A headless frame still builds the CanvasItem draw list; the renderer
	# doesn't produce pixels. Reconcile the actual interactive zones, not a mock.
	await process_frame; await process_frame
	ck(face.zones.size()==face.ITEMS.size(),label+": zones do not match active items")
	for i in face.ITEMS.size():
		ck(face._area(i).has_area(),label+": invisible "+face.ITEMS[i])
		ck(face._item_at(face._area(i).get_center())==i,label+": invalid mouse hit "+face.ITEMS[i])

func run():
	startup_defaults()
	var game=load("res://main.tscn").instantiate()
	root.add_child(game);game.set_process(false)
	preference_roundtrip(game)
	var face=game.ui._face
	game.action("pause")
	await targets(face,"healthy")
	ck(not face.ITEMS.has("repair"),"sound boat advertised action")
	face.choice=face.ITEMS.find("reset")
	tap(KEY_DOWN)
	ck(selected(face)=="quit","healthy Reset->Quit keyboard order")
	tap(KEY_UP)
	ck(selected(face)=="reset","healthy Quit->Reset keyboard order")
	joy(JOY_BUTTON_DPAD_DOWN)
	ck(selected(face)=="quit","healthy controller encountered invisible repair")
	joy(JOY_BUTTON_DPAD_UP)
	ck(selected(face)=="reset","healthy reverse controller order")
	# Integrated candidate uses the actual damage model. Standalone gameplay
	# branch tests the same production display contract with a damaged payload
	# because its separately owned damage dependency is not present yet.
	var live:=game.damage_model!=null
	if live:
		game.damage_model.sail=.54;game.damage_model.flood=.11
		game.instruments()
	else:
		var s:Dictionary=face.state.duplicate(true)
		s.damage={"sail":.54,"rudder":1.,"hull":1.,"flood":.11,"stage":2}
		face.display(s)
	await targets(face,"damaged")
	ck(face.ITEMS.has("repair") and selected(face)=="reset","damage changed unrelated selection")
	tap(KEY_DOWN);ck(selected(face)=="repair","keyboard cannot select repair")
	tap(KEY_DOWN);ck(selected(face)=="quit","repair disturbed quit order")
	joy(JOY_BUTTON_DPAD_UP);ck(selected(face)=="repair","controller cannot select repair")
	var hit:int=face._item_at(face.zones.repair.get_center())
	ck(hit==face.ITEMS.find("repair"),"repair hitbox missing")
	var position:Vector2=face.zones.repair.get_center()
	var click:=InputEventMouseButton.new();click.button_index=MOUSE_BUTTON_LEFT;click.position=position;click.pressed=true
	face._gui_input(click)
	ck(face.held==hit,"repair press did not bind to repair")
	# Activate with controller while the mouse is down; the now-removed
	# repair row must clear its held target rather than activate Quit.
	if live:
		joy(JOY_BUTTON_A)
		ck(game.paused and game.damage_model.sail==1. and game.damage_model.flood==0.,"actual controller repair did not reset damage")
	else:
		var s:Dictionary=face.state.duplicate(true);s.damage={}
		face.display(s)
	click=InputEventMouseButton.new();click.button_index=MOUSE_BUTTON_LEFT;click.position=position;click.pressed=false
	face._gui_input(click)
	ck(game.paused and face.held==-1 and selected(face)=="reset","removed repair did not return to safe row")
	await targets(face,"repaired")
	tap(KEY_DOWN);ck(selected(face)=="quit","post-repair keyboard order")
	joy(JOY_BUTTON_DPAD_UP);ck(selected(face)=="reset","post-repair controller order")
	for player in game.sound.voices.values():player.stop()
	await create_timer(.25).timeout
	game.queue_free();await process_frame;await create_timer(.15).timeout
	print("MENU_STARTUP checks=",checks," failures=",errors," actual_damage_model=",live)
	quit(0 if errors==0 else 1)
