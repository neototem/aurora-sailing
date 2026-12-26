"""Aurora's original boom jaws; all dimensions in metres, original texture and geometry.
blender -b --factory-startup -t 2 -P tools/blender/foundation_ship_boom.py -- art/foundation_ship_boom.glb [study.jpg]
The optional study shows the exported group on a representative mast and boom, NOT game rendering.
Asset origin: mast centre at projected boom axis. Design axes: +X starboard, +Y up, +Z aft.
"""
import math, sys, bpy, bmesh
import numpy as np
from pathlib import Path
from mathutils import Vector
from math import sin,cos,pi,tau
bpy.ops.wm.read_factory_settings(use_empty=True)
args=sys.argv[sys.argv.index('--')+1:]
out=Path(args[0]).resolve()
def xyz(p): return (p[0],-p[2],p[1])
def mat(name,col,rough=.55,metal=0):
    body=bpy.data.materials.new(name); body.use_nodes=True
    n=body.node_tree.nodes['Principled BSDF']
    n.inputs['Base Color'].default_value=(*col,1); n.inputs['Roughness'].default_value=rough
    n.inputs['Metallic'].default_value=metal; body.diffuse_color=(*col,1)
    return body
oak=mat("Oiled grown oak",(1,1,1),.48)
# Tileable, fibre-oriented original oak sample: U follows the curve of each jaw.
w,h=384,256
u,v=np.meshgrid(np.arange(w)/w,np.arange(h)/h)
grain=v+.009*np.sin(tau*u+2.*np.sin(tau*v))+.004*np.sin(2*tau*u+tau*v)
rings=np.sin(tau*(9*grain+.19*np.sin(tau*3*grain)))
pores=np.maximum(0,np.sin(92*tau*grain+.6*np.sin(3*tau*u)))**6
rays=np.maximum(0,np.sin(tau*(3*u+12*v)+.25*np.sin(2*tau*u)))**18
noise=np.random.default_rng(1789).normal(0,.009,(h,w))
value=.86+.12*rings-.125*pores+.03*rays+noise
im=bpy.data.images.new("Original quartered oak",width=w,height=h)
rgba=np.empty((h,w,4),np.float32); rgba[:,:,:3]=value[:,:,None]*np.array([.52,.331,.183]); rgba[:,:,3]=1
im.pixels.foreach_set(rgba.ravel()); im.pack()
tex=oak.node_tree.nodes.new('ShaderNodeTexImage'); tex.image=im
oak.node_tree.links.new(tex.outputs['Color'],oak.node_tree.nodes['Principled BSDF'].inputs['Base Color'])
hide=mat("Oiled rawhide",(.132,.065,.034),.65)
truck=mat("Dark parrel trucks",(.099,.052,.023),.37)
iron=mat("Blackened wrought iron",(.042,.048,.046),.5,.74)
ironwear=mat("Peened iron",(.117,.124,.112),.4,.7)
hemp=mat("Tarred hemp",(.157,.105,.058),.78)

def mesh(name,verts,faces,material,uv=None,smooth=True):
    m=bpy.data.meshes.new(name); m.from_pydata([xyz(p) for p in verts],[],faces); m.update()
    if uv:
        layer=m.uv_layers.new(name="Long grain")
        for loop in m.loops: layer.data[loop.index].uv=uv[loop.vertex_index]
    bm=bmesh.new(); bm.from_mesh(m); bmesh.ops.recalc_face_normals(bm,faces=bm.faces[:]); bm.to_mesh(m); bm.free()
    o=bpy.data.objects.new(name,m); bpy.context.collection.objects.link(o); m.materials.append(material)
    for p in m.polygons: p.use_smooth=smooth
    return o
def section(name,rings,material,uv=None,smooth=True):
    n=len(rings[0]); pts=sum(rings,[]); fs=[tuple(reversed(range(n))),tuple(range(len(pts)-n,len(pts)))]
    for i in range(len(rings)-1):
        fs.extend([(i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j) for j in range(n)])
    return mesh(name,pts,fs,material,uv,smooth)
