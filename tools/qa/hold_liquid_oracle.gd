extends RefCounted
## Offline hydrostatic oracle. SI; no Nodes, time integration, project state or RNG.
## A cell is a single connected free surface, represented by weighted longitudinal
## slices. Each slice: {"dz": metres, "poly": PackedVector2Array(x=starboard,y=up)}.
## Give simple, non-overlapping CCW section polygons; slices of a cell share head.
## Subdivided sealed cells must be prepared/filled independently. See the QA note.

# Transform each section to world horizontal u and world vertical v. Store edges
# as doubles: ordinary Godot Vector2/PackedVector2Array positions are float32.
static func _orient(slices:Array, angle:float) -> Dictionary:
	var s:=sin(angle); var c:=cos(angle)
	var edges:=PackedFloat64Array()
	var lo:=INF; var hi:=-INF; var capacity:=0.0
	for slice in slices:
		var dz:float=slice.dz
		var poly:PackedVector2Array=slice.poly
		if not is_finite(dz) or dz<=0.0 or poly.size()<3: return {}
		var area2:=0.0
		var p:=poly[-1]
		for q in poly:
			if not q.is_finite(): return {}
			area2+=float(p.x)*q.y-float(q.x)*p.y
			var u:=c*p.x-s*p.y; var v:=s*p.x+c*p.y
			var u1:=c*q.x-s*q.y; var v1:=s*q.x+c*q.y
			edges.append(u); edges.append(v); edges.append(u1); edges.append(v1); edges.append(dz)
			lo=minf(lo,v); hi=maxf(hi,v)
			p=q
		if area2<=0.0: return {}
		capacity+=0.5*area2*dz
	if not is_finite(capacity) or capacity<=0.0: return {}
	return {"e":edges,"lo":lo,"hi":hi,"capacity":capacity}

# Exact line integrals over each submerged section boundary (relative height
# w=v-h). The free-surface closure has w=0 and so adds nothing to the first
# three integrals. The last three are lengths and moments of the waterline(s).
# This works for concave sections too: separate intervals add with proper signs.
static func _integrals(edges:PackedFloat64Array, h:float, moments:bool) -> PackedFloat64Array:
	var vol:=0.0; var mu:=0.0; var mv:=0.0
	var a:=0.0; var aq:=0.0; var aqq:=0.0
	for i in range(0,edges.size(),5):
		var w0:=edges[i+1]-h; var w1:=edges[i+3]-h
		if w0>=0.0 and w1>=0.0: continue
		var u0:=edges[i]; var u1:=edges[i+2]
		if w0>0.0:
			u0+=w0/(w0-w1)*(u1-u0); w0=0.0
		elif w1>0.0:
			u1+=w1/(w1-w0)*(u0-u1); w1=0.0
		var du:=(u1-u0)*edges[i+4]
		vol-=du*(w0+w1)*0.5
		a+=du
		if moments:
			mu-=du*((2.0*u0+u1)*w0+(u0+2.0*u1)*w1)/6.0
			mv-=du*(w0*w0+w0*w1+w1*w1)/6.0
			aq+=du*(u0+u1)*0.5
			aqq+=du*(u0*u0+u0*u1+u1*u1)/3.0
	return PackedFloat64Array([vol,mu,mv+h*vol,a,aq,aqq])

static func _fill(frame:Dictionary, volume:float) -> PackedFloat64Array:
	var low:float=frame.lo; var high:float=frame.hi
	# Exact dry/full are handled by caller. Safeguarded Newton with the true
	# waterplane area dV/dh. Bisection remains valid across geometric kinks.
	var h:=lerpf(low,high,volume/float(frame.capacity))
	for _i in 55:
		var r:=_integrals(frame.e,h,false)
		var error:=r[0]-volume
		if absf(error)<=maxf(1.e-13, minf(volume,float(frame.capacity)-volume)*2.e-12):
			break
		if error<0.0: low=h
		else: high=h
		var candidate:=h-error/r[3] if r[3]>1.e-12 else INF
		if candidate<=low or candidate>=high: candidate=0.5*(low+high)
		h=candidate
	var r:=_integrals(frame.e,h,true)
	r.append(h)
	return r

# Build the upright reference once for this prescribed amount of water.
# Invalid (not clamped) quantities signal a caller or cell geometry error.
static func prepare(slices:Array, volume:float) -> Dictionary:
	var frame:=_orient(slices,0.0)
	if frame.is_empty() or not is_finite(volume) or volume<0.0 or volume>float(frame.capacity): return {}
	var x:=0.0; var y:=0.0
	if volume>0.0:
		var r:=_integrals(frame.e,frame.hi,true) if volume==float(frame.capacity) else _fill(frame,volume)
		x=r[1]/r[0]; y=r[2]/r[0]
	return {"sections":slices,"volume":volume,"capacity":frame.capacity,"x0":x,"y0":y}

# Rotates exactly as Basis(Vector3.BACK,+heel) in navigation.pose(): +raise
# starboard. m4 * rho * g gives the signed moment ABOUT +Z relative to the
# same water frozen at its upright centroid. It is not total weight or a GZ.
static func sample(cell:Dictionary, heel:float) -> Dictionary:
	if cell.is_empty() or not is_finite(heel): return {}
	var v:float=cell.volume
	var c:=cos(heel); var s:=sin(heel)
	var u0:=c*float(cell.x0)-s*float(cell.y0)
	var v0:=s*float(cell.x0)+c*float(cell.y0)
	if v==0.0 or v==float(cell.capacity):
		return {"m4":0.0,"tangent_m4":0.0,"waterplane_i_m4":0.0,"volume":v,
				"x":cell.x0,"y":cell.y0,"frozen_weight_m4":-v*u0}
	var frame:=_orient(cell.sections,heel)
	if frame.is_empty(): return {}
	var r:=_fill(frame,v)
	var u:=r[1]/r[0]; var vertical:=r[2]/r[0]
	var it:=maxf(0.0,r[5]-r[4]*r[4]/r[3]) if r[3]>1.e-12 else 0.0
	# At fixed volume, dh/dtheta is the waterplane centroid in u. Fluid
	# redistribution contributes -I_fs to d(integral u dV)/dtheta;
	# the rotation of coordinates contributes -integral v dV.
	return {"m4":0.0 if heel==0.0 else v*(u0-u),
			"tangent_m4":it+v*(vertical-v0),"waterplane_i_m4":it,"volume":r[0],
			"x":c*u+s*vertical,"y":-s*u+c*vertical,"frozen_weight_m4":-v*u0}
