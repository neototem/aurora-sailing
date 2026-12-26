extends SceneTree
## Cheap intact negative control: A and B in the same process, interleaved
## against the same inputs, not in separate process/CPU-frequency windows.
## --path CANDIDATE --script res://tools/qa/working_rig_intact.gd -- --qa
## --rig-reference=/absolute/path/to/[same-base-assets]/code/ship.gd
const BATCH := 240
func _initialize():call_deferred("run")
func run():
    var path:=""
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--rig-reference="):path=arg.trim_prefix("--rig-reference=")
    if path.is_empty():
        # Default suite runs an A/A control on the checked-out ship.
        path="res://code/ship.gd"
    var scripts=[load(path),preload("res://code/ship.gd")]
    var contexts:=[]
    for impl in scripts:
        if impl==null:quit(1);return
        var scene=load("res://main.tscn").instantiate()
        scene.ship.free();scene.ship=impl.new();root.add_child(scene);scene.set_process(false)
        contexts.append(scene)
    for route in ["dry","tack"]:
        var samples:=[PackedFloat64Array(),PackedFloat64Array()]
        for k in 42:
            for turn in 2:
                var side:=(turn+k)%2
                var g=contexts[side];var ship=g.ship;var damage=g.nav.damage
                var elapsed:=0
                for n in BATCH:
                    var t:=float(k*BATCH+n)/60.
                    var storm:=.9 if route=="tack" else .0
                    var boom:=.96*sin(t*.7) if route=="tack" else .55
                    var sail:=.5+.5*cos(t*.62) if route=="tack" else 1.
                    ship.rotation=Vector3(.06*sin(t),0.,.37*cos(t*.55)) if route=="tack" else Vector3.ZERO
                    var clock:=Time.get_ticks_usec()
                    ship.apply_damage(damage);ship.update_ship(t,sail,.84*cos(t*.25),boom,1.,.65*sin(t*.46),storm)
                    elapsed+=Time.get_ticks_usec()-clock
                if k>=2:samples[side].append(float(elapsed)/BATCH)
        for side in 2:samples[side].sort()
        var a:float=.5*(samples[0][19]+samples[0][20]);var b:float=.5*(samples[1][19]+samples[1][20])
        print("INTACT_CONTROL ",route," usec/update %.3f -> %.3f (%+.2f%%)"%[a,b,100.*(b/a-1.)])
    quit()
