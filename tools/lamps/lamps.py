"""Aurora's screened side lights, masthead oil lanterns and binnacle cowl.
Run blender --factory-startup -b -t 2 --python native/tools/lamps/lamps.py
An optional GLB destination after -- allows testing outside the live project.
All dimensions are in metres, with +X starboard, +Y up and -Z forward.
"""
from pathlib import Path
from math import sin,cos,pi,tau,radians
from mathutils import Vector as V
import sys,bpy,bmesh

here=Path(__file__).resolve().parent
output=here.parents[1]/'art'/'lamps.glb'
if '--' in sys.argv:
    output=Path(sys.argv[sys.argv.index('--')+1])

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version=0
scene=bpy.context.scene
scene.unit_settings.system='METRIC'
scene.render.engine='CYCLES'
scene.cycles.samples=32
X,Y,Z=V((1,0,0)),V((0,1,0)),V((0,0,1))

def color(hexcode):
    def linear(c):
        k=int(c,16)/255.
        return ((k+.055)/1.055)**2.4 if k>.04045 else k/12.92
    return tuple(linear(hexcode[i:i+2]) for i in (0,2,4))+(1.,)

def finish(name,tint,metal,roughness):
    material=bpy.data.materials.new(name)
    material.use_nodes=True
    material.use_backface_culling=True
    rgba=color(tint)
    material.diffuse_color=rgba
    bsdf=material.node_tree.nodes.get('Principled BSDF')
    bsdf.inputs['Base Color'].default_value=rgba
    bsdf.inputs['Metallic'].default_value=metal
    bsdf.inputs['Roughness'].default_value=roughness
    return material

B=finish('Oil rubbed bronze','9d6131',.856,.34)
G=finish('Turned brass','e2b063',.892,.252)
D=finish('Midnight enamel','1c2931',.326,.34)
K=finish('Lampblack','181718',.368,.50)
RED=finish('LensPort','952617',.13,.142)
GREEN=finish('LensStarboard','177051',.13,.135)
AFT=finish('LensMain','dc995c',.11,.184)
FORE=finish('LensFore','dc995c',.11,.184)
DIAL=finish('LensCompass','f4bc68',.12,.176)

def godot(p):
    return V((p.x,-p.z,p.y))

class Assembly:
    def __init__(self,name,origin):
        self.name,self.origin=name,origin
        self.v,self.f,self.m,self.uv,self.s=[],[],[],[],[]
    def point(self,p):
        self.v.append(godot(p-self.origin))
        return len(self.v)-1
    def face(self,indices,material,uv=None,smooth=True):
        self.f.append(tuple(indices))
        self.m.append(material)
        self.uv.append(uv if uv else [(self.v[i][0],self.v[i][2]+self.v[i][1]) for i in indices])
        self.s.append(smooth)
    def commit(self):
        mesh=bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.v,[],self.f)
        uv=mesh.uv_layers.new(name='Fresnel heights')
        mats=list(dict.fromkeys(self.m))
        for m in mats:
            mesh.materials.append(m)
        for face,mat,coords,smooth in zip(mesh.polygons,self.m,self.uv,self.s):
            face.material_index=mats.index(mat)
            face.use_smooth=smooth
            for i,st in zip(face.loop_indices,coords):
                uv.data[i].uv=st
        mesh.update()
        bm=bmesh.new()
        bm.from_mesh(mesh)
        for e in bm.edges:
            if len(e.link_faces)==2 and e.calc_face_angle(.0)>.766:
                e.smooth=False
        bm.to_mesh(mesh)
        bm.free()
        assert not mesh.validate(),self.name
        obj=bpy.data.objects.new(self.name,mesh)
        scene.collection.objects.link(obj)
        obj.location=godot(self.origin)
        print(self.name,len(mesh.vertices),'vertices',len(mesh.polygons),'faces')

def basis(axis,front=None):
    axis=axis.normalized()
    if front is None:
        front=X if abs(axis.x)<.82 else Z
    u=(front-axis*front.dot(axis)).normalized()
    return axis,u,axis.cross(u)

def spin(o,axis,profile,mat,n=24,*,front=None,arc=None,closed=False,caps=True):
    """Turn a local (height, radius) profile into a revolved shell or hood."""
    a,u,v=basis(axis,front)
    lo,hi=arc or (0.,tau)
    count=n+1 if arc else n
    rings=[]
    def radial(j):
        theta=lo+(hi-lo)*j/n
        return u*cos(theta)+v*sin(theta)
    for h,r in profile:
        rings.append([piece.point(o+a*h+radial(i)*r) for i in range(count)])
    top=profile[-1][0]
    bottom=profile[0][0]
    for k in range(len(rings) if closed else len(rings)-1):
        j=(k+1)%len(rings)
        for i in range(n):
            q=(i+1)%count
            idx=[rings[k][i],rings[k][q],rings[j][q],rings[j][i]]
            low=profile[k][0]
            high=profile[j][0]
            if top>bottom and not closed:
                low=(low-bottom)/(top-bottom)
                high=(high-bottom)/(top-bottom)
            piece.face(idx,mat,[(i/n,low),((i+1)/n,low),((i+1)/n,high),(i/n,high)])
    if arc and closed:
        piece.face([ring[0] for ring in rings],mat,smooth=False)
        piece.face([ring[-1] for ring in reversed(rings)],mat,smooth=False)
    elif caps and not closed:
        piece.face(list(reversed(rings[0])),mat,smooth=False)
        piece.face(rings[-1],mat,smooth=False)

