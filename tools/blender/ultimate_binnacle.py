"""Aurora / marine compass weather gear. Blender 4.3+, metric; no external assets.
Run: blender -b --factory-startup -P tools/blender/ultimate_binnacle.py -- [--preview /path/to/preview.png]
The GLB origin is the existing CompassRose pivot; +X starboard, +Y forward,
+Z normal to the card before export. Nominal 0.196 m clear radius, 0.25 m rim.
The supplement attaches to the fixed gimbal. Never parent it to the moving card.
"""
import bpy, math, sys, os
from math import sin, cos, pi, tau
from pathlib import Path
from mathutils import Vector, Matrix
from collections import defaultdict
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
scene.unit_settings.system='METRIC'
folder=Path(__file__).resolve().parent
dest=folder.parent.parent/'art'/'ultimate_binnacle.glb'
V=Vector
Z=V((0,0,1))
X=V((1,0,0))
Y=V((0,1,0))
groups=defaultdict(lambda:[[],[],[],[],[]])
group='FixedCase'
mats={}
def rgb(h):
    v=[int(h[k:k+2],16)/255 for k in (0,2,4)]
    return [x/12.92 if x<.04045 else ((x+.055)/1.055)**2.4 for x in v]
def mat(n,h,met,rough,alpha=1,emission=0):
    m=bpy.data.materials.new(n);m.use_nodes=True
    b=m.node_tree.nodes.get('Principled BSDF')
    col=rgb(h)+[1]
    b.inputs['Base Color'].default_value=col
    b.inputs['Metallic'].default_value=met
    b.inputs['Roughness'].default_value=rough
    b.inputs['Alpha'].default_value=alpha
    if emission:
        b.inputs['Emission Color'].default_value=col;b.inputs['Emission Strength'].default_value=emission
    if alpha<1:m.surface_render_method='DITHERED'
    m.diffuse_color=tuple(col[:3]+[alpha]);mats[n]=m
    return n
en=mat('Deep spruce baked enamel','28433E',.33,.33)
inr=mat('Anti-glare lining','343A37',.14,.73)
br=mat('Turned naval brass','B48F4F',.8,.32)
edge=mat('Burnished rolled brass','D8B779',.84,.25)
pat=mat('Dark cast bronze','6E624B',.73,.48)
black=mat('Blued steel','374247',.76,.42)
ink=mat('Enamel registration','D1BE99',.06,.52)
rub=mat('Compression gasket','2B302A',.03,.7)
copper=mat('Copper mesh','A56941',.8,.48)
lens=mat('Clear storm crystal','A1C5CF',.1,.13,.095)
amber=mat('Honey signal glass','C18F45',.12,.25,.74,.05)
warm=mat('Lamp wick','D59A50',.05,.48,1,.18)
def point(p):
    P=groups[group][0];P.append(tuple(p));return len(P)-1
def face(f,material,uv=None,smooth=True):
    P,F,M,U,S=groups[group];F.append(f);M.append(material);S.append(smooth)
    U.append(uv if uv is not None else [(P[i][0]*4,P[i][1]*4+P[i][2]*1.8) for i in f])
def frame(v):
    a=V(v).normalized();u=a.cross(Y if abs(a.y)<.9 else Z).normalized();return a,u,a.cross(u)
def turned(p,axis,profile,material,n=36,closed=False,cap=True):
    p=V(p);a,u,v=frame(axis);rings=[];dist=[0.]
    for k,(h,r) in enumerate(profile):
        rings.append([point(p+a*h+r*(u*cos(tau*i/n)+v*sin(tau*i/n))) for i in range(n)])
        if k:dist.append(dist[-1]+math.hypot(h-profile[k-1][0],r-profile[k-1][1]))
    for k in range(len(rings) if closed else len(rings)-1):
        nxt=(k+1)%len(rings);lo=rings[k];hi=rings[nxt]
        for i in range(n):
            j=(i+1)%n;face([lo[i],lo[j],hi[j],hi[i]],material,[(i/n,dist[k]*8),((i+1)/n,dist[k]*8),((i+1)/n,dist[nxt]*8),(i/n,dist[nxt]*8)])
    if cap and not closed:
        face(rings[0][::-1],material,smooth=False);face(rings[-1],material,smooth=False)
