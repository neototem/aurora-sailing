extends Camera3D
## Three physical stations, one view: an inertial crane, bow, and helm.
## Do not tween the eye between stations: that path cuts through the hull.
# Match the revised watertight bow and turned helm geometry.
const BOW_EYE := Vector3(0.592, 4.041, -8.414)
# The fitted wheel is centred at (0,3.41328,8.115). The old eye was
# 1.565m behind its plane; stand within actual arm's reach of the rim.
const HELM_EYE := Vector3(0.23, 4.215, 8.70)
const CRANE_BEARING := 0.913
const HORIZON := Vector3.UP

const Walker=preload("res://code/deck_walker.gd")
var walker=Walker.new()
var sheet_station=preload("res://code/working_sheet_station.gd").new()
var hold_inspection=preload("res://code/hold_inspection_station.gd").new()
var mat_station=preload("res://code/damagecontrol_mat_station.gd").new()
var sailor=preload("res://code/embodiment_sailor.gd").new()
var walking:=false
var free_look:=false
# Only a focus-lost deck can be reclaimed by a pad. Never let a held stick
# (or normal menu/chart input) start a walk as the window returns.
var _pad_refocus:=false
var _refocus_centered:=false
var helm_eye:=HELM_EYE
var helm_deck_stance:=false
var eye_bias:=0.
var view := 0
var yaw := 0.0
var pitch := 0.0
var orbit := 0.0
var tilt := 0.0
var zoom := 1.0
var distance_scale := 1.0
var follow := CRANE_BEARING
var base_height := 0.0
var roll := 0.0
var snap := true
var dragging := false
var _pitch_sea := 0.0
var _course_lead := 0.0
var _clearance := 0.0
var level_horizon := false # deck comfort setting; retained between stations
var _hull_follow := 1.0


# Optional ship-local station. This camera owns only the sailor's grip; the
# fixed-step damage model alone moves water. Do not imply a pump when an old
# ship or damage model lacks the corresponding capability.
const PUMP_STANCE_RADIUS := .43
var _pump_ship: Node3D
var _pump_damage: Object
var _pump_capable := false
var _working_pump := false
var _pump_label: Label3D

func _bind_pump(ship:Node3D, nav)->void:
	var model: Object=nav.get("damage") if ship.has_method("bilge_interaction_point") else null
	if ship==_pump_ship and model==_pump_damage: return
	_let_go_pump()
	_pump_ship=ship
	walker.station_obstacle=ship.call("bilge_keepout_rect") if ship.has_method("bilge_keepout_rect") else Rect2()
	_pump_damage=model
	_pump_capable=is_instance_valid(model) and "pump_active" in model

func _let_go_pump()->void:
	if _working_pump and is_instance_valid(_pump_damage):
		_pump_damage.set("pump_active",false)
	_working_pump=false
	if is_instance_valid(_pump_label): _pump_label.hide()

func _exit_tree()->void:
	sheet_station.release()
	mat_station.release()
	_let_go_pump()

func pump_reach()->bool:
	if not walking or not free_look or view==0 or not _pump_capable or not is_instance_valid(_pump_ship): return false
	var station:Vector3=_pump_ship.call("bilge_interaction_point")
	return walker.feet.distance_squared_to(Vector2(station.x,station.z))<=PUMP_STANCE_RADIUS*PUMP_STANCE_RADIUS and absf(walker.floor_height(walker.feet)-station.y)<.30

func _pump_target()->Vector3:
	if _pump_ship.has_method("bilge_prompt_point"):
		return _pump_ship.to_global(_pump_ship.call("bilge_prompt_point"))
	var station:Vector3=_pump_ship.call("bilge_interaction_point")
	return _pump_ship.to_global(station+Vector3.UP)

func _sees_pump()->bool:
	var to_pump:=_pump_target()-global_position
	return -global_basis.z.dot(to_pump.normalized())>.40

func _toggle_pump()->bool:
	if _working_pump:
		_let_go_pump()
		return true
	if not pump_reach() or not _sees_pump(): return false
	_working_pump=true
	_pump_damage.set("pump_active",true)
	walker.stop()
	return true

