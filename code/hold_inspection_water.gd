extends MeshInstance3D
## Inspection only: one vented V hold. Positions are ship-local metres.
## No processing callback: the hatch owner calls refresh only when inspecting.
const Z := [-8.7,-8.,-7.,-6.,-4.,-2.,0.,2.,4.,6.,7.,8.1]
const B := [.25,.49,.73,1.02,1.42,1.72,1.99,2.21,2.10,1.73,1.44,1.04]
const SCALE := 53./52.646
const FLOOR_Y := -1.4
const CHINE := -.70
const TOP := 1.05
const RISE := CHINE-FLOOR_Y
const LIMIT := 76.
const EPS := 0.00000001
var volume_m3 := -1.
var heel_rad := 0.
var head_m := FLOOR_Y
var updates := 0
var _surface: ArrayMesh

func _init() -> void:
	name="HoldFreeSurface"
	visible=false
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode=GeometryInstance3D.GI_MODE_DISABLED

# Area fraction of a triangle below an affine function, multiplied by area;
# derivative dA/dh is used by the safeguarded volume solve. Works on ties.
static func _tri(a:float,b:float,c:float,h:float,area:float)->Vector2:
	var lo:=minf(a,minf(b,c)); var hi:=maxf(a,maxf(b,c))
	if h<=lo: return Vector2.ZERO
	if h>=hi: return Vector2(area,0.)
	var mid:=a+b+c-lo-hi
	if h<mid:
		var k:=area/((mid-lo)*(hi-lo))
		return Vector2(k*(h-lo)*(h-lo),2.*k*(h-lo))
	var k:=area/((hi-mid)*(hi-lo))
	return Vector2(area-k*(hi-h)*(hi-h),2.*k*(hi-h))

static func _section(b:float,h:float,s:float,c:float)->Vector2:
	var lo:=FLOOR_Y*c; var lc:=CHINE*c-b*s; var rc:=CHINE*c+b*s
	var lt:=TOP*c-b*s; var rt:=TOP*c+b*s
	return _tri(lo,rc,lc,h,b*RISE)+_tri(lc,rc,rt,h,b*(TOP-CHINE))+_tri(lc,rt,lt,h,b*(TOP-CHINE))

# Split each linear station span where the plane hits any moving chine/roof
# corner so that even a drop near a longitudinal extremum is integrated.
static func _cuts(b0:float,b1:float,h:float,s:float,c:float)->Array[float]:
	var f:Array[float]=[0.,1.]
	var step:float=(b1-b0)*s
	if absf(step)>1e-13:
		for y:float in [CHINE,TOP]:
			for sign_x:float in [-1.,1.]:
				var t:=((h-y*c)*sign_x-b0*s)/step
				if t>1e-9 and t<1.-1e-9 and not f.has(t): f.append(t)
		f.sort()
	return f

# Midpoint/Gauss discrepancy flags the near-parallel V flank. The derivative
# is a rational function there even though the transverse clip is exact.
static func _quadrature(b:float,db:float,h:float,s:float,c:float,depth:int)->Vector2:
	var mid:=_section(b,h,s,c)
	var d:=db*sqrt(.6)
	var avg:=4./9.*mid+5./18.*(_section(b-d,h,s,c)+_section(b+d,h,s,c))
	if depth<9 and (absf(avg.y-mid.y)>.025*maxf(1e-9,avg.y) or absf(avg.x-mid.x)>.03*maxf(1e-9,avg.x)):
		var half:=db*.5
		return .5*(_quadrature(b-half,half,h,s,c,depth+1)+_quadrature(b+half,half,h,s,c,depth+1))
	return avg

static func _volume(h:float,s:float,c:float)->Vector2:
	if absf(s)<1e-10:
		var y:=clampf(h/c,FLOOR_Y,TOP)
		var d:=clampf((y-FLOOR_Y)/RISE,0.,1.)
		var v:=18.55*d*d+53.*maxf(0.,y-CHINE)
		return Vector2(v if c>0. else 111.3-v,53.*d)
	var value:=Vector2.ZERO
	for j in Z.size()-1:
		var b0:float=B[j]*SCALE; var b1:float=B[j+1]*SCALE
		var cuts:=_cuts(b0,b1,h,s,c)
		for k in cuts.size()-1:
			var mid:float=.5*(cuts[k]+cuts[k+1])
			var half:float=.5*(cuts[k+1]-cuts[k])
			var b:=lerpf(b0,b1,mid)
			value+=_quadrature(b,(b1-b0)*half,h,s,c,0)*2.*half*(Z[j+1]-Z[j])
	return value

