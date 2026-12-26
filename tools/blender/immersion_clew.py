"""Aurora's torn jib corner: a roped, served sailmaker's cringle and torn canvas.
Original metre-scale geometry; -Y Blender points aft in Godot. No texture dependencies.
blender -b -t 1 --factory-startup --python tools/blender/immersion_clew.py -- art/immersion_torn_clew.glb
"""
import bpy, math, sys
from math import sin, cos, tau
from pathlib import Path
from mathutils import Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
def mat(name, color, rough, metallic=0):
    m=bpy.data.materials.new(name); m.diffuse_color=(*color,1);m.use_nodes=True
    p=m.node_tree.nodes['Principled BSDF'];p.inputs['Base Color'].default_value=(*color,1)
    p.inputs['Roughness'].default_value=rough;p.inputs['Metallic'].default_value=metallic
    m.use_backface_culling=False
    return m
metal=mat('Worn bronze thimble',(.25,.137,.057),.5,.62)
linen=mat('Doubled weathered flax',(.552,.425,.273),.9)
rope=mat('Waxed cringle and foot bolt rope',(.281,.17,.084),.84)
pts=[];faces=[]; ids=[]
def v(p):pts.append(tuple(p));return len(pts)-1
def face(inds,mi):faces.append(inds);ids.append(mi)
def tube(points,r,mi,n=6,closed=False):
    inds=[];k=len(points)
    for j,p in enumerate(points):
        a=Vector(points[(j+1)%k if closed else min(k-1,j+1)])-Vector(points[(j-1)%k if closed else max(0,j-1)])
        a.normalize();b=a.cross(Vector((0,0,1))).normalized();c=a.cross(b)
        inds.append([v(Vector(p)+r*(cos(tau*i/n)*b+sin(tau*i/n)*c)) for i in range(n)])
    for j in range(k if closed else k-1):
        for i in range(n):face([inds[j][i],inds[j][(i+1)%n],inds[(j+1)%k][(i+1)%n],inds[(j+1)%k][i]],mi)
def outline(t):
    g=(1-cos(t))/2
    # asymmetric scrap pulls out toward the former tack; no intact triangle.
    return (.076+.107*g)*sin(t)+.017*g, .077*cos(t)-.272*g*g+g*(.021*sin(7*t)+.017*sin(13*t))
nr=46
rings=[]
for k in range(5):
    s=k/4; ring=[]
    for i in range(nr):
        t=tau*i/nr;xo,yo=outline(t); x=.043*sin(t)*(1-s)+xo*s;y=.043*cos(t)*(1-s)+yo*s
        z=.018+.019*s*s*sin(3*t+.5)+.010*s*cos(8*t)
        ring.append(v((x,y,z)))
    rings.append(ring)
for k in range(4):
    for i in range(nr):face([rings[k][i],rings[k][(i+1)%nr],rings[k+1][(i+1)%nr],rings[k+1][i]],0)
tube([(.045*sin(tau*i/30),.045*cos(tau*i/30),.019) for i in range(30)],.008,1,8,True)
tube([(.057*sin(tau*i/36),.057*cos(tau*i/36),.020) for i in range(36)],.007,2,7,True)
# intact foot rope along one edge; last frayed length follows torn foot.
tube([(-.058,-.015,.02),(-.077,-.068,.028),(-.097,-.142,.026),(-.104,-.211,.022),(-.075,-.263,.019)],.007,2)
for j in range(8):
    t=2.0+j*.29;x,y=outline(t);z=pts[rings[-1][round(t/tau*nr)%nr]][2]
    tube([(x,y,z),(x+.005*sin(j),y-.016,z-.005),(x+.012*cos(j),y-.025-.016*(j%3),z-.009)],.0018,0,4)
me=bpy.data.meshes.new('Doubled canvas and served eye');me.from_pydata(pts,[],faces);me.update()
for m in [linen,metal,rope]:me.materials.append(m)
for i,p in enumerate(me.polygons):p.material_index=ids[i];p.use_smooth=ids[i]!=0
o=bpy.data.objects.new('TornCorner',me);bpy.context.collection.objects.link(o)
bpy.ops.export_scene.gltf(filepath=str(Path(sys.argv[-1]).resolve()),export_format='GLB',export_animations=False)
print('Original torn clew',len(pts),'vertices',len(faces),'faces')
