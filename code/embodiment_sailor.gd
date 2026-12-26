extends RefCounted
## Ship-local first-person geometry, not a viewmodel rendered over the scene.
## An observer can look around a stable stance; the camera never follows a joint.
const Walker=preload("res://code/deck_walker.gd")
const SUIT:="res://art/embodiment_sailor.glb"
const WIDTH:=.101
const THIGH:=.41594
const SHIN:=.38143
var helm_hands=preload("res://code/unified_helm_grip.gd").new()
var pump_hands=preload("res://code/deckwork_pump_grip.gd").new()
var mesh_root:Node3D
var skeleton:Skeleton3D
var skin_mesh:MeshInstance3D
var joints:=PackedInt32Array()
var anchors:=[Vector2.ZERO,Vector2.ZERO]
var froms:=[Vector2.ZERO,Vector2.ZERO]
var shoes:=[Vector2.ZERO,Vector2.ZERO]
var lift:=[0.,0.]
var base_point:=Vector2.ZERO
var facing:=0.
var serial:=-1
var reset_stance:=true
var distance:=0.
var station_id:=-1
func conceal()->void:
	pump_hands.conceal()
	helm_hands.conceal()
	_hide_suit()
func _hide_suit()->void:
	if is_instance_valid(mesh_root):mesh_root.hide()
	reset_stance=true
func setup(host:Node3D)->void:
	# No load, mesh, bones or per-frame animation in an exterior-only voyage.
	mesh_root=(load(SUIT) as PackedScene).instantiate()
	mesh_root.name="SailorFeet"
	mesh_root.top_level=true
	host.add_child(mesh_root)
	skeleton=mesh_root.find_children("*","Skeleton3D",true,false)[0]
	skin_mesh=skeleton.find_children("*","MeshInstance3D",true,false)[0]
	skin_mesh.layers=4 # main eye only; planar ship reflection uses layer 1
	skin_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skin_mesh.custom_aabb=AABB(Vector3(-.75,-.17,-.85),Vector3(1.5,1.85,1.7))
	for n in ["Waist","ThighL","ShinL","BootL","ThighR","ShinR","BootR"]:
		joints.append(skeleton.find_bone(n))
func clamp_foot(w,p:Vector2,target:Vector2)->Vector2:
	# Grid cells include sailor radius. Keep excursions inside that safe
	# envelope; in a narrow aisle shorten the stride before the obstacle.
	var delta:=(target-p).limit_length(.41)
	for j in 8:
		var pt:=p+delta*(1.-j/8.)
		if w.can_stand(pt):return pt
	return p
