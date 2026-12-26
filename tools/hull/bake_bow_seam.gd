extends SceneTree
## Offline bake against the exact finished shell, not an approximate loft.
## Run in the project with Godot --headless --script res://tools/hull/bake_bow_seam.gd
const SHIP:=preload("res://art/ship.res")
const OUT:="res://art/embodiment_bow_shell.res"
const CENTER:=-8.63
const HALF:=1.05
const BAND:=.22
const THICK:=.042
const AREA:=.125
const K:=[-1.,-.86,-.68,-.46,-.26,-.08,.11,.29,.51,.69,.86,1.]
const WIDTH:=[0.,.26,.66,.81,.92,.88,1.,.87,.75,.52,.19,0.]
const KNOT:=[.012,.010,-.001,.004,-.006,-.013,-.005,.014,.008,.018,.006,.012]
var scale_w:=0.
var pts:=[[],[]]
var nrm:=[[],[]]
var uv:=[[],[]]
var colors:=[[],[]]
var dp:=[[],[]]
var dn:=[[],[]]
var cut_segments:=0

func shape(z:float,values:Array)->float:
	var t:=clampf((z-CENTER)/HALF,-1.,1.)
	for i in range(1,K.size()):
		if t<=float(K[i])+.00000001:
			return lerpf(values[i-1],values[i],clampf(inverse_lerp(K[i-1],K[i],t),0.,1.))
	return values.back()

func center_y(z:float)->float:
	return -.70+.035*(z-CENTER)+shape(z,KNOT)

func delta(p:Vector3,side:int)->Vector3:
	if side==0:return Vector3.ZERO
	var w:=shape(p.z,WIDTH)*scale_w*clampf(1.-absf(p.y-center_y(p.z))/BAND,0.,1.)
	# Lower plank springs inboard; opposing plank stays closer to its frames.
	return Vector3(.52,-.68,0.)*w if side<0 else Vector3(-.09,.32,0.)*w

func vertex(p:Vector3,n:Vector3,u:Vector2,c:Color)->Array:
	return [p,n,u,c]

func mixv(a:Array,b:Array,k:float)->Array:
	return [a[0].lerp(b[0],k),a[1].lerp(b[1],k).normalized(),a[2].lerp(b[2],k),a[3].lerp(b[3],k)]

func dist(v:Array,h:float,zplane:bool)->float:
	return v[0].z-h if zplane else v[0].y-center_y(v[0].z)-h

func clip(poly:Array,h:float,zplane:bool,lower:bool)->Array:
	var out:=[]
	if poly.is_empty():return out
	var a:Array=poly.back()
	var da:=dist(a,h,zplane)
	for b:Array in poly:
		var db:=dist(b,h,zplane)
		if (da<0. and db>0.) or (da>0. and db<0.): out.append(mixv(a,b,da/(da-db)))
		if (db<=0. if lower else db>=0.):out.append(b)
		a=b;da=db
	return out

func tri(i:int,a:Array,b:Array,c:Array,side:int)->void:
	var v:=[a,b,c]
	var p:Vector3=a[0];var q:Vector3=b[0];var r:Vector3=c[0]
	var normal:Vector3=(q-p).cross(r-p)
	if normal.length_squared()<1e-17:return
	var v0:=delta(p,side);var v1:=delta(q,side);var v2:=delta(r,side)
	var ns:Vector3=(q+v1-p-v0).cross(r+v2-p-v0).normalized()
	for j in 3:
		var old:Vector3=v[j][1]
		pts[i].append(v[j][0]);uv[i].append(v[j][2]);colors[i].append(v[j][3]);nrm[i].append(old)
		dp[i].append(v[j][0]+[v0,v1,v2][j])
		dn[i].append(ns*signf(normal.dot(old)) if (v0.length_squared()+v1.length_squared()+v2.length_squared())>1e-15 else old)

func fan(poly:Array,side:int)->void:
	for j in range(1,poly.size()-1):tri(0,poly[0],poly[j],poly[j+1],side)

