extends SceneTree
## Geometry reads only. Run with Godot --headless --path . --script res://tools/qa/wrack_morphology_smoke.gd
const Flora = preload("res://code/marine_flora.gd")
var failures := 0

func check(ok: bool, why: String) -> void:
	if not ok:
		printerr("FAIL: ",why)
		failures += 1

func _initialize() -> void:
	var total_tris := 0
	var bubble_tris := 0
	for form in Flora.FORMS:
		var ages := {}
		var near_anchors := PackedVector3Array()
		for lod in 2:
			var geo := Flora.Morphology.new()
			geo.make(form,lod)
			var anchors := PackedVector3Array()
			for vi in geo.col.size():
				if absf(geo.col[vi].r - .5) < .01 and is_zero_approx(geo.uvs[vi].y) and is_equal_approx(geo.uvs[vi].x,.5):
					anchors.append(geo.pts[vi])
					ages[roundi(geo.col[vi].g*100.)] = true
			if lod == 0:
				near_anchors = anchors
			else:
				check(anchors == near_anchors,"blade roots must survive LOD switch in form %d" % form)
			var inverted := 0
			for t in range(0,geo.idx.size(),3):
				var a := geo.idx[t]
				var b := geo.idx[t+1]
				var c := geo.idx[t+2]
				var sa := (geo.pts[b]-geo.pts[a]).cross(geo.pts[c]-geo.pts[a])
				var normals := geo.nrm[a]+geo.nrm[b]+geo.nrm[c]
				if not sa.is_finite() or sa.length_squared() < 1e-20 or sa.dot(normals) >= 0.:inverted += 1
				total_tris += 1
				if geo.col[a].r > .9:bubble_tris += 1
			check(inverted == 0,"nondegenerate clockwise exterior faces, form %d LOD %d: %d reversed" % [form,lod,inverted])
		check(ages.size() >= 12,"within-raft blade maturity distributions")
	print("wrack morphology: ",total_tris," total / ",bubble_tris," vesicle faces, four near/far pairs, ",failures," failures")
	quit(mini(failures,1))
