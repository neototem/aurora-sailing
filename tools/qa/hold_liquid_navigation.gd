extends SceneTree
## Same script runs on an archived baseline with -- --dry-reference. Compare
## both digests using the same engine/platform; no cross-platform hash promise.
const NAV=preload("res://code/navigation.gd")
var checks:=0; var failures:=0
func check(ok:bool, msg:String) -> void:
	checks+=1
	if not ok: failures+=1; if failures<10: printerr(msg)

func replay(rate:int, fill:float, record_dry:bool) -> Dictionary:
	var n=NAV.new()
	n.speed=0.;n.heading=0.;n.side=Vector2.RIGHT;n.fwd=Vector2(0.,-1.)
	n.damage.flood=fill
	var flat:=func(_x,_z):return 0.
	n.buoyancy(0.,flat)
	var state:=[0.]
	var plane:=func(x:float,z:float)->float:
		var t:float=state[0]
		return sin(.7*t)*.144*x+.12*sin(.8*t+.4*z)+.04*sin(2.8*t-.6*x)
	var trace:=PackedFloat64Array()
	var keyframes:=[]
	for j in range(1,rate*90+1):
		var t:=float(j)/rate; state[0]=t
		n._heel=.30*sin(.27*t)+.11*sin(.83*t)
		n.buoyancy(1./rate,plane)
		if record_dry:
			for d in [n.attitude.x,n.attitude.y,n.attitude.z,n.motion.x,n.motion.y,n.motion.z,n.impact,n.depth_at_stem]:
				trace.append(d)
		if j%(rate/10)==0: keyframes.append(n.attitude.z)
	if record_dry:
		var hash:=HashingContext.new()
		hash.start(HashingContext.HASH_SHA256)
		hash.update(trace.to_byte_array())
		return {"hash":hash.finish().hex_encode(),"steps":rate*90}
	return {"keyframes":keyframes}
func run()->void:
	var dry_hashes:=[]
	for r in [30,60,120]:dry_hashes.append(replay(r,0.,true).hash)
	print("HOLD_DRY_TRACE 18900 steps/all_axes=",dry_hashes)
	if "--dry-reference" in OS.get_cmdline_user_args():quit();return
	# Compare directly against the historical #81 experiment's same forcing.
	for sign_ in [-1.,1.]:
		var matched:=[]
		for fill in [0.,.5,1.]:
			var n=NAV.new()
			n.speed=0.;n.heading=0.;n.side=Vector2.RIGHT;n.fwd=Vector2(0.,-1.);n.damage.flood=fill
			var f:=func(x,_z):return sign_*.16*x
			var load_angle:float=sign_*(.30+.701*atan(.16))
			n._heel=sign_*.30
			n.buoyancy(0.,f)
			var start:float=n.attitude.z
			for j in 1800:n.buoyancy(1./60.,f)
			var a:float=n.attitude.z
			check(absf(start-a)<.00001,"initial/settled mismatch")
			var loss:Vector2=n.damage.hold_roll_loss(a)
			check(absf(a*(1.+n.ROLL_RIGHTING_CUBIC*a*a)-loss.x-load_angle)<.00001,"wrong signed static balance")
			check(absf(n.attitude.x-n.damage.draft_offset())<.00002,"unchanged heave equilibrium")
			matched.append(rad_to_deg(a))
			n._heel=0.
			var flat:=func(_x,_z):return 0.
			for j in 1500:n.buoyancy(1./60.,flat)
			check(absf(n.attitude.z)<.000001 and absf(n.motion.z)<.000001,"no phantom free list")
		check(sign_*matched[1]>sign_*matched[0]+2.,"liquid effect missing")
		print("CAPTIVE dry/38/76_m3 deg=",matched)
	var prev:=[]
	for rate in [30,60,120]:
		var samples:Array=replay(rate,.5,false).keyframes
		if not prev.is_empty():
			var maxdiff:=0.;var sq:=0.
			for i in samples.size():
				var e:=rad_to_deg(absf(samples[i]-prev[i]));maxdiff=maxf(maxdiff,e);sq+=e*e
			var rms:=sqrt(sq/samples.size())
			print("ROLL_REPLAY common_t 90s rate=",rate," peak_delta_deg=",maxdiff," rms_deg=",rms)
			check(maxdiff<.45 and rms<.20,"cadence-sensitive buoyancy response")
		prev=samples
	print("HOLD_LIQUID_NAV checks=",checks," failures=",failures);quit(1 if failures else 0)
func _initialize()->void:call_deferred("run")
