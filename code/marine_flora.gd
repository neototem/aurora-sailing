extends Node3D
## Sparse free-floating Sargassum: no benthic plants in the pelagic scene.
## World-space encounters, batched by mesh, moving independently of the boat.
## Hook: add as a child once, then step(nav,water,camera,quality) after update_view.
const SURFACE = preload("res://shaders/ultimate_flora.gdshader")
const CELL := 54.0
const FORMS := 4
const BATCH_CAP := 80
const LIMIT := [38., 57., 80.]
const RINGS := [1,2,2]
const NEAR := [6.,10.,14.]
const GRID := [196,286,420]
var material := ShaderMaterial.new()
var batches: Array[MultiMesh] = []
var draws: Array[MultiMeshInstance3D] = []
var density_cells := {}
var visits: Array = []
# Origin and current each use an integer cell + a small fractional offset.
# A million-metre voyage never casts a million-metre plant position to float.
var domain_cell := Vector2i.ZERO
var domain_tail := Vector2.ZERO
var current_cell := Vector2i.ZERO
var drift := Vector2.ZERO
var six_trains := false
var last_t := -1.
var prior_cell := Vector2i(2147483647,2147483647)
var prior_lod := -1
var inverse_grids: Dictionary = {}
var last_inventory := -1.
var last_eye := Vector2(1e9,1e9)
var count_drawn := 0
var detailed_drawn := 0
var tri_drawn := 0
var triangles: Array[int]=[]
var bound_water: Node

func _ready() -> void:
	name="PelagicWrack"
	material.shader=SURFACE
	for lod in 2:
		for form in FORMS:
			var geo:=Morphology.new()
			var mesh:=geo.make(form,lod)
			var mm:=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.use_custom_data=true
			mm.mesh=mesh
			mm.instance_count=BATCH_CAP
			mm.visible_instance_count=0
			var m:=MultiMeshInstance3D.new()
			m.name="Rafts%d_%d"%[lod,form]
			m.multimesh=mm
			m.material_override=material
			m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.layers=2 # Public view, not the ship-only reflection subviewport.
			add_child(m)
			batches.append(mm)
			draws.append(m)
			triangles.append(geo.idx.size()/3)

func grid_edge(i:float,n:float) -> float:
	var u:=i/n
	return 35.*u+135.*u*u*u+314.*pow(u,7.)+2180.*pow(u,17.)

func grid_image(q:int) -> Image:
	var half:=float(GRID[q])*.5
	var r:=Image.create_empty(1025,1,false,Image.FORMAT_RF)
	var i:=0
	for k in 1025:
		var x:=k*.25
		while grid_edge(i+1,half)<=x:i+=1
		var f:=inverse_lerp(grid_edge(i,half),grid_edge(i+1,half),x)
		r.set_pixel(k,0,Color(i+f,0.,0.))
	return r

func grid_lut(q:int) -> Texture2D:
	if inverse_grids.has(q):return inverse_grids[q]
	var tex:=ImageTexture.create_from_image(grid_image(q))
	inverse_grids[q]=tex
	return tex

# A sparse, repeatable windrow in some cells. The starting passage is hand
# composed once in world space: it does not follow the skipper around.
func populate(cell:Vector2i) -> Array:
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash(Vector3i(cell.x,cell.y,46113))
	var start:=cell==Vector2i(0,-1)
	if not start and rng.randf()>.37:return []
	var center:=Vector2(rng.randf_range(12.,42.),rng.randf_range(12.,42.))
	if start:center=Vector2(14.4,CELL-8.5)
	var axis:=Vector2(-.26,-.97).rotated(rng.randf_range(-.70,.70))
	var perp:=axis.orthogonal()
	var sites: Array = []
	for island in (3 if start else rng.randi_range(1,4)):
		var point:=center+axis*(island-1)*rng.randf_range(2.2,4.4)+perp*rng.randf_range(-.7,.7)
		for j in rng.randi_range(3,8):
			var g:=Vector2(rng.randfn(0.,.83),rng.randfn(0.,.29))
			var p:=point+axis*g.x+perp*g.y
			var size:=rng.randf_range(.49,1.25)*(.64 if j%4==3 else 1.)
			# Center, yaw, size, morphology seed; custom data RGB (phase, age, reserved).
			sites.append([p,rng.randf()*TAU,size,rng.randi()%FORMS,Color(rng.randf(),rng.randf(),0.,1.),cell])
	return sites

