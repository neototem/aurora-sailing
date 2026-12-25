"""Rebuild Aurora's double-sheave sheet block.
blender -b --factory-startup --python tools/blender/sheet_block.py -- --out /tmp/block/kraken_sheet_block.glb --preview /tmp/block/preview.png
Coordinates are metres: Blender +Z is the load axis (Godot +Y).
The origin is the pin centre. One centered mesh, five PBR materials.
"""
import argparse
import math
import sys
from pathlib import Path
import bpy
from mathutils import Vector
from mathutils.noise import noise_vector

args = argparse.ArgumentParser()
args.add_argument("--out", required=True)
args.add_argument("--preview")
opts = args.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
out = Path(opts.out).resolve()
out.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
pi, sin, cos = math.pi, math.sin, math.cos

def finish(label, rgb, metallic, rough):
    m = bpy.data.materials.new(label)
    m.diffuse_color = (*rgb, 1)
    m.use_nodes = True
    p = m.node_tree.nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value = (*rgb, 1)
    p.inputs["Metallic"].default_value = metallic
    p.inputs["Roughness"].default_value = rough
    return m

wood = finish("Oiled elm", (.29,.12,.043), 0, .56)
iron = finish("Blacked steel", (.055,.064,.072), .77, .39)
bronze = finish("Old bronze", (.36,.208,.083), .74, .43)
bright = finish("Burnished pin", (.48,.33,.15), .79, .31)
sheave = finish("Dark lignum vitae", (.089,.058,.025), 0, .37)
# The texture is part of the GLB, not an external or procedural runtime dependency.
im = bpy.data.images.new("Elm longitudinal grain", width=192, height=256, alpha=False)
px = []
for j in range(256):
    v = j / 255
    for i in range(192):
        u = i / 191
        a = noise_vector(Vector((u*3.2,v*1.5,.42)))[0]
        b = noise_vector(Vector((u*15.0,v*2.1,1.17)))[1]
        c = noise_vector(Vector((u*89.0,v*4.9,.64)))[0]
        ring = (.5+.5*sin(2*pi*(u*19 + .47*sin(v*3.8+u*4) + 1.45*a + .38*b)))**6
        pores = max(0,c-.22)*.105
        f = 1.00 - .17*ring + .16*b + .03*c - pores
        px.extend((.53*f, .30*f**1.13, .14*f**1.18, 1))
im.pixels.foreach_set(px)
im.pack()
tex = wood.node_tree.nodes.new("ShaderNodeTexImage")
tex.image = im
wood.node_tree.links.new(tex.outputs["Color"], wood.node_tree.nodes["Principled BSDF"].inputs["Base Color"])

parts = []
def mesh(name, verts, faces, material, smooth=False):
    import bmesh
    m = bpy.data.meshes.new(name)
    m.from_pydata(verts, [], faces)
    m.update()
    b = bmesh.new(); b.from_mesh(m)
    bmesh.ops.recalc_face_normals(b,faces=b.faces[:])
    b.to_mesh(m); b.free()
    m.materials.append(material)
    for f in m.polygons: f.use_smooth = smooth
    o = bpy.data.objects.new(name,m)
    scene.collection.objects.link(o)
    parts.append(o)
    return o

def shell(x, thickness, side):
    # Cambered outside cheek, with eased rim. Three plates enclose two wheels.
    segs=36
    rings=[(-.5,.94),(-.39,.986),(-.22,1),(.22,1),(.39,.986),(.5,.94)]
    vs=[]
    for ax,k in rings:
        for n in range(segs):
            a=2*pi*n/segs
            vs.append((x+thickness*ax, .071*k*sin(a)*(1-.13*cos(a)), .011+.107*k*cos(a)))
    faces=[tuple(reversed(range(segs))),tuple(range((len(rings)-1)*segs,len(rings)*segs))]
    for r in range(len(rings)-1):
        for n in range(segs):
            q=(n+1)%segs
            faces.append((r*segs+n,r*segs+q,(r+1)*segs+q,(r+1)*segs+n))
    o=mesh("Shaped cheek",vs,faces,wood)
    uv=o.data.uv_layers.new(name="Long grain")
    for lp in o.data.loops:
        p=o.data.vertices[lp.vertex_index].co
        uv.data[lp.index].uv=(.5+p.y*5.7 + side*.043+p.x*.32, .48+p.z*3.68+side*.035)
    for poly in o.data.polygons:
        poly.use_smooth=len(poly.vertices)==4
    return o

def lathe(name, x, z, profile, mat, n=36, smooth=True):
    # Revolve a radial section around the axle. Coordinates are axial offset, radius.
    vv=[(x+a, rad*cos(2*pi*i/n),z+rad*sin(2*pi*i/n)) for a,rad in profile for i in range(n)]
    ff=[tuple(reversed(range(n))),tuple(range((len(profile)-1)*n,len(profile)*n))]
    for j in range(len(profile)-1):
        for i in range(n):
            k=(i+1)%n
            ff.append((j*n+i,j*n+k,(j+1)*n+k,(j+1)*n+i))
    obj=mesh(name,vv,ff,mat)
    for f in obj.data.polygons: f.use_smooth=smooth and len(f.vertices)==4
    return obj

