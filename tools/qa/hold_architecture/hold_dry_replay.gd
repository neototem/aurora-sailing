extends SceneTree
## Infinitesimal flat-water release on the game's own stock roll integrator.
const NAV=preload("res://code/navigation.gd")
func _initialize()->void:
	for hz in [60.,240.,960.]:
		var n=NAV.new(); var dt:float=1./hz
		var sea:=func(_x,_z):return 0.
		n.buoyancy(0.,sea);n.attitude.z=.001
		var crossings:Array[float]=[];var p:float=n.attitude.z
		for j in int(10.*hz):
			n.buoyancy(dt,sea)
			var q:float=n.attitude.z
			if p*q<0.:
				crossings.append((j+p/(p-q))*dt)
			p=q
		if crossings.size()<3: printerr("insufficient dry zero crossings");quit(1);return
		var period:float=crossings[2]-crossings[0]
		var expected:float=TAU/(NAV.BASIS_FREQ.z*sqrt(1.-NAV.DAMPING.z**2))
		print("dry zero-crossing period s @",hz,"Hz: ",period," stock analytic damped ",expected)
		if absf(period-expected)>.11: quit(1);return
	quit()
