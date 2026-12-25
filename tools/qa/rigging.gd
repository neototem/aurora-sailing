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
                    var anchor:Vector3 = mast.mount.transform*mast.foot.lerp(lower,.805)
                    check(mast.blocks[0].position.distance_to(anchor.lerp(mast.pad,.19))<.0001,"Sheet tackle detached")
                for i in boat.jibs.size():
                    var jib = boat.jibs[i]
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
    print("Aurora rigging: ",cases," sheet states, ",failures," failure(s)")
    boat.queue_free()
    await process_frame
    await process_frame
    quit(0 if failures==0 and cases==300 else 1)
