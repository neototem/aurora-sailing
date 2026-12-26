extends RefCounted
## Compass hold and waypoint steering. The actuator only supplies the same
## normalized helm and halyard inputs as a player. Never change course, speed
## or forces directly. Navigation positions are doubles, not rebased local XZ.
const METRES_PER_MILE := 1852.0
const ARRIVAL := 26.0
const CLOSE_HAULED := 58.*PI/180.
const ENTER_TACK := 50.*PI/180.
const EXIT_TACK := 66.*PI/180.
var active := false
var marked := false
var mark_x := 0.
var mark_z := 0.
var holding := 0.
var ordered := 0.
var tacking := false
var tack := 0
var arrived := false
var alarm := ""
var assisted_sail := true
var _automatic := false
var _trim_cap := 1.
var _integral := 0.
var _error := 0.
var _last_switch := -1.e6
var _lee := 0.
var _bearing := 0.
var _mark_distance := 0.
var _set_time := -1.
var _desired_trim := 1.
var _wind := 0.
var _bank := 0.
var _turn_sign := 1.
var _committed := false

func set_mark(x:float,z:float)->void:
	if not is_finite(x) or not is_finite(z): return
	if active: disengage()
	mark_x=x
	mark_z=z
	marked=true
	arrived=false
	alarm=""

func remove_mark()->void:
	if marked and active:disengage()
	marked=false
	arrived=false
	alarm=""

func vector_to(nav)->Vector2:
	return Vector2(mark_x-nav.absolute_x(),mark_z-nav.absolute_z())

func bearing_to(nav)->float:
	return fposmod(atan2(mark_x-nav.absolute_x(),nav.absolute_z()-mark_z),TAU)

# Keep the plotted destination through a failure so it can be resumed
# after repairs. A deliberate reef or a temporary lull is not a failure.
func _check_gear(nav)->bool:
	if nav.damage.steering_factor()<=.001:
		disengage("Кермо пошкоджене")
		return false
	if nav.damage.drive_factor()<=.001:
		disengage("Вітрила пошкоджені")
		return false
	return true

func engage(nav)->void:
	if not _check_gear(nav):return
	active=true
	alarm=""
	arrived=false
	tacking=false
	holding=nav.heading
	ordered=holding
	_integral=0.
	_lee=0.
	tack=0
	_automatic=assisted_sail and not nav.manual_sheet
	_trim_cap=nav.trim
	_desired_trim=nav.trim
	_wind=nav.wind
	_bank=absf(nav.attitude.z)
	_set_time=nav.time
	_last_switch=-1.e6
	_committed=false
	_aim(nav,0.)

func disengage(reason:String="")->void:
	active=false
	tacking=false
	_automatic=false
	tack=0
	alarm=reason
	_integral=0.
	_committed=false

func toggle(nav)->void:
	if active: disengage()
	else: engage(nav)

