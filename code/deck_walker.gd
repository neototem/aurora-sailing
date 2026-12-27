extends RefCounted
## Coordinates: ship-local X to starboard and Z aft, metres. Grid is baked
## offline against real hull/fittings. A single ship-relative walker needs
## neither an extra draw, dynamic physics world nor full collision meshes.
const Grid:=preload("res://code/deck_walk_grid.gd")
const EYE:=1.69
const SPEED:=1.48
const SQUEEZE:=.64
# Stance, not running: shortening the step leaves the soles planted on a heel.
const MAX_STEP_DIP:=.012 # maximum vertical eye excursion, metres
const SUPPORT_STEP:=.72 # metres between footfalls on open, flat planks
const FOOT_DT:=1./60.
const GRADE_SAMPLE:=.025
const Wash:=preload("res://code/deck_wash.gd")
var wash:Wash
var feet:=Vector2.ZERO
var velocity:=Vector2.ZERO
var eye_height:=EYE
var rendered_eye_height:=EYE
var stride_phase:=0. # advances only when collision actually admits travel
var stride_weight:=0.
var distance_walked:=0.
# Read-only by convention for optional Foley. Neither resets on boarding.
var step_serial:=0 # odd/even supports alternate once per actual contact
var last_step_speed:=0. # planar metres/second at the last completed step
var input:=Vector2.ZERO
# Optional swept fitting with sailor clearance, in ship-local XZ. Empty on
# older models. Keep the immutable hull bake unchanged for both variants.
var station_obstacle:=Rect2()
# Ship-local coaming and swept lid envelope, including boot clearance. The
# walker cannot enter the hold even when the lid is shut or still moving.
var hatch_obstacle:=Rect2()

func can_stand(p:Vector2)->bool:
	return is_clear(p) and not station_obstacle.has_point(p) and not hatch_obstacle.has_point(p)

static func floor_height(p:Vector2)->float:
	# tools/hull/loft.mjs: sheer, crown and .008m finished deck planking.
	var f:=clampf((p.y+11.32)/21.5,0.,1.)
	return 1.821+1.248*(f-.554)*(f-.554)*3.69+.221*smoothstep(2.,8.,p.y)-.266+.086*(1.-p.x*p.x/9.)+.008

static func cell(p:Vector2)->int:
	var x:=roundi((p.x-Grid.X)/Grid.STEP)
	var z:=roundi((p.y-Grid.Z)/Grid.STEP)
	if z<0 or z>=Grid.ROWS.size() or x<0 or x>=Grid.ROWS[z].length():return 35
	return Grid.ROWS[z].unicode_at(x) # # blocked, : turned shoulders, . clear

static func is_clear(p:Vector2)->bool: return cell(p)!=35

func board(eye:Vector3)->bool:
	var p:=Vector2(eye.x,eye.z)
	if not can_stand(p):return false # never snap through a rail to a fallback cell
	feet=p;eye_height=eye.y-floor_height(p);rendered_eye_height=eye_height;stride_phase=0.;stop()
	return true

func stop()->void:
	input=Vector2.ZERO;velocity=Vector2.ZERO;stride_weight=0.

func _slide(d:Vector2)->void:
	# Substeps shorter than half a grid cell and axis sliding prevent corner
	# cutting. Resolve *both* directions, including diagonally into a bulkhead.
	var n:=maxi(1,ceili(d.length()/(Grid.STEP*.45)))
	var h:=d/n
	for i in n:
		var x:=feet+Vector2(h.x,0)
		if can_stand(x): feet=x
		var z:=feet+Vector2(0,h.y)
		if can_stand(z): feet=z

# World rise per metre over the deck in each ship-local axis. Includes the
# baked sheer and crown, not just the ship origin's heel or a weather preset.
static func surface_rise(p:Vector2,up_local:Vector3)->Vector2:
	var dx:=Vector2(GRADE_SAMPLE,0.)
	var dz:=Vector2(0.,GRADE_SAMPLE)
	var gx:=(floor_height(p+dx)-floor_height(p-dx))/(2.*GRADE_SAMPLE)
	var gz:=(floor_height(p+dz)-floor_height(p-dz))/(2.*GRADE_SAMPLE)
	return Vector2(up_local.x+up_local.y*gx,up_local.z+up_local.y*gz)

static func footing(direction:Vector2,rise:Vector2)->float:
	# Climbing takes shorter steps; descending and crossing a heel are cautious
	# too. Never propel an idle sailor downhill or steer the ship by walking.
	var along:=direction.dot(rise)
	return clampf(1.-.98*maxf(along,0.)-.50*maxf(-along,0.)-.62*absf(direction.cross(rise)),.52,1.)