def bead(o,axis,r,w,mat=G,n=24,*,front=None,arc=None):
    spin(o,axis,[(w*sin(tau*k/6),r+w*cos(tau*k/6)) for k in range(6)],
         mat,n,front=front,arc=arc,closed=True)

def rod(p,q,r,m,n=8,cap=False):
    spin(p,q-p,[(0.,r),((q-p).length,r)],m,n,caps=cap)

def rivet(p,a,r=.008):
    spin(p,a,[(-.002,r),(.002,r),(.004,r*.7),(.005,r*.34)],G,9)

def bail(p,n,width,rise):
    """Wire carrying bail with pivots and a fold-over return."""
    t=n.cross(Y).normalized()
    pts=[p+width*cos(pi*j/14)*t+rise*sin(pi*j/14)*Y for j in range(15)]
    for a,b in zip(pts,pts[1:]):
        rod(a,b,.0055,B,7)
    for sign in [-1,1]:
        rod(p+sign*.051*t,p+sign*(width+.006)*t,.012,B,9)
        rivet(p+sign*width*t,t*sign,.013)

def lamp(o,direction,lens,screen):
    # A different lens profile is used for the taller side lights.
    y=.119 if screen else .101
    r=.116 if screen else .104
    body=D if screen else B
    spin(o,Y,[(-y-.102,r*.59),(-y-.097,r*.75),(-y-.089,r*.81),
              (-y-.083,r*.81),(-y-.078,r*.85),(-y-.063,r*.93),
              (-y-.038,r*.96),(-y-.025,r+ .018),(-y-.011,r+.018),(-y-.005,r)],body,28)
    for h,rad in [(-y-.086,r*.807),(-y-.027,r+.015),(-y-.004,r+.004),(y+.002,r+.005)]:
        bead(o+h*Y,Y,rad,.0043,G,28)
    # A central bull's-eye belt is flanked by four prismatic rings each side.
    profile=[]
    for j in range(-4,5):
        height=2.*j*y/9.
        half=y/9.
        if j==0:
            meridian=[(-1.,-.006),(-.613,.003),(.0,.007),(.613,.003)]
        elif j<0:
            meridian=[(-1.,-.006),(-.68,-.006),(-.43,.005),(.89,.003)]
        else:
            meridian=[(-1.,-.006),(-.89,.003),(.43,.005),(.68,-.006)]
        profile.extend([(height+half*dh,r+dr) for dh,dr in meridian])
    profile.append((y,r-.006))
    spin(o,Y,profile,lens,28,front=direction,caps=False)
    # Chimney: rolled cap, black vents, raised crown and removable wick cover.
    spin(o,Y,[(y,r+.009),(y+.009,r+.018),(y+.019,r+.018),
              (y+.026,r+.011),(y+.034,r*.821),(y+.059,r*.687),(y+.064,r*.571)],body,28)
    spin(o,Y,[(y+.055,r*.55),(y+.094,r*.55)],K,21)
    bead(o+Y*(y+.016),Y,r+.017,.004,G,28)
    for j in range(10):
        p=o+r*.558*(X*cos(tau*j/10)+Z*sin(tau*j/10))
        rod(p+Y*(y+.055),p+Y*(y+.095),.0065,body,6)
    spin(o,Y,[(y+.089,r*.719),(y+.099,r*.732),(y+.104,r*.64),
              (y+.111,r*.612),(y+.125,r*.235)],B,24)
    bead(o+Y*(y+.094),Y,r*.701,.004,G,24)
    rivet(o+Y*(y+.125),Y,.021)
    a,u,v=basis(Y,direction)
    if screen:
        # Sector screen: 112.5 degrees of unobstructed light towards the bow
        # and the corresponding beam. Brass lips protect the curved enamel.
        cut=radians(60.75)
        shield=(cut,tau-cut)
        spin(o,Y,[(-.171,.176),(-.157,.186),(.166,.186),(.173,.176),
                  (.163,.167),(-.157,.167)],D,26,front=direction,arc=shield,closed=True)
        for h in (-.167,.17):
            bead(o+Y*h,Y,.179,.006,G,26,front=direction,arc=shield)
        for sign in (-1,1):
            radial=u*cos(cut)+v*(sign*sin(cut))
            p=o+.176*radial
            rod(p-.165*Y,p+.17*Y,.0084,G)
            for h in [-.136,.136]:
                rod(o+.097*radial+h*Y,p+h*Y,.0122,B,8)
                rivet(p+.01*radial+h*Y,radial)
        for j in range(5):
            m=cut+.27+(tau-2*cut-.54)*j/4
            normal=u*cos(m)+v*sin(m)
            p=o+.187*normal
            for h in [-.124,.124]:
                rivet(p+h*Y,normal)
    else:
        bail(o+Y*(y+.072),direction,.078,.119)
    # Four slender drop guards clear the fluted lens.
    angles=[-.817,.817] if screen else [tau*(j+.5)/5. for j in range(5)]
    for angle in angles:
        radial=u*cos(angle)+v*sin(angle)
        p=o+radial*(r+.011)
        rod(p-(y+.019)*Y,p+(y+.015)*Y,.0067,G,8)
        for sign in [-1,1]:
            q=p+(y+.001)*Y*sign
            rod(q-.012*Y,q+.012*Y,.009,B,9)

