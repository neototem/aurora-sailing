extends RefCounted
## Glove bores follow the ash handle mesh itself, in ship metres. No second
## pump clock; heel, rebases and stationary stroke endpoints need no special case.
const MODEL:="res://art/deckwork_pump_gloves.glb"
const SEATS:=[-.435,-.640] # two nonoverlapping bores on the tapered wood
const UPPER:=.322
const LOWER:=.294
const STROKE_LIMIT:=.460554 # asin(.12/.27), actual crank linkage
var root:Node3D
var yoke:MeshInstance3D
var glove:Array[MeshInstance3D]=[]
var upper:Array[MeshInstance3D]=[]
var lower:Array[MeshInstance3D]=[]
var contact:=[false,false]

func conceal()->void:
	if is_instance_valid(root):root.hide()
	contact[0]=false;contact[1]=false

func _setup(ship:Node3D)->void:
	root=(load(MODEL) as PackedScene).instantiate()
	root.name="PumpGloves"
	ship.add_child(root)
	yoke=root.find_child("BrakeYoke",true,false)
	for s in ["L","R"]:
		glove.append(root.find_child("BrakeMitten"+s,true,false))
		upper.append(root.find_child("BrakeUpper"+s,true,false))
		lower.append(root.find_child("BrakeLower"+s,true,false))
	for part in root.find_children("*","MeshInstance3D",true,false):
		part.layers=4
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _sleeve(mesh:MeshInstance3D,a:Vector3,b:Vector3)->void:
	var axis:=(b-a).normalized()
	var x:=Vector3.RIGHT.slide(axis)
	if x.length_squared()<.05:x=Vector3.UP.slide(axis)
	x=x.normalized()
	mesh.transform=Transform3D(Basis(x,b-a,x.cross(axis)),a)

func pose(cam:Camera3D,ship:Node3D,eye:Vector3)->void:
	# Both station ownership and mechanical demand must agree. A simulator
	# or remote crew driving pump_active alone must never sprout player arms.
	if not "_working_pump" in cam or not cam.get("_working_pump") or not cam.call("pump_reach") or not cam.get("_pump_damage").pump_active or not "pump_brake" in ship or not is_instance_valid(ship.get("pump_brake")):
		conceal();return
	if not is_instance_valid(root):_setup(ship)
	root.show()
	yoke.position=eye
	var brake:MeshInstance3D=ship.get("pump_brake")
	var gear:=ship.global_transform.affine_inverse()*(brake.get_parent() as Node3D).global_transform
	var base:=gear*Transform3D(Basis.IDENTITY,brake.position)
	var moving:=gear*brake.transform
	for i in 2:
		var m:=1. if i==0 else -1.
		# Mirrored thumbs point along the brake; fingers pass over and away
		# from the operator. Preserve the authored palm-to-cuff offset.
		var x:=Vector3(0.,-.18,.98366661)*m
		var y:=Vector3.RIGHT*m
		var grip:=Basis(x,y,x.cross(y))
		var cuff:=grip*Vector3(-.103*m,-.002,.118)
		var seat:=Vector3(SEATS[i],0,0)
		# Brace diagonally: the outboard shoulder stays forward while
		# the other opens with the chest. Its pivot matches the jacket panel.
		var shoulder:=eye+Vector3(-.053,-.328,.151)
		if i==0:shoulder+=Basis(Vector3.UP,deg_to_rad(24.))*Vector3(.362,0,0)
		var hand:=moving*Transform3D(grip,seat)
		var wrist:=moving*(seat+cuff)
		# Only show this arm from stances that can complete the *whole* stroke.
		# No popping fingers at dead centre, no stretched forearms at the
		# edge of the older station's deliberately forgiving interaction zone.
		var s:=base.affine_inverse()*shoulder
		var r:=seat+cuff
		# Dist squared on a stroke arc is a constant minus 2*(A*cos(t)+B*sin(t)).
		# Include its interior maximum if present, not just dead centres.
		var opposite:=wrapf(atan2(-s.x*r.y+s.y*r.x,s.x*r.x+s.y*r.y)+PI,-PI,PI)
		var max_d:=maxf(s.distance_to(Basis(Vector3.BACK,-STROKE_LIMIT)*r),s.distance_to(Basis(Vector3.BACK,STROKE_LIMIT)*r))
		if absf(opposite)<STROKE_LIMIT:max_d=maxf(max_d,s.distance_to(Basis(Vector3.BACK,opposite)*r))
		var v:=wrist-shoulder
		var d:=v.length()
		var reachable:=max_d<UPPER+LOWER-.002 and d<UPPER+LOWER-.001 and d>.11
		for part in [glove[i],upper[i],lower[i]]:part.visible=reachable
		contact[i]=reachable
		if not reachable:continue
		var axis:=v/d
		var pole:=Vector3(.60*m,-.65,-.52).slide(axis).normalized()
		var along:=(UPPER*UPPER-LOWER*LOWER+d*d)/(2.*d)
		var elbow:=shoulder+axis*along+pole*sqrt(maxf(0.,UPPER*UPPER-along*along))
		glove[i].transform=hand
		_sleeve(upper[i],shoulder,elbow)
		_sleeve(lower[i],elbow,wrist)
	yoke.visible=contact[0] or contact[1]