func _refresh_pump()->void:
	if _working_pump and (not pump_reach() or not _pump_damage.get("pump_active")):
		_let_go_pump()
	var host:=get_parent()
	if not pump_reach() or not _sees_pump() or (host and "hidden" in host and host.get("hidden")):
		if is_instance_valid(_pump_label): _pump_label.hide()
		return
	if not is_instance_valid(_pump_label):
		_pump_label=Label3D.new()
		_pump_label.name="BilgeHint"
		_pump_label.top_level=true
		_pump_label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		_pump_label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pump_label.font_size=32
		_pump_label.outline_size=5
		_pump_label.pixel_size=.00077
		add_child(_pump_label)
	var txt:="E / B+A · Качати помпу"
	if _working_pump:
		txt="Трюм сухий" if float(_pump_damage.get("flood"))<=.000001 else "Відкачуємо воду"
		txt+="\nE / B+A · Зупинити"
	if txt!=_pump_label.text: _pump_label.text=txt
	_pump_label.global_position=_pump_target()
	_pump_label.show()

func _ready() -> void:
	# Reuse the ship-local rail flux already sampled for shading and Foley.
	var line=get_parent().get("waterline")
	if line!=null:walker.wash=line.get("deck")
	near = 0.067
	far = 80000.0 # Public ocean horizon; the ship reflection keeps its own short frustum.
	keep_aspect = Camera3D.KEEP_HEIGHT
	current = true

func set_walk_capture(enable:bool)->void:
	_pad_refocus=false
	free_look=enable and walking
	if DisplayServer.get_name()!="headless":
		if free_look: Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
		elif Input.mouse_mode==Input.MOUSE_MODE_CAPTURED: Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	if not free_look:
		hold_inspection.hide_hint()
		sheet_station.release()
		mat_station.release()
		walker.stop()
		_let_go_pump()

func _notification(what:int)->void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and walking:
		var lost_deck:=free_look or _pad_refocus
		set_walk_capture(false)
		_pad_refocus=lost_deck
		_refocus_centered=false
	elif what==NOTIFICATION_APPLICATION_FOCUS_IN and _pad_refocus:
		var controls=get_parent().get("controls")
		_refocus_centered=controls!=null and (controls.device<0 or _sticks_centered(controls.device))

func _sticks_centered(device:int)->bool:
	for axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y,JOY_AXIS_RIGHT_X,JOY_AXIS_RIGHT_Y]:
		if absf(Input.get_joy_axis(device,axis))>.20:return false
	return true

func _input(e:InputEvent)->void:
	if not _pad_refocus or not walking or free_look:return
	var stick:bool=e is InputEventJoypadMotion and e.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y,JOY_AXIS_RIGHT_X,JOY_AXIS_RIGHT_Y]
	var confirm:bool=e is InputEventJoypadButton and e.button_index==JOY_BUTTON_A and e.pressed
	if not stick and not confirm:return
	var host=get_parent()
	if not host.controls.focused or host.paused or host.chart.visible:return
	if not _refocus_centered:
		_refocus_centered=_sticks_centered(e.device)
		if confirm:get_viewport().set_input_as_handled()
		return
	if stick and absf(e.axis_value)<.45:return
	set_walk_capture(true)
	# This A (including B+A) only re-enters the deck. Do not also take the
	# wheel, open a hatch, work a line or toggle comfort horizon on that press.
	get_viewport().set_input_as_handled()

func helm_reach()->bool:
	var p:Vector2=walker.feet
	return walking and absf(p.x)<.74 and p.y>=8.41 and p.y<=8.94

