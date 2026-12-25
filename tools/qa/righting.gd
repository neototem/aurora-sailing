extends SceneTree
## Run after importing the same checkout:
## godot --headless --path . --script res://tools/qa/righting.gd
const NAV = preload("res://code/navigation.gd")
var errors := 0
var cases := 0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		if errors <= 10: printerr(message)
func _run() -> void:
	# A fixed transverse wave slope generates a known roll load. The
	# exact static balance should preserve small heels and resist large ones.
	for angle: float in [-1.2, -.65, -.1, .0, .1, .65, 1.2]:
		for load: float in [-.6, .0, .6]:
			var nav = NAV.new()
			nav.heading = .0
			nav.fwd = Vector2(0.,-1.)
			nav.side = Vector2(1.,0.)
			nav._heel = load
			var plane := func(x: float, _z: float) -> float:
				return tan(angle) * x
			nav.buoyancy(0., plane)
			var theta: float = nav.attitude.z
			var balance: float = theta * (1.0 + nav.ROLL_RIGHTING_CUBIC * theta * theta)
			var plane_load := .701 * angle + load
			check(absf(balance - (plane_load)) < .0001, "Wrong equilibrium")
			check(absf(theta) <= absf(plane_load) + .00001, "Righting arm amplified steady heel")
			var abs_load := absf(plane_load)
			if abs_load < .14:
				check(absf(theta - (plane_load)) < .004, "Small angles distorted")
			else:
				check(absf(theta) < deg_to_rad(58.), "Large equilibrium heel excessive")
			# A wave crosses from one beam to the other. Implicit damping
			# should return smoothly to the opposite equilibrium at any step.
			nav._heel = -load
			var other := func(x: float, _z: float) -> float:
				return -tan(angle) * x
			for dt: float in [1./120., 1./60., 1./30., .18]:
				var elapsed := .0
				while elapsed < 9.0:
					nav.buoyancy(dt, other)
					check(nav.attitude.is_finite() and nav.motion.is_finite(), "Nonfinite wave response")
					check(absf(nav.attitude.z) < deg_to_rad(70.), "Unstable transient heel")
					elapsed += dt
				check(absf(nav.attitude.z + theta) < .002, "Failed to settle at opposing load")
				cases += 1
	print("RIGHTING_REGRESSION cases=",cases," failures=",errors)
	quit(0 if errors == 0 and cases == 84 else 1)