func _aim(nav,dt:float)->void:
	if not marked:
		ordered=holding
		return
	var line:=vector_to(nav)
	_mark_distance=line.length()
	if _mark_distance<=ARRIVAL:
		arrived=true
		disengage("Точку пройдено")
		return
	_bearing=fposmod(atan2(line.x,-line.y),TAU)
	var relative:float=nav.ground_velocity.dot(nav.side)
	# Estimate cross-set well away from a turn; the heading changes before
	# the hull momentum. Filter out most of that transient angle.
	var cross_set:=asin(clampf(relative/maxf(1.65,nav.speed),-.32,.32))
	var gain:=.59 if absf(nav.yaw_rate)<.04 else .08
	_lee=lerpf(_lee,cross_set,1.-exp(-gain*dt))
	var headwind:=fposmod(float(nav.wind_dir)+PI,TAU)
	var requested:=wrapf(_bearing-_lee-headwind,-PI,PI)
	var last:float=nav.time-_last_switch
	var off:=absf(requested)
	# In a light breeze a long turn loses steerage. Sail closer to the
	# wind for better VMG against the current and hold each board longer.
	# This changes the requested bearing only, never the physical forces.
	var breeze:=1.-smoothstep(4.25,8.4,nav.wind)
	var tack_angle:=lerpf(CLOSE_HAULED,deg_to_rad(44.),breeze)
	var enter:=lerpf(ENTER_TACK,deg_to_rad(39.),breeze)
	var leave:=lerpf(EXIT_TACK,deg_to_rad(50.),breeze)
	var new_tack:=false
	if not tacking and off<enter:
		tacking=true
		var tack_now:=wrapf(float(nav.heading)-headwind,-PI,PI)
		# When nearly head-to-wind continue an existing turn, instead
		# of reversing the wheel and stalling the crossing.
		tack=1 if (requested if off>.18 else tack_now)>=.0 else -1
		if absf(tack_now)<.15 and absf(nav.yaw_rate)>.04:
			tack=1 if nav.yaw_rate>0. else -1
		new_tack=true
	elif tacking and off>leave and last>5.:
		tacking=false
		tack=0
	elif tacking:
		# Aim for the opposite layline at short range. At sea use
		# longer boards with hysteresis, rather than hunt each gust.
		var side:=requested*float(tack)
		var limit:=lerpf(lerpf(.59,deg_to_rad(42.),breeze),.26,smoothstep(150.,800.,_mark_distance))
		limit=minf(limit,atan2(330.,maxf(100.,_mark_distance)))
		var hold:=clampf(_mark_distance/14.,9.,32.)
		if side < -limit and last>hold and (nav.speed>1.4 or last>hold+10.):
			tack=-tack
			new_tack=true
	if new_tack:
		_last_switch=nav.time
		_integral*=.15
		_committed=false
	ordered=fposmod(headwind+float(tack)*tack_angle if tacking else _bearing-_lee,TAU)

func steer(nav,dt:float,manual:float)->float:
	if not active:return manual
	if absf(manual)>.028:
		disengage()
		return manual
	if dt<=0.:return nav.rudder
	if not _check_gear(nav):return manual
	_aim(nav,dt)
	if not active:return manual
	_error=wrapf(ordered-nav.heading,-PI,PI)
	# Do not reverse a nearly 180-degree turn if the destination crosses
	# the stern while the vessel is rolling or the wind is veering.
	if absf(_error)>2.80:
		if not _committed:_turn_sign=signf(_error)
		_committed=true
		_error=absf(_error)*_turn_sign
	else:_committed=false
	var rate:float=nav.helm_rate()
	var rudder_limit:=minf(.96,32.*maxf(.25,nav.damage.rudder)/maxf(1.,nav.speed*nav.speed))
	if absf(_error)<.26 and rate>.02:
		_integral=clampf(_integral+_error*dt*.086,-.052,.052)
	else:
		_integral*=exp(-dt*.64)
	var request:float=.76*_error + _integral - nav.yaw_rate*.48
	return clampf(request/maxf(.019,rate),-rudder_limit,rudder_limit)

func reef(nav,manual:float)->float:
	if not active or not _automatic:return manual
	if absf(manual)>.01 or nav.manual_sheet:
		_automatic=false
		return manual
	# Halyards respond to sustained load, not individual wave crests.
	# Never raise more canvas than the amount set on engaging the pilot.
	var now:float=nav.time
	var dt:=clampf(now-_set_time,0.,.25)
	_set_time=now
	_wind=lerpf(_wind,nav.wind,1.-exp(-dt*.65))
	_bank=lerpf(_bank,absf(nav.attitude.z),1.-exp(-dt*.44))
	var weather_limit:=1.-.56*smoothstep(11.5,19.9,_wind)-.131*smoothstep(1.45,2.28,nav.sea)
	var heel_limit:=1.-.54*smoothstep(.28,.49,_bank)
	var safe:=clampf(minf(weather_limit,heel_limit),.25,1.)
	if safe<_desired_trim-.047 or safe>_desired_trim+.091 or safe>.992:
		_desired_trim=minf(_trim_cap,safe)
	return clampf((_desired_trim-nav.trim)*2.9,-.52,.29) if absf(_desired_trim-nav.trim)>.004 else 0.

func description()->String:
	if not active:return alarm if alarm!="" else "Ручне керування"
	if tacking:return "Правий галс" if tack<0 else "Лівий галс"
	return "До точки" if marked else "Тримаю курс"