func pose(cam:Camera3D,ship:Node3D,w,eye:Vector3,yaw:float,dt:float,walking:bool,station:int)->void:
	var host:=ship.get_parent()
	if host and "wildlife" in host and host.get("wildlife")!=null and host.wildlife.watching:
		conceal();return
	if station==2 and not walking:helm_hands.pose(cam,ship,eye,dt)
	else:helm_hands.conceal()
	if walking:pump_hands.pose(cam,ship,eye)
	else:pump_hands.conceal()
	# At work the feet face the brake, independently of free head look.
	if pump_hands.contact[0] or pump_hands.contact[1]:yaw=PI
	# Both the largest ordinary FoV and deck-relative head angle leave the
	# lower suit out of frame near the horizon. No invisible skinning.
	if (-cam.global_basis.z).dot(ship.global_basis.y)>-.20:
		_hide_suit();return
	if not is_instance_valid(mesh_root):setup(cam)
	mesh_root.show()
	var p:=Vector2(eye.x,eye.z)
	var floor_y:=Walker.floor_height(p)
	var eye_h:=eye.y-floor_y
	var snap:=reset_stance or station_id!=station or base_point.distance_squared_to(p)>.36
	var travelled:=maxf(0.,float(w.distance_walked)-distance) if walking else 0.
	var motion:=p-base_point if walking and not snap else Vector2.ZERO
	var mag:=motion.length()
	var angle:=angle_difference(facing,yaw)
	if snap:facing=yaw
	elif mag>.000002:facing=rotate_toward(facing,yaw,minf(1.5,dt*5.5))
	elif absf(angle)>.88:facing=rotate_toward(facing,yaw-signf(angle)*.84,maxf(0.,dt)*5.5)
	# A neck cannot turn 180 degrees on fixed hips in one input frame.
	facing=yaw-clampf(angle_difference(facing,yaw),-1.20,1.20)
	var side_axis:=Vector2.RIGHT.rotated(facing)
	var aft:=Vector2.DOWN.rotated(facing)
	var t:=float(w.stride_phase)/TAU if walking else 0.
	var support:=int(w.step_serial)%2 if walking else 0
	var direction:=motion.normalized() if mag>.000002 else Vector2.ZERO
	if snap:
		for i in 2:
			shoes[i]=clamp_foot(w,p,p+side_axis*(.144*(-1 if i==0 else 1))+aft*(-.059 if i==0 else .012))
			anchors[i]=shoes[i];froms[i]=shoes[i];lift[i]=0.
		serial=int(w.step_serial)
	elif serial!=int(w.step_serial):
		anchors[support]=shoes[support];froms[1-support]=shoes[1-support]
		serial=int(w.step_serial)
	var ship_rot:=Basis(Vector3.UP,-facing)
	mesh_root.global_transform=ship.global_transform*Transform3D(ship_rot,Vector3(p.x,floor_y,p.y))
	var ankle:=[Vector3.ZERO,Vector3.ZERO]
	var soles:=[Basis.IDENTITY,Basis.IDENTITY]
	for i in 2:
		var f:Vector2=shoes[i]
		var side:float=-1. if i==0 else 1.
		var neutral:=p+side*.134*side_axis+aft*.035
		if not snap and mag>.000002 and travelled>.000001:
			if i==support:
				f=anchors[i]
			else:
				var length:float=lerpf(.50,.72,clampf(w.last_step_speed/1.48,0.,1.))
				var target:=neutral+direction*(1.36-t)*length
				f=Vector2(froms[i]).lerp(target,t*t*(3.-2.*t))
		# No crossing feet during a sidestep or twisting through a wheel.
		if (f-p).dot(side_axis)*side<.062:f+=side_axis*(.062*side-(f-p).dot(side_axis))
		f=clamp_foot(w,p,f)
		shoes[i]=f
		var aim_lift:float=.057*pow(sin(PI*t),2.)*w.stride_weight if walking and i!=support and mag>.000002 and not snap else 0.
		lift[i]=aim_lift if aim_lift>lift[i] else move_toward(lift[i],aim_lift,dt*.9)
		var rise:=Walker.surface_rise(f,Vector3.UP)
		var normal:=Vector3(-rise.x,1.,-rise.y).normalized()
		var n:=ship_rot.transposed()*normal
		var sole:=Basis(Quaternion(Vector3.UP,n))
		soles[i]=sole
		var coord:=Vector3(f.x-p.x,Walker.floor_height(f)-floor_y+.0017+lift[i],f.y-p.y)
		ankle[i]=ship_rot.transposed()*coord+sole.y*.094
	# Two-link IK, lowering the pelvis where a wide braced step needs it.
	var hip_y:=clampf(eye_h-.76,.27,.892)
	for i in 2:
		var dx:Vector2=Vector2(ankle[i].x,ankle[i].z)-Vector2((i*2-1)*WIDTH,.151)
		hip_y=minf(hip_y,ankle[i].y+sqrt(maxf(.01,pow(THIGH+SHIN-.002,2.)-dx.length_squared())))
	# The chest turns part way with the gaze, independently of planted soles.
	var twist:=clampf(angle_difference(facing,yaw)*.58,-.68,.68)
	var chest:=Basis(Vector3.UP,-twist)
	skeleton.set_bone_pose_rotation(joints[0],chest.get_rotation_quaternion())
	# Fold the work jacket down in a deep squat under the boom. Hips,
	# boots and the lengths of both leg segments remain independently solved.
	var folded:=lerpf(.75,1.,smoothstep(.84,1.44,eye_h))
	var narrow:=.86 if w.cell(p)==58 else 1.
	skeleton.set_bone_pose_scale(joints[0],Vector3(narrow,folded,narrow))
	skeleton.set_bone_pose_position(joints[0],chest*Vector3(0,hip_y,.195))
	for i in 2:
		var hip:=Vector3((i*2-1)*WIDTH,hip_y,.151)
		var target:Vector3=ankle[i]
		var ax:=hip.direction_to(target)
		var span:=maxf(.04,hip.distance_to(target))
		var along:=clampf((THIGH*THIGH-SHIN*SHIN+span*span)/(2.*span),.0,THIGH)
		var pole:Vector3=Vector3.FORWARD.slide(ax).normalized()
		var knee:=hip+ax*along+pole*sqrt(maxf(0.,THIGH*THIGH-along*along))
		var j:=1+3*i
		skeleton.set_bone_pose_position(joints[j],hip)
		skeleton.set_bone_pose_rotation(joints[j],Quaternion(Vector3(0,-.415,-.028).normalized(),hip.direction_to(knee)))
		skeleton.set_bone_pose_position(joints[j+1],knee)
		skeleton.set_bone_pose_rotation(joints[j+1],Quaternion(Vector3(0,-.381,.018).normalized(),knee.direction_to(target)))
		skeleton.set_bone_pose_position(joints[j+2],target)
		skeleton.set_bone_pose_rotation(joints[j+2],soles[i].get_rotation_quaternion())
	base_point=p;distance=w.distance_walked;reset_stance=false;station_id=station

