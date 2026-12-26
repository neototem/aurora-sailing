extends SceneTree
## Real scene, actual sail failure and fitted foredeck; dummy renderer is legal
## for geometry and time tests only, never for visual/GPU certification.
const SHIP=preload("res://code/ship.gd")
const DAMAGE=preload("res://code/ship_damage.gd")
var failures:=0
var checks:=0
var max_stretch:=0.
var min_drop:=100.
var resting:=0
func ck(ok:bool,msg:String):
    checks+=1
    if not ok:
        failures+=1
        if failures<19:printerr("CLEW: ",msg)
func _initialize():call_deferred("run")
func run():
    var scene=load("res://main.tscn").instantiate();root.add_child(scene)
    scene.set_process(false)
    var ship=scene.ship
    var d=scene.nav.damage
    var n0:int=ship.get_child_count()
    var t:=0.
    var maximum:=0.
    for _frame in 18000:
        # A deliberately severe controlled sail load applied to the actual
        # damage owner; below is an actual user-entry presentation linkage.
        d.sample_rig(1.,23.,.75,.92,.20)
        d.step(scene.nav,1./60.)
        ship.apply_damage(d);ship.update_ship(t,1.,.9,.55,1.,0.,.9)
        t+=1./60.
        if d.stage(d.sail)==3:break
    ck(d.drive_factor()==0. and d.stage(d.sail)==3,"failed rig not reached")
    var released:=[]
    for j in ship.jibs:
        ck(j.loose_root.visible and not j.thimble.visible and not j.sheets[0].visible and not j.sheets[1].visible,"original floating gear remains")
        ck(j.recovered.instance_count==12 and j.corner.get_child_count()>0,"missing geometry")
        ck(j.cord[6].distance_to(j.thimble.position)<.0001,"corner teleported on tear")
        released.append(j.cord[6])
    for frame in 300:
        ship.update_ship(t+frame/60.,1.,-.9,-.91,-1.,0.,1.)
        for i in 3:
            var j=ship.jibs[i]
            ck(j.cord[0].distance_to(ship._jib_lead(i,1.))<.00001 and j.cord[-1].distance_to(ship._jib_lead(i,-1.))<.00001,"fairlead moved")
            for n in j.lengths.size():
                var a:Vector3=j.cord[n];var b:Vector3=j.cord[n+1]
                ck(a.is_finite() and b.is_finite(),"bad coordinate")
                maximum=maxf(maximum,absf(a.distance_to(b)-j.lengths[n])/j.lengths[n])
            ck(j.corner.position.distance_to(j.cord[6])<.00001,"eye leaves sheet ends")
    max_stretch=maximum
    for i in 3:
        var j=ship.jibs[i]
        min_drop=minf(min_drop,released[i].y-j.cord[6].y)
        var p:Vector3=j.cord[6]
        var contact:float=ship._foredeck_top(p)
        if absf(contact+ship.SHEET_RADIUS_JIB-p.y)<.06:resting+=1
        print("JIB ",i," start ",released[i]," rests ",p," foredeck top ",contact," drop ",released[i].y-p.y)
        var frozen=j.cord.duplicate()
        ship.update_ship(t+299./60.,.15,.99,1.22,.5,0.,1.)
        ck(frozen==j.cord,"paused clock advanced a free eye")
    ck(min_drop>1.,"torn thimbles still hang at previous clew")
    ck(resting>=1,"no eye reaches the real hull/foredeck field")
    ck(maximum<.075,"line length stretches excessively: "+str(maximum))
    d.reset();ship.apply_damage(d);ship.update_ship(t+6.,1.,.75,.31,1.,0.,.4)
    for j in ship.jibs:
        ck(j.thimble.visible and j.sheets[0].visible and not j.loose_root.visible,"repair didn't re-reeve the original rig")
    ck(ship.get_child_count()==n0,"new per-frame root nodes")
    var replay:=[]
    for fps in [30,60,120]:
        d.reset();ship.apply_damage(d);ship.update_ship(1.,1.,.9,.55,1.,0.,.9)
        d.sail=0.;ship.apply_damage(d)
        for frame in 3*fps+1:ship.update_ship(1.+float(frame)/fps,1.,.9,.55,1.,0.,.9)
        replay.append(ship.jibs[0].cord.duplicate())
    for i in 13:
        ck(replay[0][i].distance_to(replay[1][i])<.002 and replay[0][i].distance_to(replay[2][i])<.002,"30/60/120 Hz differ")
    # Retained segments remain continuous while tacking/rebasing on both sides.
    var sweep_error:=0.;var sweep_total:=0.;var poses:=0
    for tack:float in [-1.,1.]:
        for heel:float in [-.48,0.,.48]:
            ship.rotation=Vector3(.10,-.71,heel)
            ship.position=Vector3(240.,1.,-170.)
            d.reset();ship.apply_damage(d);ship.update_ship(1.,1.,tack,1.17*tack,1.,0.,1.)
            d.sail=0.;ship.apply_damage(d)
            var cpu0:=Time.get_ticks_usec()
            for f in 301:
                ship.update_ship(2.+float(f)/60.,1.,-tack,-1.05*tack,1.,0.,1.)
                for k in 3:
                    var hj=ship.jibs[k];var wanted:=0.;var actual:=0.
                    for n in hj.lengths.size():
                        var dist:float=hj.cord[n].distance_to(hj.cord[n+1])
                        sweep_error=maxf(sweep_error,absf(dist-hj.lengths[n])/hj.lengths[n])
                        wanted+=hj.lengths[n];actual+=dist
                    sweep_total=maxf(sweep_total,absf(actual-wanted)/wanted)
                    ck(hj.cord[0].is_equal_approx(ship._jib_lead(k,1.)),"heel/rebase detached fairlead")
            print("TACK ",tack," HEEL ",heel," geometry+QA loop ms/tick ",snappedf((Time.get_ticks_usec()-cpu0)/301000.,.001))
            poses+=1
    print("Heel/tack range: ",poses," max individual relative error ",snappedf(sweep_error,.001)," max total length error ",snappedf(sweep_total,.001))
    ck(sweep_error<.16 and sweep_total<.045,"contact-length budget exceeded on tack/heel sweep")
    ship.rotation=Vector3.ZERO;ship.position=Vector3.ZERO
    d.reset();ship.apply_damage(d);ship.update_ship(11.,0.,.8,.2,.2,.8,0.)
    d.sail=0.;ship.apply_damage(d);ship.update_ship(12.,1.,.8,.2,.2,.8,0.)
    for j in ship.jibs:ck(j.stowed and not j.loose_root.visible and j.last_set<.045,"furled corner teleported off the stay")
    # No direct condition forcing in this final route: ship poses, optics,
    # physical wind, sailing loss and gear release all flow through game.drive.
    d.reset();ship.apply_damage(d)
    var nav=scene.nav
    nav.select_weather(2,true);nav.trim=1.;nav.canvas=1.
    scene.water.advance(nav.time,nav.sea);nav.buoyancy(0.,scene.water.surface)
    var broke_at:=-1.;var at_break:=[]
    for f in 30*85:
        var goal:float=nav.wind_dir+PI-1.35
        var helm:=clampf(1.5*angle_difference(nav.heading,goal)-3.*nav.yaw_rate,-1.,1.)
        scene.drive(1./30.,helm,0.)
        if nav.damage.stage(nav.damage.sail)==3 and broke_at<0.:
            broke_at=nav.time
            for j in ship.jibs:at_break.append(j.corner.position)
    ck(broke_at>0. and d.drive_factor()==0. and at_break.size()==3,"real over-canvassed gale did not release all three exposed corners")
    if at_break.size()==3:
        for i in 3:
            var j=ship.jibs[i]
            ck(j.loose_root.visible and j.cord[6].distance_to(at_break[i])>.75,"actual voyage left the sheets suspended")
        var frozen_cord=ship.jibs[0].cord.duplicate()
        scene.action("pause");scene._process(.1);scene._process(.1)
        nav.pos+=Vector2(1060.,-994.);scene.recenter()
        ck(ship.jibs[0].cord==frozen_cord,"pause or origin change advanced the fallen rig")
        scene.action("repair")
        ck(not ship.jibs[0].loose_root.visible and ship.jibs[0].thimble.visible,"paused practice repair failed to restore rig")
    print("ACTUAL GAME GALE: release at ",snappedf(broke_at,.01)," s; 2550 presentation frames / 5100 fixed steps")
    print("IMMERSION CLEW: ",checks," checks; min downward travel ",snappedf(min_drop,.001)," m, ",resting,"/3 landed eyes; max relative segment error ",snappedf(max_stretch,.001),"; ",failures," failure(s)")
    scene.queue_free();await process_frame;await process_frame;quit(1 if failures else 0)
