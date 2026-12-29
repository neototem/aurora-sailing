extends SceneTree
## Combined, optional mask assertions added when the sibling shader is present.
var errors:=0;var n:=0
func check(ok:bool,msg:String)->void:
	n+=1
	if not ok:errors+=1;printerr("FAIL ",msg)
func _initialize():call_deferred("run")
func run():
	var g=load("res://main.tscn").instantiate();root.add_child(g);g.set_process(false)
	var s=g.ship;var model=g.damage_model
	var ocean:ShaderMaterial=g.water.mat
	var has_mask:bool=false
	for u in ocean.shader.get_shader_uniform_list():
		if u.name=="hold_inspect_ocean_mask":has_mask=true
	check(not s.is_hold_hatch_open() and s._hold_water==null,"cold start")
	for i in 121:g.draw_world(0.)
	check(s._hold_water==null and not s._hold_mask_on,"closed path is dormant")
	s.set_hold_hatch_open(true)
	g.draw_world(0.);check(s.is_hold_hatch_open(),"zero dt cancelled work")
	model.flood=0.
	for i in 48:g.drive(g.FIXED,0.,0.)
	check(s._hold_water==null and s.hold_lining.visible,"open/dry allocated flood")
	if has_mask:check(ocean.get_shader_parameter("hold_inspect_ocean_mask")==true,"no actual ocean mask")
	for vol:float in [.01,.45,18.55,38.,76.]:
		model.flood=vol/model.MAX_FLOOD_M3
		g.nav.attitude.z=.24
		g.nav.time+=.1;g.draw_world(.1)
		check(s._hold_water.visible and absf(s._hold_water.volume_m3-vol)<.00001,"wrong volume "+str(vol))
		check(absf(s._hold_water.heel_rad-.24)<.0001,"wrong roll sign")
		check(s._hold_water.get_parent()==s and s._hold_water.transform==Transform3D.IDENTITY,"wrong attachment")
		if has_mask:
			var m:Transform3D=ocean.get_shader_parameter("hold_inspect_world_to_ship")
			check((m*s.global_transform).is_equal_approx(Transform3D.IDENTITY),"bad inverse")
	var before:int=s._hold_water.updates
	for i in 120:
		g.nav.time+=1./120.
		g.nav.attitude.z=.19+.06*sin(i*.1)
		g.draw_world(1./120.)
	check(s._hold_water.updates-before<=16 and s._hold_water.updates-before>=12,"15 Hz budget")
	var jumped:int=s._hold_water.updates
	for i in 12:g.draw_world(0.)
	check(s._hold_water.updates==jumped,"paused refresh churn")
	model.flood=0.;g.draw_world(0.);check(not s._hold_water.visible,"dry failed immediate conceal")
	s.restore_jib_checkpoint([],1.)
	check(not s._hold_mask_on and not s.hold_lining.visible,"bad restore")
	if has_mask:check(ocean.get_shader_parameter("hold_inspect_ocean_mask")==false,"mask leaked after restore")
	s.set_hold_hatch_open(true);g.drive(.12,0.,0.)
	if has_mask:check(s._hold_mask_on,"detach coverage requires actually open mask")
	g.remove_child(s)
	if has_mask:check(ocean.get_shader_parameter("hold_inspect_ocean_mask")==false,"mask survived removal")
	g.add_child(s);g.draw_world(0.)
	check(not s.is_hold_hatch_open() and not s.hold_lining.visible,"reattached unsecured")
	s.set_hold_hatch_open(true);g.drive(.12,0.,0.)
	if has_mask:check(ocean.get_shader_parameter("hold_inspect_ocean_mask")==true,"mask not reacquired on re-entry")
	s._secure_hold_hatch()
	print("HOLD MODEL + WATER scene checks=",n," failures=",errors," mask=",has_mask," volume samples 0.01..76 m3; simulated second rebuilds=",jumped-before)
	g.free();quit(1 if errors else 0)
