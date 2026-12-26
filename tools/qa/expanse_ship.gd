extends SceneTree
## Regression against the actual built hull, rudder and imported double blocks.
## Godot 4.7.2: godot --headless --path . --script res://tools/qa/expanse_ship.gd
const SHIP=preload("res://code/ship.gd")
var fail:=0
var states:=0
var min_clear:=INF
var closest_falls:=INF
var nearest_other_mast:=INF
func check(ok:bool,why:String):
    if not ok:
        fail+=1
        if fail<12:push_error(why)
func _initialize(): call_deferred("run")
func start(line:Node3D)->Vector3: return line.position-.5*line.basis.y
func end(line:Node3D)->Vector3: return line.position+.5*line.basis.y
# Actual centreline endpoints of the shader's curved tube template.
func mouth(bend:MeshInstance3D,f:float,ship:Node3D)->Vector3:
    var a:=float(bend.get_instance_shader_parameter("bend_radians"))*f
    return ship.to_local(bend.to_global(Vector3(0.,sin(a)*.062,-cos(a)*.062)))
func check_pair(a:Vector3,b:Vector3,label:String):
    check(a.distance_to(b)<.00015,label)
func run():
    var boat:=SHIP.new()
    root.add_child(boat)
    var fixed:=boat.get_node("Steering gear/FixedGudgeons") as MeshInstance3D
    var blade:=boat.rudder_blade as MeshInstance3D
    var rest:=fixed.global_transform
    var parents:=boat.get_child_count()
    var verts:=PackedVector3Array()
    for surface in blade.mesh.get_surface_count():
        verts.append_array(blade.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
    check(verts.size()>350,"Missing detailed rudder mesh")
    check(blade.mesh.get_aabb().size.y>1.85 and blade.mesh.get_aabb().size.z>1.07,"Unscaled blade")
    for rud in [-2.,-1.,-.5,0.,.5,1.,2.]:
        boat.update_ship(2.,1.,.8,.45,0.,rud,0.)
        check(fixed.global_transform.is_equal_approx(rest),"Gudgeons turn with blade")
        check(absf(blade.rotation.y-deg_to_rad(32.)*clampf(rud,-1.,1.))<.00001,"Rudder angle/sign incorrect")
        check_pair(blade.to_global(Vector3(0.,-1.,0.)),Vector3(0.,-1.,9.985),"Hinge axis wandered")
        var trailing:=blade.to_global(Vector3(0.,-1.,1.10))
        check(absf(trailing.x-sin(clampf(rud,-1.,1.)*deg_to_rad(32.))*1.10)<.00001,"Reversed rudder")
        # Closest actual moving vertex behind the sternpost face at z=9.903.
        for v in verts:
            var point:=blade.to_global(v)
            min_clear=minf(min_clear,point.z-9.903)
            check(point.z>9.903,"Blade collides with the fitted sternpost")
    var spar_vertices:Dictionary={}
    for mast in boat.masts:
        for spar:MeshInstance3D in [mast.boom_mesh,mast.gaff]:
            var verts_local:=PackedVector3Array()
            for surface in spar.mesh.get_surface_count():
                verts_local.append_array(spar.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
            spar_vertices[spar]=verts_local
    for boom in [-1.38,-1.,-.5,-.08,0.,.08,.5,1.,1.38]:
        for trim in [0.,.2,.55,.8,1.]:
            for storm in [0.,1.]:
                boat.update_ship(13.,trim,signf(boom),boom,0.,signf(boom),storm)
                for m in boat.masts:
                    states+=1
                    var u:Node3D=m.blocks[0]
                    var l:Node3D=m.blocks[1]
                    var eye:Vector3=m.mount.transform*(m.boom_mesh.transform*m.boom_eye)
                    check(absf(u.position.distance_to(eye)-.288)<.0001,"Telescoping upper strop")
                    check(absf(l.position.distance_to(m.pad)-.264)<.0001,"Telescoping lower strop")
                    check(absf(u.basis.x.dot(l.basis.x))<.0001 and u.basis.y.dot(l.basis.y)>.9999,"Block axles not crossed")
                    check_pair(start(m.strops[0]),u.position+u.basis.y*.162,"Upper eye not stropped")
                    check_pair(end(m.strops[0]),eye,"Strop does not reach spar")
                    check_pair(start(m.strops[1]),m.pad,"Strop does not reach deck")
                    check_pair(end(m.strops[1]),l.position-l.basis.y*.162,"Lower eye not stropped")
                    # Trace one continuous sheet: dead end → upper A → lower A
                    # → upper B → lower B → the existing capstan.
                    check_pair(start(m.tackles[0]),l.position+l.basis.y*.066,"No standing end")
                    check_pair(end(m.tackles[0]),mouth(m.bends[0],0,boat),"Missed upper groove A entry")
                    check_pair(start(m.tackles[1]),mouth(m.bends[0],1,boat),"Missed upper groove A exit")
                    check_pair(end(m.tackles[1]),mouth(m.bends[2],1,boat),"Missed lower groove A entry")
                    check_pair(start(m.tackles[2]),mouth(m.bends[2],0,boat),"Missed lower groove A exit")
                    check_pair(end(m.tackles[2]),mouth(m.bends[1],1,boat),"Missed upper groove B entry")
                    check_pair(start(m.tackles[3]),mouth(m.bends[1],0,boat),"Missed upper groove B exit")
                    check_pair(end(m.tackles[3]),mouth(m.bends[3],0,boat),"Missed lower groove B entry")
                    check_pair(start(m.sheet_tail),mouth(m.bends[3],1,boat),"Discontinuous haul end")
                    check_pair(end(m.sheet_tail),m.winch,"Haul end misses deck winch")
                    var tangent:Vector3=(mouth(m.bends[3],1.,boat)-mouth(m.bends[3],.999,boat)).normalized()
                    check(tangent.dot(m.sheet_tail.basis.y.normalized())>.997,"Rope kinks leaving turning block")
                    for a in 4:
                        for b in range(a+1,4):
                            var ends:=Geometry3D.get_closest_points_between_segments(start(m.tackles[a]),end(m.tackles[a]),start(m.tackles[b]),end(m.tackles[b]))
                            var dist:=ends[0].distance_to(ends[1])
                            closest_falls=minf(closest_falls,dist)
                            check(dist>.018,"18 mm sheet falls intersect")
                    var c:Vector3=m.main.material.get_shader_parameter("throat")
                    var d:Vector3=m.main.material.get_shader_parameter("peak")
                    var spar_a:Vector3=start(m.gaff)
                    check_pair(spar_a,c,"Gaff throat detached")
                    check((end(m.gaff)-d).distance_to((d-c).normalized()*.188)<.001,"Gaff peak detached")
                    # Test the real tapered mesh, not an inflated capsule:
                    # a hemispherical proxy would invent a strike at the
                    # foreboom's flat-cut tail. If every projected vertex
                    # clears the opposite mast's conservative 224 mm band
                    # radius on the same Z side, so do their triangles.
                    var idx:int=boat.masts.find(m)
                    var other=boat.masts[1-idx]
                    for spar:MeshInstance3D in [m.boom_mesh,m.gaff]:
                        var height_sign:=1. if idx==0 else -1.
                        var gap:=INF
                        for v:Vector3 in spar_vertices[spar]:
                            var world_vertex:=spar.to_global(v)
                            var offset:float=(world_vertex.z-other.mount.position.z)*height_sign
                            gap=minf(gap,offset-.224)
                        nearest_other_mast=minf(nearest_other_mast,gap)
                        check(gap>.0,"Moving spar strikes the other mast")
    check(boat.get_child_count()==parents,"Per-frame rig nodes accumulated")
    print("EXPANSE SHIP: ",states," mast states, 7 helm inputs; min sternpost clearance ",snappedf(min_clear,.0001)," m; minimum sheet centre spacing ",snappedf(closest_falls,.0001)," m; conservative spar clearance ",snappedf(nearest_other_mast,.0001)," m; ",fail," failure(s)")
    boat.queue_free(); await process_frame; await process_frame; quit(0 if fail==0 and states==180 else 1)
