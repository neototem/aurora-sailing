extends SceneTree
## Linux CI: use a NEW mktemp directory as XDG_DATA_HOME and pass --qa --live.
## This test intentionally uses the real slot basenames in disposable app data.
## It will NOT touch any pre-existing primary/backup/pending file.
const Voyage=preload("res://code/passage/voyage.gd")
const PREFIX="user://"
const EXT=Voyage.EXTENDED_FILE
const OLD=Voyage.LEGACY_FILE
var g
var checks:=0
var errors:=0

func _initialize():call_deferred("run")

func ck(ok:bool,why:String):
	checks+=1
	if not ok:
		errors+=1
		printerr("SAVE_COMPAT: ",why)

func key(k:Key):
	for pressed in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=k;e.physical_keycode=k;e.pressed=pressed
		Input.parse_input_event(e);Input.flush_buffered_events()

func notice()->String:
	return g.voyage._notice.text if is_instance_valid(g.voyage._notice) else ""

func path_exists(name:String)->bool:
	return FileAccess.file_exists(PREFIX+name)

func files(slot:String)->Dictionary:
	var out:={}
	for suffix in ["",".bak",".tmp"]:
		var name:=slot+String(suffix)
		if path_exists(name):out[suffix]=FileAccess.get_sha256(PREFIX+name)
	return out

func erase(name:String):
	if path_exists(name):ck(DirAccess.remove_absolute(PREFIX+name)==OK,"fixture cleanup "+name)

func wipe(slot:String):
	for suffix in ["",".bak",".tmp"]:erase(slot+suffix)

func bytes(name:String,value:PackedByteArray):
	var f:=FileAccess.open(PREFIX+name,FileAccess.WRITE)
	ck(f!=null,"fixture opened "+name)
	if f==null:return
	f.store_buffer(value);f.close()

func invalid(name:String):
	bytes(name,PackedByteArray([1,3,7]))

func envelope(name:String,version:int,payload:Dictionary):
	var body:=var_to_bytes(payload)
	var f:=FileAccess.open(PREFIX+name,FileAccess.WRITE)
	ck(f!=null,"envelope opened "+name)
	if f==null:return
	f.store_32(Voyage.MAGIC);f.store_32(version)
	f.store_buffer(Voyage._digest(body));f.store_buffer(body);f.close()

# Only the common magic/version prefix is defined for a future envelope.
# A short version marker and a long envelope with non-v1 digest are both
# legal unknown-version candidates; use the same malformed bytes with v1
# as negative controls to ensure ordinary corruption recovery remains.
func irregular_envelope(name:String,version:int,short:bool):
	var f:=FileAccess.open(PREFIX+name,FileAccess.WRITE)
	ck(f!=null,"irregular envelope opened "+name)
	if f==null:return
	f.store_32(Voyage.MAGIC);f.store_32(version)
	if not short:
		var unknown:=PackedByteArray()
		unknown.resize(Voyage.HEADER+19)
		unknown.fill(0xa6)
		f.store_buffer(unknown)
	f.close()

func state(mark:float,sail:float,flood:float):
	var n=g.nav
	n.damage.reset()
	n.canvas=.61;g.draw_world(0.)
	n.damage.sail=sail;n.damage.rudder=.63;n.damage.hull=.72;n.damage.flood=flood
	n.damage.mat_progress=.229
	g.pilot.set_mark(mark,-mark)
	g.draw_world(0.)
	n.canvas=.01;g.draw_world(0.)

func matches(mark:float,sail:float,flood:float)->bool:
	var n=g.nav
	return g.pilot.marked and g.pilot.mark_x==mark and g.pilot.mark_z==-mark and \
		n.damage.sail==sail and n.damage.flood==flood and n.damage.hull==.72 and n.damage.rudder==.63 and \
		n.damage.mat_progress==.229

func fixture_writer(slot:String)->RefCounted:
	var v=Voyage.new(true)
	v.file=slot
	return v

