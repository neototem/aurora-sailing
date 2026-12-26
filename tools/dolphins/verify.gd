extends SceneTree
## Run after importing the art. From the native project directory use
## godot --headless --path . --script res://tools/dolphins/verify.gd

const Pod := preload("res://code/fauna/dolphins.gd")
const Ocean := preload("res://code/ocean.gd")
const Nav := preload("res://code/navigation.gd")

var pod := Pod.new()
var water := Ocean.new()
var camera := Camera3D.new()
var nav := Nav.new()
var errors: Array[String] = []
var events := 0
var min_hull := INF
var min_peer := INF
var max_speed := .0
var peak := -INF
var samples := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	if not ok and message not in errors:
		errors.append(message)


func on_contact(pos: Vector3, velocity: Vector3, spread: float, kind: String) -> void:
	events += 1
	check(kind == "dolphin" and spread >= .7 and spread <= 1.6, "invalid contact")
	check(velocity.is_finite() and velocity.length() <= 17.0, "invalid splash velocity")
	check(absf(water.surface(pos.x, pos.z) - pos.y) < .002, "splash off displaced surface")


func run() -> void:
	root.add_child(water)
	root.add_child(camera)
	root.add_child(pod)
	pod.setup(water)
	pod.surface_event.connect(on_contact)
	nav.select_weather(0, true)
	water.advance(nav.time, nav.sea)
	pod.step(.1, nav, camera, .0, 2)
	check(pod.bodies().is_empty() and pod.target() == Vector3.INF, "premature encounter")
	for node in pod.get_children():
		check(not node.visible and node.layers == 4 and node.mesh.get_surface_count() == 1,
				"mesh visibility, render layer or surface count")

	# Ride both shoulders, rebase during a jump, tack, stop, then resume
	# into rough seas. Retain individual identities through camera changes.
	var dt := 1.0 / 30.0
	var port := false
	var starboard := false
	var rebased := false
	var departed := false
	var last: Array[Vector4] = []
	for frame in 30 * 65:
		var t := frame * dt
		if t < 12.0:
			nav.advance(dt, 0.0, 0.0)
		elif t < 26.0:
			nav.advance(dt, 1.0 if t < 19.0 else -1.0, 0.0)
		elif t < 34.0:
			nav.speed = 0.0
			nav.time += dt
		else:
			if frame == 30 * 34:
				nav.select_weather(2)
			nav.advance(dt, sin(t * .53), 0.0)
		water.advance(nav.time, nav.sea)
		pod.set_encounter(t < 58.0, 46)
		pod.step(dt, nav, camera, float(t > 32.0), 2 if t < 27.0 else 0)
		var now := pod.bodies()
		if now.is_empty():
			departed = true
			check(t >= 62.0 and pod.target() == Vector3.INF, "departure or stale camera target")
			continue
		check(not departed and now.size() >= 3 and now.size() <= 6, "pod continuity or size")
		check(pod.target().distance_to(Vector3(now[0].x, now[0].y, now[0].z)) < .001,
				"unstable lead animal")
		for i in now.size():
			var p := now[i]
			check(p.is_finite() and p.w > 2.0 and p.w < 3.1, "invalid animal")
			var delta := Vector2(p.x, p.z) - nav.pos
			var along := delta.dot(nav.fwd)
			var abeam := delta.dot(nav.side)
			min_hull = minf(min_hull, Vector2(along / 13.7, abeam / 5.1).length())
			var relative_y: float = p.y - water.surface(p.x, p.z)
			if t < 12.0:
				peak = maxf(peak, relative_y)
				if along > 11.0 and along < 20.0 and absf(abeam) < 7.0 and relative_y > .25:
					port = port or abeam < 0.0
					starboard = starboard or abeam > 0.0
			for k in i:
				var diff := p - now[k]
				min_peer = minf(min_peer, Vector3(diff.x, diff.y, diff.z).length())
			if not last.is_empty():
				var d := p - last[i]
				max_speed = maxf(max_speed, Vector3(d.x, d.y, d.z).length() / dt)
			samples += 1
		if not rebased and peak > .55:
			var shift := Vector2(1000.0, -1000.0)
			var old := pod.target()
			pod.translate_domain(shift)
			water.translate_domain(shift)
			nav.pos -= shift
			var translated := pod.bodies()
			check((old - Vector3(shift.x, 0.0, shift.y)).distance_to(pod.target()) < .0002,
					"camera anchor jumped on rebase")
			for i in now.size():
				check((now[i] - Vector4(shift.x, 0.0, shift.y, 0.0)).distance_to(translated[i]) < .0002,
						"body jumped on rebase")
			now = translated
			rebased = true
		if frame == 105:
			var pose: Transform3D = pod.get_child(0).transform
			var before := events
			for k in 12:
				camera.position += Vector3(40.0, 50.0, .0)
				pod.step(.0, nav, camera, 1.0, 0)
			check(now == pod.bodies() and pose == pod.get_child(0).transform and before == events, "pause")
		last = now
	check(port and starboard and peak > .75 and peak < 2.4, "paired bow breaches")
	check(min_hull > .999 and min_peer > 1.3 and max_speed < 14.0, "clearance or continuity")
	check(rebased and departed and events >= 16 and events % 2 == 0, "missing water crossings")
	for node in pod.get_children():
		check(not node.visible, "lingering mesh")

	# Deactivating mid-flight must let the arc finish and the pod swim away.
	nav.select_weather(0, true)
	var stopped := false
	var previous := events
	for frame in 30 * 11:
		nav.advance(dt, 0.0, .0)
		water.advance(nav.time, nav.sea)
		pod.set_encounter(not stopped, 5)
		pod.step(dt, nav, camera, .0, 1)
		if not stopped and events > previous:
			stopped = true
			pod.set_encounter(false, 5)
			check(pod.target().is_finite(), "disappeared during jump")
	check(stopped and events >= previous + 2 and events % 2 == 0 and pod.bodies().is_empty(),
			"interrupted jump did not finish")
	print("TURSIOPS samples=%d contacts=%d bow_apex=%.3fm hull_radius=%.4f peer=%.2fm speed=%.2fm/s" %
			[samples, events, peak, min_hull, min_peer, max_speed])
	for error in errors:
		printerr("FAIL ", error)
	pod.free()
	camera.free()
	water.free()
	await process_frame
	quit(int(not errors.is_empty()))
