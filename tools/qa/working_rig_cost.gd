extends SceneTree
## Matched CPU rig-presentation probe, not a renderer/whole-frame benchmark.
## Run on both revisions with the same official Godot binary and -- --qa.
const COUNT := 240
# Optional Linux-only scheduled CPU time for the full matched probe loop;
# use wall time around apply_damage/update_ship on other platforms.
func scheduled_ns()->int:
    if OS.get_name()!="Linux":return -1
    var f:=FileAccess.open("/proc/thread-self/schedstat",FileAccess.READ)
    if f==null:return -1
    var value:=f.get_line().get_slice(" ",0)
    return value.to_int() if value.is_valid_int() else -1
func _initialize():call_deferred("run")
func run():
    var full:bool="--rig-full-parity" in OS.get_cmdline_user_args()
    var scene=load("res://main.tscn").instantiate();root.add_child(scene);scene.set_process(false)
    var s=scene.ship;var d=scene.nav.damage
    for route in ["dry", "tack", "torn", "mat_pump", "restow"]:
        d.reset();s.apply_damage(d);s.rotation=Vector3.ZERO
        s.update_ship(0.,1.,.8,.55,1.,0.,0.)
        if route=="torn" or route=="mat_pump" or route=="restow":
            if route=="restow":s.update_ship(.01,.4,.8,.55,1.,0.,0.)
            d.sail=0.
            if route=="mat_pump":d.hull=.48;d.mat_progress=.9;d.pump_active=true
            s.apply_damage(d)
        var expected:=3 if route in ["torn","mat_pump"] else (2 if route=="restow" else 0)
        var samples:=PackedInt64Array();var cpu_ns:=PackedInt64Array();var sums:=HashingContext.new();sums.start(HashingContext.HASH_SHA256)
        for k in 7:
            var start_cpu:=scheduled_ns()
            var elapsed:=0
            for n in COUNT:
                var f:=k*COUNT+n
                var t:float=(f+1)/60.
                var storm:=.9 if route!="dry" else .0
                var boom:=.55 if route=="dry" else .96*sin(t*.7)
                var sail:=1. if route!="tack" else .5+.5*cos(t*.62)
                s.rotation=Vector3(.06*sin(t),0.,.37*cos(t*.55)) if route!="dry" else Vector3.ZERO
                if route=="mat_pump":d.pump_phase=fposmod(t*.85,1.)
                var start:=Time.get_ticks_usec()
                s.apply_damage(d);s.update_ship(t,sail,.84*cos(t*.25),boom,1.,.65*sin(t*.46),storm)
                elapsed+=Time.get_ticks_usec()-start
                if f==1:
                    var released:=0
                    for j in s.jibs:
                        if j.loose_root.visible:released+=1
                    if released!=expected:
                        printerr("Wrong released sheet count: ",route," expected ",expected," got ",released);quit(1);return
                if full or f%31==0 or f==7*COUNT-1:
                    for j in s.jibs:
                        for arr in [j.cord,j.old_cord,j.lengths]:
                            if not arr.is_empty():sums.update(arr.to_byte_array())
                        sums.update(var_to_bytes([j.stowed,j.thimble.transform,j.sail.mesh.visible,j.sail.material.get_shader_parameter("clew")]))
                    for m in s.masts:
                        sums.update(var_to_bytes([m.boom_mesh.transform,m.blocks[0].transform,m.blocks[1].transform,m.stays[0].transform,m.tackles[3].transform]))
                    sums.update(var_to_bytes([s.rudder_blade.transform,s.pump_brake.transform,s.pump_link.transform,s.pump_spear.transform,d.pump_phase,d.mat_progress,s._bow_open]))
            var end_cpu:=scheduled_ns()
            if k>0:
                samples.append(elapsed)
                if end_cpu>start_cpu and start_cpu>=0:cpu_ns.append(end_cpu-start_cpu)
        print("WORKING_RIG ",route," usec/240=",samples," ns_loop/240=",cpu_ns," sha256=",sums.finish().hex_encode())
    quit()
