"""Build Aurora's original pintle-hung rudder, in metres.
blender -b -t 1 --factory-startup --python tools/blender/expanse_rudder.py -- art/expanse_rudder.glb
Design axes below are Godot (x starboard, y up, z aft); +z is NOT the hinge.
The existing loft already contains a fixed post (aft face z=9.903 m).
This asset has only the fittings and rudder. The origin is the vertical
hinge at stern station 9.985 m, not the centre of buoyancy of the blade.
"""
import math, sys, bpy, bmesh
from mathutils import Vector
from pathlib import Path
bpy.ops.wm.read_factory_settings(use_empty=True)
out = Path(sys.argv[sys.argv.index("--")+1]).resolve()
def mat(name, col, metallic=0., rough=.5):
    m=bpy.data.materials.new(name); m.diffuse_color=(*col,1)
    m.use_nodes=True; n=m.node_tree.nodes["Principled BSDF"]
    for k,v in [("Base Color",(*col,1)),("Metallic",metallic),("Roughness",rough)]:
        n.inputs[k].default_value=v
    return m
paint = mat("Antifouling red oxblood",(.205,.048,.029),0,.55)
seam = mat("Dark copper bottom",(.141,.033,.022),0,.58)
strap = mat("Patinated rudder bronze",(.186,.113,.057),.59,.48)
pins = mat("Pintle bearing",(.244,.173,.088),.72,.38)
def xyz(v): return (v[0],-v[2],v[1])
def obj(name,pts,faces,material,smooth=False):
    m=bpy.data.meshes.new(name); m.from_pydata([xyz(v) for v in pts],[],faces); m.update()
    bm=bmesh.new(); bm.from_mesh(m); bmesh.ops.recalc_face_normals(bm,faces=bm.faces[:]); bm.to_mesh(m); bm.free()
    m.materials.append(material); o=bpy.data.objects.new(name,m); bpy.context.collection.objects.link(o)
    if smooth:
        for f in m.polygons:f.use_smooth=True
    return o
def ringstack(name,rings,matl,smooth=True):
    k=len(rings[0]); verts=sum(rings,[])
    fs=[tuple(reversed(range(k))),tuple(range(len(verts)-k,len(verts)))]
    for i in range(len(rings)-1):
        for j in range(k): fs.append((i*k+j,i*k+(j+1)%k,(i+1)*k+(j+1)%k,(i+1)*k+j))
    return obj(name,verts,fs,matl,smooth)
def cyl(name,p,q,r,matl,n=14):
    p,q=Vector(p),Vector(q); a=(q-p).normalized(); b=a.cross(Vector((1,0,0)) if abs(a.x)<.8 else Vector((0,1,0))).normalized(); c=a.cross(b)
    return ringstack(name,[[tuple(pos+r*(b*math.cos(2*math.pi*i/n)+c*math.sin(2*math.pi*i/n))) for i in range(n)] for pos in (p,q)],matl)
def group(name,objects):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:o.select_set(True)
    bpy.context.view_layer.objects.active=objects[0]; bpy.ops.object.join()
    g=bpy.context.object; g.name=name; g.data.name=name+"Mesh"
    return g
def width(u):
    # Rounded nose, thick forward third and a narrow but finite trailing edge.
    return .011 + .064*(math.sqrt(u)*(1.-u)*2.72 + .21*(1.-u)**2)
profile=[(-2.085,.069,.56),(-2.05,.065,.72),(-1.96,.049,.85),(-1.68,.042,1.04),
         (-1.28,.042,1.12),(-.83,.042,1.12),(-.54,.042,1.04),(-.33,.044,.88),
         (-.22,.045,.71),(-.19,.052,.56)]
fractions=[0,.033,.095,.19,.34,.52,.74,.91,1.]
rings=[]
for y,z0,z1 in profile:
    chord=z1-z0; edge=[]
    for side,us in [(1,fractions),(-1,list(reversed(fractions)))]:
        for u in us:edge.append((side*width(u),y,z0+chord*u))
    rings.append(edge)
blade=ringstack("RudderBlade",rings,paint); blade.data.materials.append(seam)
# Soft variation across planks, without fake grooves at the joints.
for i,p in enumerate(blade.data.polygons):
    if i>1 and ((i-2)%len(rings[0])) in (5,11):p.material_index=1
moving=[blade]; fixed=[]
# Narrow fixed lugs bridge existing sternpost aft face to the coaxial bearings.
# Pintles pass between the alternating, vertically separated hinge knuckles.
for y in (-.46,-1.56):
    for yy in [y-.059,y+.059]:
        fixed += [cyl("Gudgeon bridge",(0,yy,-.103),(0,yy,-.020),.033,strap),
                  cyl("Gudgeon barrel",(0,yy-.026,0),(0,yy+.026,0),.047,strap)]
    moving += [cyl("Pintle",(0,y-.10,0),(0,y+.107,0),.024,pins),
               cyl("Pintle barrel",(0,y-.027,0),(0,y+.027,0),.042,strap)]
    for side in (-1,1):
        # Forged strap lies on the actual foil, not through its middle.
        zs=[.02,.055,.13,.23,.38,.48]; xs=[.021,.04,.066,.078,.084,.082]
        surf=[]
        for z,x in zip(zs,xs):
            h=.028 if z<.38 else (.022 if z<.47 else .011)
            surf.append([(side*(x+o),y+d,z) for o,d in [(-.003,-h),(.004,-h),(.004,h),(-.003,h)]])
        moving.append(ringstack("Strap",surf,strap,False))
        for z,x in [(.13,.066),(.36,.084),(.452,.084)]:
            moving.append(cyl("Bolt",(side*(x+.002),y,z),(side*(x+.010),y,z),.013,pins,8))
group("RudderBlade",moving); group("FixedGudgeons",fixed)
bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB",export_animations=False,export_texcoords=False)
