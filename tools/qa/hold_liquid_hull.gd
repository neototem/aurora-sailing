extends SceneTree
## Reproducible game-geometry fixture; no runtime code or saves consumed.
const O=preload("res://tools/qa/hold_liquid_oracle.gd")
# 12 authored transverse offsets (meters) inside the measured baked shell.
const Z:=[-8.70,-8.,-7.,-6.,-4.,-2.,0.,2.,4.,6.,7.,8.10]
const B:=[.25,.49,.73,1.02,1.42,1.72,1.99,2.21,2.10,1.73,1.44,1.04]
const SCALE:=53.0/52.646
var checks:=0; var failures:=0
var max_volume_error:=0.; var max_tangent_error:=0.
func ck(ok:bool,label:String) -> void:
	checks+=1
	if not ok: failures+=1; printerr("FAILED: ",label)
func near(a:float,b:float,tol:float,label:String)->void:
	ck(is_finite(a) and absf(a-b)<=tol,label+" got "+str(a)+" expected "+str(b))
static func sections(n:int) -> Array:
	var out:=[]
	for j in range(Z.size()-1):
		var dz:float=(Z[j+1]-Z[j])/n
		for k in n:
			var b:=SCALE*lerpf(float(B[j]),float(B[j+1]),(k+.5)/n)
			var p:=PackedVector2Array([Vector2(0.,-1.40),Vector2(b,-.70),Vector2(b,1.05),Vector2(-b,1.05),Vector2(-b,-.70)])
			out.append({"dz":dz,"poly":p})
	return out

# Independent integral over the *continuously* interpolated hull widths,
# not the solver's discretized polygon slices. For a common head
# integral[(2b)^3/12 dz] along a linear b is proportional to a^3+a²b+ab²+b³.
func exact_upright_i() -> float:
	var i:=0.
	for j in range(Z.size()-1):
		var a:float=B[j]*SCALE; var b:float=B[j+1]*SCALE
		i+=(Z[j+1]-Z[j])*(a+b)*(a*a+b*b)/6.
	return i
func _initialize()->void:
	var exact_i:=exact_upright_i()
	near(exact_i,57.32911,.00002,"continuous upright waterplane inertia")
	var vols:=[.00001,.01,.25,1.,8.,18.55,38.,60.,76.,100.,111.29]
	var degrees:=[0.,.5,5.,15.,30.,45.,60.,75.]
	var prev:={}; var max_differences:=[]
	for n in [1,2,4,8,16,32]:
		var geo:=sections(n); var current:={}; var max_delta:=0.
		var cap:float=O.prepare(geo,0.).capacity
		near(cap,111.30,1.0e-5,"true geometric capacity")
		for v:float in vols:
			var cell:=O.prepare(geo,v)
			var i_expected:=exact_i*pow(minf(v/18.55,1.),1.5)
			var upright:=O.sample(cell,0.)
			if n==32:
				near(upright.waterplane_i_m4,i_expected,0.0004,"analytical V-bilge upright inertia at "+str(v))
			for d:float in degrees:
				var a:=deg_to_rad(d); var r:=O.sample(cell,a)
				var key:=str(v)+"/"+str(d)
				current[key]=r.m4
				if prev.has(key): max_delta=maxf(max_delta,absf(r.m4-prev[key]))
				max_volume_error=maxf(max_volume_error,absf(v-r.volume))
				near(r.volume,v,1.5e-8,"fixed volume on heeled hull")
				ck(r.m4>=-1.0e-8 and r.m4<=minf(v,cap-v)*5.4+1.e-8,"positive heel/geometric bound")
				if n==32:
					var mirrored:=O.sample(cell,-a)
					near(r.m4,-mirrored.m4,2.e-8,"mirror m4")
					near(r.tangent_m4,mirrored.tangent_m4,2.e-8,"mirror tangent")
					if v>=.01 and d>0. and not is_equal_approx(v,18.55):
						var h:=.00002
						var fd:float=(O.sample(cell,a+h).m4-O.sample(cell,a-h).m4)/(2.*h)
						max_tangent_error=maxf(max_tangent_error,absf(r.tangent_m4-fd))
						near(r.tangent_m4,fd,.008,"finite-difference nonlinear tangent")
					if (v==38. or v==76.) and d in [0.,5.,15.,30.,45.,60.]:
						print("AURORA_SLACK volume_m3=",v," heel_deg=",d," transferred_m4=",r.m4," N_m=",r.m4*1025.*9.81," tangent_m4_per_rad=",r.tangent_m4," centroid_xy=",r.x,",",r.y)
			if n==32 and v==76.: ck(O.sample(cell,.4).m4>1.,"76 m3 is not a physically full hold")
		if not prev.is_empty(): max_differences.append(max_delta)
		prev=current
	# Boundary kinks make convergence nonuniform; compare actual errors, not
	# merely the nominal quadrature order. All comparisons include dilute/full.
	print("HULL_CONVERGENCE max_delta_m4 per successive refinement (1,2,4,8,16,32)=",max_differences)
	ck(max_differences[-1]<.001 and max_differences[-1]<max_differences[0]/150.,"midpoint longitudinal refinement")
	print("HOLD_LIQUID_HULL checks=",checks," failures=",failures," I_continuous_m4=",exact_i," max_volume_error_m3=",max_volume_error," max_tangent_error_m4_per_rad=",max_tangent_error)
	quit(1 if failures else 0)
