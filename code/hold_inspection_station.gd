extends RefCounted
## Physical sightline from a planted deck stance to a fixed hatch fastening.
## No duplicate lid state, alternate camera, or change to the flood simulation.
const STANCE_RADIUS := .34
const LOOK_DOT := .92
const LATCH_REACH := .68
const LEAN_METRES := .25
var _has_flow_readout:=false
var ship:Node3D
var usable:=false
var stance:=Vector3.ZERO
var catch_point:=Vector3.ZERO
var hint:Label3D
var lean:=0.

func bind_gear(vessel:Node3D,walker)->void:
	if ship==vessel:return
	hide_hint()
	ship=vessel;usable=false;lean=0.
	_has_flow_readout=ship.has_method(&"hold_hatch_taking_water")
	walker.hatch_obstacle=Rect2()
	for method in [&"hold_inspect_point",&"hold_inspect_prompt_point",&"hold_inspect_obstacle",&"is_hold_hatch_open",&"set_hold_hatch_open"]:
		if not ship.has_method(method):return
	stance=ship.call("hold_inspect_point")
	catch_point=ship.call("hold_inspect_prompt_point")
	var footprint:Rect2=ship.call("hold_inspect_obstacle")
	if not footprint.is_finite() or not footprint.has_area():return
	walker.hatch_obstacle=footprint
	usable=stance.is_finite() and catch_point.is_finite() and walker.can_stand(Vector2(stance.x,stance.z))

func at_sill(c)->bool:
	if not usable or not is_instance_valid(ship) or not c.walking or not c.free_look or c.view==0:return false
	var foot:Vector2=c.walker.feet
	return foot.distance_squared_to(Vector2(stance.x,stance.z))<=STANCE_RADIUS*STANCE_RADIUS and foot.distance_squared_to(Vector2(catch_point.x,catch_point.z))<=LATCH_REACH*LATCH_REACH and absf(c.walker.floor_height(foot)-stance.y)<.21

func aimed(c)->bool:
	return (-c.global_basis.z).dot((ship.to_global(catch_point)-c.global_position).normalized())>=LOOK_DOT

func available(c)->bool:
	return at_sill(c) and not c._working_pump and not c.mat_station.gripping and not c.sheet_station.gripping and not c.helm_reach() and c.walker.input.is_zero_approx() and c.walker.velocity.length_squared()<.015*.015 and aimed(c)

# Let mouse AND stick look down to the sill. Same response at horizon; no
# angular snap when entering/leaving the area or when the lid moves.
func down_pitch(c,angle:float)->float:
	if not usable or not c.walking or angle>=-.70:return angle
	var d:float=c.walker.feet.distance_to(Vector2(stance.x,stance.z))
	return angle-.35*(1.-smoothstep(.34,.90,d))*smoothstep(.70,1.14,-angle)

# Voluntary lean: feet stay in the aisle. The body solver keeps the stance;
# only the eye moves forward. No camera portal, collision bypass or cut.
func eye_offset(c,dt:float,eye:Vector3,look:Vector3)->Vector3:
	if not usable or not c.walking:
		lean=0.
		return Vector3.ZERO
	var foot:Vector2=c.walker.feet
	var toward:=Vector2(catch_point.x,catch_point.z)-foot
	var goal:=0.
	if at_sill(c) and c.walker.velocity.length_squared()<.025*.025 and bool(ship.call("is_hold_hatch_open")):
		var aim:=(catch_point-eye).normalized()
		goal=smoothstep(.84,.97,look.dot(aim))*smoothstep(.70,.93,-look.y)
	lean=lerpf(lean,goal,1.-exp(-maxf(dt,0.)*9.))
	if lean<.0001:return Vector3.ZERO
	var d:=toward.normalized()*minf(LEAN_METRES,maxf(0.,toward.length()-.11))*lean
	return Vector3(d.x,-.12*lean,d.y)

func interact(c)->bool:
	if not available(c):return false
	ship.call("set_hold_hatch_open",not bool(ship.call("is_hold_hatch_open")))
	return true

func hide_hint()->void:
	if is_instance_valid(hint):hint.hide()

func refresh(c)->void:
	if not available(c) or c.get_parent().get("hidden")==true:
		hide_hint()
		return
	if not is_instance_valid(hint):
		hint=Label3D.new();hint.name="HoldHatchHint"
		hint.top_level=true;hint.layers=4
		hint.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		hint.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hint.font_size=30;hint.outline_size=5;hint.pixel_size=.00068
		c.add_child(hint)
	var text:="E / B+A · Закрити люк" if bool(ship.call("is_hold_hatch_open")) else "E / B+A · Відкрити люк"
	# Only at the actual fastening, while the solver reports admitted water.
	# No HUD alert on every wave elsewhere on deck; no retained warning.
	if _has_flow_readout and ship.call("hold_hatch_taking_water"):
		text+="\nВода переливається через край!"
	if hint.text!=text:hint.text=text
	# Above the starboard sill, not over the view into the hold.
	hint.global_position=ship.to_global(catch_point+Vector3(.0,.14,.18))
	hint.show()
