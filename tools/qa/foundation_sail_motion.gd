extends SceneTree
## Independent survey: measure area and height from the shader corner pins on
## the built ship, not from navigation's curve. No shader render is claimed.
const NAV=preload("res://code/navigation.gd")
var failures:=0
var checks:=0
var reference := false
var clock:=0.
var direction:=Vector2.UP
const SHIP=preload("res://code/ship.gd")
func _initialize():
	reference=OS.get_cmdline_user_args().has("--measure-baseline")
	call_deferred("run")
func ck(ok:bool,why:String):
	checks+=1
	if not ok:
		failures+=1
		if failures<20:printerr("RIG MOTION: ",why)
func triangle(a:Vector3,b:Vector3,c:Vector3) -> Vector2:
	var area:float=(b-a).cross(c-a).length()*.5
	return Vector2(area,area*(a.y+b.y+c.y)/3.)
func cloth(panel) -> Vector2:
	if not panel.mesh.visible:return Vector2.ZERO
	var m=panel.material
	var a:Vector3=m.get_shader_parameter("tack")
	var b:Vector3=m.get_shader_parameter("clew")
	var c:Vector3=m.get_shader_parameter("throat")
	var d:Vector3=m.get_shader_parameter("peak")
	return triangle(a,b,c)+triangle(b,d,c)
func geometry(boat,n):
	var worst_height:=0.
	var worst_area:=0.
	for i in 65:
		var set_point:=i/64.
		boat.update_ship(0.,set_point,0.,.25,0.,0.,0.)
		var total:=Vector2.ZERO
		for m in boat.masts:total+=cloth(m.main)+cloth(m.top)
		for j in boat.jibs:total+=cloth(j.sail)
		if not reference:
			var plan:Vector2=n._sail_plan(set_point)
			worst_area=maxf(worst_area,absf(plan.x-total.x))
			worst_height=maxf(worst_height,absf(plan.y-total.y/total.x))
		if i%16==0:print("PLAN canvas=%.2f area_m2=%.3f geometric_height_m=%.3f"%[set_point,total.x,total.y/total.x])
	if not reference:
		ck(worst_area<1.35 and worst_height<.085,"rig geometry no longer matches the force curve")
		print("GEOMETRY max_area_error_m2=%.4f max_height_error_m=%.4f"%[worst_area,worst_height])

func rigid(n):
	# Differentiate the actual pose in world axes around the midpoint. Check
	# heel, pitch and yaw together, and reversed signs/coordinate handedness.
	var h:=9.0
	var eps:=.001
	for hand:float in [-1.,1.]:
		n.heading=1.13
		n.attitude=Vector3(0.,.27,-.56*hand)
		n.yaw_rate=.17*hand
		n.motion=Vector3(0.,-.21*hand,.31*hand)
		var forward:=Vector3(sin(n.heading),0.,-cos(n.heading))
		var starboard:=Vector3(cos(n.heading),0.,sin(n.heading))
		var mid_heading:float=n.heading
		var mid_angles:Vector3=n.attitude
		var analytic:Vector2=n._rig_velocity(h)
		n.heading=mid_heading+eps*n.yaw_rate;n.attitude=mid_angles+eps*n.motion
		var plus:Vector3=n.pose().basis*Vector3.UP*h
		n.heading=mid_heading-eps*n.yaw_rate;n.attitude=mid_angles-eps*n.motion
		var minus:Vector3=n.pose().basis*Vector3.UP*h
		var xyz:Vector3=(plus-minus)/(2.*eps)
		ck(analytic.distance_to(Vector2(xyz.dot(forward),xyz.dot(starboard)))<.001,"wrong angular velocity/sign")
	n.attitude=Vector3.ZERO;n.motion=Vector3(0.,0.,.2);n.yaw_rate=0.
	n.canvas=1.
	var gust:Vector2=n._apparent_flow()-n._translation_flow()
	ck(absf(gust.x)<.0001 and absf(gust.y-2.0446)<.00015,"upright mast roll")
	n.canvas=.25
	var reef:Vector2=n._apparent_flow()-n._translation_flow()
	ck(absf(reef.y-1.1904)<.0002,"reef didn't lower effective height")
	n.motion=Vector3(3.,0.,0.)
	ck(n._apparent_flow().is_equal_approx(n._translation_flow()),"pure heave induced a horizontal wind")

func pulse(setting:float,roll_rate:float,pitch_rate:float)->Vector3:
	var n=NAV.new()
	n.heading=n.wind_dir+PI-1.1
	n.canvas=setting;n.trim=setting;n.speed=4.0;n.boom=.47
	n.motion=Vector3(0.,pitch_rate,roll_rate)
	var v:float=n.speed
	var dt:=1./120.
	n.advance(dt,0.,0.)
	return Vector3((n.speed-v)/dt,n._heel,n._apparent_flow().length())

func wave(x:float,z:float)->float:
	var k:=TAU/35.
	return .75*sin(k*direction.dot(Vector2(x,z))-sqrt(9.81*k)*clock)
func captive(dir:Vector2,hz:int)->float:
	direction=dir
	var n=NAV.new();n.heading=0.;n.fwd=Vector2.UP;n.side=Vector2.RIGHT
	n.speed=5.;n.wind_dir=.75;n.wind=10.;n._sway=0.;n.yaw_rate=0.
	var sq:=0.
	for i in 75*hz:
		clock=i/float(hz);n.pos=Vector2.UP*(5.*clock)
		n.buoyancy(1./hz,wave)
		if i<15*hz:continue
		var ground:=Vector2(n.wind*cos(n.wind_dir)-n.speed,n.wind*sin(n.wind_dir))
		var err:Vector2=n._apparent_flow()-ground
		sq+=err.length_squared()
	return sqrt(sq/(60.*hz))

func run():
	var n=NAV.new()
	if not reference and not n.has_method("_sail_plan"):
		push_error("New sail plan missing; pass --measure-baseline only for the differential comparison")
		quit(1);return
	var boat=SHIP.new();root.add_child(boat)
	geometry(boat,n)
	if not reference:rigid(n)
	for setting:float in [0.,.25,.5,1.]:
		var a:=pulse(setting,-.2,-.1)
		var b:=pulse(setting,.2,.1)
		print("MATCHED set=%.2f opposite signed angular rates: surge_delta_mps2=%.5f heel_load_delta_deg=%.4f"%[setting,b.x-a.x,rad_to_deg(b.y-a.y)])
		if not reference:
			if setting==0.:ck(absf(b.x-a.x)<.00001 and absf(b.y-a.y)<.00001,"bare poles use sail-level acceleration")
			if setting==1.:ck(absf(b.x-a.x)>.05 and absf(b.y-a.y)>.05,"motion did not reach real force and heel")
	var ds:=[Vector2.DOWN,Vector2.UP,Vector2.RIGHT,Vector2(1.,1.).normalized()]
	for i in ds.size():
		var value:=captive(ds[i],60)
		print("CAPTIVE dir=%d rig_relative_wind_RMS_mps=%.5f"%[i,value])
		if not reference:
			ck(value>.1 and value<8.,"wave not seen by rig")
			var fine:=captive(ds[i],120)
			ck(absf(value-fine)<.035*maxf(1.,fine),"excessive time-step sensitivity")
	boat.queue_free()
	await process_frame
	print("SAIL_MOTION reference=",reference," checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