static func solve(v:float,heel:float,initial:float=NAN)->float:
	var s:=sin(heel); var c:=cos(heel)
	var upright:=FLOOR_Y+RISE*sqrt(v/18.55) if v<=18.55 else -1.05+v/53.
	if absf(heel)<1e-9: return upright
	var broad:float=2.21*SCALE*absf(s)
	var low:=minf(FLOOR_Y*c,minf(CHINE*c,TOP*c)-broad)
	var high:=maxf(FLOOR_Y*c,maxf(CHINE*c,TOP*c)+broad)
	var h:=initial if is_finite(initial) and initial>low and initial<high else clampf(upright,low,high)
	for i in 44:
		var r:=_volume(h,s,c)
		var error:=float(r.x)-v
		if absf(error)<=maxf(1e-11,v*4e-7): break
		if error>0.: high=h
		else: low=h
		if high-low<2e-10: break
		var candidate:=h-error/r.y if r.y>1e-12 else INF
		h=candidate if candidate>low and candidate<high else .5*(low+high)
	return h

# Clip the in-plane coordinate u by k*u <= d. Point is
# (x,y)=(c*u+s*h,-s*u+c*h), i.e. +heel raises starboard as in navigation.
static func _cut(ab:Vector2,k:float,d:float)->Vector2:
	if k>1e-13: ab.y=minf(ab.y,d/k)
	elif k< -1e-13: ab.x=maxf(ab.x,d/k)
	elif d< -EPS: return Vector2(1.,-1.)
	return ab

static func _line(b:float,h:float,s:float,c:float)->Vector2:
	var ab:=Vector2(-8.,8.)
	ab=_cut(ab,c,b-s*h); ab=_cut(ab,-c,b+s*h)
	ab=_cut(ab,-s,TOP-c*h)
	for sx:float in [-1.,1.]:
		ab=_cut(ab,sx*RISE*c+b*s,b*(c*h-FLOOR_Y)-sx*RISE*s*h)
	return ab

# For a linearly interpolated strip edge, the signed clearance to either V
# wall, b(z)*(y-invert) ± rise*x, is quadratic. Its endpoints and middle
# Bernstein coefficient being nonnegative certifies the entire edge, not
# just the submitted vertices. Flat walls are affine and need no extra cut.
static func _safe_mid(ab:Vector2,bm:float,be:float,ue:float,h:float,s:float,c:float)->Vector2:
	var xe:=c*ue+s*h; var ye:=-s*ue+c*h
	for sx:float in [-1.,1.]:
		ab=_cut(ab,sx*RISE*c+be*s,be*(c*h-FLOOR_Y)+bm*(ye-FLOOR_Y)-sx*RISE*(s*h+xe))
	return ab

static func _point(u:float,z:float,h:float,s:float,c:float)->Vector3:
	return Vector3(c*u+s*h,-s*u+c*h,z)

static func _strip(lo:Vector2,hi:Vector2,z0:float,z1:float,h:float,s:float,c:float,verts:PackedVector3Array)->void:
	var a:=_point(lo.x,z0,h,s,c); var b:=_point(lo.y,z0,h,s,c)
	var d:=_point(hi.x,z1,h,s,c); var e:=_point(hi.y,z1,h,s,c)
	# Godot renders clockwise faces; the normal is set explicitly for lighting.
	if lo.y-lo.x>1e-7: verts.append(a); verts.append(b); verts.append(e)
	if hi.y-hi.x>1e-7: verts.append(a); verts.append(e); verts.append(d)

