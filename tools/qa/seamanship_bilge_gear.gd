extends SceneTree
## Verify port-side deck hardware in the actual sailing scene, independently of input.
const WALK=preload("res://code/deck_walker.gd")
class Condition:
    var sail:=1.
    var pump_phase:=0.
    var pump_active:=true
    func steering_factor()->float:return 1.
    func stage(_health:float)->int:return 0
var checks:=0
var fail:=0
func check(ok:bool,msg:String):
    checks+=1
    if not ok:
        fail+=1
        if fail<12:printerr(msg)
func add_mesh(mesh:Mesh,tr:Transform3D):
    var shape:=mesh.create_trimesh_shape()
    shape.backface_collision=true
    var body:=StaticBody3D.new()
    var col:=CollisionShape3D.new();col.shape=shape;body.add_child(col)
    root.add_child(body);body.transform=tr
func _initialize():call_deferred("run")
func run():
    var scene=load("res://main.tscn").instantiate()
    root.add_child(scene);scene.set_process(false)
    var b=scene.ship
    var c:=Condition.new()
    var stance:Vector3=b.bilge_interaction_point()
    var foot:Vector2=Vector2(stance.x,stance.z)
    check(WALK.is_clear(foot) and absf(stance.y-WALK.floor_height(foot))<.001,"bad stance")
    var guard:Rect2=b.bilge_keepout_rect()
    check(not guard.has_point(foot) and guard.has_point(Vector2(b.BILGE_FOOT.x,b.BILGE_FOOT.z)),"unreachable pump")
    var minhand:=INF;var maxhand:=-INF;var minrod:=INF;var maxrod:=-INF
    var surfaces:=0;var triangles:=0
    for mesh_node in b.pump_gear.find_children("*","MeshInstance3D",true,false):
        var mesh:Mesh=mesh_node.mesh;surfaces+=mesh.get_surface_count()
        for i in mesh.get_surface_count():
            var array:=mesh.surface_get_arrays(i)
            triangles+=int(array[Mesh.ARRAY_INDEX].size()/3.)
    check(surfaces==5 and triangles<4500,"over deck detail budget")
    for i in 361:
        c.pump_phase=float(i)/360.;b.apply_damage(c)
        var top:Vector3=b.pump_brake.transform*Vector3(b.BILGE_ARM,0.,0.)
        var fork_end:Vector3=b.pump_link.transform*Vector3(0.,b.BILGE_LINK,0.)
        var pole:Vector3=b.pump_spear.position
        var handle:Vector3=b.pump_brake.transform*Vector3(-.735,0.,0.)
        check(top.distance_to(fork_end)<.00001 and b.pump_link.position.distance_to(pole)<.00001,"unseated pin")
        check(absf(pole.x)<.000001 and pole.y>.607 and pole.y-.46<.56,"rod leapt out of gland")
        check(top.distance_to(pole)<.18001 and top.distance_to(pole)>.17999,"stretched linkage")
        minhand=minf(minhand,handle.y);maxhand=maxf(maxhand,handle.y)
        minrod=minf(minrod,pole.y);maxrod=maxf(maxrod,pole.y)
        var ship_rel:Vector3=b.pump_gear.position+handle
        check(Vector2(ship_rel.x-stance.x,ship_rel.z-stance.z).length()<.66,"unreachable grip")
    check(absf(maxrod-minrod-.24)<.00001,"wrong piston stroke")
    check(maxhand-minhand>.55 and maxhand-minhand<.70,"wrong ergonomic handle throw")
    c.pump_phase=.37;b.apply_damage(c);c.pump_active=false
    var press:Transform3D=b.pump_brake.transform
    for i in 12:
        b.apply_damage(c);b.update_ship(2.+i,1.,.7,.4,.3,.9,.5)
        check(b.pump_brake.transform.is_equal_approx(press),"unattended lever rotates")
    b.set_rig_quality(0)
    check(b.pump_brake.visible and b.pump_link.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"Economy missing movement or casting tiny shadows")
    b.set_rig_quality(2)
    check(b.pump_spear.visibility_range_end==28. and b.pump_link.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON,"detail range")
    var min_boom:=INF
    for tack in [-1.2,-.85,-.4,0.,.4,.85,1.2]:
        for trim in [.22,.57,1.]:
            b.update_ship(42.,trim,signf(tack),tack,.3,.4,.9)
            for mast in b.masts:
                var tr:Transform3D=mast.mount.transform*mast.boom_mesh.transform
                var a:=tr*Vector3(0.,mast.foot.y-.12,0.)
                var end:Vector3=tr*(mast.clew+Vector3(0,-.08,.46))
                for phase in [0.,.25,.5,.75]:
                    c.pump_phase=phase;b.apply_damage(c)
                    var grip:Vector3=b.pump_gear.position+b.pump_brake.transform*Vector3(-.81,0.,0.)
                    var pt:=Geometry3D.get_closest_point_to_segment(grip,a,end)
                    min_boom=minf(min_boom,grip.distance_to(pt)-.18)
    check(min_boom>.25,"boom strikes brake")
    print("Minimum handle to expanded boom axis clearance over 21 rig states: ",min_boom," m")
    # A conservative collision check using the actual hull/coachroof/fittings
    # meshes. Test just above the pump foot, not through its deck fastening.
    add_mesh(b.SHIP,Transform3D.IDENTITY)
    for res in ["fittings","foredeck","lamps","carvings"]:
        var gear=load("res://art/"+res+".glb").instantiate()
        root.add_child(gear)
        for obj in gear.find_children("*","MeshInstance3D",true,false):
            add_mesh(obj.mesh,obj.global_transform)
        gear.queue_free()
    await physics_frame;await physics_frame
    var world:=root.world_3d.direct_space_state
    var q:=PhysicsShapeQueryParameters3D.new()
    var box:=BoxShape3D.new();q.shape=box;q.margin=.001
    # Three disjoint envelopes: casting, lever/shaft sweep, horizontal outlet.
    for span in [[Vector3(-.80,1.755,2.417),Vector3(-.31,2.729,2.623)],
                 [Vector3(-1.52,2.252,2.46),Vector3(-.38,3.07,2.58)]]:
        box.size=span[1]-span[0];q.transform=Transform3D(Basis.IDENTITY,(span[0]+span[1])*.5)
        check(world.intersect_shape(q,1).is_empty(),"pump envelope intersects existing deck fitting: "+str(span))
    var floor_hit:=world.intersect_ray(PhysicsRayQueryParameters3D.create(b.BILGE_FOOT+Vector3.UP*.025,b.BILGE_FOOT-Vector3.UP*.025))
    check(not floor_hit.is_empty() and absf(float(floor_hit.get("position",Vector3.ZERO).y)-b.BILGE_FOOT.y)<.005,"unseated bed flange")
    # Ensure mounting hasn't severed the ship-relative pose under heel and rebase.
    b.rotation=Vector3(.06,.45,-.34);b.position=Vector3(-800.,.7,-345.)
    check(b.to_local(b.pump_gear.global_position).distance_to(b.BILGE_FOOT)<.0002,"rebase")
    print("BILGE GEAR checks=",checks," errors=",fail," surfaces=",surfaces," tris=",triangles," rod stroke=",maxrod-minrod," handle=",maxhand-minhand)
    quit(1 if fail else 0)