def tube(pts,r,material,sides=8):
    pts=[V(p) for p in pts];rings=[];u=None;d=0
    for j,p in enumerate(pts):
        a=(pts[min(j+1,len(pts)-1)]-pts[max(j-1,0)]).normalized()
        u=frame(a)[1] if u is None else (u-a*u.dot(a)).normalized();v=a.cross(u)
        rings.append([point(p+r*(u*cos(tau*i/sides)+v*sin(tau*i/sides))) for i in range(sides)])
        if j:
            prev=d;d+=(p-pts[j-1]).length
            for i in range(sides):
                i2=(i+1)%sides;face([rings[j-1][i],rings[j-1][i2],rings[j][i2],rings[j][i]],material,[(i/sides,prev*10),((i+1)/sides,prev*10),((i+1)/sides,d*10),(i/sides,d*10)])
    face(rings[0][::-1],material,smooth=False);face(rings[-1],material,smooth=False)
def ring(p,axis,r,minor,material,n=48):
    turned(p,axis,[(minor*sin(tau*j/8),r+minor*cos(tau*j/8)) for j in range(8)],material,n,True)
def pin(p,axis,r,slot=.8):
    a,u,v=frame(axis);p=V(p)
    turned(p,a,[(-.3*r,r*.76),(-.14*r,r),(.15*r,r),(.3*r,r*.87),(.32*r,r*.74)],br,14)
    b=u*cos(slot)+v*sin(slot)
    tube([p+a*r*.323-b*r*.63,p+a*r*.323+b*r*.63],r*.065,black,5)
def hpoint(t,s,inside=False):
    # Aft opening and rolled edge are swept back to give an uninterrupted sight line.
    w=.16+.84*max(0.,cos(t/1.36*pi/2))**.67
    r=.242-.016*s-.038*s**2
    if inside:r-=.0025
    return V((sin(t)*r,cos(t)*r,.014+w*(.096*s+.018*sin(pi*s))))
A=64;B=8
shell=[]
for inside in (False,True):
    rings=[]
    for j in range(B+1):
        s=j/B;rings.append([point(hpoint(-1.36+2.72*i/A,s,inside)) for i in range(A+1)])
    for j in range(B):
        for i in range(A):
            ff=[rings[j][i],rings[j+1][i],rings[j+1][i+1],rings[j][i+1]]
            face(ff if not inside else ff[::-1],en if not inside else inr,[(i/A,j/B),(i/A,(j+1)/B),((i+1)/A,(j+1)/B),((i+1)/A,j/B)])
    shell.append(rings)
for i in range(A):
    face([shell[0][-1][i],shell[1][-1][i],shell[1][-1][i+1],shell[0][-1][i+1]],br)
for t in [-1.36,1.36]:tube([hpoint(t,j/B) for j in range(B+1)],.0024,br)
for j,r,m in [(0,.0039,pat),(B,.0036,edge)]:
    tube([hpoint(-1.36+2.72*i/A,j/B) for i in range(A+1)],r,m)
# Stiffening beads with finishing rivets, rather than large decorative spikes.
for t in [-1.05,-.62,.62,1.05]:
    tube([hpoint(t,j/12)+V((sin(t),cos(t),0))*.0014 for j in range(1,12)],.00175,br,7)
    p=hpoint(t,.15);n=V((sin(t),cos(t),.24)).normalized();pin(p+.0015*n,n,.0037,t)
