extends SceneTree
## Sample the actual untransformed baked hull at vertical/longitudinal
## sections. Each upright starboard half-section is assumed solid back to
## the centreline. This is a design-waterline envelope, not a lines plan.
const HULL = preload("res://art/ship.res")
const NAV = preload("res://code/navigation.gd")
const Z0 := -13.0
const Z1 := 12.0
const DRAFT_BOX := 3.2

func measure(rows:int,cols:int) -> Vector3:
	var dz:float=(Z1-Z0)/cols
	var dy:float=DRAFT_BOX/rows
	# Last row lies exactly on the waterline. Other rows integrate midpoints.
	var half_beams:=PackedFloat32Array()
	half_beams.resize((rows+1)*cols)
	for s in HULL.get_surface_count():
		var arrays:Array=HULL.surface_get_arrays(s)
		var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var ids:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		for q in range(0,ids.size() if not ids.is_empty() else verts.size(),3):
			var a:=verts[ids[q] if not ids.is_empty() else q]
			var b:=verts[ids[q+1] if not ids.is_empty() else q+1]
			var c:=verts[ids[q+2] if not ids.is_empty() else q+2]
			var lo_y:=minf(a.y,minf(b.y,c.y))
			if lo_y>0.0 or maxf(a.x,maxf(b.x,c.x))<=0.0: continue
			var u:=b-a; var v:=c-a
			var determinant:=u.y*v.z-u.z*v.y
			if absf(determinant)<.000000001: continue
			var r0:=clampi(floori((lo_y+DRAFT_BOX)/dy-.5),0,rows)
			var r1:=clampi(ceili((maxf(a.y,maxf(b.y,c.y))+DRAFT_BOX)/dy-.5),0,rows)
			var k0:=clampi(floori((minf(a.z,minf(b.z,c.z))-Z0)/dz-.5),0,cols-1)
			var k1:=clampi(ceili((maxf(a.z,maxf(b.z,c.z))-Z0)/dz-.5),0,cols-1)
			for r in range(r0,r1+1):
				var y:=0.0 if r==rows else -DRAFT_BOX+(r+.5)*dy
				for k in range(k0,k1+1):
					var z:=Z0+(k+.5)*dz
					var p:=((y-a.y)*v.z-(z-a.z)*v.y)/determinant
					var t:=(u.y*(z-a.z)-u.z*(y-a.y))/determinant
					if minf(p,t)>=-.000001 and p+t<=1.000001:
						var i:=r*cols+k
						half_beams[i]=maxf(half_beams[i],a.x+p*u.x+t*v.x)
	var volume:=0.0; var area:=0.0; var beam:=0.0
	for r in rows+1:
		for k in cols:
			var width:=2.0*half_beams[r*cols+k]
			if r==rows:
				area+=width*dz
				beam=maxf(beam,width)
			else: volume+=width*dy*dz
	return Vector3(volume,area,beam)

func _initialize() -> void:
	var coarse:=measure(48,200)
	var fine:=measure(96,400)
	var dry_limit:=sqrt(9.81*fine.y/fine.x)
	# Runtime oscillator frees a 10 cm displacement on flat water from rest.
	var n=NAV.new()
	var flat:=func(_x,_z): return 0.0
	n.buoyancy(0.0,flat)
	n.attitude.x=.1
	var dt:=.0005
	n.buoyancy(dt,flat)
	var initial:float=-n.motion.x/(dt*.1)
	print("HULL design-waterline coarse(V m³/A m²/B m)=",coarse," fine=",fine," dry_omega=",dry_limit," initial_heave_k_per_s2=",initial)
	var stable:=absf(coarse.x-fine.x)<.02*fine.x and absf(coarse.y-fine.y)<.02*fine.y
	# This allows a range of positive effective added mass, not a claim that
	# the game's assumed added mass was measured; also catches instant springs.
	var sane:=initial<dry_limit**2*1.05 and initial>dry_limit**2*.62
	print("HULL_HYDROSTATICS converged=",stable," stiffness_in_geometry_band=",sane)
	quit(0 if stable and sane else 1)
