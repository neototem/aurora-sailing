extends RefCounted
## Static liquid shift only, relative to the same V frozen at upright CG.
## Returns (m^4, m^4/rad); +theta lifts starboard. No iteration/allocation per tick.
const D = preload("res://code/hold_liquid_data.gd")
const STEP:=PI/(D.ANGLES-1)

static func sample(volume:float, theta:float) -> Vector2:
	if volume<=0.0: return Vector2.ZERO
	# V is physically bounded by ship_damage; the last row is NOT pressed-full.
	var iv:=clampi(D.VOLUMES.bsearch(volume)-1,0,D.VOLUMES.size()-2)
	var f:=clampf((volume-D.VOLUMES[iv])/(D.VOLUMES[iv+1]-D.VOLUMES[iv]),0.0,1.0)
	# Geometry repeats after a full turn. Keep frozen-water cubic independent.
	var signed_angle:=wrapf(theta,-PI,PI)
	var a:=absf(signed_angle)
	var j:=mini(floori(a/STEP),D.ANGLES-2)
	var t:=(a-j*STEP)/STEP
	var idx:=2*(iv*D.ANGLES+j)
	var row:=idx+2*D.ANGLES
	# Interpolate coefficients in V first. Return the analytic derivative of
	# the very same cubic used for the moment; no secant or derivative table lookup.
	var p:=lerpf(D.samples[idx],D.samples[row],f)
	var m:=STEP*lerpf(D.samples[idx+1],D.samples[row+1],f)
	var q:=lerpf(D.samples[idx+2],D.samples[row+2],f)
	var n:=STEP*lerpf(D.samples[idx+3],D.samples[row+3],f)
	var b:=3.0*(q-p)-2.0*m-n
	var c:=2.0*(p-q)+m+n
	return Vector2(signf(signed_angle)*(p+t*(m+t*(b+t*c))), (m+t*(2.0*b+3.0*c*t))/STEP)
