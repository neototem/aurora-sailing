extends SceneTree
## Matched maneuvers: sail to windward then put the helm down.
## godot --headless --audio-driver Dummy --path . --script res://tools/qa/helm_handling.gd -- --qa
const NAV = preload("res://code/navigation.gd")
const CAM = preload("res://code/camera_rig.gd")
const DT := 1./60.
var errors := 0
func _initialize(): call_deferred("_run")
func check(b:bool, why:String):
	if not b:
		errors+=1
		if errors<12: printerr(why)
func flat(_x:float,_z:float) -> float: return 0.

func sea_trial(sea:int, hand:float, gybe:bool) -> void:
	var n = NAV.new()
	n.select_weather(sea,true)
	n.heading = n.wind_dir+(0.0 if gybe else PI)-hand*.82
	n.speed = [2.55,4.7,5.8][sea]
	var first_side := 0.
	var opposite := false
	var min_load := 1.
	
	var min_speed := INF
	var crossing := -1.
	var recovered := -1.
	for tick in 60*65:
		var t := tick*DT
		# Sail cleanly out on the opposite tack, not a full uncontrolled circle.
		var helm := 0. if tick<360 or opposite else hand
		n.advance(DT,helm,0.)
		n.buoyancy(DT,flat)
		var h:Dictionary=n.helm_readings()
		var angle:float=h.angle
		if tick==359: first_side=signf(angle)
		if tick>360 and crossing<0. and first_side*signf(angle)<0.:
			crossing=t
		if crossing>=0. and first_side*signf(angle)<0.:
			var clean_exit := absf(angle)<2.38 if gybe else absf(angle)>.72
			if clean_exit: opposite=true
		min_speed=minf(min_speed,n.speed)
		if tick>360 and (crossing<0. or t-crossing<3.):
			min_load=minf(min_load,h.load)
		if crossing>=0. and t-crossing>0.4:
			if opposite and recovered<0. and h.load>.9: recovered=t
		check(absf(float(h.wind_from.length())-n._apparent_flow().length())<.00001,"Wind speed mismatch")
	check(crossing>=0., "Did not cross the wind")
	check(opposite, "Did not sail out on opposite tack")
	check(min_load<(.87 if gybe else .42),"Sail never unloaded")
	check(recovered>crossing,"Cloth did not refill on exit")
	print("MANEUVER mode=","gybe" if gybe else "tack"," sea=",sea," helm=",hand,
		" crossing_s=",snappedf(crossing,.01)," min_fill=",snappedf(min_load,.01),
		" refill_s=",snappedf(recovered-crossing,.01)," min_mps=",snappedf(min_speed,.01))

func _run():
	var n = NAV.new()
	n.heading=0.
	n.wind_dir=PI*.5
	n.wind=9.
	n.speed=4.
	n._sway=1.25
	var vane:Vector2=n.helm_readings().wind_from
	check(vane.distance_to(Vector2(-7.75,-4.))<.0001,"Vane ignored leeway or reversed sides")
	for sea in 3:
		for hand:float in [-1.,1.]:
			sea_trial(sea,hand,false)
			sea_trial(sea,hand,true)
	var ship=Node3D.new()
	var camera=CAM.new()
	root.add_child(ship)
	root.add_child(camera)
	n.attitude=Vector3(.2,.19,.60)
	ship.global_transform=n.pose()
	camera.choose(2)
	camera.place(DT,ship,n,flat)
	var normal_roll:float = absf(camera.global_basis.x.y)
	var press:=InputEventMouseButton.new()
	press.button_index=MOUSE_BUTTON_MIDDLE
	press.pressed=true
	camera.mouse(press)
	camera.place(DT,ship,n,flat)
	check(absf(camera.global_basis.x.y)>normal_roll*.90, "Horizon changed abruptly")
	for i in 180: camera.place(DT,ship,n,flat)
	check(absf(camera.global_basis.x.y)<.001,"Deck horizon lock did not settle")
	check(camera.global_position.distance_to(ship.to_global(CAM.HELM_EYE))<.001,"Horizon lock moved the eye off deck")
	camera.choose(1)
	camera.place(DT,ship,n,flat)
	check(absf(camera.global_basis.x.y)<.001,"Horizon setting lost between stations")
	camera.queue_free(); ship.queue_free()
	await process_frame
	print("HELM_HANDLING failures=",errors)
	quit(0 if errors==0 else 1)