def axis(name,p,q,profile,material,n=16):
    p,q=Vector(p),Vector(q); d=(q-p).normalized()
    t=d.cross(Vector((0,1,0) if abs(d.y)<.8 else (1,0,0))).normalized(); b=d.cross(t)
    return section(name,[[p.lerp(q,f)+r*(t*cos(tau*i/n)+b*sin(tau*i/n)) for i in range(n)] for f,r in profile],material)
def rope(name,points,r,material,n=8):
    points=list(map(Vector,points)); rings=[]
    for i,p in enumerate(points):
        d=(points[min(i+1,len(points)-1)]-points[max(i-1,0)]).normalized()
        t=d.cross(Vector((0,1,0) if abs(d.y)<.88 else (1,0,0))).normalized(); b=d.cross(t)
        rings.append([p+r*(t*cos(tau*j/n)+b*sin(tau*j/n)) for j in range(n)])
    return section(name,rings,material)
# z, inner face x, outer face x, half-depth. Broad cheek at the bearing, scarf taper at the heel.
stations=[(-.140,.244,.294,.043),(-.132,.238,.312,.056),(-.107,.237,.327,.062),
          (-.03,.238,.338,.071),(.070,.228,.338,.084),(.144,.212,.317,.091),
          (.217,.179,.281,.095),(.280,.136,.237,.094),(.352,.093,.201,.095),
          (.433,.083,.176,.092),(.530,.079,.157,.083),(.609,.079,.137,.072),
          (.668,.083,.115,.057),(.677,.090,.105,.044)]
def beveled(inner,outer,h):
    width=outer-inner; b=min(.012,width*.24,h*.18)
    return [(inner+b,-h),(outer-b,-h),(outer-b*.24,-h+b*.29),(outer,-h+b),
            (outer,h-b),(outer-b*.24,h-b*.29),(outer-b,h),(inner+b,h),
            (inner+b*.24,h-b*.29),(inner,h-b),(inner,-h+b),(inner+b*.24,-h+b*.29)]
for s in (-1,1):
    rg=[]; uv=[]
    for z,a,b,dy in stations:
        contour=beveled(a,b,dy); rg.append([(x*s,y,z) for x,y in contour])
        for j,(x,y) in enumerate(contour):
            uv.append((z*1.42+.25,j/12.+.17*s))
    section("Grown oak cheek",rg,oak,uv)
    lin=[]
    for z,a,b,dy in stations[1:9]:
        t=min(1,max(.5,(z+.13)*23),max(.4,(.36-z)*27))
        lin.append([(s*x,y,z) for x,y in beveled(a-.008*t,a+.003,dy*.79)])
    section("Leather chafe liner",lin,hide)
    # Plugs on opposite faces are the ends of the same two through-bolts.
    for z,x in [(.353,.201),(.532,.157)]:
        axis("Black iron rove",(s*(x-.009),0,z),(s*(x+.006),0,z),[(0,.032),(.72,.032),(1,.028)],iron,24)
        axis("Square peen",(s*(x+.006),0,z),(s*(x+.018),0,z),[(0,.019),(.65,.019),(1,.013)],ironwear,8)
# Short parrel arcs around the fore face of the real mast; each bored truck is tangent to the line.
def forward(t):
    return Vector((.292*cos(t),-.004-.012*sin(t),-.094-.231*sin(t)))
pts=[forward(pi*i/38) for i in range(39)]
rope("Parrel line",pts,.009,hemp)
for j in range(1,10):
    a=pi*j/10; p=forward(a); t=(forward(a+.001)-forward(a-.001)).normalized()
    axis("Turned parrel truck",p-t*.030,p+t*.030,[(0,.012),(.035,.021),(.17,.029),(.4,.033),
           (.6,.033),(.83,.029),(.965,.021),(1,.012)],truck,18)
