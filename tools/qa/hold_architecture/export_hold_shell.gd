extends SceneTree
## Offline analysis only: flatten actual baked Godot mesh triangles to little-endian f32 xyz.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1:
		printerr("Pass output binary path after --"); quit(2); return
	var out:=FileAccess.open(args[0],FileAccess.WRITE)
	if not out: printerr("cannot open triangle dump"); quit(2);return
	var mesh:Mesh=load("res://art/ship.res")
	for s in mesh.get_surface_count():
		var a:=mesh.surface_get_arrays(s)
		var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var i:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		var flat:=PackedFloat32Array()
		for j in (v.size() if i.is_empty() else i.size()):
			var p:Vector3=v[j if i.is_empty() else i[j]]
			flat.append(p.x);flat.append(p.y);flat.append(p.z)
		out.store_buffer(flat.to_byte_array())
	out.close()
	quit()
