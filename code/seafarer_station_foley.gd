extends RefCounted
## Observes scene snapshots; no authority over controls, phase, water, or mat.
## Voices are children of the existing soundscape, thus they leave the tree
## before that soundscape drops its per-game effects bus.
const CLIPS:=["brake","spout","haul","slip","sheet_haul","sheet_ease"]
const PATHS:=[
	"res://art/audio/station_foley/brake.wav","res://art/audio/station_foley/spout.wav",
	"res://art/audio/station_foley/haul.wav","res://art/audio/station_foley/slip.wav",
	"res://art/audio/deckwork_sheet/deckwork_haul.wav","res://art/audio/deckwork_sheet/deckwork_ease.wav"]
const SHEET_HAUL:=4
const SHEET_EASE:=5
# Accepted angular-equivalent line travel, not time or movement of the boom.
const DRAW_STEP:=.0838
const TOUCH_STEP:=.0105 # brief deliberate tugs still rub; tiny jitter does not
# End of the flared mouth in the original pump-casting mesh, port of the barrel.
const OUTLET:=Vector3(-.199,.332,0.)
var voices:Dictionary={}
var counts:=PackedInt32Array([0,0,0,0,0,0])
var _clock:=-1.
var _phase:=0.
var _progress:=0.
var _pumping:=false
var _working:=false
var _muted:=true

var _sheet_seen:=false
var _last_limit:=0.
var _travel:=0.
var _direction:=0
var _first_grain:=true
var _last_grain_at:=[-1.,-1.]

func _silence_sheet()->void:
	if _direction!=0:
		for id in [SHEET_HAUL,SHEET_EASE]:
			if voices.has(id):voices[id].stop()
	_direction=0
	_travel=0.
	_first_grain=true

func _sheet(game,sound,dt:float,quiet:bool)->void:
	var nav=game.nav
	var cam=game.get("camera")
	var station=cam.get("sheet_station") if is_instance_valid(cam) else null
	var active:bool=not quiet and is_instance_valid(station) and station.gripping and nav.manual_sheet
	if active:
		active=game.controls.focused and not game.chart.visible and not game.pilot.active and station.reachable(cam)
	var setting:float=nav.sheet_limit
	if dt<0.:_last_grain_at.fill(-1.)
	if not active or not _sheet_seen or dt<0. or dt>=.23:
		_silence_sheet()
	elif dt>0.:
		var diff:=setting-_last_limit
		if absf(diff)<=.000001 or absf(diff)>nav.SHEET_RATE*dt+.00001:
			_silence_sheet()
		else:
			var direction:=-1 if diff<0. else 1
			if _direction!=direction:
				_silence_sheet()
				_direction=direction
			_travel+=absf(diff)
			var step:=TOUCH_STEP if _first_grain else DRAW_STEP
			var side:=0 if direction<0 else 1
			if _travel>=step and nav.time-float(_last_grain_at[side])>=.10:
				_travel=fmod(_travel-step,DRAW_STEP)
				_first_grain=false
				_last_grain_at[side]=nav.time
				# Scale grain pressure by cloth fill and hoist, not a synthetic force sensor.
				var load_factor:float=clampf(nav.helm_readings().load*nav.canvas,0.,1.)
				_emit(sound,SHEET_HAUL if direction<0 else SHEET_EASE,station.rig.winch,lerpf(.12,.24,load_factor))
	_last_limit=setting
	_sheet_seen=active

func _emit(owner:Node3D,id:int,pt:Vector3,level:float)->void:
	if not is_instance_valid(owner) or AudioServer.get_bus_index(owner.mix_bus)<=0:return
	var v:AudioStreamPlayer3D=voices.get(id)
	if not is_instance_valid(v):
		v=AudioStreamPlayer3D.new()
		v.name="Station_"+String(CLIPS[id])
		v.bus=owner.mix_bus
		v.stream=load(PATHS[id])
		v.unit_size=2.4;v.max_distance=32.;v.max_polyphony=1
		owner.add_child(v);voices[id]=v
	v.position=pt
	v.volume_linear=level
	var sequence:=[1.0,.95,1.045,.983,1.022]
	v.pitch_scale=float(sequence[counts[id]%sequence.size()])
	counts[id]+=1;v.play()

func _stop()->void:
	for v in voices.values():
		if is_instance_valid(v) and v.playing:v.stop()

func observe(ship:Node3D,state)->void:
	var game:=ship.get_parent()
	if not is_instance_valid(game) or not "sound" in game or not "nav" in game:return
	var sound=game.sound
	if not is_instance_valid(sound) or not sound.is_inside_tree() or not "mix_bus" in sound:return
	var now:float=game.nav.time
	var phase:float=state.pump_phase
	var progress:float=state.mat_progress
	var quiet:bool=game.paused or game.muted
	var dt:=now-_clock
	_sheet(game,sound,dt,quiet)
	# Duplicate draw/rebase notifications don't produce another revolution.
	if quiet:
		if not _muted:_stop()
	elif not _muted and dt>0. and dt<.23:
		if state.pump_active and _pumping:
			var travel:=fposmod(phase-_phase,1.)
			# Reject a reset or seek, even across a wrap boundary.
			if travel>0. and travel<=.66*dt+.0001:
				if phase<_phase or (_phase<.5 and phase>=.5):
					_emit(sound,0,ship.BILGE_FOOT+ship.BILGE_PIVOT,.15 if phase<.5 else .12)
				# Actual spout flux, on the discharge half of the lift only.
				if _phase<.72 and phase>=.72 and state.last_pump_flow_m3s>0.:
					_emit(sound,1,ship.BILGE_FOOT+OUTLET,.18*sqrt(clampf(state.last_pump_flow_m3s/.0028,0.,1.)))
		var d:=progress-_progress
		# Hauling sounds index *distance* drawn; stopping/holding a belay is silent.
		if d>0. and d<=dt/29.9 and (state.mat_working or (_working and progress>=1.)):
			if floori(progress*24.)>floori(_progress*24.):_emit(sound,2,ship.mat_prompt_point(),.14)
		elif d<0. and -d<=dt*.601 and not state.mat_working and state.breach_area_m2()>0.:
			if ceili(progress*12.)<ceili(_progress*12.):_emit(sound,3,ship.mat_prompt_point(),.12+minf(.14,-d/dt*.3))
	_clock=now;_phase=phase;_progress=progress
	_pumping=state.pump_active;_working=state.mat_working;_muted=quiet