func reveal(poly:Array)->void:
	var seg:=[]
	for j in poly.size():
		var a:Array=poly[j];var b:Array=poly[(j+1)%poly.size()]
		var d:=dist(a,0.,false);var e:=dist(b,0.,false)
		if absf(d)<1e-8:seg.append(a[0])
		elif d*e<0.:seg.append(a[0].lerp(b[0],d/(d-e)))
	if seg.size()<2 or seg[0].distance_to(seg[1])<.00001:return
	var p:Vector3=seg[0];var q:Vector3=seg[1]
	if q.z<p.z:var tmp:=p;p=q;q=tmp
	cut_segments+=1
	for side:int in [-1,1]:
		var norm:Vector3=Vector3.RIGHT.cross(q-p).normalized()*side
		var v:=[]
		for k in 4:
			var inner:=k==2 or k==3
			var pt:=q if k==1 or k==2 else p
			if inner:pt.x+=THICK
			var color:=Color(.43,.255,.13) if inner else Color(.68,.44,.24)
			v.append(vertex(pt,norm,Vector2(pt.z*2.,float(inner)),color))
		tri(1,v[0],v[1],v[2],side);tri(1,v[0],v[2],v[3],side)

func score(poly:Array)->void:
	if poly.size()<3:return
	reveal(poly)
	var rest:=poly
	for i in 3:
		var threshold:float=[-BAND,0.,BAND][i]
		fan(clip(rest,threshold,false,true),[0,-1,1][i])
		rest=clip(rest,threshold,false,false)
	fan(rest,0)

func process_face(poly:Array)->void:
	var a:Vector3=poly[0][0];var b:Vector3=poly[1][0];var c:Vector3=poly[2][0]
	if maxf(a.x,maxf(b.x,c.x))>=0. or maxf(a.z,maxf(b.z,c.z))<CENTER-HALF or minf(a.z,minf(b.z,c.z))>CENTER+HALF or minf(a.y,minf(b.y,c.y))>-.38 or maxf(a.y,maxf(b.y,c.y))< -1.02:
		fan(poly,0);return
	var rest:=poly
	for i in K.size():
		var z:float=CENTER+HALF*float(K[i])
		var portion:=clip(rest,z,true,true)
		if i==0:fan(portion,0)
		else:score(portion)
		rest=clip(rest,z,true,false)
	fan(rest,0)

func _init()->void:
	var integral:=0.
	for i in range(1,K.size()):integral+=HALF*(K[i]-K[i-1])*(WIDTH[i]+WIDTH[i-1])*.5
	scale_w=AREA/integral
	var surf:=SHIP.surface_find_by_name("6")
	var src:=SHIP.surface_get_arrays(surf)
	var ix:PackedInt32Array=src[Mesh.ARRAY_INDEX]
	for j in range(0,ix.size(),3):
		var v:=[]
		for k in 3:
			var i:=ix[j+k]
			v.append(vertex(src[Mesh.ARRAY_VERTEX][i],src[Mesh.ARRAY_NORMAL][i],src[Mesh.ARRAY_TEX_UV][i],src[Mesh.ARRAY_COLOR][i]))
		process_face(v)
	var mesh:=ArrayMesh.new()
	# Absolute targets preserve real unit normals through Godot normal packing.
	# A zero normal delta in a relative target decodes as a full unit vector.
	mesh.blend_shape_mode=Mesh.BLEND_SHAPE_MODE_NORMALIZED
	mesh.add_blend_shape("Sprung seam")
	for i in 2:
		var arr:=[];arr.resize(Mesh.ARRAY_MAX)
		var blend:=[];blend.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX]=PackedVector3Array(pts[i]);arr[Mesh.ARRAY_NORMAL]=PackedVector3Array(nrm[i]);arr[Mesh.ARRAY_TEX_UV]=PackedVector2Array(uv[i]);arr[Mesh.ARRAY_COLOR]=PackedColorArray(colors[i])
		blend[Mesh.ARRAY_VERTEX]=PackedVector3Array(dp[i]);blend[Mesh.ARRAY_NORMAL]=PackedVector3Array(dn[i])
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr,[blend])
		mesh.surface_set_name(i,["6","0"][i])
	var err:=ResourceSaver.save(mesh,OUT,ResourceSaver.FLAG_COMPRESS)
	print("BOW BAKE reference triangles=",ix.size()/3," lower/reveal triangles=",pts[0].size()/3,"/",pts[1].size()/3," split segments=",cut_segments," max mouth_m=",scale_w," result=",err)
	quit(0 if err==OK and cut_segments>=K.size()-1 else 1)