static func vertices(h:float,heel:float)->PackedVector3Array:
	var s:=sin(heel); var c:=cos(heel); var verts:=PackedVector3Array()
	for j in Z.size()-1:
		var b0:float=B[j]*SCALE; var b1:float=B[j+1]*SCALE
		var cuts:=_cuts(b0,b1,h,s,c)
		for k in cuts.size()-1:
			var t0:=cuts[k]; var t1:=cuts[k+1]
			var za:=lerpf(Z[j],Z[j+1],t0); var zb:=lerpf(Z[j],Z[j+1],t1)
			_patch(lerpf(b0,b1,t0),lerpf(b0,b1,t1),za,zb,h,s,c,verts,0)
	return verts

static func _patch(ba:float,bb:float,za:float,zb:float,h:float,s:float,c:float,verts:PackedVector3Array,depth:int)->void:
	var bm:=.5*(ba+bb)
	var ab:=_line(ba,h,s,c); var cd:=_line(bb,h,s,c); var mid:=_line(bm,h,s,c)
	if mid.x>=mid.y or ab.x>ab.y+2e-6 or cd.x>cd.y+2e-6: return
	if ab.x>ab.y: ab=Vector2.ONE*.5*(ab.x+ab.y)
	if cd.x>cd.y: cd=Vector2.ONE*.5*(cd.x+cd.y)
	var left:=_safe_mid(_safe_mid(mid,bm,ba,ab.x,h,s,c),bm,bb,cd.x,h,s,c)
	var right:=_safe_mid(_safe_mid(mid,bm,ba,ab.y,h,s,c),bm,bb,cd.y,h,s,c)
	var interior:=Vector2(left.x,right.y)
	var chord:=.5*(ab+cd)
	var err:=maxf(absf(chord.x-mid.x),absf(chord.y-mid.y))
	err=maxf(err,maxf(absf(interior.x-mid.x),absf(interior.y-mid.y)))
	var zm:=.5*(za+zb)
	# Refine the rapidly curved wet/dry boundary near a shallow-heeled chine.
	if depth<14 and err>minf(.0015,maxf(.00002,.007*(mid.y-mid.x))):
		_patch(ba,bm,za,zm,h,s,c,verts,depth+1)
		_patch(bm,bb,zm,zb,h,s,c,verts,depth+1)
		return
	if interior.x>interior.y: return
	_strip(ab,interior,za,zm,h,s,c,verts)
	_strip(interior,cd,zm,zb,h,s,c,verts)

func conceal()->void:
	visible=false

func refresh(volume:float,heel:float)->void:
	if not is_finite(volume) or not is_finite(heel) or volume<=0.:
		conceal()
		volume_m3=0.
		if _surface and _surface.get_surface_count()>0: _surface.clear_surfaces()
		return
	var v:=minf(volume,LIMIT)
	heel=wrapf(heel,-PI,PI)
	# Sub-millimetre motion is held at the last built state, not discarded each
	# frame: slow pumping accumulates. Never suppress the first wet frame.
	if volume_m3>0. and absf(v-volume_m3)<minf(.00025,v*.0001) and absf(heel-heel_rad)<.00035:
		visible=_surface!=null and _surface.get_surface_count()>0
		return
	if _surface==null:
		_surface=ArrayMesh.new()
		mesh=_surface
		var m:=ShaderMaterial.new()
		m.resource_name="Inspectable bilge water"
		m.shader=load("res://shaders/hold_inspection_water.gdshader")
		material_override=m
	head_m=solve(v,heel,head_m if volume_m3>0. else NAN)
	var pts:=vertices(head_m,heel)
	_surface.clear_surfaces()
	if pts.size()>0:
		var normals:=PackedVector3Array()
		normals.resize(pts.size()); normals.fill(Vector3(sin(heel),cos(heel),0.))
		var arrays:=[]; arrays.resize(Mesh.ARRAY_MAX)
		var widths:=PackedVector2Array(); widths.resize(pts.size())
		for i in pts.size():
			var z:=pts[i].z; var j:=clampi(Z.bsearch(z)-1,0,Z.size()-2)
			widths[i]=Vector2(SCALE*lerpf(B[j],B[j+1],inverse_lerp(Z[j],Z[j+1],z)),0.)
		arrays[Mesh.ARRAY_TEX_UV]=widths
		arrays[Mesh.ARRAY_VERTEX]=pts; arrays[Mesh.ARRAY_NORMAL]=normals
		_surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	volume_m3=v; heel_rad=heel; updates+=1; visible=pts.size()>0
