extends SceneTree
## Export actual Godot-coordinate bow triangles to the offline Blender fitter.
func _init()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1:printerr("Expected destination .f32 path");quit(1);return
	var raw:=PackedVector3Array()
	var ship:ArrayMesh=load("res://art/ship.res")
	for i in ship.get_surface_count():
		var a:=ship.surface_get_arrays(i)
		var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		for j in range(0,idx.size(),3):
			var p:=v[idx[j]];var q:=v[idx[j+1]];var r:=v[idx[j+2]]
			if maxf(p.z,maxf(q.z,r.z))< -10.35 or minf(p.z,minf(q.z,r.z))> -7. or minf(p.y,minf(q.y,r.y))>3.07:continue
			raw.append(p);raw.append(q);raw.append(r)
	var f:=FileAccess.open(args[0],FileAccess.WRITE)
	f.store_buffer(raw.to_byte_array());f.close()
	print("bow reference triangles ",raw.size()/3);quit()
