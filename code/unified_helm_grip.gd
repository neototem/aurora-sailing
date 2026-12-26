extends RefCounted
## The grip is indexed by physical wheel angle, not an independent animation.
## Unit metres, angles radians. The fittings asset has 10 turned handles.
const MODEL:="res://art/unified_helm_gloves.glb"
const PITCH:=TAU/10.
const R:=.727
const UPPER:=.322
const LOWER:=.294
var root:Node3D
var wheel:MeshInstance3D
var glove:Array[MeshInstance3D]=[]
var upper:Array[MeshInstance3D]=[]
var lower:Array[MeshInstance3D]=[]
var contact:=[false,false]
var peg:=[-1,-1]
var palms:=[Vector3.ZERO,Vector3.ZERO]
var wrists:=[Vector3.ZERO,Vector3.ZERO]
var elbows:=[Vector3.ZERO,Vector3.ZERO]
var last_angle:=0.
var first:=true
var last_bases:=[0.,0.]
var last_open:=[0.,0.]
var shoulders:=[Vector3.ZERO,Vector3.ZERO]

func conceal()->void:
	if is_instance_valid(root):root.hide()
	contact[0]=false;contact[1]=false
	first=true

func _setup(ship:Node3D)->bool:
	var game:=ship.get_parent()
	if not game or not "hardware" in game or not is_instance_valid(game.hardware.helm):return false
	wheel=game.hardware.helm
	root=(load(MODEL) as PackedScene).instantiate()
	root.name="HelmGloves"
	ship.add_child(root)
	for suffix in ["L","R"]:
		glove.append(root.find_child("Mitten"+suffix,true,false))
		upper.append(root.find_child("Upper"+suffix,true,false))
		lower.append(root.find_child("Lower"+suffix,true,false))
	for mesh in root.find_children("*","MeshInstance3D",true,false):
		mesh.layers=4
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return true

func _bone(mesh:MeshInstance3D,a:Vector3,b:Vector3)->void:
	var y:Vector3=(b-a).normalized()
	var x:=Vector3.RIGHT.slide(y)
	if x.length_squared()<.05:x=Vector3.UP.slide(y)
	x=x.normalized()
	mesh.transform=Transform3D(Basis(x,b-a,x.cross(y)),a)

func pose(_cam:Camera3D,ship:Node3D,eye:Vector3,dt:float)->void:
	if not is_instance_valid(root) and not _setup(ship):return
	root.show()
	var t:=ship.global_transform.affine_inverse()*wheel.global_transform
	var theta:=atan2(t.basis.y.x,t.basis.y.y)
	var omega:=absf(angle_difference(last_angle,theta))/maxf(dt,.001) if not first else 0.
	last_angle=theta
	for i in 2:
		var mirror:=1. if i==0 else -1.
		var preferred:=-.25 if i==0 else .65
		var best:=roundi((preferred-theta)/PITCH)
		var idx:=best if first or not contact[i] else int(peg[i])
		var a:=wrapf(theta+idx*PITCH,-PI,PI)
		# A planted glove follows one named spoke until the elbow approaches
		# the end of its working sector; it doesn't slide around a fixed rim.
		if absf(angle_difference(preferred,a))>.48:
			idx=best;a=wrapf(theta+idx*PITCH,-PI,PI)
		var actual:=t*Vector3(sin(idx*PITCH)*R,cos(idx*PITCH)*R,0.)
		var running:=omega>2.1
		if running:a=preferred
		var p:=actual
		if running:
			p=t.origin+Vector3(sin(a)*R,cos(a)*R,.056)
		elif not first and not contact[i]:
			# Stay aft of the assembly until the open palm is over the peg.
			var gap:=Vector2(palms[i].x-p.x,palms[i].y-p.y).length()
			p.z+=.052*smoothstep(.006,.052,gap)
		if not first:
			p=Vector3(palms[i]).move_toward(p,2.30*maxf(dt,0.))
			a=rotate_toward(float(last_bases[i]),a,3.9*maxf(dt,0.))
		last_bases[i]=a
		var basis:=Basis(Vector3(cos(a),-sin(a),0),Vector3(sin(a),cos(a),0),Vector3.BACK)
		var planted:=not running and p.distance_to(actual)<.00012 and absf(angle_difference(a,theta+idx*PITCH))<.0005
		# Unwrap the hooked fingers clear of the moving wood before gathering;
		# let them settle individually around the next captured spoke.
		var openness:=0. if planted and first else (move_toward(float(last_open[i]),0.,maxf(dt,0.)*12.) if planted else 1.)
		if not first and dt<=0.:openness=last_open[i]
		glove[i].set_blend_shape_value(0,openness);last_open[i]=openness
		var wrist:=p+basis*Vector3(-.103*mirror,-.002,.118)
		# Shoulders lean forward of the eye; an off-centre player may be
		# physically unable to reach with both hands. Never stretch the arms.
		var shoulder:=eye+Vector3(-.196*mirror-.105,-.245,-.125)
		var v:=wrist-shoulder
		var d:=v.length()
		var reachable:=d>.08 and d<UPPER+LOWER-.001
		for ob in [glove[i],upper[i],lower[i]]:ob.visible=reachable
		contact[i]=reachable and planted and openness<.015
		peg[i]=idx
		palms[i]=p;wrists[i]=wrist;shoulders[i]=shoulder
		if not reachable: continue
		var axis:=v/d
		var pole:=Vector3(-.31*mirror,-1.,.18).slide(axis).normalized()
		var along:=(UPPER*UPPER-LOWER*LOWER+d*d)/(2.*d)
		var e:=shoulder+axis*along+pole*sqrt(maxf(0.,UPPER*UPPER-along*along))
		elbows[i]=e
		glove[i].transform=Transform3D(basis,p)
		_bone(upper[i],shoulder,e)
		_bone(lower[i],e,wrist)
	first=false