func translate_domain(shift:Vector2) -> void:
	# Main subtracts shift from every local position. The absolute seeded cell
	# remains untouched; only its small render-relative transform changes.
	domain_tail+=shift
	var cells:=Vector2i((domain_tail/CELL).floor())
	domain_cell+=cells
	domain_tail-=Vector2(cells)*CELL
	last_inventory=-1.

func site_position(site:Array) -> Vector2:
	var key:Vector2i=site[5]
	return Vector2(key-domain_cell+current_cell)*CELL+Vector2(site[0])-domain_tail+drift

func load_cells(cell:Vector2i,q:int) -> void:
	var next:={}
	visits.clear()
	var r:int=RINGS[q]
	for z in range(-r,r+1):
		for x in range(-r,r+1):
			var key:=cell+Vector2i(x,z)
			if density_cells.has(key):next[key]=density_cells[key]
			else:next[key]=populate(key)
			visits.append_array(next[key])
	density_cells=next

func step(nav,water,camera:Camera3D,quality:int) -> void:
	var q:=clampi(quality,0,2)
	var time:=float(nav.time)
	if last_t>=0. and time>last_t:
		var wind:Vector3=nav.air_velocity()
		# Background surface current plus ~1.2% windage; no speed/heading teleport.
		drift+=(Vector2(.063,.024)+.012*Vector2(wind.x,wind.z))*(time-last_t)
		var crossed:=Vector2i((drift/CELL).floor())
		if crossed!=Vector2i.ZERO:
			current_cell+=crossed
			drift-=Vector2(crossed)*CELL
			last_inventory=-1.
	elif last_t>=0. and time<last_t:
		drift=Vector2.ZERO
		current_cell=Vector2i.ZERO
		last_inventory=-1.
	last_t=time
	if bound_water!=water:
		six_trains=water.has_method("roll_height")
		material.set_shader_parameter("six_trains",six_trains)
		if not six_trains:material.set_shader_parameter("cross_k",water.mat.get_shader_parameter("cross_k"))
		for key in ["swells","chop","ripples"]:
			material.set_shader_parameter(key,water.mat.get_shader_parameter(key))
		bound_water=water
	if six_trains:
		material.set_shader_parameter("long_waves",water.long_waves)
		material.set_shader_parameter("shift_a",water.offsets[0])
		material.set_shader_parameter("shift_b",water.offsets[1])
		material.set_shader_parameter("shift_c",water.offsets[2])
		var wake_on:bool=water.mat.get_shader_parameter("wake_on")==true
		material.set_shader_parameter("wake_on",wake_on)
		if wake_on:
			material.set_shader_parameter("wake_field",water.mat.get_shader_parameter("wake_field"))
			material.set_shader_parameter("wake_anchor",water.mat.get_shader_parameter("wake_anchor"))
	else:
		material.set_shader_parameter("cross_state",water.mat.get_shader_parameter("cross_state"))
	for key in ["phase","intensity"]:
		material.set_shader_parameter(key,water.mat.get_shader_parameter(key))
	material.set_shader_parameter("drift",drift)
	material.set_shader_parameter("origin",nav.pos)
	material.set_shader_parameter("heading",nav.fwd)
	material.set_shader_parameter("speed",nav.speed)
	material.set_shader_parameter("clock",time)
	material.set_shader_parameter("storm",nav.storm)
	var eye:=Vector2(camera.global_position.x,camera.global_position.z)
	var cell:=domain_cell-current_cell+Vector2i(((eye+domain_tail-drift)/CELL).floor())
	var changed:=q!=prior_lod
	if q!=prior_lod:
		material.set_shader_parameter("half_grid",GRID[q]*.5)
		material.set_shader_parameter("lattice",grid_lut(q))
	if cell!=prior_cell or changed:
		load_cells(cell,q)
		prior_cell=cell
		changed=true
	prior_lod=q
	# Only spatial membership and distance LOD are throttled; the ocean/boat
	# displacement and advection above update every draw from the simulation clock.
	if not changed and last_inventory>=0. and time-last_inventory<.20 and eye.distance_squared_to(last_eye)<2.25:return
	last_inventory=time
	last_eye=eye
	var counts:=PackedInt32Array()
	counts.resize(batches.size())
	count_drawn=0
	detailed_drawn=0
	tri_drawn=0
	var limit:float=LIMIT[q]
	for site in visits:
		var p:=site_position(site)-drift
		var dist:=eye.distance_to(p+drift)
		# Outside the ocean's near displacement grid is never populated (even
		# for third-party detached/free-camera rigs).
		if dist>=limit or (p+drift).distance_squared_to(nav.pos)>242.*242.:continue
		var lod:=int(dist>float(NEAR[q])*float(site[2]))
		if lod==0 and counts[int(site[3])]>=12:lod=1
		var key:=int(site[3])+lod*FORMS
		var index:=counts[key]
		if index>=BATCH_CAP:continue
		var scale_:float=site[2]*(1.-smoothstep(limit-8.,limit,dist))
		if scale_<.04:continue
		var tx:=Transform3D(Basis(Vector3.UP,site[1]).scaled(Vector3.ONE*scale_),Vector3(p.x,0.,p.y))
		batches[key].set_instance_transform(index,tx)
		batches[key].set_instance_custom_data(index,site[4])
		counts[key]+=1
		count_drawn+=1
		if lod==0:detailed_drawn+=1
		tri_drawn+=triangles[key]
	# Shader offsets do not contribute to engine bounds. Dynamic bounds are
	# centered on the real camera/current region, not on a fixed world origin.
	for i in batches.size():
		batches[i].visible_instance_count=counts[i]
		batches[i].custom_aabb=AABB(Vector3(eye.x-limit-10.,-12.,eye.y-limit-10.),Vector3(2.*limit+20.,25.,2.*limit+20.))

