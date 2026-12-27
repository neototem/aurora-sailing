extends RefCounted
## Vented deck aperture. Coordinates from tools/blender/hold_inspection/hatch.py.
## All wave/contact samples share the same fixed-step ship pose.
const WALKER = preload("res://code/deck_walker.gd")
const CAP = preload("res://code/deck_wash.gd").CAP_TOP
const Z0 := -11.32 + 29.*21.5/53. + .0165
const Z1 := -11.32 + 31.*21.5/53. - .0165
const ZC := (Z0+Z1)*.5
const HALF := .4975
const LIP := 1.772
const PIN_X := -.543
const PIN_Y := 1.764
const G := 9.81
const CD := .60 # effective sharp-edged opening, not a certified coefficient
const TRAVEL_S := .77
var rails := PackedVector3Array()
var decks := PackedVector3Array()

static func opening_left(travel:float)->float:
	var a:=smoothstep(0.,1.,travel)*PI*.5
	# Rightmost projection of oak planks, backing tongue and lower braces.
	# Taking the brace envelope along the whole opening errs toward less inflow.
	var c:=cos(a); var s:=sin(a)
	var oak:float=(.537-PIN_X)*c-(1.7725-PIN_Y)*s
	var tongue:float=(.538-PIN_X)*c-(1.767-PIN_Y)*s
	var brace:float=(.482-PIN_X)*c-(1.7275-PIN_Y)*s
	return clampf(PIN_X+maxf(oak,maxf(tongue,brace)),-HALF,HALF)

static func _depth(water,pose:Transform3D,p:Vector3,speed:float,nav)->float:
	var w:=pose*p
	# Full CPU near-hull proxy: physics is independent of GPU wake/quality.
	return maxf(0.,float(water.skin_height(Vector2(w.x,w.z),p,speed,nav.pos,nav.fwd))-w.y)

func flow(nav,water,ship,travel:float,volume:float)->float:
	var left:=opening_left(travel)
	if left>=HALF:return 0.
	var pose:Transform3D=nav.pose()
	var up:=pose.basis.y.y
	if up<=0.:return 0. # inverted vented-hold flow is outside this model
	if rails.is_empty():
		for iz in 2:
			var z:=lerpf(Z0,Z1,(.5+iz)*.5)
			for side:float in [-1.,1.]:
				var rail:Vector3=ship._rail(z,side)+Vector3.UP*CAP
				var x:float=(rail.x+side*HALF)*.5
				rails.append(rail)
				decks.append(Vector3(x,WALKER.floor_height(Vector2(x,z)),z))
	var speed:=clampf(float(nav.speed)*.195,0.,1.55)
	var rate:=0.
	var strip:=(HALF-left)*(Z1-Z0)*up*.25
	# Normally the retained water is well below the sill. This upper bound on
	# the internal horizontal free surface follows from the V-hold's known
	# upright fill level and maximum projected width/length. At extreme trim
	# it intentionally undercounts, rather than pumping against internal head.
	var upper:=-INF
	if volume>0.:
		var h:float=-1.4+.7*sqrt(volume/18.55) if volume<=18.55 else -1.05+volume/53.
		upper=pose.origin.y+h*up+2.23*absf(pose.basis.x.y)+8.7*absf(pose.basis.z.y)
	# Two by two midpoint cells over just the EXPOSED rectangle. Tilt reduces
	# its horizontal projection. No fictitious reverse siphon to the ocean.
	for iz in 2:
		# The continued FFT skin inside a dry hull is not green water. In this
		# SAME fore/aft strip, a side must wet both cap and intervening deck.
		var supply:=0.
		for side in 2:
			var i:=2*iz+side
			var edge:=_depth(water,pose,rails[i],speed,nav)
			if edge<=0.:continue
			edge=minf(edge,_depth(water,pose,decks[i],speed,nav))
			supply+=(2./3.)*CD*(Z1-Z0)*.5*sqrt(2.*G*edge)*edge
		if supply<=0.:continue
		var drain:=0.
		for ix in 2:
			var p:=Vector3(lerpf(left,HALF,(.5+ix)*.5),LIP,lerpf(Z0,Z1,(.5+iz)*.5))
			var d:=_depth(water,pose,p,speed,nav)
			var counter:=maxf(0.,upper-(pose*p).y)
			drain+=CD*strip*sqrt(2.*G*maxf(0.,d-counter))
		rate+=minf(drain,supply) # thin overfall cannot feed a full-bore orifice
	return rate
