extends SceneTree
## Run after import: godot --headless --audio-driver Dummy --script res://tools/qa/expanse_gulls.gd -- --qa
const FLOCK:=preload("res://code/seabirds.gd")
var failed:=0
var checked:=0
func check(ok:bool,reason:String)->void:
	checked+=1
	if not ok:
		failed+=1
		if failed<12:push_error(reason)
func _initialize()->void:call_deferred("run")
func run()->void:
	change_scene_to_file("res://main.tscn")
	await scene_changed
	var game=current_scene
	game.set_process(false)
	var standalone:bool=not ("seabirds" in game)
	var flock=FLOCK.new() if standalone else game.seabirds
	if standalone:game.add_child(flock)
	var clone:=FLOCK.new()
	game.add_child(clone);clone.visible=false
	var nav=game.nav
	var water=game.water
	var c=game.camera
	# Initialize same starting time; fresh candidate may already have a flight.
	flock.step(nav,water,c,2,false);clone.step(nav,water,c,2,false)
	var min_sea:=999.;var min_ship:=999.;var max_bank:=0.;var min_range:=999.
	var active_ticks:=0;var quiet_ticks:=0;var near_ticks:=0;var far_ticks:=0
	var flap_ticks:=0;var glide_ticks:=0;var windward:=0;var rewinds:=0
	var best_t:=0.;var start:float=nav.time;var forced_shifts:=0
	for i in 14500:
		var weather:=int(i/1800.)%3
		if i%1800==0:nav.select_weather(weather,true)
		var night:bool=(int(i/2700.)%2)==1
		nav.advance(.1,sin(float(i)*.0007)*.17,0.)
		water.advance(nav.time,nav.sea)
		c.position=Vector3(nav.pos.x,5.,nav.pos.y)
		flock.step(nav,water,c,2,night);clone.step(nav,water,c,2,night)
		var count_visible:=0
		for j in flock.POOL:
			var b=flock.birds[j]
			var other=clone.birds[j]
			check(b.active==other.active and b.point.distance_to(other.point)<.0001,"Replay diverged")
			if not b.active:continue
			active_ticks+=1
			if b.flap>.9:flap_ticks+=1
			if b.flap<.02:glide_ticks+=1
			if b.lod==0:near_ticks+=1
			if b.lod==1:far_ticks+=1
			if b.lod>=0:count_visible+=1
			max_bank=maxf(max_bank,absf(b.bank))
			var rel:Vector2=b.point-nav.pos
			var arm:=clampf(rel.dot(nav.fwd),-flock.SPAR_ARM,flock.SPAR_ARM)
			var distance:float=(rel-nav.fwd*arm).length()
			min_ship=minf(min_ship,distance)
			var sea_clear:float=b.height-water.surface(b.point.x,b.point.y)
			min_sea=minf(min_sea,sea_clear)
			check(b.point.is_finite() and is_finite(b.height) and absf(b.bank)<.60,"Invalid flight state")
			check(b.height>=26.99 or distance>=flock.BODY_CLEAR-.001,"Schooner capsule breach")
			check(sea_clear>1.6,"Sea clipping")
			if i<280 and rel.length()<min_range:min_range=rel.length();best_t=nav.time-start
			var av:Vector3=nav.air_velocity()
			var av2:=Vector2(av.x,av.z)*.67
			var direction:=Vector2(sin(b.heading),-cos(b.heading))
			if absf(av2.cross(direction))>1.:
				check(absf((b.ground-av2).cross(direction))<.002,"Wrong wind reference")
				windward+=1
		if count_visible==0:quiet_ticks+=1
		if i%299==0:
			for b in flock.birds:
				if not b.active:continue
				var snapshot:Vector2=b.point
				var beat:float=b.phase
				flock.step(nav,water,c,0,night)
				check(b.point==snapshot and b.phase==beat,"Pause advanced birds")
		if i==61:
			# Exercise both signs and axes while birds are visible; the later
			# unforced route also crosses a genuine 768 m recenter threshold.
			for shift in [Vector2(1000.,-1000.),Vector2(-1000.,1000.),Vector2(-1000.,0.),Vector2(1000.,0.)]:
				var snap:Vector2=flock.birds[0].point-nav.pos
				var old_height:float=flock.birds[0].height
				nav.pos-=shift;water.translate_domain(shift);clone.translate_domain(shift);flock.translate_domain(shift)
				c.position-=Vector3(shift.x,0.,shift.y)
				check(snap.distance_to(flock.birds[0].point-nav.pos)<.0003 and old_height==flock.birds[0].height,"In-flight signed 1 km shift")
				forced_shifts+=1
		if maxf(absf(nav.pos.x),absf(nav.pos.y))>768.:
			var shift:Vector2=(nav.pos/1000.).round()*1000.
			var selected=flock.birds[0]
			var was:Vector2=selected.point-nav.pos
			nav.pos-=shift;water.translate_domain(shift);clone.translate_domain(shift);flock.translate_domain(shift)
			c.position-=Vector3(shift.x,0.,shift.y)
			if selected.active:check(was.distance_to(selected.point-nav.pos)<.0002,"Floating origin jumped")
			rewinds+=1
	check(quiet_ticks>8600 and flock.passed>=3,"Encounter density")
	check(near_ticks>3 and far_ticks>15 and glide_ticks>15 and flap_ticks>15,"Missing LOD or motion mode")
	check(max_bank>.14 and windward>200 and rewinds>=1 and forced_shifts==4,"Turn, wind or rebase coverage")
	# A 120 Hz display must see three distinct intermediate poses between
	# 30 Hz integrations; they stay on the solved path, also through a rebase.
	var probe=flock.birds[0]
	probe.active=true
	probe.point=nav.pos+Vector2(15.,17.);probe.height=10.
	probe.remember()
	probe.point+=Vector2(1.2,.7);probe.height+=.8;probe.arm=.8
	var start_pos:=Vector3(probe.prev_point.x,probe.prev_height,probe.prev_point.y)
	var end_pos:=Vector3(probe.point.x,probe.height,probe.point.y)
	var last:=start_pos
	for phase in [.25,.5,.75]:
		flock.remainder=phase*flock.TICK
		flock._draw(probe,c,2)
		check(probe.pivot.position.distance_to(start_pos.lerp(end_pos,phase))<.001 and probe.pivot.position.distance_to(last)>.03,"120 Hz smooth local-pose interpolation")
		last=probe.pivot.position
	var hi=flock.birds[0].near_mesh.mesh;var lo=flock.birds[0].far_mesh.mesh
	check(hi.get_surface_count()==1 and lo.get_surface_count()==1,"Meshes need one draw per active bird")
	var aabb:AABB=hi.get_aabb()
	check(aabb.size.x>1.0 and aabb.size.x<1.1 and aabb.size.z>.40,"Wrong mesh unit scale or axes")
	var hi_faces:int=hi.surface_get_array_index_len(0)/3
	var lo_faces:int=lo.surface_get_array_index_len(0)/3
	check(hi_faces>1500 and lo_faces<.3*hi_faces,"Near/far geometry invalid")
	print("GULLS checks=",checked," failed=",failed," encounter_windows=",flock.encounters," launched=",flock.passed," quiet=",quiet_ticks,"/14500 active Bird ticks=",active_ticks," near/far=",near_ticks,"/",far_ticks," glide/flap=",glide_ticks,"/",flap_ticks," rebases=",rewinds," forced=",forced_shifts," sea_min=",min_sea," capsule_min=",min_ship," bank_max=",max_bank," first_closest=",min_range," at +",best_t,"s. tris=",hi_faces,"/",lo_faces)
	clone.queue_free()
	for p in game.sound.voices.values():p.stop()
	game.queue_free();await process_frame;await process_frame
	quit(1 if failed else 0)

