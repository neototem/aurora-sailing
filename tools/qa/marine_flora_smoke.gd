extends SceneTree
const FLORA=preload("res://code/marine_flora.gd")
const OCEAN=preload("res://code/ocean.gd")
const NAV=preload("res://code/navigation.gd")
var failures:=0
func check(ok:bool,what:String)->void:
	if not ok:
		printerr("FAIL ",what);failures+=1
func _initialize()->void:call_deferred("run")
# Reference baseline from project's actual raw, trilinear FFT samples and
# material coordinates; no mock height callback. Pressure is excluded only
# in the far-from-ship test points. Primarily catches lattice/origin drift.
func corner(w,p:Vector2,cam:Vector2)->Vector3:
	var dist:=p.distance_to(cam)
	var a:Vector3=w.sample_layer(p,0)
	var b:Vector3=w.sample_layer(p,1)
	var c:Vector3=w.sample_layer(p,2)
	var d:=a+b*(1.-smoothstep(120.,350.,dist))+c*(1.-smoothstep(26.,81.,dist))
	var q:=p+Vector2(d.x*.828,d.z*.754)/maxf(1.,w.amp.x*.694)
	var y:float=d.y
	if w.has_method("roll_height"):
		y+=w.roll_height(q)
	else:
		var ck:Vector4=w.mat.get_shader_parameter("cross_k")
		y+=sin(q.dot(Vector2(ck.x,ck.y))+w.cross_state.x)*w.cross_state.z+sin(q.dot(Vector2(ck.z,ck.w))+w.cross_state.y)*w.cross_state.w
	return Vector3(q.x,y,q.y)
func edge_lower(f,p:float,n:float)->int:
	var l:=0
	while f.grid_edge(l+1,n)<=absf(p):l+=1
	return l if p>=0. else -1-l
func surface_triangle(f,w,p:Vector2,cam:Vector2,n:float)->Vector3:
	var i:=Vector2i(edge_lower(f,p.x,n),edge_lower(f,p.y,n))
	var lo:=Vector2(f.grid_edge(i.x,n),f.grid_edge(i.y,n))
	var hi:=Vector2(f.grid_edge(i.x+1,n),f.grid_edge(i.y+1,n))
	var t:=(p-lo)/(hi-lo)
	var upper:=t.x+t.y>=1.
	var a:=corner(w,Vector2(hi.x,lo.y),cam);var b:=corner(w,Vector2(lo.x,hi.y),cam)
	var c:=corner(w,hi if upper else lo,cam)
	return a*(1.-t.y if upper else t.x)+b*(1.-t.x if upper else t.y)+c*absf(1.-t.x-t.y)
