extends RefCounted
## One explicit voyage checkpoint. No scene instances, scripts or input
## bindings are deserialised. Keep the last verified generation as a fallback.
const MAGIC:=0x41555241
const VERSION:=1
const LIMIT:=256*1024
const HEADER:=40 # magic, version and SHA-256 of the payload
const FONT=preload("res://art/NotoSansBold.ttf")
const ShipRig=preload("res://code/ship.gd")
const Damage=preload("res://code/ship_damage.gd")

# Include the integrator memory on both sides of a fixed physics tick.
# Never iterate a file's keys when assigning properties on a live object.
const FIELDS:={
	"scene":"step_timer light_mode",
	"nav":("_wave_entry_decel previous_plane water_velocity pos heading yaw_rate rudder speed wind_dir "+
		"wind sea storm weather miles time trim canvas lateral boom flag attitude motion impact first "+
		"depth_at_stem fwd side log_distance ground_velocity water_miles _sway _boom_rate _tack _heel "+
		"_cloth_load _backed manual_sheet sheet_limit _sheet_luff _sheet_stall"),
	"weather":("auto_weather sea_fog currents current pressure tendency rain fog cloud wind_target sea_target "+
		"front_axis _last_sample _squall_target _fog_target _rain_target _wind_bearing _current_target "+
		"_front_axis"),
	"damage":("sail rudder hull flood last_breach_flow_m3s pump_phase mat_progress _mat_conditions_ok "+
		"_mat_recovery_s _rig_pa _wet_entry _immersion _entry_valid _crest_peak _crest_hull _release"),
	"pilot":("active marked mark_x mark_z holding ordered tacking tack arrived alarm assisted_sail "+
		"_automatic _trim_cap _integral _error _last_switch _lee _bearing _mark_distance _set_time "+
		"_desired_trim _wind _bank _turn_sign _committed"),
	"clock":"hours running night current_mode days",
	"ocean":("domain_x domain_z carried_x carried_z phase_shift track_drift track last_track last_view_time "+
		"last_stern last_wake_strength"),
	"drift":"domain_cell domain_tail current_cell drift",
	"log":"track_x track_z _previous _bearing started",
	"life":"visits opportunities elapsed _last_seen",
	"encounters":"state",
}
const RECORD:={"id":0,"name":"","time":"","bearing":0,"range":0,"x":0.,"z":0.}

# New builds must never rotate the same generations as the old executable.
# Keep the payload at version 1; isolate the slot rather than losing tear history.
const LEGACY_FILE:="passage.aur"
const EXTENDED_FILE:="passage-extended.aur"

var file:=EXTENDED_FILE
var _notice:Label
var _save_problem:=""

func _init(testing:bool)->void:
	if testing:file="qa-passage-%d.aur"%OS.get_process_id()

func _sources(g)->Dictionary:
	return {"scene":g,"nav":g.nav,"weather":g.nav.climate,"damage":g.nav.damage,
		"pilot":g.pilot,"clock":g.sun_clock,"ocean":g.water,"drift":g.flora,
		"log":g.logbook,"life":g.wildlife,"encounters":g.wildlife._rng}

func _capture(g)->Dictionary:
	var data:={}
	var src:=_sources(g)
	for group in FIELDS:
		var row:={}
		for key in FIELDS[group].split(" "):
			row[key]=src[group].get(key)
		data[group]=row
	return data

func _matches(value,example)->bool:
	if typeof(value)!=typeof(example):return false
	match typeof(example):
		TYPE_DICTIONARY:
			if value.size()!=example.size():return false
			for field in example:
				if not value.has(field) or not _matches(value[field],example[field]):return false
		TYPE_ARRAY:
			if value.size()!=example.size():return false
			for i in example.size():
				if not _matches(value[i],example[i]):return false
		TYPE_PACKED_FLOAT64_ARRAY:
			if value.size()>8192:return false
			for f in value:
				if not is_finite(f) or absf(f)>1.e12:return false
		TYPE_PACKED_VECTOR4_ARRAY:
			if value.size()!=example.size():return false
			for v in value:
				if not v.is_finite():return false
		TYPE_FLOAT:return is_finite(value) and absf(value)<1.e12
		TYPE_VECTOR2,TYPE_VECTOR3:return value.is_finite() and value.length_squared()<1.e20
		TYPE_STRING:return value.length()<=80
		TYPE_INT,TYPE_VECTOR2I,TYPE_BOOL:return true
		_:return false
	return true

