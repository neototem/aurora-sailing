extends SceneTree
## Real runtime ship, mesh topology, UV-space cloth area, physical geometry, draw budget.
const SHIP = preload("res://code/ship.gd")
class Condition:
    var sail := 1.
    var helm := 1.
    func steering_factor(): return helm
    func stage(score:float)->int:
        return 0 if score>.9 else (1 if score>.65 else (2 if score>.25 else 3))
var errors:=0
var samples:=0
func ck(ok:bool,why:String):
    if not ok:
        errors+=1
        if errors<15:printerr(why)
func _initialize(): call_deferred("run")
func area(m:ArrayMesh)->float:
    var a:=m.surface_get_arrays(0)
    var u:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
    var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
    var total:=0.
    for i in range(0,ix.size(),3):
        var p:=u[ix[i]]; var q:=u[ix[i+1]]; var r:=u[ix[i+2]]
        total+=absf((q-p).cross(r-p))*.5
    return total
func run():
    var b:=SHIP.new();root.add_child(b)
    var base:ArrayMesh=b.cloth_grid
    var condition:=Condition.new()
    var previous:=1.01
    var area_curve:=[]
    var c0:=b.get_child_count()
    for sf in [1.,.84,.54,.18]:
        condition.sail=sf;condition.helm=sf if sf>.25 else 0.
        b.apply_damage(condition)
        var cloth:ArrayMesh=b.masts[0].main.mesh.mesh
        var a:=area(cloth);area_curve.append(snappedf(a,.0001))
        ck(a>0. and a<previous,"Sail did not visibly lose cloth")
        previous=a
        for angle in [-1.,0.,1.]:
            b.update_ship(1.7,.91,signf(angle),angle,.3,1.,1.)
            ck(absf(b.rudder_blade.rotation.y-b.MAX_RUDDER_ANGLE*condition.helm)<.00001,"Blade ignores steering failure/double-applies factor")
            for mast in b.masts:
                ck((mast.main.mesh.mesh==base)==(sf>.90),"Healthy mesh not preserved/damage invisible")
                ck(mast.main.mesh.mesh.get_surface_count()==1,"Damage adds sail draw calls")
            ck(null!=b.jibs[0].sail.mesh.mesh,"Lost entire rig, not a torn sail")
        b.apply_damage(condition)
        ck(b.masts[0].main.mesh.mesh==cloth,"Allocated the same damage stage twice")
    ck(area_curve[3]>.1 and area_curve[3]<.31,"Failed sail not ragged remnants")
    ck(absf(float(b.masts[0].main.material.get_shader_parameter("side")))<.05,"Failed sail still takes full pressure")
    condition.sail=1.;condition.helm=1.;b.apply_damage(condition)
    ck(b.masts[0].main.mesh.mesh==base and b.jibs[1].sail.mesh.mesh==base,"Repair/reset did not restore original cloth")
    b.set_rig_quality(0); ck(not b.masts[0].boom_jaws.visible,"Economy submits added geometry")
    b.set_rig_quality(1); ck(b.masts[0].boom_jaws.visible,"Close-up boom group stays hidden")
    var pole_gap:=INF;var cross_gap:=INF;var shroud_gap:=INF
    var rigs:=[]
    for mi in 2:
        var ma=b.masts[mi]
        var meshes:Array=ma.boom_jaws.find_children("*","MeshInstance3D",true,false)
        ck(meshes.size()==1,"Expected one consolidated fitting")
        var o:=meshes[0] as MeshInstance3D
        ck(o.visibility_range_end==28.,"Long-range boom details not culled")
        var verts:=PackedVector3Array()
        for su in o.mesh.get_surface_count():
            var ary:Array=o.mesh.surface_get_arrays(su)
            for v:Vector3 in ary[Mesh.ARRAY_VERTEX]:
                verts.append(ma.boom_jaws.to_local(o.to_global(v)))
        rigs.append(verts)
    for boom:float in [-1.38,-1.,-.6,0.,.6,1.,1.38]:
        for trim:float in [0.,.12,.28,.49,.62,.72,1.]:
            for weather:float in [0.,1.]:
                b.update_ship(11.,trim,signf(boom),boom,0.,0.,weather)
                for mi in 2:
                    var m=b.masts[mi]
                    var head:float=[14.75,12.93][mi]
                    var gear:Transform3D=m.mount.transform*m.boom_jaws.transform
                    var centre:Vector3=m.boom_mesh.transform*Vector3(0.,float(b.RIG[mi][1])-.099,0.)
                    var heel:Vector3=m.boom_jaws.position
                    ck(heel.distance_to(centre)<.0001,"Jaw pivot not seated on the existing boom")
                    var bail:Vector3=m.boom_jaws.transform*b.TACK_BAIL
                    ck(bail.distance_to(m.tack_lashing.position-m.tack_lashing.basis.y*.5)<.0001,"Tack lashing misses bail")
                    ck(m.foot.distance_to(m.tack_lashing.position+m.tack_lashing.basis.y*.5)<.0001,"Tack lashing detached from sail")
                    var wires:=[]
                    for ss:float in [-1.,1.]:
                        for j in 4:
                            var dz:float=-.201+j*.492
                            var af:Vector3=b._rail(m.mount.position.z+dz,ss)
                            af.x*=1.035; af.y-=.35; af.z-=m.mount.position.z
                            wires.append([af,Vector3(.1*ss,head,0)])
                    for v:Vector3 in rigs[mi]:
                        var p:=gear*v; p.z-=m.mount.position.z
                        var radius:=lerpf(.211,.139,clampf((p.y-1.42)/(head-1.42),0.,1.))
                        var j:=clampi(roundi((p.y-2.09)/(head-2.15)*13.),0,13)
                        if absf(p.y-(2.09+(head-2.15)*j/13.+.036))<.037:
                            radius=maxf(radius,.222-j*.0051)
                        pole_gap=minf(pole_gap,Vector2(p.x,p.z).length()-radius)
                        if absf(p.x)<.675 and absf(p.z)<.367:
                            cross_gap=minf(cross_gap,(head-.198)-p.y)
                        if absf(p.x)<1.23 and absf(p.z)<.083:
                            cross_gap=minf(cross_gap,(head-.272)-p.y)
                        if weather==0. and trim in [0.,1.]:
                            for w in wires:
                                shroud_gap=minf(shroud_gap,p.distance_to(Geometry3D.get_closest_point_to_segment(p,w[0],w[1]))-.0225)
                    samples+=1
    ck(pole_gap>.0,"Boom jaw intersects the actual tapered mast/bands")
    ck(cross_gap>.0,"Boom jaw intersects spreader/platform")
    ck(shroud_gap>.0,"Boom jaw intersects standing shrouds")
    ck(b.get_child_count()==c0,"Per-frame node leak")
    print("FOUNDATION SHIP: ",samples," mast states; main cloth UV area ",area_curve,"; min jaw clearance mast / trees / shrouds m ",snappedf(pole_gap,.001)," / ",snappedf(cross_gap,.001)," / ",snappedf(shroud_gap,.001),"; failures ",errors)
    b.queue_free();await process_frame;await process_frame;quit(0 if errors==0 else 1)