func run()->void:
	var nav=NAV.new()
	var water=OCEAN.new();root.add_child(water)
	var cam:=Camera3D.new();root.add_child(cam);cam.current=true
	var f=FLORA.new()
	var setup0:=Time.get_ticks_usec()
	root.add_child(f)
	print("source forms triangles (near x4, reduced x4): ",f.triangles," mesh setup us: ",Time.get_ticks_usec()-setup0)
	check(f.batches.size()==8,"batched mesh variants")
	var mesh=f.batches[0].mesh
	var ar=mesh.surface_get_arrays(0)
	var parts:={}
	var miny:=999.;var maxy:=-999.
	for i in ar[Mesh.ARRAY_VERTEX].size():
		var p:Vector3=ar[Mesh.ARRAY_VERTEX][i]
		miny=minf(miny,p.y);maxy=maxf(maxy,p.y)
		parts[roundi(ar[Mesh.ARRAY_COLOR][i].r*2.)]=true
	check(parts.size()==3 and miny<-.035 and maxy>.028,"three solid morphological organs span waterline")
	var occupied:=0;var total:=0
	for z in range(-10,10):
		for x in range(-10,10):
			var patches=f.populate(Vector2i(x,z))
			if patches.size()>0:occupied+=1
			total+=patches.size()
	check(occupied>95 and occupied<190,"sparse distribution")
	check(f.populate(Vector2i(0,-1))==f.populate(Vector2i(0,-1)),"world encounter deterministic")
	var wave_file:=FileAccess.open("res://art/ocean2.bin",FileAccess.READ)
	water.displacement[2]=wave_file.get_buffer(OCEAN.N[2]*OCEAN.N[2]*4*OCEAN.FRAMES[2])
	var grid_error:=0.
	for q in 3:
		var n:float=FLORA.GRID[q]*.5
		var image:Image=f.grid_image(q)
		check(not image.is_empty(),"CPU lattice texture exists")
		if image!=null and not image.is_empty():
			for k in range(1,23040,3):
				var p:=k*.01
				var s:=p*4.
				var estimate:=floori(lerpf(image.get_pixel(floori(s),0).r,image.get_pixel(ceili(s),0).r,fposmod(s,1.)))
				if f.grid_edge(estimate,n)>p:estimate-=1
				elif f.grid_edge(estimate+1,n)<=p:estimate+=1
				grid_error=maxf(grid_error,absf(estimate-edge_lower(f,p,n)))
	print("grid inverse max index error ",grid_error)
	check(grid_error==0.,"lookup gives exact nonlinear ocean grid triangle")
	cam.position=Vector3(11.,2.3,-9.)
	var stats:=[]
	var peak:=0;var dt_usec:=0
	for weather in 3:
		nav.select_weather(weather,true)
		var err:=0.;var rms:=0.;var samples:=0
		for j in 24:
			nav.time+=.125
			water.advance(nav.time,nav.sea)
			var here:=Vector2(24.+j*.48,-12.3+j*.55)
			var x:=surface_triangle(f,water,here,Vector2(11.,-9.),210.)
			var diff:=absf(x.y-float(water.surface(x.x,x.z)))
			err=maxf(err,diff);rms+=diff*diff;samples+=1
			var before:=Time.get_ticks_usec()
			f.step(nav,water,cam,2)
			dt_usec+=Time.get_ticks_usec()-before
			peak=maxi(peak,f.tri_drawn)
		if water.has_method("roll_height"):
			check(f.material.get_shader_parameter("long_waves")==water.long_waves,"same six rebased swell trains")
		else:
			check(f.material.get_shader_parameter("cross_state")==water.cross_state,"same bound cross swell state")
		check(f.material.get_shader_parameter("phase")==water.mat.get_shader_parameter("phase"),"same bound FFT phases")
		check(is_equal_approx(float(f.material.get_shader_parameter("storm")),float(nav.storm)),"weather passed to flora")
		stats.append([snappedf(sqrt(rms/samples),.001),snappedf(err,.001)])
		check(err<.49,"actual CPU surface versus rendered-triangle alignment (weather %d, peak %.3f)"%[weather,err])
	var drift_before:Vector2=f.drift
	var clock_before:float=f.last_t
	f.step(nav,water,cam,2)
	check(f.drift==drift_before and f.last_t==clock_before,"pause freezes current")
	var wind:Vector3=nav.air_velocity()
	nav.time+=.20;water.advance(nav.time,nav.sea);f.step(nav,water,cam,2)
	var expected:Vector2=(Vector2(.063,.024)+.012*Vector2(wind.x,wind.z))*.2
	check((f.drift-drift_before).distance_to(expected)<.00001,"wind/current advection")
	check(f.count_drawn>0 and f.detailed_drawn>0,"starting passage renders real resolved and reduced clumps")
	var high_count:int=f.count_drawn
	var anchor:Array=f.populate(Vector2i(0,-1))[0]
	var old_position:Vector2=f.site_position(anchor)
	var old_surface:float=water.surface(old_position.x,old_position.y)
	var shift:=Vector2(1000.,-1000.)
	f.translate_domain(shift)
	nav.pos-=shift
	cam.position-=Vector3(shift.x,0.,shift.y)
	if water.has_method("translate_domain"):water.translate_domain(shift)
	f.step(nav,water,cam,2)
	var new_position:Vector2=f.site_position(anchor)
	check((new_position+shift).distance_to(old_position)<.0002,"continuous rebased absolute tuft")
	check(f.count_drawn==high_count,"identical post-rebase membership")
	if water.has_method("skin_height"):
		check(absf(water.surface(new_position.x,new_position.y)-old_surface)<.0006,"real water stays coherent across 1 km rebase")
		check(f.material.get_shader_parameter("shift_c")==water.offsets[2],"fractional ripple shift forwarded")
		var skin:float=water.skin_height(new_position,Vector3(24.,0.,-21.),0.)
		check(absf(skin-old_surface)<.38,"real near-skin height under raft")
		print("1km local origin reset: absolute site error ",(new_position+shift).distance_to(old_position)," m, true water height change ",absf(water.surface(new_position.x,new_position.y)-old_surface)," m")
	f.step(nav,water,cam,0)
	check(f.count_drawn<=high_count and f.prior_lod==0,"low quality batched radius")
	cam.position=Vector3(1e5,2.,-1e5);f.step(nav,water,cam,0)
	check(f.count_drawn==0 and f.density_cells.size()==9,"detached camera bound and cache eviction")
	print("coverage ",occupied," / 400 cells, ",total," tufts; morphology Y ",miny,"..",maxy)
	print("real FFT surface [RMS,max] m calm/trade/storm ",stats)
	print("lod draw counts hi ",high_count," max submitted triangles ",peak," avg update us ",dt_usec/72)
	root.remove_child(f);f.free();root.remove_child(water);water.free();cam.free()
	print("marine flora smoke: ",failures," failures")
	quit(mini(1,failures))
