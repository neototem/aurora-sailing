extends RefCounted
## This is an input station, not a winch simulation. Use the existing main
## tackle's working end as the access point for Aurora's single sheet limit.
## The navigation solver, not the player camera, owns all line and sail state.
const REACH := .65 # horizontal working reach of the low line, measured from planted feet
const LOOK_DOT := .92
var ship:Node3D
var nav:Object
var rig:Object
var gripping:=false
var hint:Label3D

func bind_gear(vessel:Node3D, model)->void:
	if vessel==ship and model==nav:return
	release()
	ship=vessel;nav=model;rig=null
	if not nav.has_method("set_manual_sheet") or not "masts" in ship:return
	var masts:Array=ship.get("masts")
	if masts.is_empty():return
	var main_rig=masts[0]
	if main_rig is Object and "winch" in main_rig and "sheet_tail" in main_rig and is_instance_valid(main_rig.sheet_tail) and main_rig.sheet_tail.get_parent()==ship:
		rig=main_rig

func release()->void:
	gripping=false
	if is_instance_valid(hint):hint.hide()

func reachable(c)->bool:
	if not is_instance_valid(rig) or not c.walking or not c.free_look or c.view==0 or c.helm_reach():return false
	var line:Vector3=rig.winch
	var feet:Vector2=c.walker.feet
	var height:float=line.y-c.walker.floor_height(feet)
	return feet.distance_squared_to(Vector2(line.x,line.z))<=REACH*REACH and height>=.02 and height<=.41

func facing(c)->bool:
	var to_line:Vector3=ship.to_global(rig.winch)-c.global_position
	return -c.global_basis.z.dot(to_line.normalized())>=LOOK_DOT

func interact(c)->bool:
	if gripping:
		release()
		return true
	if c._working_pump or c.mat_station.gripping or not reachable(c) or not facing(c):return false
	gripping=true
	c.walker.stop()
	return true

func ease(c,controls)->float:
	if not gripping:return 0.
	if not controls.focused or not reachable(c) or not c.walker.input.is_zero_approx():
		release()
		return 0.
	# Taking or releasing the line alone never changes its length or assist.
	# While planted the sailor may look up to judge the set of the sail.
	return controls.sheet_input(false)

func refresh(c)->void:
	if gripping and (not reachable(c) or not c.walker.input.is_zero_approx()):release()
	if not reachable(c) or not facing(c) or c.get_parent().get("hidden")==true:
		if is_instance_valid(hint):hint.hide()
		return
	if not is_instance_valid(hint):
		hint=Label3D.new();hint.name="WorkingSheetHint"
		hint.top_level=true;hint.layers=4
		hint.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		hint.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hint.font_size=32;hint.outline_size=5;hint.pixel_size=.00076
		c.add_child(hint)
	var txt:="E / B+A · Взяти шкот"
	if gripping:
		var setting:="Авто" if not nav.manual_sheet else "%d°" % roundi(rad_to_deg(nav.sheet_limit))
		txt="Шкоти · %s\nJ / B+↑ · Добрати   K / B+↓ · Потравити\nE / B+A · Відпустити" % setting
	if hint.text!=txt:hint.text=txt
	hint.global_position=ship.to_global(rig.winch+Vector3.UP*.17)
	hint.show()