for side,lens,name in [(-1,RED,'Port'),(1,GREEN,'Starboard')]:
    o=V((side*3.015,2.814,.578))
    d=V((side*sin(radians(56.25)),0.,-cos(radians(56.25))))
    piece=Assembly(name+' running light',o)
    lamp(o,d,lens,True)
    foot=V((side*2.904,2.462,.578))
    spin(foot,Y,[(-.08,.061),(-.06,.061),(-.041,.052),(.025,.052),(.035,.071),(.058,.074),(.068,.066)],B,20)
    bead(foot+.046*Y,Y,.071,.006,G)
    rod(foot+.042*Y,o-.186*Y,.048,B,16)
    rod(foot-.047*Y,o-.221*Y,.023,B,10)
    rod(o-.234*Y,o-.206*Y,.073,G,20)
    piece.commit()

for name,lens,x,y,z,mast in [
    ('Mainmast lantern',AFT,.36,3.126,1.934,1.72),
    ('Foremast lantern',FORE,-.349,2.648,-5.57,-5.35)]:
    o=V((x,y,z))
    centre=V((0.,y,mast))
    d=(o-centre).normalized()
    piece=Assembly(name,o)
    lamp(o,d,lens,False)
    # Forged lower arm and diagonal brace on two bolted saddle straps.
    for h in [-.31,-.113]:
        p=centre+Y*h
        spin(p,Y,[(-.028,.214),(-.025,.222),(.025,.222),(.028,.214),
             (.025,.185),(-.025,.185)],B,18,front=d,arc=(-1.01,1.01),closed=True)
        for sign in (-1,1):
            n=d*cos(.83)+Y.cross(d)*(sign*sin(.83))
            rivet(p+.222*n,n,.013)
    p=centre+.205*d
    rod(p-.124*Y,o-.188*Y,.033,B,14)
    rod(p-.302*Y,o-.194*Y,.02,B,12)
    rod(p-.312*Y,p-.113*Y,.035,B,12)
    spin(o,Y,[(-.232,.043),(-.215,.059),(-.202,.074),(-.198,.08),(-.188,.079),(-.178,.054)],B,20)
    bead(o-.193*Y,Y,.078,.0047,G)
    piece.commit()

# Hood on the forward side of the existing gimballed compass. Its lower
# lip carries an amber strip below eye level and leaves the heading free.
a=.401
axis=V((0.,cos(a),sin(a)))
forward=V((0.,sin(a),-cos(a)))
card=V((.708,3.758,7.792))
piece=Assembly('Binnacle lamp',card)
arc=(-1.098,1.098)
spin(card,axis,[(.004,.248),(.018,.255),(.036,.255),(.066,.25),
                (.082,.238),(.096,.221),(.103,.201),(.107,.178),(.105,.168),
                (.096,.168),(.093,.2),(.086,.219),(.076,.23),
                (.06,.237),(.007,.237)],B,36,front=forward,arc=arc,closed=True)
for height,r,w in [(.022,.255,.004),(.098,.215,.0034),(.102,.17,.0043)]:
    bead(card+height*axis,axis,r,w,G,36,front=forward,arc=arc)
# A dark internal baffle prevents glare from behind the wheel.
spin(card,axis,[(.092,.169),(.103,.17),(.108,.165),(.104,.161),(.091,.163)],
     D,32,front=forward,arc=arc,closed=True)
small=(-.866,.866)
spin(card,axis,[(.058,.225),(.07,.213),(.079,.198),(.088,.182)],DIAL,28,
     front=forward,arc=small,caps=False)
for i in range(9):
    a=2.02*i/8.-1.01
    radial=forward*cos(a)+axis.cross(forward)*sin(a)
    p=card+.26*radial+.046*axis
    if i%2==0:
        rivet(p-.008*radial,radial,.0071)
    else:
        n=axis.cross(radial)
        rod(p-.021*n,p+.021*n,.0037,G,7)
piece.commit()
bpy.ops.wm.save_as_mainfile(filepath=str(here/'Aurora-Lanterns.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(output),export_format='GLB',export_normals=True,
                         export_texcoords=True,export_materials='EXPORT',export_yup=True)
