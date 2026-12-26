extends RefCounted
## Wetting history lives on the hull. The boat's roll moves a strip of wet
## paint with the planking, even after the crest that marked it has passed.
const STATIONS := 48
const STERN := 10.18
const STEM := -11.32
const DRY_RATE := .105 # metres of damp strake per second in fair weather
var panel := Image.create_empty(STATIONS, 2, false, Image.FORMAT_RGF)
var texture: ImageTexture
var hull: PackedVector3Array
var level: PackedFloat32Array
var damp: PackedFloat32Array
var deck = preload("res://code/deck_wash.gd").new()
var last := -1.
var last_daylight := -1.

func setup(ship) -> void:
	deck.setup(ship)
	texture = ImageTexture.create_from_image(panel)
	for type in [5, 6, 8, 9]:
		ship.finishes[type].set_shader_parameter("wash", texture)
		ship.finishes[type].set_shader_parameter("has_wash", true)
	for side in [-1., 1.]:
		for i in STATIONS:
			var f := float(i)/(STATIONS-1)
			var rail: Vector3 = ship._rail(lerpf(STEM,STERN,f), side)
			# Half-breadth on the design waterplane (below the sheer).
			hull.append(Vector3(rail.x*(.884+.071*sin(PI*f)),0.,rail.z))
	level.resize(hull.size())
	damp.resize(hull.size())

func update(ship, water, nav, daylight: float, quality: int) -> void:
	if texture == null: setup(ship)
	var t: float = nav.time
	for type in [0, 1, 5, 6, 8, 9]:
		ship.finishes[type].set_shader_parameter("sea_time", t)
		if absf(daylight-last_daylight) > .003:
			ship.finishes[type].set_shader_parameter("sun_bounce", daylight)
	if absf(daylight-last_daylight) > .003: last_daylight=daylight
	var speed:float = clampf(nav.speed*.195,0.,1.55)
	# The GPU tank owns the remaining response in the full renderer.
	var analytic_share := .659 if water.mat.get_shader_parameter("wake_on")==true else 1.
	deck.update(ship,water,nav,speed,analytic_share)
	var delta := t-last
	var reset := last<0. or delta<0. or delta>.41
	if not reset and delta < [.099,.049,.032][quality]: return
	last=t
	var step := 1 if quality==2 else 2
	var transform:Transform3D = ship.transform
	var clear:float = delta*DRY_RATE*lerpf(1.,.29,nav.storm)
	var tilt:float = maxf(.41,transform.basis.y.y)
	for row in 2:
		var start := row*STATIONS
		for i in STATIONS:
			var index := i+start
			var plank := hull[index]
			var base := transform*plank
			if i%step==0 or i==STATIONS-1:
				var point := base
				if not reset: point += transform.basis.y*level[index]
				var surface:float = water.skin_height(Vector2(point.x,point.z),plank,speed,nav.pos,nav.fwd,analytic_share)
				level[index]=(surface-base.y)/tilt
				if step==2 and i>1 and i%2==0:
					level[index-1]=(level[index-2]+level[index])*.5
		for i in STATIONS:
			var index := i+start
			var zero := (transform*hull[index]).y
			var contact := level[index]
			# A little wash climbs the topsides at the shoulders as the
			# stem hits an oncoming wave. Residual water trickles away.
			var slosh:float = (.046+.234*nav.impact)*speed*(1.-smoothstep(.14,.69,float(i)/STATIONS))
			var line := contact+slosh
			damp[index] = line if reset else maxf(line,damp[index]-clear)
			panel.set_pixel(i,row,Color(zero+contact*tilt,zero+damp[index]*tilt,0.,1.))
	texture.update(panel)
