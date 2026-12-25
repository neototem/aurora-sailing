extends Camera3D
## Horizon-stabilized tracking crane and two ship-mounted viewpoints.
var view := 0
var yaw := 0.
var pitch := 0.
var orbit := .0
var tilt := .0
var zoom := 1.
var distance_scale := 1.
var follow := .913
var base_height := 0.
var roll := 0.
var snap := true
var dragging := false

func _ready() -> void:
	near = .067
	far = 3400.
	keep_aspect = Camera3D.KEEP_HEIGHT
	current = true

func choose(mode:int) -> void:
	view=mode
	orbit=0.
	tilt=0.
	zoom=1.
	yaw=0.
	pitch=0.
	distance_scale=1.
	dragging=false
	snap=true

func mouse(e:InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_LEFT or e.button_index==MOUSE_BUTTON_RIGHT:
			dragging=e.pressed
		if e.pressed:
			if e.button_index==MOUSE_BUTTON_WHEEL_UP: dolly(-1.)
			if e.button_index==MOUSE_BUTTON_WHEEL_DOWN: dolly(1.)
	if dragging and e is InputEventMouseMotion:
		orbit += e.relative.x*(-.0041 if view==0 else .00281)*minf(zoom,1.)
		tilt += e.relative.y*(.0034 if view==0 else -.0029)*minf(zoom,1.)
		tilt = clampf(tilt,-.335 if view==0 else -1.14,1.354)

func dolly(step:float) -> void:
	zoom=clampf(zoom*exp(step*.109),.286 if view==0 else .39,2.64 if view==0 else 1.23)

func place(dt:float,ship:Node3D,nav,water:Callable) -> void:
	var fast := 1. if snap else 1.-exp(-dt*17.)
	var slow := 1. if snap else 1.-exp(-dt*3.48)
	yaw=lerpf(yaw,orbit,fast)
	pitch=lerpf(pitch,tilt,fast)
	distance_scale=lerpf(distance_scale,zoom,1. if snap else 1.-exp(-dt*9.73))
	follow=lerp_angle(follow,nav.heading,slow)
	roll=lerpf(roll,nav.attitude.z,slow)
	base_height=lerpf(base_height,nav.attitude.x,1. if snap else 1.-exp(-dt*1.68))
	snap=false
	if view==0:
		fov=38.0
		near=.23
		var dims:=get_viewport().get_visible_rect().size
		var aspect:=dims.x/maxf(dims.y,1.)
		var radius:=46.65*distance_scale*clampf(1.46/aspect,1.,2.5)
		var a:=follow-.913+yaw
		var elevation:=.012+pitch
		var center:=ship.global_position
		var target_height:=lerpf(2.03,9.296,smoothstep(14.,46.,radius))
		center.y=target_height+base_height*.52
		# Slight lead room in the direction of travel.
		center+=Vector3(nav.fwd.x,0.,nav.fwd.y)*.63
		var delta:=Vector3(-sin(a)*cos(elevation),sin(elevation),cos(a)*cos(elevation))*radius
		var eye:=center+delta
		var surface:float=water.call(eye.x,eye.z)
		eye.y=maxf(eye.y,maxf(.901,surface+.745))
		look_at_from_position(eye,center,Vector3.UP)
	else:
		near=.054
		fov=(66.0 if view==1 else 66.3)*distance_scale
		var local_eye:=Vector3(.592,4.041,-8.414) if view==1 else Vector3(.293,4.345,9.68)
		var eye:=ship.to_global(local_eye)
		var head:=Basis(Vector3.UP,-yaw)*Basis(Vector3.RIGHT,pitch-(.165 if view==1 else .233))
		var dir:=ship.global_basis*head*Vector3.FORWARD
		var up:=Vector3.UP.lerp(ship.global_basis.y,.532)
		look_at_from_position(eye,eye+dir,up)