func _exit_tree() -> void:
	# The compute wake owns its render-device texture; release our sampler
	# reference before that owner shuts the device down.
	material.set_shader_parameter("wake_field",null)

class Morphology:
	var pts:=PackedVector3Array()
	var nrm:=PackedVector3Array()
	var uvs:=PackedVector2Array()
	var col:=PackedColorArray()
	var idx:=PackedInt32Array()
	var rng:=RandomNumberGenerator.new()
	var coarse:=false
	func vertex(p:Vector3,n:Vector3,u:Vector2,c:Color)->int:
		var id:=pts.size()
		pts.append(p);nrm.append(n.normalized());uvs.append(u);col.append(c)
		return id
	func tri(a:int,b:int,c:int)->void:
		idx.append(a);idx.append(b);idx.append(c)
	func tube(points:Array,rad:float,age:float)->void:
		var start:=pts.size()
		var sides:=3 if coarse else 5
		for k in points.size():
			var dir:Vector3=(points[mini(k+1,points.size()-1)]-points[maxi(0,k-1)]).normalized()
			var perp:=dir.cross(Vector3.UP).normalized()
			var top:=perp.cross(dir).normalized()
			var t:=float(k)/float(points.size()-1)
			for s in sides:
				var phi:=TAU*s/sides
				var n:=cos(phi)*perp+sin(phi)*top
				vertex(points[k]+n*rad*lerpf(1.,.26,t),n,Vector2(float(s)/sides,t),Color(0.,age,.58))
			if k==0:continue
			for s in sides:
				var a:=start+(k-1)*sides+s
				var b:=start+(k-1)*sides+(s+1)%sides
				tri(a,b,a+sides);tri(b,b+sides,a+sides)
	func bladder(at:Vector3,r:float,age:float)->void:
		var base:=pts.size()
		var seg:=4 if coarse else 7
		var rings:=2 if coarse else 4
		var lean:=Vector3(at.x,0.,at.z).normalized()*.11
		for k in range(rings+1):
			var phi:=PI*k/rings
			for j in seg:
				var a:=TAU*j/seg
				var n:=Vector3(cos(a)*sin(phi),cos(phi),sin(a)*sin(phi))
				# Slightly pear-shaped pneumatocyst: the neck pinches in, the
				# rounded crown tilts outboard. Derivative normal includes the lean.
				var belt:=.92+.17*n.y
				var horiz:=Vector3(n.x,0.,n.z)
				var shell:=horiz*belt+Vector3.UP*(1.08*n.y)+lean*n.y
				var norm_y:=(n.y*belt-.17*(1.-n.y*n.y)-horiz.dot(lean))/1.08
				vertex(at+shell*r,Vector3(n.x,norm_y,n.z),Vector2(float(j)/seg,float(k)/rings),Color(.98,age,.5+.5*n.y))
		for k in rings:
			for j in seg:
				var a:=base+k*seg+j
				var b:=base+k*seg+(j+1)%seg
				# Godot fronts face clockwise. A reversed bubble lights its
				# far side, showing a black cap even under open midday sky.
				if k>0:tri(a,a+seg,b)
				if k<rings-1:tri(b,a+seg,b+seg)
	func blade(anchor:Vector3,dir:Vector3,length_:float,w:float,age:float)->void:
		var side:=dir.cross(Vector3.UP).normalized()
		var tilt:=rng.randf_range(-.75,.75)
		var curl:=rng.randf_range(-.030,.034)
		var kink:=rng.randf_range(-.21,.21)
		# Reuse the seed draws shared by both LODs: the parent branch, blade
		# placement and vesicles must not jump when the distance LOD changes.
		var maturity:=clampf(.62*age+.38*inverse_lerp(-.030,.034,curl),0.,1.)
		var roll:=tilt*.84
		var hump:=clampf(.5+kink*.64,.38,.62)
		var twist:=.64*kink+.24*tilt
		var base:=pts.size()
		if coarse:
			var ctr:=anchor+dir*length_*hump+side*kink*length_*hump*hump+Vector3.UP*curl
			var axis:=(side+Vector3.UP*(roll+twist*hump)).normalized()
			var end:=anchor+dir*length_+side*kink*length_-Vector3.UP*length_*.13
			# A hinge across the shoulder keeps both coarse triangles aligned
			# with the leaning sheet, even if its tip curves past one edge.
			var heel_normal:=axis.cross(ctr-anchor).normalized()
			var tip_normal:=axis.cross(end-ctr).normalized()
			var up:=(heel_normal+tip_normal).normalized()
			vertex(anchor,heel_normal,Vector2(.5,0.),Color(.5,maturity,.62))
			vertex(ctr+axis*w,up,Vector2(1.,hump),Color(.5,maturity,.75))
			vertex(end,tip_normal,Vector2(.5,1.),Color(.5,maturity,.90))
			vertex(ctr-axis*w,up,Vector2(0.,hump),Color(.5,maturity,.75))
			tri(base,base+3,base+1);tri(base+1,base+3,base+2)
			return
		var sections:=7
		for j in range(sections+1):
			var t:=float(j)/sections
			var ctr:=anchor+dir*(t*length_)+side*kink*length_*t*t+Vector3.UP*(curl*sin(t*PI)-length_*.13*t*t)
			# Broad older shoulder, narrower petiole, and two offset shallow
			# notches rather than a perfectly mirrored serrated spear.
			var profile:=t*.5/hump if t<hump else .5+.5*(t-hump)/(1.-hump)
			var wid:=w*pow(maxf(.019,sin(profile*PI)),lerpf(.89,.65,maturity))
			var shoulder:=sin(t*PI)
			var cross_axis:=(side+Vector3.UP*(roll+twist*t+.19*sin(t*PI+kink*5.))).normalized()
			# Differentiate the curved centreline, not its flat chord:
			# one wet highlight should not run unchanged to the drooping tip.
			var tangent:=dir+side*(2.*kink*t)+Vector3.UP*(PI*curl*cos(PI*t)/length_-.26*t)
			var normal:=cross_axis.cross(tangent).normalized()
			if normal.y<0.:normal=-normal
			for k in 3:
				var s:=k-1.
				var notch:=.91 if (j+2*k)%3==0 else 1.
				var span:=wid*notch*(1.+s*kink*.57*shoulder)
				var camber:=.16+.17*maturity+.11*sin(t*PI+tilt)
				var fold:=span*absf(s)*camber
				var n:=(normal+cross_axis*s*camber).normalized()
				vertex(ctr+cross_axis*s*span-normal*fold,n,Vector2(k*.5,t),Color(.50,maturity,.62+.28*t))
			if j==0:continue
			var a:=base+3*(j-1)
			tri(a,a+3,a+1);tri(a+1,a+3,a+4);tri(a+1,a+4,a+2);tri(a+2,a+4,a+5)
	func make(form:int,lod:int)->ArrayMesh:
		rng.seed=24184+form*913
		coarse=lod==1
		var age:=rng.randf_range(.11,.85)
		var lanes:=4+form%2
		for k in lanes:
			var yaw:=TAU*(float(k)/lanes+rng.randf_range(-.086,.086))
			var dir:=Vector3(sin(yaw),0.,cos(yaw))
			var side:=dir.cross(Vector3.UP)
			var length_:=rng.randf_range(.29,.65)
			var curve:=rng.randf_range(-.34,.34)
			var depth:=rng.randf_range(-.077,.024)
			var root:=Vector3(rng.randf_range(-.045,.045),-.025,rng.randf_range(-.035,.035))
			var path: Array=[]
			var count:=6
			for j in range(count+1):
				var t:=float(j)/count
				var axis:=root+dir*length_*t+side*(curve*length_*t*t+.018*sin(t*8.+k))
				axis.y+=t*depth+.047*sin(t*PI)
				path.append(axis)
			tube(path,.0065,age)
			for j in range(1,count+1):
				var t:=float(j)/count
				var sign_:=1. if j%2==0 else -1.
				var branch:=(dir*.58+side*sign_*.92).normalized()
				var tip:Vector3=path[j]+branch*lerpf(.135,.047,t)+Vector3.UP*rng.randf_range(.003,.026)
				var node:Vector3=path[j].lerp(tip,.53)+Vector3.UP*.009
				if coarse:tube([path[j],tip],.0037,age)
				else:tube([path[j],node,tip],.0037,age)
				# Sample all random values at both LODs so the skeleton stays put.
				var len1:=rng.randf_range(.054,.105)
				var w1:=rng.randf_range(.008,.017)
				blade(node,(branch+.65*dir).normalized(),len1,w1,age)
				blade(tip,(branch-.46*dir).normalized(),len1*.81,w1*.89,age)
				# The upper lateral shoots are crowded with young, shorter blades;
				# keep juvenile leaves slender instead of scaling the whole frond.
				if (j+k)%3!=0:
					var collar:Vector3=path[j].lerp(tip,.29)+Vector3.UP*.002
					blade(collar,(branch+dir*1.8).normalized(),len1*.63,w1*.72,age*.76)
					if j%3==1:
						blade(tip,(branch+dir*.96).normalized(),len1*.47,w1*.57,age*.68)
				if j%2==0:
					var neck:=tip+Vector3.UP*.012+dir*.006
					if not coarse:tube([tip,neck],.0027,age)
					bladder(neck+Vector3.UP*.007,rng.randf_range(.008,.014),age)
		var array:=[]
		array.resize(Mesh.ARRAY_MAX)
		array[Mesh.ARRAY_VERTEX]=pts;array[Mesh.ARRAY_NORMAL]=nrm
		array[Mesh.ARRAY_TEX_UV]=uvs;array[Mesh.ARRAY_COLOR]=col;array[Mesh.ARRAY_INDEX]=idx
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,array)
		return mesh
