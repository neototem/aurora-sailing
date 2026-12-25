extends SceneTree
func _init():
 var f=FileAccess.open("res://tools/hull/aurora.meshdata",FileAccess.READ)
 if f==null:
  push_error("Run node tools/hull/loft.mjs first")
  quit(1)
  return
 for part in f.get_32():
  var what=f.get_buffer(f.get_32()).get_string_from_ascii()
  var mesh=ArrayMesh.new()
  for sub in f.get_32():
   var kind=f.get_32()
   var size=f.get_32()
   var v=f.get_buffer(44*size).to_float32_array()
   var st=SurfaceTool.new()
   st.begin(Mesh.PRIMITIVE_TRIANGLES)
   for i in range(0,v.size(),11):
    st.set_normal(Vector3(v[i+3],v[i+4],v[i+5]))
    st.set_uv(Vector2(v[i+6],v[i+7]))
    st.set_color(Color(v[i+8],v[i+9],v[i+10]))
    st.add_vertex(Vector3(v[i],v[i+1],v[i+2]))
   st.index()
   st.commit(mesh)
   mesh.surface_set_name(sub,str(kind))
  var err=ResourceSaver.save(mesh,'res://art/'+what+'.res',ResourceSaver.FLAG_COMPRESS)
  if err!=OK:
   push_error('Failed to save '+what)
   quit(1)
   return
  print('Baked ',what)
 quit()