func deck_interact()->void:
	if walking:
		if sheet_station.interact(self) or _toggle_pump() or mat_station.interact(self) or hold_inspection.interact(self):return
		if not helm_reach():return
		# Take the wheel from where the player actually stands, without jumping
		# back to a magic camera marker. Re-selecting station C restores defaults.
		helm_eye=Vector3(walker.feet.x,Walker.floor_height(walker.feet)+walker.rendered_eye_height,walker.feet.y)
		helm_deck_stance=true; view=2; walking=false;set_walk_capture(false)
		return
	if view==0:choose(2)
	var eye:=BOW_EYE if view==1 else helm_eye
	if not walker.board(eye):return
	# Preserve the current view on entry even if the fixed station was still
	# easing toward its previous target. Captured look itself must not lag.
	if not snap: orbit=yaw;tilt=pitch
	walking=true;dragging=false;set_walk_capture(true)

func sheet_ease(controls)->float:
	return sheet_station.ease(self,controls)

func choose(mode: int) -> void:
	hold_inspection.lean=0.
	sheet_station.release()
	mat_station.release()
	sailor.conceal()
	_let_go_pump()
	if walking: walking=false;set_walk_capture(false)
	helm_eye=HELM_EYE;helm_deck_stance=false
	view = clampi(mode, 0, 2)
	eye_bias=.165 if view==1 else .233
	orbit = 0.0
	tilt = 0.0
	zoom = 1.0
	dragging = false
	snap = true

func mouse(e: InputEvent) -> void:
	if e is InputEventMagnifyGesture:
		# Godot reports a multiplicative pinch factor, not wheel steps.
		if e.factor>0.0 and is_finite(e.factor):
			dolly(-log(e.factor)/0.109)
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT or e.button_index == MOUSE_BUTTON_RIGHT:
			if walking and e.pressed and not free_look:
				set_walk_capture(true)
			dragging = e.pressed
		if e.pressed and e.button_index == MOUSE_BUTTON_MIDDLE and view != 0:
			level_horizon = not level_horizon
		if e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP:
			dolly(-e.factor)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dolly(e.factor)
	elif (dragging or (walking and free_look)) and e is InputEventMouseMotion:
		var sensitivity := minf(zoom, 1.0)
		var delta:Vector2=e.screen_relative if walking and e.screen_relative!=Vector2.ZERO else e.relative
		orbit = wrapf(orbit + delta.x * (-0.0041 if view == 0 else 0.00281) * sensitivity, -PI, PI)
		tilt = clampf(tilt + delta.y * (0.0034 if view == 0 else -0.0029) * sensitivity,
				-0.335 if view == 0 else -1.14, 1.354)

func dolly(step: float) -> void:
	zoom = clampf(zoom * exp(step * 0.109), 0.286 if view == 0 else 0.39, 2.64 if view == 0 else 1.23)

func _gain(rate: float, dt: float) -> float:
	return 1.0 if snap else 1.0 - exp(-rate * maxf(0.0, dt))

func place(dt: float, ship: Node3D, nav, water: Callable) -> void:
	_bind_pump(ship,nav)
	sheet_station.bind_gear(ship,nav)
	mat_station.bind_gear(ship,nav)
	hold_inspection.bind_gear(ship,walker)
	var aim := _gain(19.0, dt)
	# Follow an explicit first-person look input on the next drawn frame.
	# Inertia belongs to the crane, hull and optical zoom, not the player's neck.
	yaw = orbit if walking else lerp_angle(yaw, orbit, aim)
	pitch = tilt if walking else lerpf(pitch, tilt, aim)
	distance_scale = lerpf(distance_scale, zoom, _gain(9.73, dt))
	follow = lerp_angle(follow, float(nav.heading), _gain(3.48, dt))
	_course_lead = lerpf(_course_lead, clampf(float(nav.yaw_rate) * 0.42, -0.115, 0.115), _gain(2.3, dt))
	roll = lerpf(roll, float(nav.attitude.z), _gain(4.0, dt))
	_pitch_sea = lerpf(_pitch_sea, float(nav.attitude.y), _gain(5.3, dt))
	base_height = lerpf(base_height, float(nav.attitude.x), _gain(2.4, dt))
	_hull_follow = lerpf(_hull_follow,0.0 if level_horizon else 1.0,_gain(3.8,dt))
	if view == 0:
		_crane(dt, ship, nav, water)
	else:
		_deck(ship, nav, dt)
	_refresh_pump()
	mat_station.refresh(self)
	sheet_station.refresh(self)
	hold_inspection.refresh(self)
	snap = false

