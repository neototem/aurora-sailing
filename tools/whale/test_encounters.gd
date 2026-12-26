extends SceneTree
## godot --headless --path . --script res://tools/whale/test_encounters.gd
## Deterministic tests with an analytic local wave and a moving helm.

const Whale = preload("res://code/fauna/whale.gd")
var whale := Whale.new()
var camera := Camera3D.new()
var pos := Vector2.ZERO
var fwd := Vector2.UP
var side := Vector2.RIGHT
var speed := 5.17
var sea := 0.
var storm := .0
var time := 0.
var wind := 10.1
var _origin := Vector2.ZERO
var _events: Array[String] = []
var _failed := false
var _max_vertical_speed := 0.
var _near := 999.
var _cases := 0

func air_velocity() -> Vector3:
	return Vector3(.64,0.,-.77)*wind

func surface(x: float, z: float) -> float:
	var p := Vector2(x,z)+_origin
	return sea*(.43*sin(.225*p.x+.156*p.y+2.42*time)+.28*cos(.158*p.y+1.441*time))

func _check(ok: bool, detail: String) -> void:
	if not ok and not _failed:
		_failed = true
		push_error("Whale case %d at %.3f s. %s" % [_cases,time,detail])

func _event(p: Vector3,v: Vector3,size: float,kind: String) -> void:
	_events.append(kind)
	_check(p.is_finite() and v.is_finite() and size > .0,"invalid surface event")
	if kind == "blow":
		_check(p.y > surface(p.x,p.z),"exhale under the waterline")
	else:
		_check(kind == "whale" and is_equal_approx(p.y,surface(p.x,p.z)),"splash off the waterline")
		_check(size >= 2. and size <= 6.,"unexpected splash scale")

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	root.add_child(whale)
	root.add_child(camera)
	whale.setup(self)
	whale.setup(self)
	whale.surface_event.connect(_event)
	_check(whale.get_child_count() == 3,"duplicate model or spray emitter")
	_check(whale._animal.get_child(0).layers == 4,"body on incorrect layer")
	_check(whale._plume.layers == 2 and whale._sheet.layers == 2,"spray on incorrect layer")
	for hz in [11.,30.,60.]:
		for id in [1,5]:
			_simulate(id,hz,5.17,1.,0.)
	for stop in [1.1,2.91,4.72,5.86,10.96,15.34]:
		_simulate(5,30.,5.17,1.,0.,stop)
	for id in range(1,26):
		_simulate(id,24.,[0.,5.17,7.8,10.1][id%4],[.27,1.,2.34][id%3],1.)
	if not _failed:
		print("Whale PASS. %d encounters, %.2f m min surface separation, %.2f m/s peak |vy|." % [
			_cases,_near,_max_vertical_speed])
	quit(1 if _failed else 0)

func _simulate(id: int,hz: float,pace: float,wave: float,turn: float,stop := 99.) -> void:
	_cases += 1
	var dt := 1./hz
	time = 0.
	_origin = Vector2.ZERO
	pos = Vector2.ZERO
	_events.clear()
	speed = pace
	sea = wave
	var previous := Vector3.INF
	var best := -INF
	var passed := false
	whale.set_encounter(false,id)
	whale.set_encounter(true,id)
	for i in ceili(34.*hz):
		time += dt
		# Combination of a regular tack and a heading correction near mid-pass.
		var angle := turn*(.29*sin(time*.48+id)+.27*cos(time*.861+id*.56))
		fwd = Vector2.UP.rotated(angle)
		side = Vector2(-fwd.y,fwd.x)
		pos += fwd*speed*dt
		whale.set_encounter(time<stop,id)
		whale.step(dt,self,camera,.0,i%3)
		var bodies := whale.bodies()
		if bodies.is_empty():
			passed = true
			_check(whale.target() == Vector3.INF,"retired body left a camera target")
			continue
		_check(not passed and bodies.size() == 1,"duplicate spawn")
		_check(is_equal_approx(bodies[0].w,14.394),"wrong body scale")
		var p := Vector3(bodies[0].x,bodies[0].y,bodies[0].z)
		var focus := whale.target()
		_check(p.is_finite() and focus.is_finite() and (focus-p).length()<8.,"invalid camera target")
		best = maxf(best,p.y)
		if previous.is_finite():
			var v := (p-previous)/dt
			_max_vertical_speed = maxf(_max_vertical_speed,absf(v.y))
			_check(Vector2(v.x,v.z).length() < 5. and absf(v.y) < 12.,"position jumped")
		previous = p
		if p.y > -5.:
			var r := (Vector2(p.x,p.z)-pos).length()
			_near = minf(r,_near)
			_check(r > 15.,"near-surface hull overlap")
		if i in [roundi(hz*3.3),roundi(hz*15.83)]:
			var shift := Vector2(1000.,-1000.) if time < 5. else Vector2(-1000.,1000.)
			var jump := Vector3(shift.x,0.,shift.y)
			whale.translate_domain(shift)
			_origin += shift
			pos -= shift
			previous -= jump
			var clock: float = whale._elapsed
			whale.step(.0,self,camera,.0,2)
			_check((whale.target()-focus+jump).length()<.0005 and whale._elapsed == clock,"pause/rebase drift")
	_check(whale.bodies().is_empty(),"animal did not depart")
	if turn == 0. and stop > 34.:
		if id%5 == 0:
			_check(_events == ["whale","blow","whale"] and best>2.,"unexpected breach sequence")
		else:
			_check(_events == ["blow","blow","whale"] and best<1.,"unexpected breath sequence")
	if stop < 34.:
		_check(_events.count("blow") <= (1 if stop > 10. else 0),"breathing during departure")