func _valid(data:Dictionary,shape:Dictionary)->bool:
	if not data.get("records") is Array or data.records.size()>48:return false
	for r in data.records:
		if not _matches(r,RECORD) or r.id<0 or r.id>=6 or r.range<0 or r.range>150 or r.bearing<0 or r.bearing>=360:return false
	var fields:=data.duplicate()
	fields.erase("records")
	fields.erase("jib_caps")
	if not _matches(fields,shape):return false
	if data.has("jib_caps"):
		if Damage.stage(data.damage.sail)!=3 or not ShipRig.valid_jib_checkpoint(data.jib_caps):return false
	var n:Dictionary=data.nav
	if n.weather<0 or n.weather>2 or n.time<0. or n.sea<=0. or n.sea>10.:return false
	if n.storm<0. or n.storm>1. or n.trim<0. or n.trim>1.:return false
	if n.canvas<0. or n.canvas>1.:return false
	if absf(n.pos.x)>769. or absf(n.pos.y)>769. or absf(n.speed)>100.:return false
	if data.scene.step_timer<-.000001 or data.scene.step_timer>.016668:return false
	if data.clock.hours<0. or data.clock.hours>=24. or data.clock.days<0:return false
	if data.clock.current_mode not in [0,1,2,3] or data.scene.light_mode not in [0,1,2,3]:return false
	if data.ocean.phase_shift.size()!=shape.ocean.phase_shift.size():return false
	if data.ocean.domain_x!=n.log_distance.x or data.ocean.domain_z!=n.log_distance.y:return false
	if data.log.track_x.is_empty() or data.log.track_x.size()!=data.log.track_z.size():return false
	for f in ["sail","hull","rudder","flood","mat_progress","pump_phase"]:
		if data.damage[f]<0. or data.damage[f]>1.:return false
	return true

static func _digest(bytes:PackedByteArray)->PackedByteArray:
	var hash_state:=HashingContext.new()
	hash_state.start(HashingContext.HASH_SHA256)
	hash_state.update(bytes)
	return hash_state.finish()

func _read(name:String,shape:Dictionary)->Dictionary:
	var stream:=FileAccess.open("user://"+name,FileAccess.READ)
	if stream==null or stream.get_length()<=HEADER or stream.get_length()>LIMIT:return {}
	if stream.get_32()!=MAGIC or stream.get_32()!=VERSION:return {}
	var expected:=stream.get_buffer(32)
	var bytes:=stream.get_buffer(stream.get_length()-HEADER)
	if bytes.is_empty() or _digest(bytes)!=expected:return {}
	# The safe decoder disallows full object construction.
	var candidate=bytes_to_var(bytes)
	if candidate is Dictionary and _valid(candidate,shape):return candidate
	return {}

# A recognizable future-version prefix or checksum-valid unsupported shape
# is not safe to discard just because this executable cannot decode it.
# Bound reads exactly as in _read; a recognised oversized file is also protected.
func _intact_unreadable(name:String)->bool:
	var stream:=FileAccess.open("user://"+name,FileAccess.READ)
	if stream==null:return FileAccess.file_exists("user://"+name)
	var length:=stream.get_length()
	if length<8 or stream.get_32()!=MAGIC:return false
	# Magic + version are the only shared prefix we may interpret for a
	# future format. It may use a shorter or wholly different envelope.
	if stream.get_32()!=VERSION:return true
	if length<=HEADER:return false
	if length>LIMIT:return true
	var expected:=stream.get_buffer(32)
	var bytes:=stream.get_buffer(length-HEADER)
	return not bytes.is_empty() and _digest(bytes)==expected

func _slot_exists(name:String)->bool:
	return FileAccess.file_exists("user://"+name) or FileAccess.file_exists("user://"+name+".bak")

func save(g)->bool:
	_save_problem=""
	var data:=_capture(g)
	var shape:=data.duplicate()
	data.records=g.wildlife.seen
	if Damage.stage(data.damage.sail)==3:data.jib_caps=g.ship.jib_stow_checkpoint()
	if not _valid(data,shape):return false
	var bytes:=var_to_bytes(data)
	if bytes.is_empty() or bytes.size()+HEADER>LIMIT:return false
	var pending:=file+".tmp"
	var backup:=file+".bak"
	var primary_valid:=not _read(file,shape).is_empty()
	if (not primary_valid and _intact_unreadable(file)) or \
			(_read(backup,shape).is_empty() and _intact_unreadable(backup)):
		_save_problem="Несумісне збереження не перезаписано"
		return false
	var stream:=FileAccess.open("user://"+pending,FileAccess.WRITE)
	if stream==null:return false
	stream.store_32(MAGIC)
	stream.store_32(VERSION)
	stream.store_buffer(_digest(bytes))
	stream.store_buffer(bytes)
	stream.flush()
	var written:=stream.get_error()==OK
	stream.close()
	if not written or _read(pending,shape).is_empty():return false
	var dir:=DirAccess.open("user://")
	if dir==null:return false
	# Recheck immediately before rotation; the preflight may have gone stale.
	primary_valid=not _read(file,shape).is_empty()
	if (not primary_valid and _intact_unreadable(file)) or \
			(_read(backup,shape).is_empty() and _intact_unreadable(backup)):
		_save_problem="Несумісне збереження не перезаписано"
		return false
	# If the last write was interrupted, preserve an intact backup instead
	# of rotating a truncated primary over the only recoverable progress.
	if dir.file_exists(file):
		if not primary_valid:
			if dir.remove(file)!=OK:return false
		else:
			if dir.file_exists(backup) and dir.remove(backup)!=OK:return false
			if dir.rename(file,backup)!=OK:return false
	return dir.rename(pending,file)==OK