# Replace no existing dial markings. Soft dome clears the existing 9 mm pivot cap.
group='WatchCrystal'
turned((0,0,0),Z,[(.0150,.1965),(.0173,.1963),(.0202,.184),(.0228,.165),(.0254,.140),(.0277,.110),(.0292,.065),(.0297,.018),(.02985,.0005)],lens,64,False,False)
group='FixedCase'
ring((0,0,.0141),Z,.1963,.0021,rub,80)
# Mechanical lubber sights are captive and on the fixed frame, not on the magnetic card.
for side in [-1,1]:
    a=side*1.63
    d=V((sin(a),cos(a),0));tan=V((cos(a),-sin(a),0))
    turned(.202*d+Z*.0171,Z,[(0,.004),(.002,.0045),(.004,.0031)],pat,12)
    tube([.202*d+Z*.021,.187*d+Z*.0235],.0007,edge,5)
# Side illuminating lantern, vertically carried on the fixed gimbal with a removable oil pot;
# the local counter-tilt keeps its chimney upright on the nominal upright ship.
# The original 312 mm grab rail passes below the bracket. Carry the oil pot
# outside that rail, with over 20 mm of real clearance at its widest point.
offset=V((.379,.046,-.011))
rot=Matrix.Rotation(-.401,3,'X')
def lp(x,y,z):return offset+rot@V((x,y,z))
lz=rot@Z; ly=rot@Y
# Cast dovetail bracket inboard and a concealed mounting flange at the housing.
tube([V((.236,.037,-.043)),V((.275,.041,-.033)),lp(-.038,0,-.020)],.0115,pat,12)
tube([V((.227,.030,-.102)),V((.268,.038,-.075)),V((.280,.040,-.039)),lp(-.032,0,-.032),lp(-.030,0,-.020)],.0072,pat,10)
turned(lp(0,0,0),lz,[(-.055,.027),(-.053,.035),(-.049,.037),(-.043,.037),(-.041,.034),(-.019,.034),(-.015,.039),(-.010,.040),(-.007,.034),(.006,.030),(.009,.029)],br)
ring(lp(0,0,-.044),lz,.0352,.0015,edge)
turned(lp(0,0,0),lz,[(.009,.030),(.012,.031),(.014,.029),(.019,.026),(.024,.023)],black,32)
# Lamp lens has modest Fresnel ribs and a dark core; the top/bottom collars are opaque.
group='LampGlass'
turned(lp(0,0,0),lz,[(.021,.023),(.025,.026),(.029,.026),(.034,.027),(.050,.028),(.068,.0255),(.072,.024),(.076,.0225)],amber,24)
group='FixedCase'
turned(lp(0,0,0),lz,[(.016,.012),(.024,.014),(.029,.010),(.036,.004),(.041,.002)],warm,16)
for z,r in [(.022,.0255),(.074,.0238)]:ring(lp(0,0,z),lz,r,.002,edge)
# Glass guard, with tapered vertical pillars and rolled top cap.
for i in range(6):
    a=tau*i/6
    tube([lp(r*cos(a),r*sin(a),z) for z,r in [(.014,.029),(.022,.031),(.063,.030),(.078,.026)]],.0018,br,7)
turned(lp(0,0,0),lz,[(.074,.023),(.077,.028),(.08,.030),(.083,.0275),(.084,.023),(.093,.019)],pat,36)
# Real gaps between chimney louvers; backing darkens rather than painting holes black.
turned(lp(0,0,0),lz,[(.09,.013),(.109,.014)],black,28)
for i in range(14):
    a=tau*i/14
    tube([lp(.017*cos(a),.017*sin(a),.091),lp(.017*cos(a+.04),.017*sin(a+.04),.109)],.00185,br,6)
turned(lp(0,0,0),lz,[(.108,.018),(.109,.023),(.112,.024),(.114,.022),(.116,.016),(.12,.0095),(.123,.004)],br,40)
# Swept brass bail and its pivot washers.
tube([lp(.031*cos(pi*i/26),0,.078+.072*sin(pi*i/26)) for i in range(27)],.0025,edge,8)
for s in [-1,1]:
    pin(lp(.030*s,0,.078),X*s,.005,s*.6)
