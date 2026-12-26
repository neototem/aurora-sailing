"""Build Aurora's original four-piece working common pump. Blender -b -P thisfile.

All mesh dimensions below are metres in ship-local (starboard, up, aft).
No external textures. A split vertex-color layer serves all castings and timbers.
"""
import math, pathlib
import bpy
from mathutils import Vector
from math import sin, cos, pi
bpy.ops.wm.read_factory_settings(use_empty=True)
def mat(name,metal,rough):
    m=bpy.data.materials.new(name);m.use_nodes=True
    bs=m.node_tree.nodes.get("Principled BSDF")
    c=m.node_tree.nodes.new("ShaderNodeVertexColor");c.layer_name="Finish"
    m.node_tree.links.new(c.outputs["Color"],bs.inputs["Base Color"])
    bs.inputs["Metallic"].default_value=metal;bs.inputs["Roughness"].default_value=rough
    return m
metal=mat("Forged and burnished fittings",.68,.42)
wood=mat("Oiled ash brake",0,.46)
iron=(.043,.053,.052);brass=(.36,.204,.072);dark=(.023,.028,.026)
worn=(.20,.18,.14);brassdark=(.14,.104,.052);ash=(.337,.170,.070)
def B(p):return (p[0],-p[2],p[1])
def gh(c,v):return tuple(c[i]*v for i in range(3))+(1.,)
class Part:
    def __init__(self):self.v=[];self.f=[];self.c=[];self.s=[];self.m=[]
    def face(self,ids,c,s=False,w=0):
        self.f.append(ids);self.c.append(c);self.s.append(s);self.m.append(w)
    def shell(self,origin,axis,rings,c,n=16,w=0,grain=False,smooth=True):
        # Radii of revolution can return inside the bore: no capped outlet.
        a=Vector(axis).normalized();u=a.cross(Vector((0,0,1)) if abs(a.z)<.8 else Vector((1,0,0))).normalized();v=a.cross(u);o=Vector(origin);start=len(self.v)
        for h,r in rings:
            for j in range(n):
                th=2*pi*j/n
                self.v.append(B(o+h*a+r*(u*cos(th)+v*sin(th))))
        for i in range(len(rings)-1):
            for j in range(n):
                k=(j+1)%n
                tone=(.87+.12*sin(j*2.51)+.04*sin(j*6.9+i*.29)) if grain else 1.
                self.face((start+i*n+j,start+i*n+k,start+(i+1)*n+k,start+(i+1)*n+j),gh(c,tone),smooth and rings[i][0]!=rings[i+1][0],w)
        if rings[0][1]>0:self.face(tuple(start+j for j in reversed(range(n))),gh(c,.84),False,w)
        if rings[-1][1]>0:self.face(tuple(start+(len(rings)-1)*n+j for j in range(n)),gh(c,.84),False,w)
    def bar(self,a,b,r,c,n=14,w=0):
        d=Vector(b)-Vector(a);self.shell(a,d,[(0,r*.90),(.003,r),(d.length-.003,r),(d.length,r*.90)],c,n,w)
    def finish(self,name):
        m=bpy.data.meshes.new(name);m.from_pydata(self.v,[],self.f);m.update()
        ob=bpy.data.objects.new(name,m);bpy.context.collection.objects.link(ob)
        m.materials.append(metal)
        if 1 in self.m:m.materials.append(wood)
        cl=m.color_attributes.new(name="Finish",type="FLOAT_COLOR",domain="CORNER")
        for p,c,s,w in zip(m.polygons,self.c,self.s,self.m):
            p.material_index=w;p.use_smooth=s
            for idx in p.loop_indices:cl.data[idx].color=c
        return ob
