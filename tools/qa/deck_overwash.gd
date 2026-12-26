extends SceneTree
## Actual exposed deck + pooled replay using the shipped ocean. The controlled
## ledge cases distinguish deck-height wetting from actual cap overtopping.
const MAIN=preload("res://main.tscn")
const Deck=preload("res://code/deck_wash.gd")
const Nav=preload("res://code/navigation.gd")
var errors:=0
class TestSurface:
	var port_head := -.1
	var starboard_head := -.1
	var sample_count := 0
	func skin_height(_q:Vector2,p:Vector3,_speed:float,_center:Vector2,_forward:Vector2,_share:float) -> float:
		sample_count+=1
		return p.y+(port_head if p.x<0. else starboard_head)
func check(ok:bool,reason:String):
	if not ok: errors+=1;push_error(reason)
func _initialize(): call_deferred("run")
func peak(a:PackedFloat32Array,start:int,stop:int)->float:
	var h:=0.
	for i in range(start,stop): h=maxf(h,a[i])
	return h
func run():
	var g=MAIN.instantiate()
	root.add_child(g)
	g.set_process(false)
	# Verify material 9 actually belongs to the exposed bed, not a coachroof.
	var mesh:Mesh=g.ship.SHIP
	var found:=0
	for si in mesh.get_surface_count():
		if mesh.surface_get_name(si)!="9": continue
		var points:PackedVector3Array=mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
		for p in points:
			var cap:Vector3=g.ship._rail(p.z,1.)
			var y:=cap.y-.266+.086*(1.-p.x*p.x/9.)+.008
			if absf(p.y-y)<.035: found+=1
	check(found>1000,"Missing actual walkable teak surface")
	var w=TestSurface.new()
	var n=Nav.new()
	g.ship.transform=Transform3D.IDENTITY
	var d=Deck.new()
	d.setup(g.ship)
	var N:int=d.STATIONS
	d.update(g.ship,w,n,1.,1.)
	for k in 7:
		n.time+=.1;d.update(g.ship,w,n,1.,1.)
	check(not d.active and peak(d.film,0,2*N)==0.,"An outside wave above the bed but below the cap leaked through the hull")
	var dry_calls:int=w.sample_count
	d.update(g.ship,w,n,1.,1.)
	check(w.sample_count==dry_calls,"Paused contact sampled the ocean")
	w.port_head=.53
	var first_peak:=0.
	for k in 6:
		n.time+=.1;d.update(g.ship,w,n,1.,1.)
		if k==0:first_peak=d.film[8]
	check(first_peak>.12 and first_peak<.26 and d.film[8]>first_peak*4.,"A thin finite wash front must take time to move across the boards")
	check(d.active and peak(d.film,N,2*N)==0.,"Port overtopping wetted the starboard bank")
	var x:float=absf(d.rail[8].x)
	check(absf(d.panel.get_pixel(8,0).r-(x+d.DRY_MARGIN-d.film[8]))<.004,"Port film shader coordinate disagrees with measured runout")
	var pre:PackedByteArray=d.panel.get_data()
	n.pos-=Vector2(1000.,-1000.)
	g.ship.position=Vector3(n.pos.x,0.,n.pos.y)
	d.update(g.ship,w,n,1.,1.)
	check(d.panel.get_data()==pre,"Rebase/paused camera mutated hull-space history")
	w.port_head=-.11
	for k in 23:
		n.time+=.1;d.update(g.ship,w,n,1.,1.)
	check(d.film[8]==0. and d.damp[8]>.6,"Retained saltwater should outlast the free surface film")
	n.time-=6.
	d.update(g.ship,w,n,1.,1.)
	check(not d.active and peak(d.damp,0,2*N)==0.,"Backwards simulation clock retained foreign water")
	w.starboard_head=.53
	for k in 4:n.time+=.1;d.update(g.ship,w,n,1.,1.)
	check(d.active and peak(d.film,0,N)==0. and d.film[N+8]>.7,"Starboard contact leaked to port")
	# Real shipped FFT and the game's heave, pitch, roll and wind. Same
	# unsteered 45 s from spawn; neither hull nor waves get test offsets.
	for weather in [0,2]:
		n=Nav.new();n.select_weather(weather,true)
		g.water.advance(n.time,n.sea);n.buoyancy(0.,g.water.surface)
		d=Deck.new();d.setup(g.ship)
		g.ship.transform=n.pose();d.update(g.ship,g.water,n,1.,.659)
		var max_run:=0.;var max_mark:=0.;var salt_ticks:=0
		for step in 2700:
			n.advance(1./60.,0.,0.);g.water.advance(n.time,n.sea);n.buoyancy(1./60.,g.water.surface)
			if step%6!=5:continue
			g.ship.transform=n.pose()
			d.update(g.ship,g.water,n,clampf(.195*n.speed,0.,1.55),.659)
			max_run=maxf(max_run,peak(d.film,0,2*N))
			max_mark=maxf(max_mark,peak(d.damp,0,2*N))
			if d.active:salt_ticks+=1
		print("OVERWASH weather=",weather," active=",salt_ticks,"/450 max connected run=",max_run," m; retained=",max_mark," m")
		if weather==0:check(salt_ticks==0,"Calm passage invented wave wash")
		else:
			check(salt_ticks>2 and max_run>.4,"Actual storm never pushed water inside the sheer")
			var twin=Deck.new();twin.setup(g.ship)
			twin.film=d.film.duplicate();twin.damp=d.damp.duplicate();twin.last=d.last;twin.active=d.active
			n.time+=.1;g.water.advance(n.time,n.sea)
			var speed:=clampf(.195*n.speed,0.,1.55)
			d.update(g.ship,g.water,n,speed,.659)
			var shift:=Vector2(1000.,-1000.)
			n.pos-=shift;g.water.translate_domain(shift);g.ship.transform=n.pose()
			twin.update(g.ship,g.water,n,speed,.659)
			var worst:=0.
			for i in 2*N:
				worst=maxf(worst,absf(twin.film[i]-d.film[i]))
				worst=maxf(worst,absf(twin.damp[i]-d.damp[i]))
			print("OVERWASH active-rebase max front error ",worst," m")
			check(worst<.001,"Advancing real-wave contact changed across a kilometre rebase")
	for player in g.sound.voices.values(): player.stop()
	g.queue_free();await process_frame;await process_frame
	print("OVERWASH CHECKS: ",errors," failures; verified teak vertices ",found)
	quit(1 if errors else 0)
