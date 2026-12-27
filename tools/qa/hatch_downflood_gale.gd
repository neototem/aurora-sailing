extends SceneTree
## Real public drive loop, authored ocean/buoyancy and weather transition. The
## paired station branch separately verifies E/B+A, F9 and visual state ownership.
var errors:=0
func ck(v:bool,msg:String):
	if not v:errors+=1;printerr("HATCH_GALE: ",msg)
func _initialize():call_deferred("run")
func run():
	var game=load("res://main.tscn").instantiate();root.add_child(game);game.set_process(false)
	var nav=game.nav;var d=nav.damage
	game.action("weather2");d.set_hatch_target(true)
	var hatch:=0.;var seam:=0.;var peak:=0.;var wet:=0;var first:=-1;var first_hull:=0.;var residual:=0.
	var dt:=float(game.FIXED)
	for i in 60*45:
		var heading:float=nav.wind_dir+PI-.70
		var turn:=clampf(1.5*angle_difference(nav.heading,heading)-3.*nav.yaw_rate,-1.,1.)
		game.drive(dt,turn,0.)
		hatch+=d.last_hatch_flow_m3s*dt;seam+=d.last_breach_flow_m3s*dt
		if d.last_hatch_flow_m3s>0.:
			if first<0:first=i;first_hull=d.hull
			wet+=1;peak=maxf(peak,d.last_hatch_flow_m3s)
		residual=maxf(residual,absf(hatch+seam-d.flood*d.MAX_FLOOD_M3))
	ck(wet>0 and first_hull==1. and peak>0.,"natural contact did not admit through an intact vessel")
	ck(residual<1e-8,"retained water not explained by actual net exchanges")
	print("HATCH_GALE secs=",2700*dt," first_s=",first*dt," hull_at_first=",first_hull," wet_ticks=",wet," seam_m3=",seam," hatch_m3=",hatch," peak_m3s=",peak," retained_m3=",d.flood*d.MAX_FLOOD_M3," balance_error_m3=",residual)
	for voice in game.sound.voices.values():voice.stop()
	game.queue_free();await process_frame;await create_timer(.1).timeout;quit(int(errors>0))