func _crane(dt: float, ship: Node3D, nav, water: Callable) -> void:
	near = 0.23
	fov = 38.0
	var dims := get_viewport().get_visible_rect().size
	var aspect := dims.x / maxf(dims.y, 1.0)
	var radius := 46.65 * distance_scale * clampf(1.46 / aspect, 1.0, 2.5)
	var framing := smoothstep(14.0, 46.0, radius)
	var azimuth := follow - CRANE_BEARING + yaw
	var elevation := 0.012 + pitch
	var center := ship.global_position
	# At deck level keep the ship in frame; farther out let the sea move around it.
	center.y = lerpf(2.03, 9.296, framing) + base_height * lerpf(0.85, 0.45, framing)
	var lead := 0.45 + 1.25 * smoothstep(0.0, 8.0, float(nav.speed))
	var course := float(nav.heading) + _course_lead
	center += Vector3(sin(course), 0.0, -cos(course)) * lead
	var offset := Vector3(-sin(azimuth) * cos(elevation), sin(elevation), cos(azimuth) * cos(elevation)) * radius
	var eye := center + offset
	# Rise immediately over a crest; release slowly on its far side. Never pass
	# the lens through the water just to achieve a smooth camera trajectory.
	var water_floor := maxf(0.82, float(water.call(eye.x, eye.z)) + 0.78)
	var lift := maxf(0.0, water_floor - eye.y)
	_clearance = maxf(lift, lerpf(_clearance, lift, _gain(3.8, dt)))
	eye.y += _clearance
	look_at_from_position(eye, center, HORIZON)

func _deck(ship: Node3D, nav, dt:float) -> void:
	near = 0.054
	# Wheel zooms the lens rather than translating the eye through deck fittings.
	# Linear focal length ratios correspond to tan(FOV/2), not degrees.
	var base_fov := 66.0 if view == 1 else 66.3
	fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(base_fov) * 0.5) * distance_scale))
	var local:=BOW_EYE if view==1 else helm_eye
	if walking:
		if not walker.input.is_zero_approx():
			if _working_pump: _let_go_pump()
			if mat_station.gripping: mat_station.release()
		if free_look: walker.move(dt,yaw,ship.global_basis.transposed()*HORIZON)
		else: walker.stop()
		# The existing level-horizon comfort control eases out even the small
		# step translation; no forced head tilt, side sway or FOV animation.
		local=walker.local_eye(ship,dt,_hull_follow)
		eye_bias=lerpf(eye_bias,0.,1.-exp(-3.8*dt))
	elif not helm_deck_stance: eye_bias=.165 if view==1 else .233
	# The feet follow the real deck rigidly, but a sailor stabilizes their gaze
	# against high-frequency pitch and heel. No idle head oscillation.
	# At the wheel, the resting gaze looks a little into the turn.
	# Suppress that lead when looking along a rail or using the spyglass.
	var lead := _course_lead * (1.-smoothstep(.10,.72,absf(yaw))) * minf(distance_scale,1.)
	var course := Basis(HORIZON, -float(nav.heading) - (lead if view == 2 and not walking and not helm_deck_stance else 0.))
	var vessel := course * Basis(Vector3.RIGHT, _pitch_sea * 0.64 * _hull_follow) * Basis(Vector3.BACK, roll * 0.36 * _hull_follow)
	var neck := Basis(HORIZON, -yaw) * Basis(Vector3.RIGHT, hold_inspection.down_pitch(self,pitch) - eye_bias)
	var pose := (vessel * neck).orthonormalized()
	var lean:Vector3=hold_inspection.eye_offset(self,dt,local,ship.global_basis.inverse()*(-pose.z))
	global_transform = Transform3D(pose, ship.to_global(local+lean))
	sailor.pose(self,ship,walker,local+Vector3.UP*lean.y,yaw,dt,walking,3 if walking else view)