# Wick adjuster has a finely knurled edge and a real slot in its face.
turned(lp(0,-.032,-.020),-ly,[(0,.003),(.011,.003),(.012,.008),(.014,.009),(.019,.009),(.021,.008)],edge,28)
for i in range(20):
    a=tau*i/20
    tube([lp(.009*cos(a),-.0463,-.020+.009*sin(a)),lp(.009*cos(a+.08),-.050,-.020+.009*sin(a+.08))],.00075,pat,5)
pin(lp(0,-.054,-.020),-ly,.0025,.5)
# Etched ivory maker's lugs on the top foot are restrained thread gauges, not labels.
for side in (-1,1):
    for k in range(4):
        a=side*(1.05+.058*k)
        d=V((sin(a),cos(a),0))
        tube([d*.219+Z*.0138,d*(.2215 if k%2 else .224)+Z*.0138],.00065,ink,5)
def finish(name,data):
    P,F,M,U,S=data
    me=bpy.data.meshes.new(name)
    me.from_pydata(P,[],F);me.update()
    labels=list(dict.fromkeys(M))
    for x in labels:me.materials.append(mats[x])
    uv=me.uv_layers.new(name='FabricationUV')
    for f,ma,coords,sm in zip(me.polygons,M,U,S):
        f.material_index=labels.index(ma);f.use_smooth=sm
        for i,v in zip(f.loop_indices,coords):uv.data[i].uv=v
    ob=bpy.data.objects.new(name,me);scene.collection.objects.link(ob)
    return ob
assets=[finish(n,d) for n,d in groups.items()]
for ob in assets:ob.select_set(True)
bpy.context.view_layer.objects.active=assets[0]
bpy.ops.export_scene.gltf(filepath=str(dest),export_format='GLB',export_yup=True,export_apply=True,export_materials='EXPORT',export_normals=True,export_texcoords=True,export_animations=False,use_selection=True)
print('Binnacle details:',sum(len(o.data.polygons) for o in assets),'faces',dest.stat().st_size,'bytes')
if '--preview' in sys.argv:
    # Render in context of authentic stationary casing + moving card from the game's original GLB.
    original=dest.parent/'fittings.glb'
    bpy.ops.import_scene.gltf(filepath=str(original))
    origin=V((.708,-7.792,3.758));tilt=Matrix.Rotation(.401,4,'X')
    for ob in list(scene.objects):
        if ob in assets:ob.matrix_world=Matrix.Translation(origin)@tilt
        elif ob.type=='MESH' and ob.name not in ('Binnacle','CompassRose'):
            ob.hide_render=True
    def area(name,p,energy,size,col):
        data=bpy.data.lights.new(name,'AREA');data.energy=energy;data.shape='DISK';data.size=size;data.color=col
        ob=bpy.data.objects.new(name,data);scene.collection.objects.link(ob)
        ob.location=origin+V(p);ob.rotation_euler=(origin-ob.location).to_track_quat('-Z','Y').to_euler()
    area('Port daylight',(-.7,-.8,1.0),26,.8,(.94,.96,1))
    area('Horizon bounce',(.7,-.1,.56),14,.5,(1,.86,.60))
    area('Rim',(-.35,.80,.72),22,.6,(.93,.97,1))
    scene.world=bpy.data.worlds.new('Soft stage');scene.world.use_nodes=True
    scene.world.node_tree.nodes['Background'].inputs['Color'].default_value=(.19,.22,.24,1)
    scene.world.node_tree.nodes['Background'].inputs['Strength'].default_value=.45
    cam=bpy.data.objects.new('Binnacle study',bpy.data.cameras.new('Binnacle study'));scene.collection.objects.link(cam);scene.camera=cam
    target=origin+V((.049,0,-.025));cam.location=target+V((.40,-.95,.64))
    cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.type='ORTHO';cam.data.ortho_scale=.84
    scene.render.engine='CYCLES';scene.cycles.samples=24;scene.cycles.use_denoising=False
    scene.render.resolution_x=840;scene.render.resolution_y=615;scene.render.resolution_percentage=100
    scene.render.image_settings.file_format='PNG';scene.render.filepath=sys.argv[sys.argv.index('--preview')+1]
    bpy.ops.render.render(write_still=True)

