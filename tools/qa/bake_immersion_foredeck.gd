extends SceneTree
## Offline two-dimensional contact field for dropped jib sheets. Cast against the
## original foredeck triangles, rig and windlass. No triangle collider at runtime.
const STEP:=.10
const X:=-6.0
const Z:=-18.0
const NX:=121
const NZ:=162
const BASE:=.50
const QUANT:=.025
var bodies:=0
func _initialize(): call_deferred("run")
func collider(mesh:Mesh,tr:Transform3D):
    if not mesh:return
    var shape:=mesh.create_trimesh_shape()
    if not shape:return
    shape.backface_collision=true
    var body:=StaticBody3D.new()
    var col:=CollisionShape3D.new();col.shape=shape
    body.add_child(col);root.add_child(body);body.transform=tr;bodies+=1
func run():
    collider(preload("res://art/ship.res"),Transform3D.IDENTITY)
    for s in [preload("res://art/foredeck.glb"),preload("res://art/fittings.glb")]:
        var model=s.instantiate();root.add_child(model)
        for node in model.find_children("*","MeshInstance3D",true,false):collider(node.mesh,node.global_transform)
        model.queue_free()
    await physics_frame;await physics_frame
    var space:=root.world_3d.direct_space_state
    var q:=PhysicsRayQueryParameters3D.new();q.hit_back_faces=true
    var h:=PackedByteArray();h.resize(NX*NZ)
    var count:=0
    for j in NZ:
        for i in NX:
            var x:=X+i*STEP;var z:=Z+j*STEP
            q.from=Vector3(x,4.6,z);q.to=Vector3(x,BASE,z)
            var hit:=space.intersect_ray(q)
            if hit.is_empty():continue
            var y:float=hit.position.y
            h[j*NX+i]=clampi(1+ceili((y-BASE)/QUANT),1,255);count+=1
    var data:="# Baked from the actual hull and foredeck by tools/qa/bake_immersion_foredeck.gd.\nextends RefCounted\nconst X:=-6.0\nconst Z:=-18.0\nconst STEP:=.10\nconst NX:=121\nconst NZ:=162\nconst BASE:=.50\nconst QUANT:=.025\nconst BYTES:=\""+Marshalls.raw_to_base64(h.compress(FileAccess.COMPRESSION_DEFLATE))+"\"\n"
    var out:="res://art/immersion_foredeck_contact.gd"
    if OS.get_cmdline_user_args().has("--bake"):
        var f:=FileAccess.open(out,FileAccess.WRITE);f.store_string(data)
    elif data!=FileAccess.get_file_as_string(out):push_error("Rebake needed");quit(1);return
    print("CLEW_BAKE ",bodies," original collider bodies; ",count," supported cells / ",NX*NZ)
    quit()
