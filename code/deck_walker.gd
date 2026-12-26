extends RefCounted
## Coordinates: ship-local X to starboard and Z aft, metres. Grid is baked
## offline against real hull/fittings. A single ship-relative walker needs
## neither an extra draw, dynamic physics world nor full collision meshes.
const Grid:=preload("res://code/deck_walk_grid.gd")
const EYE:=1.69
const SPEED:=1.48
const SQUEEZE:=.64
var feet:=Vector2.ZERO
var velocity:=Vector2.ZERO
var eye_height:=EYE
var input:=Vector2.ZERO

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
	if not is_clear(p):return false # never snap through a rail to a fallback cell
	feet=p;eye_height=eye.y-floor_height(p);stop()
	return true

func stop()->void:
	input=Vector2.ZERO;velocity=Vector2.ZERO

func _slide(d:Vector2)->void:
	# Substeps shorter than half a grid cell and axis sliding prevent corner
	# cutting. Resolve *both* directions, including diagonally into a bulkhead.
	var n:=maxi(1,ceili(d.length()/(Grid.STEP*.45)))
	var h:=d/n
	for i in n:
		var x:=feet+Vector2(h.x,0)
		if is_clear(x): feet=x
		var z:=feet+Vector2(0,h.y)
		if is_clear(z): feet=z

func move(dt:float,look_yaw:float)->void:
	if dt<=0.:return
	var target:=input.limit_length(1.).rotated(look_yaw)*(SQUEEZE if cell(feet)==58 else SPEED)
	velocity=velocity.move_toward(target,dt*(8. if input.is_zero_approx() else 4.8))
	_slide(velocity*dt)

func local_eye(ship,dt:float)->Vector3:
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
	# spar inside the eye. No artificial head bob or sideways camera shake.
	if dt>0.:
		eye_height=lerpf(eye_height,cap,1.-exp(-dt*(12. if cap<eye_height else 3.8)))
		if cap<EYE-.01: eye_height=minf(eye_height,cap+.035)
	return Vector3(feet.x,floor_y+eye_height,feet.y)