def tube(name, pts, radius, mat, cuts=8, loop=False):
    pts=list(map(Vector,pts)); vv=[]; ff=[]
    for i,p in enumerate(pts):
        p0 = pts[(i-1)%len(pts)] if loop or i else p
        p1 = pts[(i+1)%len(pts)] if loop or i+1<len(pts) else p
        tangent=(p1-p0).normalized()
        n=tangent.cross(Vector((1,0,0)))
        if n.length_squared<.001: n=tangent.cross(Vector((0,1,0)))
        n.normalize(); k=tangent.cross(n).normalized()
        for j in range(cuts):
            a=2*pi*j/cuts
            vv.append(tuple(p+radius*(cos(a)*n+sin(a)*k)))
    for i in range(len(pts) if loop else len(pts)-1):
        for j in range(cuts):
            ff.append((i*cuts+j,i*cuts+(j+1)%cuts,((i+1)%len(pts))*cuts+(j+1)%cuts,((i+1)%len(pts))*cuts+j))
    if not loop: ff.extend([tuple(reversed(range(cuts))),tuple(range(len(vv)-cuts,len(vv)))])
    return mesh(name,vv,ff,mat,True)

for side in (-1,1):
    shell(side*.0615,.018,side)
shell(0,.009,0)
for s in (-1,1):
    # Concave running groove on each sheave, not a decorative cylinder.
    lathe("Grooved sheave",s*.030,0,[(-.020,.046),(-.020,.059),(-.017,.064),(-.012,.065),(-.007,.057),(0,.053),(.007,.057),(.012,.065),(.017,.064),(.020,.059),(.020,.046)],sheave)
    lathe("Bronze washer",s*.073,0,[(-.002,.019),(-.001,.021),(.001,.021),(.002,.019)],bronze,28)
    lathe("Hex pin head",s*.0765,0,[(-.003,.014),(-.002,.016),(.002,.016),(.003,.013)],bright,6,False)
    # Outer wrought-iron strap: tapered from axle through the shell crown into the eye.
    vv=[]
    levels=[(0,.0105,.071),(.068,.011,.073),(.098,.009,.073),(.109,.0085,.072),(.12,.008,.060),(.127,.007,.033),(.129,.006,.004)]
    for z,w,h in levels:
        for dx,y in ((-.0017,-w),(.0017,-w),(.0017,w),(-.0017,w)):
            vv.append((s*(h+dx),y,z))
    ff=[(0,1,2,3),tuple(range(len(vv)-4,len(vv)))]
    for j in range(len(levels)-1):
        for i in range(4): ff.append((4*j+i,4*j+(i+1)%4,4*(j+1)+(i+1)%4,4*(j+1)+i))
    mesh("Forged cheek strap",vv,ff,iron)
    for z in (.065,-.065):
        lathe("Peened cheek fastener",s*.0718,z,[(-.0018,.0052),(.0006,.0059),(.0024,.0048),(.0031,.0029)],bright,12)
# Eye plane orthogonal to pulley pin; actual open hole and smooth welded shoulders.
tube("Forged suspension eye",[(0,.019*cos(2*pi*i/36),.143+.024*sin(2*pi*i/36)) for i in range(36)],.0053,iron,10,True)
# Riveted foot tie keeps the cheeks apart and breaks the see-through silhouette.
lathe("Heel tie",0,-.065,[(-.062,.005),(.062,.005)],bronze,12)

bpy.ops.object.select_all(action="DESELECT")
for ob in parts: ob.select_set(True)
bpy.context.view_layer.objects.active=parts[0]
bpy.ops.object.join()
asset=bpy.context.object; asset.name="DoubleSheaveBlock"; asset.data.name="DoubleSheaveBlockMesh"
bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB",use_selection=True,export_yup=True,export_extras=False,export_animations=False)
if opts.preview:
    # Studio is a preview aid only, never part of the exported runtime asset.
    scene.render.engine="CYCLES"; scene.cycles.samples=96; scene.cycles.use_denoising=False
    scene.world=bpy.data.worlds.new("Cool sky");scene.world.use_nodes=True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value=(.31,.36,.43,1)
    scene.world.node_tree.nodes["Background"].inputs[1].default_value=.55
    def look(ob, at): ob.rotation_euler=(Vector(at)-ob.location).to_track_quat("-Z","Y").to_euler()
    def lamp(pos,w,size,rgb):
        bpy.ops.object.light_add(type="AREA",location=pos); ob=bpy.context.object
        ob.data.energy=w; ob.data.shape="DISK"; ob.data.size=size; ob.data.color=rgb;look(ob,(0,0,.03))
    lamp((.38,-.45,.60),6,.44,(1,.88,.75))
    lamp((-.37,.23,.36),6,.4,(.76,.88,1))
    lamp((.35,.4,-.12),1.5,.37,(.95,.93,.87))
    bpy.ops.object.camera_add(location=(.43,-.52,.255)); camera=bpy.context.object
    look(camera,(0,0,.036)); camera.data.type="ORTHO";camera.data.ortho_scale=.335
    scene.camera=camera;scene.render.resolution_x=460;scene.render.resolution_y=520;scene.render.resolution_percentage=100
    scene.render.image_settings.file_format="PNG";scene.render.filepath=str(Path(opts.preview).resolve())
    bpy.ops.render.render(write_still=True)
