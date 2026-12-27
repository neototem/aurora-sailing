extends SceneTree
## Validate every interpolation cell's restoring-derivative bound and compare
## held-out oracle samples in the physically scoped 0–75 degree range.
const L=preload("res://code/hold_liquid_roll.gd")
const D=preload("res://code/hold_liquid_data.gd")
const O=preload("res://tools/qa/hold_liquid_oracle.gd")
const H=preload("res://tools/qa/hold_liquid_hull.gd")
const NAV=preload("res://code/navigation.gd")
const DAMAGE=preload("res://code/ship_damage.gd")
const SCALE:=DAMAGE.DRY_REFERENCE_GM_M*DAMAGE.DISPLACEMENT_M3
var bad:=0; var checks:=0
func ck(good:bool,msg:String)->void:
	checks+=1
	if not good: bad+=1; if bad<10: printerr(msg)
func _initialize()->void:
	var minimum:=INF; var min_at:=[]
	# For fixed V row and heel bin the complete restoring derivative is an
	# exact quadratic in t. For intermediate V it is linear in V. Check
	# endpoints and every internal quadratic extremum, not just a sampled grid.
	for i in D.VOLUMES.size():
		for j in D.ANGLES-1:
			var idx:=2*(i*D.ANGLES+j); var d:=L.STEP
			var p:=D.samples[idx]; var m:=d*D.samples[idx+1]
			var q:=D.samples[idx+2]; var n:=d*D.samples[idx+3]
			var angle:=j*d; var f:=3.*NAV.ROLL_RIGHTING_CUBIC
			var qa:=f*d*d-3.*(2.*(p-q)+m+n)/(d*SCALE)
			var qb:=2.*f*angle*d-2.*(3.*(q-p)-2.*m-n)/(d*SCALE)
			var qc:=1.+f*angle*angle-m/(d*SCALE)
			var at:=clampf(-qb/(2.*qa),0.,1.) if qa>0. else (0. if qb+qa>=0. else 1.)
			var value:=qc+at*(qb+qa*at)
			if value<minimum: minimum=value; min_at=[D.VOLUMES[i],rad_to_deg(angle+d*at)]
			ck(value>.50,"nonpositive/low tangent in cell "+str([i,j,value]))
	print("ALL_ANGLES restoring_slope_min=",minimum," at [m3,deg]=",min_at)
	var geo:=H.sections(32); var em:=0.; var ed:=0.; var wm:=[]; var wd:=[]
	var max_slope_check:=0.; var oracle_count:=0
	for i in D.VOLUMES.size()-1:
		for blend:float in [.25,.5,.75]:
			var vol:=lerpf(D.VOLUMES[i],D.VOLUMES[i+1],blend)
			var cell:=O.prepare(geo,vol)
			for j in range(0,38):
				var off:=.18+fmod(i*.137+j*.273+blend, .64)
				var a:=minf(deg_to_rad(75.),L.STEP*(j+off))
				var actual:=L.sample(vol,a); var ref:=O.sample(cell,a)
				var e:=absf(actual.x-ref.m4); var de:=absf(actual.y-ref.tangent_m4)
				if e>em: em=e; wm=[vol,rad_to_deg(a)]
				if de>ed: ed=de; wd=[vol,rad_to_deg(a)]
				oracle_count+=1
				# Use wide enough step for binary32 Vector2 output. Differentiate
				# the continuous lookup itself, not independent table derivatives.
				var step:=.00025
				var fd:float=(L.sample(vol,a+step).x-L.sample(vol,a-step).x)/(2.*step)
				max_slope_check=maxf(max_slope_check,absf(actual.y-fd))
	print("TABLE_AUDIT oracle_n=",oracle_count," max_moment_error_m4=",em," at=",wm," max_tangent_error_m4=",ed," at=",wd," fd_lookup_error=",max_slope_check)
	ck(em<.05 and ed<1.1,"excess lookup error")
	ck(max_slope_check<.025,"lookup slope disagreement")
	# CPU time only, no GPU, no claim of a physical Mac benchmark. A variable
	# input and consumed sum discourage constant folding. Report raw cost.
	var sum:=0.; var start:=Time.get_ticks_usec()
	for k in 100000:
		var r:=L.sample(.0001+fmod(k*.227,75.999),sin(k*.01)*1.2)
		sum+=r.x+r.y
	var elapsed:=Time.get_ticks_usec()-start
	print("TABLE_CPU 100000 calls_us=",elapsed," mean_us=",elapsed/100000.," sum=",sum)
	print("HOLD_TABLE_VALIDATION checks=",checks," failures=",bad)
	quit(1 if bad else 0)