# A wet stance changes voluntary pace, not the position of a planted sailor.
# Average both support patches with a modest bias to the less secure one.
func wet_caution(side:Vector2,rise:Vector2,direction:Vector2)->float:
	if wash==null or not wash.active:return 0.
	var spread:=side*.105
	var left:=feet-spread
	var right:=feet+spread
	var a:=wash.sole_cover(left if can_stand(left) else feet)
	var b:=wash.sole_cover(right if can_stand(right) else feet)
	var cover:Vector2=a.max(b)*.65+a.min(b)*.35
	var bracing:=maxf(absf(direction.dot(rise)),absf(direction.cross(rise)))
	# Tuned gameplay envelope, not a measured boot/teak friction coefficient.
	# Damp timber is milder than a live sheet; grade reduces grip reserve.
	return clampf((.18*cover.x+.06*cover.y)*(1.+.52*smoothstep(.05,.42,bracing)),0.,.36)

func move(dt:float,look_yaw:float,up_local:=Vector3.UP)->void:
	if dt<=0.:return
	var wish:=input.limit_length(1.)
	if wish.is_zero_approx() and velocity.is_zero_approx():
		# Stationary in a rolling sea is still stationary on the planks.
		stride_weight=move_toward(stride_weight,0.,dt*7.)
		return
	var local_dir:=wish.normalized()
	var direction:=local_dir.rotated(look_yaw)
	# A side-step or a backwards step is not the same stride as walking ahead.
	var stance:=1.-.19*absf(local_dir.x)-.28*maxf(0.,local_dir.y)
	var rise:=surface_rise(feet,up_local)
	var traction:=footing(direction,rise)
	var side_axis:=Vector2.RIGHT.rotated(look_yaw)
	var count:=maxi(1,ceili(dt/FOOT_DT-.00001))
	var h:=dt/float(count)
	for i in count:
		var speed:float=SQUEEZE if cell(feet)==58 else SPEED
		var speed_cap:=speed*stance*traction
		var caution:=wet_caution(side_axis,rise,direction)
		speed_cap*=1.-caution
		var target:=direction*wish.length()*speed_cap
		velocity=velocity.move_toward(target,h*(8. if wish.is_zero_approx() else 4.8*(1.-caution)))
		var prev:=feet
		var expected:=velocity*h
		_slide(expected)
		var accepted:=feet-prev
		# Do not bank a hidden velocity into a mast or push a footfall through a
		# bulwark. Tangential motion remains free and counts as real travel.
		if absf(expected.x-accepted.x)>.00001: velocity.x=0.
		if absf(expected.y-accepted.y)>.00001: velocity.y=0.
		var travelled:=accepted.length()
		distance_walked+=travelled
		var step_len:=SUPPORT_STEP*lerpf(.68,1.,speed_cap/SPEED)
		step_len*=1.-.32*caution
		var next_phase:=stride_phase+TAU*travelled/step_len
		if next_phase>=TAU:
			step_serial+=1
			last_step_speed=travelled/h
		stride_phase=fposmod(next_phase,TAU)
		var weight:=clampf(travelled/(h*SPEED),0.,1.)
		stride_weight=move_toward(stride_weight,weight,h*(7. if weight<stride_weight else 4.))

func local_eye(ship,dt:float,gait_scale:=1.)->Vector3:
	var floor_y:=floor_height(feet)
	var cap:=EYE
	# Measure the live, raked booms rather than an arbitrary weather or tack
	# flag. Round the shoulders before reaching a spar; leave 18 cm above eye.
	for mast in ship.masts:
		var tr:Transform3D=mast.mount.transform*mast.boom_mesh.transform
		var start:Vector3=tr*Vector3(0,mast.foot.y-.12,0)
		var end:Vector3=tr*(mast.clew+Vector3(0,-.08,.46))
		var a:=Vector2(start.x,start.z)
		var axis:=Vector2(end.x-start.x,end.z-start.z)
		var u:=clampf((feet-a).dot(axis)/maxf(.001,axis.length_squared()),0.,1.)
		var separation:=feet.distance_to(a+u*axis)
		if separation<.86:
			var low:=minf(EYE,lerpf(start.y,end.y,u)-floor_y-.34)
			cap=minf(cap,lerpf(low,EYE,smoothstep(.22,.86,separation)))
	# Ease up after a spar. Ease down early, but don't leave a fast-moving
	# spar inside the eye. A contact step may lower the eye but never raise it into a spar.
	if dt>0.:
		eye_height=lerpf(eye_height,cap,1.-exp(-dt*(12. if cap<eye_height else 3.8)))
		if cap<EYE-.01: eye_height=minf(eye_height,cap+.035)
	# This is displacement along a *completed* step, not a time oscillator:
	# no drift, vertical shake, or sideways clipping when stationary at sea.
	var dip:=.5*(1.-cos(stride_phase))*MAX_STEP_DIP*stride_weight*clampf(gait_scale,0.,1.)
	rendered_eye_height=eye_height-dip
	return Vector3(feet.x,floor_y+rendered_eye_height,feet.y)
