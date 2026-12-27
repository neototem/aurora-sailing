extends SceneTree
## Independent analytic and limit tests of the roll-only hold water oracle.
const O = preload("res://tools/qa/hold_liquid_oracle.gd")
var count:=0
var failures:=0
var largest_volume_error:=0.0
var largest_tangent_error:=0.0

func ck(ok: bool, what:String) -> void:
	count+=1
	if not ok:
		failures+=1
		printerr("FAILED: ",what)
func close(value:float,want:float,tol:float,label:String) -> void:
	ck(is_finite(value) and absf(value-want)<=tol,"%s: got %.12f expected %.12f" % [label,value,want])
func box(l:float,x0:float,x1:float,y0:float,y1:float) -> Array:
	return [{"dz":l,"poly":PackedVector2Array([Vector2(x0,y0),Vector2(x1,y0),Vector2(x1,y1),Vector2(x0,y1)])}]
func test_box() -> void:
	# Exact centered 10 x 4 x 2 m tank, half full. Positive heel raises +x.
	var l:=10.; var b:=4.; var h:=2.; var v:=l*b*h/2.
	var shape:=box(l,-2.,2.,-1.,1.); var cell:=O.prepare(shape,v)
	close(cell.x0,0.,1.e-12,"upright transverse centroid")
	close(cell.y0,-.5,1.e-12,"upright vertical centroid")
	# Exact finite-angle centroid: free surface intersects side walls or caps.
	for deg in [0.,.1,5.,15.,26.565051177,30.,45.,65.,80.,89.999]:
		for sign_ in [-1.,1.]:
			var angle:=deg_to_rad(float(deg)*float(sign_)); var t:=tan(angle)
			var x:float; var y:float
			if absf(t)<=h/b:
				x=-b*b*t/(6.*h); y=-h/4.+b*b*t*t/(12.*h)
			else:
				x=signf(t)*(-b/4.+h*h/(12.*b*t*t)); y=-h*h/(6.*b*absf(t))
			var r:=O.sample(cell,angle)
			close(r.x,x,1.e-8,"finite centroid x "+str(angle))
			close(r.y,y,1.e-8,"finite centroid y")
			close(r.m4,-v*(cos(angle)*x-sin(angle)*(y+.5)),1.e-7,"finite signed heeling moment")
			close(r.volume,v,5.e-9,"finite conserved volume")
	# I = L B^3/12; dividing into n independent equal bays gives 1/n^2.
	var i0:=l*b*b*b/12.
	for n in [1,2,3,4,8]:
		var tangent:=0.; var delta:=0.
		for j in n:
			var rect:=box(l,-b/2.+j*b/n,-b/2.+(j+1)*b/n,-1.,1.)
			var c:=O.prepare(rect,v/n)
			tangent+=float(O.sample(c,0.).tangent_m4)
			delta+=float(O.sample(c,.0002).m4)
		close(tangent,i0/(n*n),2.e-6,"isolated bays small-angle tangent")
		close(delta/.0002,i0/(n*n),2.e-6,"independent small-angle slope")
	# Mesh tessellation is not physical subdivision: two open horizontal strips
	# at common head must give the same 40 m3 result as an undivided cell.
	var tiled:=box(l,-2.,0.,-1.,1.)+box(l,0.,2.,-1.,1.)
	var joined:=O.prepare(tiled,v)
	for a in [-1.2,-.3,0.,.2,.9]:
		close(O.sample(joined,a).m4,O.sample(cell,a).m4,2.e-8,"common head invariant")
	# Off-centre, unequal isolated loads already carry a frozen static list;
	# the solver's *increment* is zero at upright, does not erase that list.
	var port:=O.prepare(box(l,-2.,0.,-1.,1.),36.)
	var stbd:=O.prepare(box(l,0.,2.,-1.,1.),4.)
	var mirrored_p:=O.prepare(box(l,-2.,0.,-1.,1.),4.)
	var mirrored_s:=O.prepare(box(l,0.,2.,-1.,1.),36.)
	var a0:=O.sample(port,0.); var b0:=O.sample(stbd,0.)
	close(a0.frozen_weight_m4+b0.frozen_weight_m4,32.,1.e-8,"static asymmetric load")
	close(a0.m4+b0.m4,0.,0.,"no spurious upright liquid-shift")
	for a in [.04,.37,.94]:
		close(O.sample(port,a).m4+O.sample(stbd,a).m4,
			-O.sample(mirrored_p,-a).m4-O.sample(mirrored_s,-a).m4,1.e-7,"mirror unequal cells")

func test_limits() -> void:
	var slices:=box(4.,-2.,2.,-1.,1.); var cap:=32.
	for v in [0.,cap,1.e-7,cap-1.e-7,0.001,2.,15.,27.,31.99]:
		var cell:=O.prepare(slices,v)
		for a in [-1.2,-.71,-.1,0.,.15,.6,1.1]:
			var r:=O.sample(cell,a)
			largest_volume_error=maxf(largest_volume_error,absf(r.volume-v))
			close(r.volume,v,5.e-10,"swept volume")
			if v==0. or v==cap:
				close(r.m4,0.,0.,"dry/pressed-up exact zero")
				close(r.tangent_m4,0.,0.,"dry/pressed-up exact tangent zero")
			else:
				var diameter:=sqrt(20.)
				# Near full, only the complementary missing volume can shift.
				ck(absf(r.m4)<=minf(v,cap-v)*diameter+1.e-8,"geometric upper bound")
				ck(r.x>=-2.000001 and r.x<=2.000001 and r.y>=-1.000001 and r.y<=1.000001,"inside hull")
				var step:=.00001
				var fd:float=(float(O.sample(cell,a+step).m4)-float(O.sample(cell,a-step).m4))/(2.*step)
				# Near endpoint at zero heel even 1e-5 rad moves the water
				# into a corner; that finite difference is not the local slope.
				if minf(v,cap-v)>0.01:
					largest_tangent_error=maxf(largest_tangent_error,absf(fd-r.tangent_m4))
					close(r.tangent_m4,fd,4.e-5,"analytic tangent vs centered difference")
	ck(O.prepare(slices,-1.).is_empty() and O.prepare(slices,cap+1.).is_empty(),"reject invalid quantities")
	ck(O.prepare([],1.).is_empty(),"reject missing geometry")
	ck(O.prepare([{"dz":1.,"poly":PackedVector2Array([Vector2(0,0),Vector2(0,1),Vector2(1,0)])}],.1).is_empty(),"reject reversed interior")
	# Same continuous prescribed fill and heel at common instants: stateless
	# sampling should have no cursor drift. No integrator or slosh claim.
	var common:={}
	for rate in [30,60,120]:
		for j in range(rate*2+1):
			var time:=float(j)/float(rate); var v:=16.+10.*sin(2.4*time); var a:=.8*cos(2.*time)
			var r:=O.sample(O.prepare(slices,v),a)
			close(r.volume,v,3.e-9,"clock-sampled prescribed volume")
			if j%(rate/30)!=0: continue
			var key:int=j/(rate/30)
			if rate==30: common[key]=[r.m4,r.volume]
			else:
				close(r.m4,common[key][0],0.,"same instant same torque 30/60/120 Hz")
				close(r.volume,common[key][1],0.,"same instant same amount 30/60/120 Hz")

func _initialize() -> void:
	test_box()
	test_limits()
	print("HOLD_LIQUID_ANALYTIC checks=",count," failures=",failures," max_abs_volume_m3=",largest_volume_error," max_abs_tangent_m4_per_rad=",largest_tangent_error)
	quit(1 if failures else 0)