func run():
	# Match the *actual* Godot user directory, not a guessed path.
	var box:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var app_dir:=OS.get_user_data_dir().simplify_path()
	if OS.get_name()!="Linux" or not OS.get_cmdline_user_args().has("--qa") or \
			not box.is_absolute_path() or not box.get_file().begins_with("aurora-save-qa-") or \
			not app_dir.begins_with(box+"/"):
		printerr("SAVE_COMPAT: refusing non-isolated data; set XDG_DATA_HOME to a fresh aurora-save-qa-* directory")
		quit(2);return
	if not files(OLD).is_empty() or not files(EXT).is_empty():
		printerr("SAVE_COMPAT: refusing pre-existing checkpoint fixture")
		quit(2);return

	change_scene_to_file("res://main.tscn");await scene_changed
	g=current_scene;g.set_process(false)
	var qa=g.voyage
	ck(qa.file.begins_with("qa-passage-"),"QA naming unchanged")
	g.voyage=Voyage.new(false)
	ck(g.voyage.file==EXT and EXT!=OLD,"authoritative slot distinct")
	var v=g.voyage
	ck(Voyage.VERSION==1,"unchanged payload version")
	var legacy=fixture_writer(OLD)

	key(KEY_F9);ck(notice().contains("немає") and files(OLD).is_empty() and files(EXT).is_empty(),"new installation F9")
	state(10.,1.,.08);ck(legacy.save(g),"legacy-compatible payload fixture")
	var dry:=files(OLD)
	ck(not legacy._read(OLD,v._capture(g)).has("jib_caps"),"old normal shape")
	# An actual QA instance may not import a player's legacy slot.
	g.voyage=qa
	state(11.,.8,.11);key(KEY_F9)
	ck(notice().contains("немає") and matches(11.,.8,.11) and files(OLD)==dry,"QA does not use legacy")
	g.voyage=v
	state(12.,.8,.12);key(KEY_F9)
	ck(matches(10.,1.,.08) and notice().contains("старий перехід"),"normal legacy restore")
	ck(files(OLD)==dry and files(EXT).is_empty(),"F9 legacy fallback read-only")
	# Tear pose is from the actual rig, not an invented jib_caps array.
	state(20.,.1,.23);ck(legacy.save(g),"delivered-preview torn fixture")
	var old_payload:Dictionary=legacy._read(OLD,v._capture(g))
	var caps:Array=g.ship.jib_stow_checkpoint()
	ck(old_payload.get("jib_caps",[])==caps and caps.size()>0,"torn fixture contains actual geometry")
	var old_files:=files(OLD)
	ck(old_files.get(".bak","")==dry.get("",""),"normal legacy generation retained")
	invalid(EXT+".tmp")
	var pending_only:=files(EXT)
	state(21.,1.,.14);key(KEY_F9)
	ck(matches(20.,.1,.23) and g.ship.jib_stow_checkpoint()==caps,"legacy tear pose and damage restored")
	ck(notice().contains("старий перехід") and files(OLD)==old_files and files(EXT)==pending_only,"uncommitted new temporary does not hide legacy or cause writes")

	# Real paused F5 establishes the extended primary and never rotates legacy.
	key(KEY_ESCAPE);ck(g.paused,"pause before migration")
	var exact:Dictionary=v._capture(g).duplicate(true)
	key(KEY_F5);ck(notice().contains("збережено") and g.paused and v._capture(g)==exact,"paused save keeps exact restored voyage")
	var extended:=files(EXT)
	ck(path_exists(EXT) and not path_exists(EXT+".tmp") and files(OLD)==old_files and not path_exists(EXT+".bak"),"first new save leaves legacy generations")
	ck(v._read(EXT,v._capture(g))==old_payload,"migration keeps full saved payload")
	key(KEY_ESCAPE);state(30.,1.,.05)
	# Imitate an ordinary old-format save into the old namespace. Exact old
	# executable downgrade is verified separately on the original writer code.
	ck(legacy.save(g),"legacy side of rollback writes")
	var rollback_old:=files(OLD)
	ck(files(EXT)==extended,"legacy write cannot replace extended generation")
	key(KEY_ESCAPE)
	key(KEY_F9);ck(g.ui._face.confirming_load and matches(30.,1.,.05),"paused load requires confirmation")
	key(KEY_RIGHT);key(KEY_ENTER)
	ck(g.paused and matches(20.,.1,.23) and g.ship.jib_stow_checkpoint()==caps and notice()=="Перехід відновлено","confirmed paused extended load")
	ck(files(OLD)==rollback_old and files(EXT)==extended,"restore does not rewrite either pair")
	key(KEY_ESCAPE)
	key(KEY_TAB);ck(g.chart.visible,"chart hotkeys")
	state(40.,.87,.3);key(KEY_F5)
	var second:=files(EXT)
	ck(second.get(".bak","")==extended.get("","") and files(OLD)==rollback_old,"chart F5 rotates only extended")
	state(41.,1.,.31);key(KEY_F9)
	ck(g.chart.visible and matches(40.,.87,.3),"chart F9 reads extended")
	key(KEY_TAB)

	# Corrupt extended primary: recover its own backup, not the old slot.
	invalid(EXT);var corrupted:=files(EXT)
	key(KEY_F9)
	ck(matches(20.,.1,.23) and g.ship.jib_stow_checkpoint()==caps and notice().contains("резервну"),"recover extended backup")
	ck(files(EXT)==corrupted and files(OLD)==rollback_old,"backup read-only")
	key(KEY_F5)
	ck(files(EXT).get(".bak","")==extended.get("","") and files(OLD)==rollback_old,"corrupt primary never overwrites good backup")
	invalid(EXT);invalid(EXT+".bak")
	state(50.,1.,.21);key(KEY_F9)
	ck(matches(50.,1.,.21) and notice().contains("Не вдалося"),"both new corrupt: no legacy fallback")
	ck(files(OLD)==rollback_old,"corrupt new generations never modify old")
	key(KEY_F5);ck(notice().contains("збережено"),"corrupt generations can be replaced by explicit save")
	# Checksummed future version and structurally incompatible v1 are protected.
	var supported:Dictionary=v._read(EXT,v._capture(g))
	envelope(EXT+".bak",Voyage.VERSION+1,supported)
	var before:=files(EXT)
	key(KEY_F5)
	ck(files(EXT)==before and _blocked() and files(OLD)==rollback_old,"valid future backup refusal")
	var extra:=supported.duplicate(true);extra["future_field"]=19
	envelope(EXT,Voyage.VERSION,extra)
	before=files(EXT)
	key(KEY_F5)
	ck(files(EXT)==before and _blocked(),"checksummed unknown v1 shape refusal")
	key(KEY_F9)
	ck(matches(50.,1.,.21) and notice().contains("Не вдалося"),"unsupported new generations not applied")
	erase(EXT+".bak");before=files(EXT)
	key(KEY_F5)
	ck(files(EXT)==before and _blocked(),"unsupported sole primary refusal")
	# Test every combination of unknown-vs-current version, primary-vs-backup,
	# and short-vs-different envelope. The future case must not use v1 header,
	# digest or payload properties to infer whether the existing file is safe.
	for version in [Voyage.VERSION+17,Voyage.VERSION]:
		for tail in ["",".bak"]:
			for short in [true,false]:
				wipe(EXT)
				var other:=".bak" if tail=="" else ""
				envelope(EXT+other,Voyage.VERSION,supported)
				irregular_envelope(EXT+tail,version,short)
				before=files(EXT)
				key(KEY_F5)
				var tag:="version=%d tail=%s short=%s"%[version,tail,short]
				if version!=Voyage.VERSION:
					ck(files(EXT)==before and _blocked() and files(OLD)==rollback_old,"future envelope preserved "+tag)
				else:
					ck(notice().contains("збережено") and not path_exists(EXT+".tmp") and \
						files(EXT).get(".bak","")==before.get(other,"") and files(OLD)==rollback_old,"current corrupt recovery "+tag)
	# Exercise a supported primary plus corrupt backup and exact legacy backup fallback.
	wipe(EXT);invalid(EXT+".bak")
	state(60.,1.,.19);key(KEY_F9)
	ck(matches(60.,1.,.19) and notice().contains("Не вдалося"),"existing corrupt backup alone blocks legacy fallback")
	wipe(EXT)
	invalid(OLD)
	var old_bad:=files(OLD)
	key(KEY_F9)
	ck(matches(20.,.1,.23) and g.ship.jib_stow_checkpoint()==caps and notice().contains("стару резервну"),"legacy fallback to its backup")
	ck(files(OLD)==old_bad and files(EXT).is_empty(),"legacy backup fallback read-only")
	invalid(OLD+".bak");old_bad=files(OLD)
	state(70.,1.,.17);key(KEY_F9)
	ck(matches(70.,1.,.17) and notice().contains("Не вдалося"),"invalid legacy leaves scene")
	key(KEY_F5)
	ck(path_exists(EXT) and files(OLD)==old_bad and notice().contains("збережено"),"new save despite bad legacy; no old writes")
	# End with empty-new and absent-legacy cases: a first save must stay isolated.
	wipe(EXT);wipe(OLD);key(KEY_F5)
	ck(path_exists(EXT) and files(OLD).is_empty() and notice().contains("збережено"),"new installation save")
	state(71.,1.,.17);key(KEY_F9)
	ck(matches(70.,1.,.17),"new installation read")
	for voice in g.sound.voices.values():voice.stop()
	print("SAVE_COMPAT checks=",checks," failures=",errors," isolated=",app_dir)
	await create_timer(.12).timeout;g.queue_free();await process_frame;await create_timer(.15).timeout
	quit(0 if errors==0 else 1)

func _blocked()->bool:
	return notice().contains("Несумісне") and not path_exists(EXT+".tmp")