for s in (-1,1):
    rope("Stopper tail",[(s*.287,-.004,-.094),(s*.335,-.004,-.094),(s*.351,-.015,-.092),(s*.362,-.047,-.080)],.009,hemp)
    for k in range(2):
        axis("Stopper turns",(s*(.331+k*.011),-.004,-.094),(s*(.343+k*.011),-.004,-.094),
             [(0,.013),(.25,.019),(.75,.019),(1,.013)],hemp,12)
# The tack lashing rides the crown of this forged bail. Ends turn on a transverse pin and roves.
bail=[(-.192,-.005,.389),(-.192,.070,.388),(-.171,.111,.386),(-.092,.153,.384),
      (-.042,.177,.383),(0,.185,.382),(.042,.177,.383),(.092,.153,.384),
      (.171,.111,.386),(.192,.070,.388),(.192,-.005,.389)]
rope("Tack bail",bail,.012,iron,12)
for s in (-1,1):
    axis("Bail pivot",(s*.164,0,.389),(s*.209,0,.389),[(0,.019),(.66,.019),(.72,.024),(.91,.023),(1,.015)],ironwear,16)
bpy.ops.object.select_all(action='SELECT')
bpy.context.view_layer.objects.active=bpy.context.selected_objects[0]; bpy.ops.object.join()
asset=bpy.context.object; asset.name='BoomJaws'; asset.data.name='BoomJaws'
bpy.ops.export_scene.gltf(filepath=str(out),export_format='GLB',export_animations=False,use_selection=True)
if len(args)>1:
    # Neutral fitting study; no environment, ship scenery or camera is included in the GLB.
    lightwood=mat("Study spar",(.236,.132,.064),.52)
    # A 7-degree working rake: relative to the spar, the mast inclines by 14 degrees.
    def from_world(p):
        x,y,z=p; a=math.radians(7)
        return (x, y*cos(a)-z*sin(a),y*sin(a)+z*cos(a))
    axis("Reference mast",from_world((0,-1.5,0)),from_world((0,1.6,0)),[(0,.212),(1,.181)],lightwood,64)
    axis("Reference boom",(0,0,.249),(0,0,1.58),[(0,.119),(1,.110)],lightwood,48)
    rope("Reference tack lashing",[(0,.194,.382),(0,.147,.312),(0,.097,.232)],.011,hemp,16)
    scene=bpy.context.scene; scene.render.engine='CYCLES'; scene.cycles.device='CPU'; scene.cycles.samples=80
    scene.cycles.use_denoising=False; scene.render.resolution_x=920; scene.render.resolution_y=650; scene.render.resolution_percentage=100
    world=bpy.data.worlds.new("Overcast"); scene.world=world; world.use_nodes=True
    world.node_tree.nodes['Background'].inputs[0].default_value=(.42,.50,.59,1); world.node_tree.nodes['Background'].inputs[1].default_value=.65
    def aim(o,p): o.rotation_euler=(Vector(xyz(p))-o.location).to_track_quat('-Z','Y').to_euler()
    for p,size,energy in [((1.7,2.7,2),2.6,195),((-1.0,.6,-1.1),1.4,100)]:
        light=bpy.data.lights.new('Window','AREA'); light.energy=energy; light.shape='DISK'; light.size=size
        o=bpy.data.objects.new('Window',light); scene.collection.objects.link(o); o.location=xyz(p); aim(o,(0,0,.12))
    cam=bpy.data.cameras.new('Study'); c=bpy.data.objects.new('Study',cam); scene.collection.objects.link(c); c.location=xyz((1.42,1.07,-.76)); aim(c,(0,0,.16))
    cam.type='ORTHO'; cam.ortho_scale=1.36; scene.camera=c
    scene.render.image_settings.file_format='JPEG'; scene.render.image_settings.quality=91; scene.render.filepath=str(Path(args[1]).resolve())
    bpy.ops.render.render(write_still=True)
