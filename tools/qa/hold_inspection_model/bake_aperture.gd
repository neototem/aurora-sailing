extends SceneTree
## Offline surgery: two whole bays of six deck strakes and their caulking.
## Do not re-loft/re-index the hull: retain its packed attributes and every
## triangle outside the opening. Run with official Godot 4.7.2.
const SOURCE := preload("res://art/ship.res")
const OUT := "res://art/hold_inspection_hull.res"
const Z0 := -11.32+29.*21.5/53.
const Z1 := -11.32+31.*21.5/53.
func _init():
	var raw:Array=SOURCE.get("_surfaces")
	var removed:={}
	for s in SOURCE.get_surface_count():
		var tag:=SOURCE.surface_get_name(s)
		if tag not in ["9","0"]:continue
		var a:=SOURCE.surface_get_arrays(s)
		var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		var r:Dictionary=raw[s].duplicate(false)
		var stride:int=r.index_data.size()/ix.size()
		var packed:PackedByteArray=r.index_data
		var out:=PackedByteArray()
		out.resize(packed.size())
		var keep:=0
		for t in range(0,ix.size(),3):
			var m:Vector3=(p[ix[t]]+p[ix[t+1]]+p[ix[t+2]])/3.
			# Never touch a mast, stays, fittings or hull shell. Slight overhang
			# from a boundary caulk/dowel is buried in the solid oak reveal.
			if absf(m.x)<.5161 and m.z>Z0-.00001 and m.z<Z1+.00001 and absf(m.y-1.65)<.035:
				continue
			for i in range(3*stride):
				out[keep*stride+i]=packed[t*stride+i]
			keep+=3
		out.resize(keep*stride)
		r.index_data=out;r.index_count=keep;raw[s]=r
		removed[tag]=(ix.size()-keep)/3
		print("Hatch cut ",tag,": ",removed[tag]," of ",ix.size()/3," triangles")
	if removed["9"]!=24 or removed["0"]<70:push_error("Unrecognised stock deck");quit(1);return
	var variant:=ArrayMesh.new()
	variant.set("_surfaces",raw)
	# Labels are part of the ship's per-finish wet/damage bindings.
	for j in variant.get_surface_count():
		variant.surface_set_name(j,SOURCE.surface_get_name(j))
	var rc:=ResourceSaver.save(variant,OUT,ResourceSaver.FLAG_COMPRESS)
	quit(rc)