Y=(0,1,0); X=(1,0,0); Z=(0,0,1)
f=Part()
# Cast barrel, foot, outlet above the deck, removable bonnet, guide bush.
f.shell((0,0,0),Y,[(-.01,.099),(.01,.104),(.029,.103),(.038,.086),(.049,.078),(.18,.073),(.192,.082),(.211,.084),(.224,.071),(.454,.069),(.49,.082),(.52,.084),(.53,.070),(.555,.063)],iron,24)
f.shell((0,0,0),Y,[(.537,.065),(.55,.071),(.565,.067),(.58,.043),(.603,.036),(.608,.028),(.608,.018),(.561,.018)],brass,24)
# Port discharge is flared, with visibly recessed dark interior (blind inner end, not a solid cap over the mouth).
f.shell((-.047,.332,0),(-1,0,0),[(0,.043),(.04,.042),(.062,.040),(.111,.041),(.147,.050),(.152,.049),(.152,.040),(.133,.037),(.07,.034)],brassdark,18)
# Cast yoke's splayed feet, slender cheek struts and two fork eyes.
for z in [-.075,.075]:
    f.shell((-.27,0,z),Y,[(-.009,.038),(.014,.041),(.03,.036)],iron,12)
    f.bar((-.27,.021,z),(-.27,.944,z*.70),.021,iron)
    f.shell((-.27,.96,z*.70),Z,[(-.012,.044),(.012,.044)],iron,16)
    f.bar((-.26,.06,z),(-.075,.45,z*.4),.015,iron,10)
f.bar((-.27,.96,-.079),(-.27,.96,.079),.016,worn,16)
for z in [-.083,.077]: f.shell((-.27,.96,z),Z,[(0,.025),(.006,.023)],brassdark,12)
for j in range(6):
    th=2*pi*j/6; f.shell((.088*cos(th),.028,.088*sin(th)),Y,[(0,.009),(.005,.009),(.007,.007)],worn,6)
f.finish("PumpCasting")
# Lever pivot is (0,0,0) in its mesh; head and heel rotate together.
p=Part()
p.shell((0,0,0),X,[(-.810,.019),(-.807,.026),(-.795,.029),(-.78,.025),(-.67,.022),(-.57,.028),(-.46,.032),(-.24,.035),(-.125,.036),(-.098,.035)],ash,18,1,True)
p.shell((0,0,0),X,[(-.22,.036),(-.218,.038),(-.205,.038),(-.203,.036),(-.12,.038),(-.112,.039),(-.09,.037),(-.028,.029),(.02,.032),(.25,.022),(.27,.021)],iron,16)
for x,size in [(0.,.040),(.27,.029)]:
    p.shell((x,0,0),Z,[(-.032,size),(.032,size)],iron,18)
p.finish("PumpBrake")
# Pin-jointed fork joins plunger slider to the lever's circular path.
q=Part()
for z in [-.039,.039]:
    q.bar((0,0,z*.50),(0,.18,z),.010,worn,10)
    q.shell((0,.18,z),Z,[(-.006,.020),(.006,.020)],brassdark,16)
q.bar((0,.18,-.052),(0,.18,.052),.010,brass,14)
q.bar((0,0,-.029),(0,0,.029),.010,brass,14)
q.finish("PumpLink")
r=Part()
r.shell((0,0,0),Y,[(-.46,.013),(-.064,.013),(-.048,.019),(-.026,.016),(0,.016)],worn,18)
r.shell((0,0,0),Z,[(-.014,.022),(.014,.022)],iron,16)
r.finish("PumpSpear")
# Author the same rest pose the runtime displays. Standalone GLB viewers
# therefore open on a connected working mechanism instead of exploded parts.
angle=math.asin(.12/.27)
top=(-.27+.27*cos(angle),.96+.27*sin(angle))
below=math.sqrt(.18**2-top[0]**2)
spear=(0.,top[1]-below,0.)
brake=bpy.data.objects["PumpBrake"];brake.location=B((-.27,.96,0.));brake.rotation_euler.y=-angle
link=bpy.data.objects["PumpLink"];link.location=B(spear);link.rotation_euler.y=-math.atan2(-top[0],below)
bpy.data.objects["PumpSpear"].location=B(spear)
out=pathlib.Path(__file__).resolve().parents[2]/"art"/"seamanship_bilge_pump.glb"
bpy.ops.export_scene.gltf(filepath=str(out),export_format="GLB",export_yup=True,export_texcoords=False,export_normals=True,export_materials="EXPORT",export_cameras=False,export_lights=False)
