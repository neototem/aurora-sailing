extends RefCounted
## Observes scene snapshots; no authority over controls, phase, water, or mat.
## Voices are children of the existing soundscape, thus they leave the tree
## before that soundscape drops its per-game effects bus.
const CLIPS:=["brake","spout","haul","slip"]
# End of the flared mouth in the original pump-casting mesh, port of the barrel.
const OUTLET:=Vector3(-.199,.332,0.)
const DIR:="res://art/audio/station_foley/"
var voices:Dictionary={}
var counts:=PackedInt32Array([0,0,0,0])
var _clock:=-1.
var _phase:=0.
var _progress:=0.
var _pumping:=false
var _working:=false
var _muted:=true

func _emit(owner:Node3D,id:int,pt:Vector3,level:float)->void:
	if not is_instance_valid(owner) or AudioServer.get_bus_index(owner.mix_bus)<=0:return
	var v:AudioStreamPlayer3D=voices.get(id)
	if not is_instance_valid(v):
		v=AudioStreamPlayer3D.new()
		v.name="Station_"+String(CLIPS[id])
		v.bus=owner.mix_bus
		v.stream=load(DIR+String(CLIPS[id])+".wav")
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
