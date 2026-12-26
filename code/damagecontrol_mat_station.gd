extends RefCounted
## A deck hand tending the two bow lines, not the structural/leak solver.
## No time accumulates here. The model alone decides whether work can take
## place and whether a made-fast mat holds. Seeking the pump is independent.
const REACH:=.43
const LOOK_DOT:=.62
var ship:Node3D
var state:Object
var capable:=false
var gripping:=false
var hint:Label3D

func bind_gear(next_ship:Node3D,nav)->void:
	var model:Object=nav.get("damage")
	if next_ship==ship and model==state:return
	release()
	ship=next_ship;state=model
	capable=is_instance_valid(state) and "mat_working" in state and "mat_progress" in state and state.has_method("mat_can_work") and state.has_method("breach_area_m2") and ship.has_method("mat_interaction_point") and ship.has_method("mat_prompt_point")

func release()->void:
	# Preserve belayed progress and the permanent underlying breach.
	if gripping and is_instance_valid(state):state.set("mat_working",false)
	gripping=false
	if is_instance_valid(hint):hint.hide()

func reachable(c)->bool:
	if not capable or not c.walking or not c.free_look or c.view==0:return false
	var stand:Vector3=ship.call("mat_interaction_point")
	var feet:Vector2=c.walker.feet
	return feet.distance_squared_to(Vector2(stand.x,stand.z))<=REACH*REACH and absf(c.walker.floor_height(feet)-stand.y)<.30

func facing(c)->bool:
	var delta:Vector3=ship.to_global(ship.call("mat_prompt_point"))-c.global_position
	return -c.global_basis.z.dot(delta.normalized())>=LOOK_DOT

func interact(c)->bool:
	if gripping:
		release()
		return true
	if not reachable(c) or not facing(c) or not state.call("mat_can_work") or c._working_pump:return false
	state.set("mat_working",true)
	gripping=true
	c.walker.stop()
	return true

func refresh(c)->void:
	var in_reach:=reachable(c)
	var at_line:=in_reach and facing(c)
	if gripping and (not at_line or not state.get("mat_working") or not state.call("mat_can_work")):
		release()
	var host:Node=c.get_parent()
	if not at_line or (host and "hidden" in host and host.get("hidden")) or float(state.call("breach_area_m2"))<=0.:
		if is_instance_valid(hint):hint.hide()
		return
	if not is_instance_valid(hint):
		hint=Label3D.new()
		hint.name="CollisionMatHint"
		hint.top_level=true
		hint.layers=4 # local player's eye; never reflected in the sea
		hint.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		hint.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hint.font_size=32;hint.outline_size=5;hint.pixel_size=.00077
		c.add_child(hint)
	var progress:=clampf(float(state.get("mat_progress")),0.,1.)
	var txt:String
	if progress>=1.:txt="Аварійний пластир заведено"
	elif gripping:txt="Заводимо пластир · %d%%\nE / B+A · Припинити"%floori(100.*progress)
	elif not state.call("mat_can_work"):txt="Пластир · зменште хід і дочекайтеся тихішої хвилі"
	elif progress>0.:txt="E / B+A · Продовжити заводити пластир · %d%%"%floori(100.*progress)
	else:txt="E / B+A · Завести пластир на пробоїну"
	if txt!=hint.text:hint.text=txt
	hint.global_position=ship.to_global(ship.call("mat_prompt_point")+Vector3.UP*.13)
	hint.show()