func _apply(g,data:Dictionary)->void:
	# Cancel station input first, before restoring the pressure and flood
	# integrators. The player can resume pumping after walking to the brake.
	g.camera.choose(0)
	g.restart_encounters()
	var dest:=_sources(g)
	for group in FIELDS:
		for key in FIELDS[group].split(" "):
			dest[group].set(key,data[group][key])
	g.nav.damage.pump_active=false
	g.nav.damage.mat_working=false
	g.ship.restore_jib_checkpoint(data.get("jib_caps",[]),g.nav.canvas)
	g.wildlife.seen.assign(data.records)
	g.sun_clock._last_time=-1.
	g.sun_clock._last_mode=-1
	# Rebuild the local short-lived fields at the restored FFT phase.
	# Neither a future wake nor a spray streak should span the jump.
	g.water._set_water_origin(Vector2.ZERO)
	g.water.advance(g.nav.time,g.nav.sea)
	g.wake.last_time=-1.
	g.wake.cell_drift=Vector2.ZERO
	g.wake.impulses.clear()
	g.waterline.last=-1.
	g.waterline.deck.last=-1.
	g.spray._last_clock=-1.
	g.spray._domain_offset=Vector3.ZERO
	g.spray.translate_domain(Vector2(g.nav.log_distance))
	g.spray._wind_integral=Vector3.ZERO
	g.lens._wetness=0.
	g.sound.flash=0.
	g.sound.flash_age=1.
	g.sound.thunder_delay=0.
	g.sound.initialized=false
	g.sound.previous_impact=g.nav.impact
	g.sound.bow_hit=g.nav.impact
	g.sound._foot_valid=false
	g.flora.last_t=-1.
	g.flora.last_inventory=-1.
	g.flora.prior_lod=-1
	g.marine.previous_time=-1.
	g.marine.sequence=-1
	g.marine.last_atlas=-1000.
	g.seabirds.last_time=-1.
	g.dolphins.last_t=-1.
	g.chart._drag=false
	g.chart.home()
	g.draw_world(0.)

func restore(g)->String:
	var shape:=_capture(g)
	# Read-only fallback for the initial upgrade. Existing (even corrupt)
	# extended generations always take precedence over legacy ones. A leftover
	# .tmp is uncommitted, and neither it nor legacy generations are promoted here.
	var legacy:=file==EXTENDED_FILE and not _slot_exists(file) and _slot_exists(LEGACY_FILE)
	var source:=LEGACY_FILE if legacy else file
	var data:=_read(source,shape)
	var backup:=data.is_empty()
	if backup:data=_read(source+".bak",shape)
	if data.is_empty():
		if _slot_exists(source):
			return "Не вдалося прочитати збереження"
		return "Ще немає збережень   ·   F5 зберегти"
	_apply(g,data)
	if legacy:
		return ("Відновлено стару резервну копію" if backup else "Відновлено старий перехід")+ \
			"   ·   F5 у нову комірку"
	return "Відновлено резервну копію" if backup else "Перехід відновлено"

func command(g,cmd:String)->void:
	var msg:String
	if cmd=="save":
		if save(g):msg="Перехід збережено"
		else:msg=_save_problem if not _save_problem.is_empty() else "Не вдалося зберегти перехід"
	else:msg=restore(g)
	# A dedicated notice also reaches the chart and observation cameras,
	# where the normal helm status line is not visible.
	if is_instance_valid(_notice):_notice.queue_free()
	_notice=Label.new()
	_notice.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_notice.text=msg
	_notice.add_theme_font_override("font",FONT)
	_notice.add_theme_font_size_override("font_size",17)
	_notice.add_theme_color_override("font_color",Color("f5f1e2"))
	var panel:=StyleBoxFlat.new()
	panel.bg_color=Color("091e29ed")
	panel.content_margin_left=22
	panel.content_margin_right=22
	panel.content_margin_top=10
	panel.content_margin_bottom=10
	_notice.add_theme_stylebox_override("normal",panel)
	g.ui.add_child(_notice)
	_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP,Control.PRESET_MODE_MINSIZE,113)
	var fade:=_notice.create_tween()
	fade.tween_interval(2.35)
	fade.tween_property(_notice,"modulate:a",0.,.45)
	fade.tween_callback(_notice.queue_free)
