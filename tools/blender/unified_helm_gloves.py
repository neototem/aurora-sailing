"""Original seam-cut work gloves and wool sleeves, dimensions in metres.
Run blender -b -P tools/blender/unified_helm_gloves.py -- <output.glb>.
Godot coordinates: Y runs along the handle, +Z aft toward the sailor.
"""
import bpy, math, sys
from mathutils import Vector
from math import sin, cos, radians, tau
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
out=sys.argv[sys.argv.index("--")+1]
def material(name,c,r):
    m=bpy.data.materials.new(name);m.diffuse_color=(*c,1);m.use_nodes=True
    p=m.node_tree.nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value=(*c,1);p.inputs["Roughness"].default_value=r
    return m
wool=material("Indigo wool",(.028,.051,.067),.98)
edge=material("Worn welting",(.145,.074,.031),.80)
leather=material("Oiled russet hide",(.235,.128,.060),.83)
stitch=material("Waxed flax thread",(.316,.214,.122),.91)
cuff=material("Cuff facings",(.045,.067,.075),.94)
V=Vector
class Part:
    def __init__(self,name,mir=1):
        self.v=[];self.f=[];self.mi=[];self.mat=[];self.name=name;self.mir=mir
    def add(self,rings,m):
        if m not in self.mat:self.mat.append(m)
        o=len(self.v);n=len(rings[0])
        for ring in rings:
            self.v.extend([(self.mir*x,-z,y) for x,y,z in ring])
        f=[]
        for j in range(len(rings)-1):
            for i in range(n):
                f.append((o+j*n+i,o+j*n+(i+1)%n,o+(j+1)*n+(i+1)%n,o+(j+1)*n+i))
        f+=[tuple(o+i for i in reversed(range(n))),tuple(o+(len(rings)-1)*n+i for i in range(n))]
        self.f.extend(f if self.mir>0 else [tuple(reversed(k)) for k in f]);self.mi.extend([self.mat.index(m)]*len(f))
    def tube(self,pts,radii,m,n=12):
        rings=[]
        for j,p in enumerate(pts):
            d=(V(pts[min(j+1,len(pts)-1)])-V(pts[max(j-1,0)])).normalized()
            ref=V((0,1,0)) if abs(d.y)<.94 else V((1,0,0))
            a=(ref-d*ref.dot(d)).normalized();b=d.cross(a)
            ry,rr=radii[j] if isinstance(radii[j],tuple) else (radii[j],)*2
            rings.append([V(p)+a*(ry*cos(tau*i/n))+b*(rr*sin(tau*i/n)) for i in range(n)])
        self.add(rings,m)
    def finish(self):
        me=bpy.data.meshes.new(self.name);me.from_pydata(self.v,[],self.f);me.update()
        ob=bpy.data.objects.new(self.name,me);bpy.context.collection.objects.link(ob)
        for m in self.mat:me.materials.append(m)
        for p,mi in zip(me.polygons,self.mi):p.material_index=mi;p.use_smooth=len(p.vertices)==4
        return ob
# Glove built around the actual 60–80mm turned handle, four curled fingers
# with individually tapered tips and a separate opposed thumb, no stock mesh.
for side,mir in [('L',1),('R',-1)]:
    h=Part('Mitten'+side,mir)
    pts=[(-.103,-.002,.118),(-.09,-.001,.103),(-.074,0,.088),(-.059,0,.073),(-.039,.001,.064),(-.009,.002,.059),(.013,.002,.055),(.022,.002,.053)]
    h.tube(pts,[(.032,.022),(.033,.024),(.034,.022),(.039,.019),(.045,.014),(.046,.013),(.044,.012),(.040,.009)],leather,20)
    h.tube(pts[:3],[(.036,.026),(.035,.026),(.035,.024)],edge,20)
    for j,(y,rad,extent) in enumerate([(-.032,.0088,126),(-.012,.0100,145),(.009,.0104,152),(.031,.0094,140)]):
        ang=[18,35,57,80,98,117,extent]
        centers=[];rs=[]
        for k,t in enumerate(ang):
            rr=.050+(y+.032)*.070
            centers.append((rr*sin(radians(t)),y+.0008*k,rr*cos(radians(t))))
            rs.append((rad*(1.04-.035*k),rad*(1.05-.03*k)))
        end=centers[-1];centers.append((end[0]-.003,end[1],end[2]-.002));rs.append((.003,.003))
        h.tube(centers,rs,leather)
        seam=[(x+.007*sin(radians(t)),yy,z+.007*cos(radians(t))) for (x,yy,z),t in zip(centers,ang)]
        h.tube(seam,[.0008]*len(seam),edge,6)
    h.tube([(-.042,.018,.069),(-.051,.031,.056),(-.052,.042,.038),(-.052,.044,.018),(-.052,.04,-.004),(-.050,.036,-.017),(-.045,.033,-.027)],[(.016,.014),(.016,.015),(.015,.012),(.013,.011),(.012,.010),(.011,.009),(.005,.005)],leather)
    for y in [-.032,.032]:
        h.tube([(-.081,y*.72,.113),(-.052,y,.088),(-.020,y,.073),(.010,y,.068)],[.0013]*4,stitch,6)
    ob=h.finish()
    ob.shape_key_add(name="Closed")
    opened=ob.shape_key_add(name="Uncurl")
    for pt in opened.data:
        x,z,y=pt.co; x*=mir;z=-z
        rr=math.hypot(x,z); t=math.atan2(x,z)
        # Unroll the curved finger pads onto the aft tangent; keep the cuff and palm.
        if x>0 and t>.32:
            x=.016+rr*(t-.32);z=.053+(rr-.047)
        elif x<-.028 and z<.048:
            amount=min(1.,(.048-z)/.030)
            x=x*(1.-amount)+(-.043-.048*max(0.,-t-.80))*amount
            z=z*(1.-amount)+(.054+rr-.052)*amount
        pt.co=(mir*x,-z,y)
    for nm,rs in [('Upper',[(0,.059,.056),(.1,.066,.066),(.35,.069,.067),(.68,.058,.057),(.92,.056,.053),(1,.048,.050)]),('Lower',[(0,.051,.050),(.07,.057,.057),(.27,.054,.054),(.47,.051,.049),(.70,.045,.042),(.84,.045,.044),(.89,.046,.043),(.99,.041,.038),(1,.036,.035)])]:
        p=Part(nm+side,mir)
        rings=[]
        for y,rx,rz in rs:
            ring=[]
            for i in range(18):
                t=-tau*i/18; fold=1+.038*cos(5*t+3*y)+.026*sin(3*t-5*y)
                ring.append((rx*cos(t)*fold,y,rz*sin(t)*fold))
            rings.append(ring)
        p.add(rings,wool)
        if nm=='Lower':
            p.add([[(x*1.028,y,z*1.028) for x,y,z in ring] for ring in rings[-4:-1]],cuff)
        p.finish()
bpy.ops.export_scene.gltf(filepath=out,export_format='GLB',export_yup=True,export_normals=True,export_animations=False,export_materials='EXPORT')
