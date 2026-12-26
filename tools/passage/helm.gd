extends SceneTree
## godot --headless --path . --script res://tools/passage/helm.gd -- --qa
## Isolate low-speed rudder authority and loss of steerage during a passage.
const Boat=preload("res://code/navigation.gd")
const Pilot=preload("res://code/passage/pilot.gd")
const DT:=1./60.
var errors:=PackedStringArray()
var checks:=0

func _initialize()->void:
	call_deferred("run")

func check(result:bool,why:String)->void:
	checks+=1
	if not result:
		errors.append(why)
		printerr("FAIL ",why)

func flat(_x:float,_z:float)->float:
	return 0.

func stopped(sail:float,canvas:float)->Boat:
	var n:=Boat.new()
	n.heading=n.wind_dir+PI
	n.fwd=Vector2.UP.rotated(n.heading)
	n.side=Vector2.RIGHT.rotated(n.heading)
	n.speed=0.
	n.damage.sail=sail
	n.trim=canvas
	n.canvas=canvas
	n.buoyancy(0.,flat)
	return n

func helm_response()->void:
	var intact:=stopped(1.,1.)
	var torn:=stopped(.45,1.)
	var lost:=stopped(0.,1.)
	var bare:=stopped(1.,0.)
	var start:=lost.heading
	check(intact.helm_rate()>0.,"intact rig still helps complete a tack")
	check(is_equal_approx(torn.helm_rate(),intact.helm_rate()*.5),"partial drive scales assist")
	check(lost.helm_rate()==0. and bare.helm_rate()==0.,"no stationary assist from failed or furled cloth")
	for i in 60*60:
		for n in [lost,bare]:
			n.advance(DT,1.,0.)
			n.buoyancy(DT,flat)
			n.damage.step(n,DT)
	var turn:=rad_to_deg(angle_difference(start,lost.heading))
	check(absf(turn)<.001 and absf(lost.speed)<.001,"a failed rig cannot spin a stopped hull head to wind")
	check(lost.pos.distance_to(bare.pos)<.001 and is_equal_approx(lost.heading,bare.heading),"bare-pole drift is preserved")
	lost.speed=4.
	bare.speed=4.
	check(lost.helm_rate()>0. and is_equal_approx(lost.helm_rate(),bare.helm_rate()),"rudder still works when coasting")
	lost.damage.rudder=0.
	check(lost.helm_rate()==0.,"broken rudder transmits no wheel input")
	print("Head-to-wind full wheel, failed sail, 60 s: %.4f degrees"%turn)

func pilot_response()->void:
	var n:=Boat.new()
	var pilot:=Pilot.new()
	pilot.set_mark(700.,400.)
	pilot.engage(n)
	check(pilot.active,"starts toward a plotted mark")
	n.damage.sail=.45
	pilot.steer(n,DT,0.)
	check(pilot.active,"a tear does not cancel the passage")
	n.damage.sail=0.
	check(pilot.steer(n,DT,0.)==0. and not pilot.active,"lost sail releases the wheel")
	check(not pilot.tacking and pilot.reef(n,.25)==.25,"failed passage returns halyard control")
	check(pilot.marked and pilot.mark_x==700. and pilot.mark_z==400. and not pilot.arrived,"failure preserves the unvisited mark")
	check(pilot.alarm.contains("Вітрила"),"pilot reports the failed sail")
	pilot.engage(n)
	check(not pilot.active and pilot.steer(n,DT,-.7)==-.7,"cannot immediately re-engage on failed cloth")
	n.damage.reset()
	pilot.engage(n)
	check(pilot.active and pilot.alarm.is_empty(),"explicit re-engagement after repair")
	n.damage.rudder=0.
	check(pilot.steer(n,DT,0.)==0. and not pilot.active and pilot.alarm.contains("Кермо"),"lost rudder releases the wheel")
	n.damage.reset()
	pilot.remove_mark()
	n.canvas=0.
	n.trim=0.
	pilot.engage(n)
	check(pilot.active and pilot.reef(n,0.)==0.,"deliberately lowered canvas is not damage")
	n.damage.sail=0.
	pilot.steer(n,DT,0.)
	check(not pilot.active,"a failed rig also releases compass hold")

func run()->void:
	helm_response()
	pilot_response()
	print("Passage helm checks=",checks," failures=",errors.size())
	quit(int(not errors.is_empty()))
