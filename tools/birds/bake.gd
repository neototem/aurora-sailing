extends SceneTree
## Convert the Blender vertex stream into two indexed Godot ArrayMeshes.
func _init() -> void:
	var src := FileAccess.open("res://tools/birds/albatross.meshdata",FileAccess.READ)
	if src==null:
		push_error("Run albatross.py in Blender first.")
		quit(1)
		return
	for model in ["bird_albatross","bird_albatross_far"]:
		var count:=src.get_32()
		var length:=src.get_32()
		var floats:=src.get_buffer(count*52).to_float32_array()
		var xyz:=PackedVector3Array()
		var normals:=PackedVector3Array()
		var uv:=PackedVector2Array()
		var rig:=PackedVector2Array()
		var tint:=PackedColorArray()
		for i in count:
			var offset:=i*13
			xyz.push_back(Vector3(floats[offset],floats[offset+1],floats[offset+2]))
			normals.push_back(Vector3(floats[offset+3],floats[offset+4],floats[offset+5]))
			uv.push_back(Vector2(floats[offset+6],floats[offset+7]))
			rig.push_back(Vector2(floats[offset+8],floats[offset+9]))
			tint.push_back(Color(floats[offset+10],floats[offset+11],floats[offset+12]))
		var arrays:=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=xyz
		arrays[Mesh.ARRAY_NORMAL]=normals
		arrays[Mesh.ARRAY_TEX_UV]=uv
		arrays[Mesh.ARRAY_TEX_UV2]=rig
		arrays[Mesh.ARRAY_COLOR]=tint
		arrays[Mesh.ARRAY_INDEX]=src.get_buffer(length*4).to_int32_array()
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var err:=ResourceSaver.save(mesh,"res://art/fauna/"+model+".res",ResourceSaver.FLAG_COMPRESS)
		if err!=OK:
			push_error(error_string(err))
			quit(1)
			return
		print(model,": ",count," vertices, ",length/3," triangles")
	quit()
