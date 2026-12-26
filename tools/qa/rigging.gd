extends SceneTree
## Run on an imported checkout:
## godot --headless --path . --script res://tools/qa/rigging.gd
## Checks the game ship, not a duplicate model. Shader slope/lay additionally
## need a rendered test; this exercises transforms and CPU-supplied uniforms.
const SHIP = preload("res://code/ship.gd")
var failures := 0
var cases := 0

func _initialize() -> void:
    call_deferred("run")

func check(value:bool, message:String) -> void:
    if not value:
        failures += 1
        if failures < 12: push_error(message)

func sample_center(line:MeshInstance3D, sag_ratio:float, u:float) -> Vector3:
    var span := line.global_transform.basis.y
    var axis := span.normalized()
    var down_perp := Vector3.DOWN - axis*axis.dot(Vector3.DOWN)
    var dip := minf(.48, span.length()*sag_ratio)
    return line.global_position + (u-.5)*span + down_perp*dip*4.*u*(1.-u)

func run() -> void:
    var boat := SHIP.new()
    root.add_child(boat)
    var count := boat.get_child_count()
    for angle in [-1.2,-.6,0.,.6,1.2]:
        for trim in [0.,.25,.55,.8,1.]:
            for storm in [0.,1.]:
                var side := clampf(float(angle)*2.,-1.,1.)
                boat.update_ship(3.,trim,side,angle,.4,0.,storm)
                for mast in boat.masts:
                    var lower:Vector3 = mast.boom_mesh.transform*mast.clew
                    var real_tack:Vector3 = mast.boom_mesh.transform*mast.foot
                    check(real_tack.distance_to(mast.foot)<.0001,"Lift detached gooseneck")
                    check(mast.main.material.get_shader_parameter("clew").distance_to(lower)<.0001,"Lift detached sail from boom")
                    var anchor:Vector3 = mast.mount.transform*(mast.boom_mesh.transform*mast.boom_eye)
                    check(absf(mast.blocks[0].position.distance_to(anchor)-.288)<.0001,"Sheet tackle detached")
                    var upper:Vector3=mast.gaff.transform.origin+mast.gaff.transform.basis.y*.5
                    check(upper.is_finite(), "Peak gaff endpoint invalid")
                    check(mast.lacing.instance_count==mast.bays*2+12,"Missing lacing instances")
                    check(mast.lacing.mesh==boat.loop_shape, "Lacing mesh was rebuilt")
                    check(mast.lacing.mesh.material==boat.lacing_finish,"Closed loops use straight-rope deformation shader")
                    for bridle in mast.bridle:
                        var end:Vector3=bridle.transform.origin-bridle.transform.basis.y*.5
                        check(end.distance_to(mast.peak_block.position)<.0001,"Peak bridle detached")
                var previous_unfurl:float=0.
                for i in boat.jibs.size():
                    var jib = boat.jibs[i]
                    var schedule:Vector2=boat.HEADSAIL_SET[i]
                    var unfurl:=smoothstep(schedule.x,schedule.y,trim)
                    check(unfurl>=previous_unfurl-.0001,"Outer sail sets before inner sail")
                    previous_unfurl=unfurl
                    var radius:=.021+.084*sqrt(1.-unfurl)
                    check(absf(jib.rolled.transform.basis.x.length()-radius)<.0001,"Rolled sail radius incorrect")
                    check((jib.rolled.position-jib.rolled.transform.basis.y*.5).distance_to(jib.foot)<.0001,"Rolled sail detached from tack")
                    for j in 2:
                        var line:MeshInstance3D = jib.sheets[j]
                        var ratio = line.get_instance_shader_parameter("sag_ratio")
                        check(ratio != null, "Missing sag uniform")
                        if ratio == null: continue
                        var start:Vector3 = jib.thimble.global_position
                        var finish:Vector3 = boat._rail(-10.77+20.95*float(3+i)/24.,1. if j==0 else -1.)+Vector3.UP*.633
                        check(line.mesh == boat.sheet_shape, "Sheet template replaced per update")
                        check(line.global_transform.is_finite(), "Non-finite sheet transform")
                        check(sample_center(line,ratio,0.).distance_to(start)<.0001,"Clew detached")
                        check(sample_center(line,ratio,1.).distance_to(finish)<.0001,"Fairlead detached")
                        for k in 15:
                            var p:=sample_center(line,ratio,(k+1)/16.)
                            check(p.is_finite() and p.y>=minf(start.y,finish.y)-.081,"Slack below lower eye")
                        cases+=1
    check(boat.get_child_count()==count,"Rig nodes accumulated")
    var fittings=preload("res://code/fittings.gd").new()
    boat.add_child(fittings)
    var lamps=preload("res://code/lamps.gd").new()
    boat.add_child(lamps)
    var gear:=fittings.find_child("BinnacleWeatherGear",true,false) as Node3D
    var glass:=gear.find_child("LampGlass",true,false) as MeshInstance3D if gear else null
    check(fittings.find_child("ForedeckMetalwork",true,false)!=null,"Foredeck geometry absent")
    check(glass!=null and lamps.compass_luminous.size()==2,"Detailed side lamp not bound to night lighting")
    var suppressed:=0
    for fixture in lamps.find_children("*","MeshInstance3D",true,false):
        for k in fixture.mesh.get_surface_count():
            var material:=fixture.mesh.surface_get_material(k) as StandardMaterial3D
            if material and material.resource_name=="LensCompass" and not fixture.visible: suppressed+=1
    check(suppressed==1,"Original duplicate compass hood not hidden exactly once")
    check(lamps.lights.size()==5,"Navigation light count incorrect")
    if glass and lamps.lights.size()==5:
        check(lamps.lights[4].global_position.distance_to(glass.to_global(Vector3(.379,.034,-.064)))<.0001,"Compass light not located inside modeled lamp")
        lamps.update_lamps(2.,1.,.55)
        for light in lamps.lights: check(light.visible and light.light_energy>0.,"Night light unlit")
        for mat in lamps.compass_luminous: check(mat.emission_energy_multiplier>0.,"Night lamp has no radiance")
        lamps.update_lamps(3.,0.,.55)
        for light in lamps.lights: check(not light.visible and light.light_energy==0.,"Day lamp not turned off")
        for mat in lamps.compass_luminous: check(mat.emission_energy_multiplier==0.,"Day lamp continues glowing")
    print("Aurora rigging: ",cases," sheet states, ",failures," failure(s)")
    boat.queue_free()
    await process_frame
    await process_frame
    quit(0 if failures==0 and cases==300 else 1)
