"""Aurora deck fittings. Tested on Blender 4.3. Run in background from any directory.
All input dimensions in metres, ship coordinates x starboard, y up, z aft.
The resulting Blender file is editable. Export pivots are also used in game.
"""
import bpy, bmesh, math, random, os
from mathutils import Vector as V, Matrix
from math import cos,sin,sqrt,pi,tau,radians
from pathlib import Path
folder=Path(__file__).resolve().parent
art=folder.parent.parent/'art'
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
scene.unit_settings.system='METRIC'
scene.render.engine='CYCLES'
scene.cycles.samples=32
X=V((1.,0.,0.));Y=V((0.,1.,0.));Z=V((0.,0.,1.));O=V((0.,0.,0.))
rng=random.Random(1907)
def cv(p):
    return V((p[0],-p[2],p[1]))
def color(code):
    rgb=[int(code[i:i+2],16)/255 for i in (0,2,4)]
    return tuple([v/12.92 if v<.04045 else ((v+.055)/1.055)**2.4 for v in rgb]+[1.])
palette={}
def surface(name,hex,metal=0.,rough=.44):
    m=bpy.data.materials.new(name)
    m.use_nodes=True
    bs=m.node_tree.nodes.get("Principled BSDF")
    bs.inputs['Base Color'].default_value=color(hex)
    bs.inputs['Metallic'].default_value=metal
    bs.inputs['Roughness'].default_value=rough
    m.diffuse_color=color(hex)
    palette[name]=m
    return name
C=surface('Rosewood','692e16',.0,.276)
W=surface('Oak','ac6435',.0,.363)
E=surface('Ebony','331b13',0.,.273)
B=surface('Brass','d7a150',.92,.223)
L=surface('Bright brass','edc37b',.89,.17)
P=surface('Patinated bronze','7c522d',.843,.411)
F=surface('Blackened steel','272628',.712,.348)
I=surface('Compass ivory','e9d5a9',0.,.52)
K=surface('Dial ink','182129',.24,.43)
R=surface('Crimson enamel','b43726',.191,.297)
D=surface('Pine enamel','162f35',.251,.279)
H=surface('Manila','bd9055',.0,.753)
T=surface('Weathered tar','3f2e23',.0,.889)
A=surface('Sailcloth','b4aa88',.0,.853)
N=surface('Sailcloth blue','375360',.0,.84)
class Part:
    def __init__(self):
        self.p=[];self.f=[];self.m=[];self.uv=[];self.sm=[]
    def face(self,indices,mat,uv=None,smooth=True):
        self.f.append(tuple(indices)); self.m.append(mat); self.sm.append(smooth)
        self.uv.append(uv or [(self.p[i][0],self.p[i][1]+.83*self.p[i][2]) for i in indices])
    def add(self,p):
        self.p.append(V(p))
        return len(self.p)-1
    def finish(self,name,pivot=O):
        mesh=bpy.data.meshes.new(name)
        mesh.from_pydata([cv(v-pivot) for v in self.p],[],self.f)
        mats=list(dict.fromkeys(self.m))
        for key in mats:mesh.materials.append(palette[key])
        uv=mesh.uv_layers.new(name='UVMap')
        for poly,key,faceuv,sm in zip(mesh.polygons,self.m,self.uv,self.sm):
            poly.material_index=mats.index(key)
            poly.use_smooth=sm
            for i,p in zip(poly.loop_indices,faceuv):uv.data[i].uv=p
        mesh.update()
        bm=bmesh.new()
        bm.from_mesh(mesh)
        for edge in bm.edges:
            if len(edge.link_faces)==2 and edge.calc_face_angle(0.)>.874:edge.smooth=False
        bm.to_mesh(mesh);bm.free()
        obj=bpy.data.objects.new(name,mesh)
        scene.collection.objects.link(obj)
        obj.location=cv(pivot)
        print('BUILT',name,len(mesh.vertices),'verts',len(mesh.polygons),'faces',flush=True)
        return obj
def polar(axis):
    q=V(axis).normalized()
    u=q.cross(Y if abs(q.y)<.91 else Z).normalized()
    return q,u,q.cross(u)
def lathe(p,axis,profile,mat,n=32,closed=False,cap=True):
    """Pairs (distance along axis, radius). UV grain follows the spindle."""
    a,u,v=polar(axis)
    stride=len(shape.p)
    rings=len(profile)
    rim=0.
    for j,(height,r) in enumerate(profile):
        for i in range(n):
            ang=tau*i/n
            shape.add(p+a*height+(u*cos(ang)+v*sin(ang))*r)
    if cap and not closed:
        shape.face([stride+i for i in reversed(range(n))],mat,smooth=False)
        shape.face([stride+n*(rings-1)+i for i in range(n)],mat,smooth=False)
    for j in range(rings if closed else rings-1):
        low=stride+j*n;high=stride+((j+1)%rings)*n
        h,r=profile[j];hh,rr=profile[(j+1)%rings]
        old=rim;rim+=math.hypot(hh-h,rr-r)
        for i in range(n):
            k=(i+1)%n
            aa=tau*(r+rr)*.5*i/n;ab=tau*(r+rr)*.5*(i+1)/n
            nuv=[(aa,old),(ab,old),(ab,rim),(aa,rim)]
            if closed:nuv=[(old,aa),(old,ab),(rim,ab),(rim,aa)]
            shape.face([low+i,low+k,high+k,high+i],mat,nuv)
def stem(p,q,r,m,n=16,edge=0.):
    axis=q-p
    h=axis.length
    a=min(h*.28,edge,r*.48)
    profile=[(0.,r),(h,r)] if a==0 else [(0.,r-a),(.33*a,r-.18*a),(a,r),(h-a,r),(h-.33*a,r-.18*a),(h,r-a)]
    lathe(p,axis,profile,m,n)
def ring(p,normal,rad,r,m,n=48,k=8):
    lathe(p,normal,[(r*sin(tau*i/k),rad+r*cos(tau*i/k)) for i in range(k)],m,n,True)
def band(p,axis,inner,outer,width,m,n=60):
    h=width*.5;b=min((outer-inner)*.23,h*.48)
    lathe(p,axis,[(-h+b,outer),(h-b,outer),(h,outer-b),(h,inner+b),(h-b,inner),(-h+b,inner),(-h,inner+b),(-h,outer-b)],m,n,True)
def tube(pts,r,m,n=8,cap=True,twist=0.):
    pts=[V(p) for p in pts]
    start=len(shape.p)
    t=0.
    normals=[]
    for i,p in enumerate(pts):
        f=(pts[min(i+1,len(pts)-1)]-pts[max(0,i-1)]).normalized()
        if i==0:u=polar(f)[1]
        else:u=(u-f*f.dot(u)).normalized()
        v=f.cross(u)
        if i:t+=(p-pts[i-1]).length
        for j in range(n):
            a=tau*j/n
            rad=r*(1.+.115*cos(3.*a+t*twist)) if twist else r
            shape.add(p+rad*(cos(a)*u+sin(a)*v))
        if i:
            a0=start+n*(i-1);a1=a0+n
            for j in range(n):
                j1=(j+1)%n
                x0=tau*r*j/n;x1=tau*r*(j+1)/n
                shape.face([a0+j,a0+j1,a1+j1,a1+j],m,[(x0,prev),(x1,prev),(x1,t),(x0,t)])
        prev=t
    if cap:
        shape.face(list(reversed(range(start,start+n))),m,smooth=False)
        shape.face(list(range(start+n*(len(pts)-1),start+n*len(pts))),m,smooth=False)
def box(c,sz,m,rot=None):
    dims=V(sz)*.5
    points=[V((i*dims.x,j*dims.y,k*dims.z)) for k in (-1,1) for j in (-1,1) for i in (-1,1)]
    start=len(shape.p)
    for p in points:shape.add(c+(rot@p if rot is not None else p))
    for a,b,d,e in ((0,2,3,1),(4,5,7,6),(1,3,7,5),(0,4,6,2),(2,6,7,3),(0,1,5,4)):
        l=(points[a]-points[b]).length;w=(points[a]-points[e]).length
        shape.face([start+i for i in (a,b,d,e)],m,[(0,0),(0,l),(w,l),(w,0)],False)
def screw(p,axis,r,m=B,n=12,slot=True):
    a,u,v=polar(axis)
    lathe(p,a,[(-r*.28,r),(.12*r,r),(.37*r,.81*r),(.43*r,r*.6)],m,n)
    if slot:
        alpha=rng.random()*pi
        q=cos(alpha)*u+sin(alpha)*v
        end=p+.423*r*a
        stem(end-.581*q*r,end+.581*q*r,r*.083,F,5)
def rope(p,q,r,m=H):
    delta=q-p;d=delta.normalized()
    a,u,v=polar(d)
    steps=int(max(6,min(240,delta.length/r*3)))
    for i in range(3):
        pts=[]
        for j in range(steps+1):
            f=j/steps
            ang=f*delta.length/r*1.42+tau*i/3.
            pts.append(p+delta*f+r*.511*(u*cos(ang)+v*sin(ang)))
        tube(pts,.514*r,m if i<2 else H,6)
def rotor(alpha):
    return Matrix.Rotation(alpha,3,'Z')
# The helm pivots around the rudder shaft. Metal bands protect both faces.
shape=Part()
hub=V((0,3.41328,8.115))
lathe(hub,Z,[(-.115,.108),(-.099,.124),(-.082,.13),(-.061,.133),(-.054,.147),(.048,.147),(.066,.139),(.078,.124),(.078,.116),(.085,.111)],C,64)
lathe(hub,Z,[(-.098,.135),(-.086,.154),(-.058,.154),(-.048,.143)],P,56)
lathe(hub,Z,[(.054,.152),(.07,.151),(.076,.147),(.082,.113),(.092,.105),(.094,.097),(.115,.092),(.119,.083)],B,64)
ring(hub+.074*Z,Z,.143,.0038,L,64,6)
band(hub+.108*Z,Z,.076,.099,.009,P)
stem(hub+.118*Z,hub+.124*Z,.078,D,56)
ring(hub+.125*Z,Z,.074,.0032,L,56,6)
ring(hub+.125*Z,Z,.061,.0016,B,56,4)
for i in range(16):
    a=i*pi/8.
    p=hub+.125*Z
    d=V((sin(a),cos(a),0.))
    n=d.cross(Z)
    leg=.058 if i%4==0 else .045 if i%2==0 else .036
    p1=shape.add(p+d*leg);p2=shape.add(p+.008*n+.019*d);p3=shape.add(p-.008*n+.019*d);p4=shape.add(p+.003*Z)
    shape.face([p4,p1,p3],B,smooth=False)
    shape.face([p4,p2,p1],L,smooth=False)
screw(hub+.13*Z,Z,.014,B,20,False)
for i in range(10):
    a=i*tau/10.
    d=V((sin(a),cos(a),0.))
    n=d.cross(Z)
    lathe(hub,d,[(.13,.03),(.149,.036),(.158,.039),(.161,.034),(.174,.031),(.185,.036),(.192,.04),(.206,.042),(.219,.039),(.228,.032),(.238,.029),(.258,.026),(.323,.021),(.344,.022),(.366,.026),(.383,.032),(.394,.033),(.416,.029),(.425,.026),(.452,.022),(.481,.021),(.494,.024),(.503,.029),(.526,.032),(.545,.033),(.641,.036)],W,18)
    for j,h in enumerate([.164,.232,.381,.404,.506,.548]):
        r=[.036,.031,.034,.033,.031,.038][j]
        ring(hub+h*d,d,r,.0039 if j!=5 else .0055,P if j%2 else B,18,6)
    lathe(hub,d,[(.626,.036),(.638,.038),(.655,.036),(.676,.031),(.687,.03),(.751,.038),(.77,.036),(.785,.03),(.793,.017),(.795,.005)],C,24)
    lathe(hub,d,[(.631,.042),(.645,.042),(.652,.04),(.654,.036)],B,26)
    ring(hub+.675*d,d,.031,.003,L,22,6)
    ring(hub+.764*d,d,.037,.0027,P,22,6)
    if i==0:
        for j in range(14):
            height=.682+.0052*j
            ring(hub+d*height,d,.032+.0059*j/14,.003,H,21,5)
    for side in (-1,1):
        screw(hub+.59*d+.0383*Z+.021*n*side,Z,.0086,L)
        screw(hub+.136*d+.078*Z+.023*n*side,Z,.0077,B)
    # Dovetailed joints, with slightly different tones on alternate felloes.
    for j in range(3):
        t=a+.311+.014*j
        u=V((sin(t),cos(t),0))
        s=u.cross(Z)
        lower=.549+.028*j
        start=hub+lower*u+Z*.0363
        stem(start,start+.028*u,.00137,E,5)
# Bent wood felloes and protective brass rubbing strips.
lathe(hub,Z,[(-.028,.639),(.024,.639),(.032,.634),(.036,.623),(.036,.556),(.032,.548),(.025,.545),(-.025,.545),(-.036,.556),(-.036,.621)],C,128,True)
for s in [-1,1]:
    band(hub+.036*Z*s,Z,.552,.564,.007,B,96)
    band(hub+.036*Z*s,Z,.615,.626,.007,B,96)
    ring(hub+.036*Z*s,Z,.606,.00189,L,96,5)
    ring(hub+.036*Z*s,Z,.573,.00146,P,96,5)
band(hub,Z,.638,.641,.024,P,96)
shape.finish('TurnedHelm',hub)
# Offset magnetic binnacle. Inclined glass and a separate pivoting card.
shape=Part()
tilt=.401
incline=Matrix.Rotation(tilt,3,'X')
axis=incline@Y
along=incline@Z
centre=V((.708,3.758,7.792))
collar=V((0,3.456,7.895))
body=centre-axis*.16
# Spindle housing, flanged support arm, and bracket.
lathe(collar,Y,[(-.39,.168),(-.31,.172),(-.285,.183),(-.263,.185),(-.259,.164),(.112,.164),(.15,.198),(.168,.192),(.199,.136),(.207,.088),(.212,.021)],P,44)
for off,r,w in [(-.27,.181,.007),(.113,.171,.008),(.144,.194,.006)]:
    ring(collar+Y*off,Y,r,w,B,48,8)
screw(collar+Y*.216,Y,.029)
stem(collar-Y*.041,body-Y*.132,.046,P,22)
stem(collar+Y*.049,body-Y*.046,.036,B,24)
stem(collar-Y*.25,X*.515+collar-Y*.015,.031,P)
base=V((centre.x,3.322,body.z))
lathe(base,Y,[(0.,.043),(.01,.053),(.024,.057),(.063,.063),(.107,.089),(.134,.098),(.155,.092),(.211,.139),(.251,.179),(.284,.198)],D,42)
for h,r in [(.009,.049),(.104,.089),(.152,.092)]:
    ring(base+Y*h,Y,r,.0068,B)
lathe(centre,axis,[(-.193,.109),(-.18,.152),(-.157,.192),(-.141,.211),(-.116,.232),(-.082,.242),(-.047,.245),(-.029,.247),(-.021,.247)],P,64)
band(centre-axis*.042,axis,.18,.254,.033,B,80)
band(centre-axis*.02,axis,.206,.25,.028,D,80)
band(centre-axis*.002,axis,.196,.248,.026,B,80)
ring(centre+.011*axis,axis,.246,.0046,L,80,6)
ring(centre+.011*axis,axis,.208,.003,F,80,6)
ring(centre+.011*axis,axis,.203,.002,L,80,6)
for i in range(12):
    a=i*tau/12.
    d=X*sin(a)-along*cos(a)
    screw(centre+.228*d+.011*axis,axis,.0081,P)
for s in [-1,1]:
    stem(centre+s*.212*X-.094*axis,centre+s*.27*X-.094*axis,.038,P,18,.008)
    screw(centre+s*.266*X-.094*axis,s*X,.034,B)
    ring(centre+s*.184*X-.17*axis,X,.057,.009,P,28,6)
# Red lubber line pointing forward.
q=centre-axis*.001-.201*along
idx=[shape.add(q+X*.015+axis*.016),shape.add(q-X*.015+axis*.016),shape.add(q+.047*along+axis*.012)]
shape.face(idx,R,smooth=False)
# Curved guard and lower grab tubes.
tube([centre+X*(.312*sin(-1.799+3.598*i/32))-.312*along*cos(-1.799+3.598*i/32)-axis*.072 for i in range(33)],.014,B,10)
shape.finish('Binnacle')
shape=Part()
# Card exported in a horizontal frame, tilted with its gimbal by Godot.
card=centre
stem(card-.017*Y,card,.197,K,96)
for r,th,m in [(.192,.00135,I),(.163,.0011,B),(.117,.0011,B),(.049,.0016,I),(.039,.0011,B)]:
    ring(card+Y*.0009,Y,r,th,m,80,5)
for i in range(120):
    a=tau*i/120.
    d=X*sin(a)-Z*cos(a)
    n=X*cos(a)+Z*sin(a)
    r1=.152 if i%10==0 else .164 if i%5==0 else .178
    w=.00224 if i%5==0 else .00123
    q=card+Y*.0023
    idx=[shape.add(q+d*k+n*w*s) for k,s in [(r1,-1),(r1,1),(.19,1),(.19,-1)]]
    shape.face(idx,I if i else R,smooth=False)
    if i%15==0:
        leg=.12 if i%30==0 else .099
        for sign in (-1,1):
            pts=[q+.03*d,q+.058*d+sign*.024*n,q+leg*d]
            if sign<0:pts.reverse()
            shape.face([shape.add(p) for p in pts],(R if i==0 else I) if sign==1 else B,smooth=False)
stem(card+.003*Y,card+.009*Y,.031,P,29)
screw(card+.009*Y,Y,.016,L,20,False)
# Thin geometric cardinal letters remain legible in a moving reflection.
letters={
    'N': [(-1,1),(-1,-1),(1,1),(1,-1)],
    'E': [(1,1),(-1,1),(-1,-1),(1,-1),(-1,-1),(-1,0),(.67,0)],
    'W': [(-1,-1),(-.6,1),(0,.15),(.6,1),(1,-1)],
    'S': [(.94,-.88),(.4,-1),(-.6,-1),(-1,-.67),(-.89,-.2),(-.42,-.06),(.52,.06),(.84,.28),(.91,.72),(.51,1),(-.41,1),(-.94,.79)]
}
for i,letter in enumerate('NESW'):
    a=i*pi*.5
    d=X*sin(a)-Z*cos(a)
    n=X*cos(a)+Z*sin(a)
    pts=[card+Y*.004+.134*d+n*u*.0117+Z*v*.014 if i==0 else card+Y*.004+.134*d+n*u*.0117-d*v*.014 for u,v in letters[letter]]
    tube(pts,.00253,I if i else R,7)
shape.finish('CompassRose',card)
def deck(z,x=0.):
    u=min(1.,max(0.,(z-2.)/6.))
    return 1.821+1.248*((z+11.32)/21.5-.554)**2*3.69+.221*u*u*(3.-2.*u)-.266+.086*(1.-x*x/9.)
# Two mahogany skylights with storm bars, latches, hold-open stays and trim.
shape=Part()
for z,l,w,h in [(4.82,4.18,2.83,.855),(-1.86,3.22,2.618,.61)]:
    floor=deck(z)+h
    top=floor+.37
    for end in [-1.,1.]:
        v=z+end*(l*.275-.026)
        box(V((0.,top-.034,v)),(1.516,.07,.086),C)
        box(V((0.,top+.0005,v)),(1.519,.019,.012),B)
        for s in (-1.,1.):
            box(V((s*.537,top+.014,v)),(.118,.017,.164),P)
            for side in (-1.,1.):
                screw(V((s*.537+.034*side,top+.023,v+.056*end)),Y,.01,B,10)
            p=V((s*.537,top+.034,v))
            stem(p-X*.064,p+X*.064,.019,B,13)
    for s in (-1.,1.):
        edge=V((s*.692,top-.025,z))
        box(edge,(.08,.078,l*.55),C)
        box(edge+s*.041*X,(.006,.025,l*.55),B)
        for k in range(4):
            zz=z+(k-1.5)*l*.104
            box(V((s*.34,top-.012,zz)),(.65,.047,.055),W)
            box(V((s*.34,top+.012,zz)),(.65,.008,.012),P)
        for k in range(4):
            x=s*(.153+k*.123)
            stem(V((x,top+.033,z-l*.266)),V((x,top+.033,z+l*.266)),.0095,B,8)
        for d in (-1.,1.):
            p=V((s*.4,top+.032,z+l*.246*d))
            stem(p-.31*X,p+.31*X,.014,P,8)
        for k in range(7):
            p=V((s*.693,top+.015,z+l*.078*(k-3.)))
            screw(p,Y,.011,B,10,False)
        # The teak perimeter covers the bright cut ends of the deckhouse.
        box(V((s*(w*.5+.021),floor+.042,z)),(.112,.176,l+.217),W)
        box(V((s*(w*.5+.079),floor+.076,z)),(.01,.024,l+.209),B)
        for d in (-1.,1.):
            p=V((s*(w*.5-.08),floor+.135,z+d*(l*.5+.026)))
            box(p,(.254,.014,.129),P)
            for x in (-.092,.092):screw(p+X*x+.008*Y,Y,.014,L,10,False)
    box(V((0.,top-.01,z)),(.071,.117,l*.56),C)
    for s in (-1.,1.):
        box(V((0.,floor+.08,z+s*(.5*l+.071))),(w+.165,.125,.094),C)
        box(V((0.,floor+.124,z+s*(.5*l+.126))),(w+.171,.009,.016),B)
    # Close hardware on the sliding entrance.
    for x in (-.376,.376):
        p=V((x,floor-.175,z+.51*l+.079))
        box(p,(.151,.092,.036),P)
        stem(p-Y*.064,p+.064*Y,.025,B,12)
        screw(p+X*.054+Z*.022,Z,.012,B)
    if z>0:
        for s in [-1,1]:
            # A recessed brass-framed oval light on each quarter.
            centre2=V((s*.993,floor-.297,z+.5*l+.026))
            stem(centre2-.05*Z,centre2+Z*.006,.17,D,32)
            band(centre2+Z*.009,Z,.135,.179,.043,B,40)
            ring(centre2+Z*.03,Z,.138,.009,P,44)
            for i in range(8):
                a=i*pi/4.
                screw(centre2+.031*Z+.158*(X*cos(a)+Y*sin(a)),Z,.009,L,10,False)
# Wind scoops made from spun brass with a dark red enamel throat.
for s in (-1.,1.):
    for j in range(2):
        z=6.29-j*12.65
        x=s*(1.991-j*.63)
        p=V((x,deck(z,x)-.019,z))
        lathe(p,Y,[(0.,.151),(.038,.157),(.041,.146),(.057,.129),(.07,.108),(.23,.104),(.47,.098),(.53,.105),(.541,.108)],P,28)
        for h,r in [(.034,.15),(.081,.112),(.445,.105),(.492,.11)]:
            ring(p+Y*h,Y,r,.008,B,24,5)
        length=.16
        bend=p+.532*Y-Z*length
        pts=[bend+Z*(length*cos(i*pi/18.))+Y*(length*sin(i*pi/18.)) for i in range(10)]
        tube(pts,.105,B,24,False)
        mouth=bend+.16*Y
        lathe(mouth,-Z,[(0.,.105),(.034,.109),(.065,.121),(.11,.151),(.14,.178),(.149,.193),(.155,.196)],B,30,False,False)
        lathe(mouth,-Z,[(.152,.185),(.131,.16),(.088,.123),(.023,.09),(-.032,.084)],R,30,False,False)
        stem(mouth-.037*Z,mouth-.016*Z,.092,E,28)
        ring(mouth-.152*Z,Z,.19,.0097,L,34)
shape.finish('Coachroofs')
# Ship's bell, a knotted bell rope, and a pair of cleated manila warps.
shape=Part()
foot=V((-.946,deck(4.82)+.855+.112,6.032))
p=foot+Y*.489
for h,r in [(0.,.113),(.046,.079),(.076,.045)]:
    stem(foot+h*Y,foot+(h+.04)*Y,r,P,24,.006)
for i in range(5):
    a=tau*i/5.
    screw(foot+.048*Y+.096*(X*sin(a)+Z*cos(a)),Y,.009,B)
lathe(foot,Y,[(.1,.038),(.13,.049),(.158,.034),(.43,.031),(.524,.044),(.541,.039),(.548,.012)],W,24)
for h in [.166,.421,.519]:ring(foot+h*Y,Y,.04,.0058,B,24,6)
tube([p-.041*Z,p+.17*Z,p+.243*Z-.015*Y,p+.267*Z-.032*Y],.022,B,10)
tube([p-.168*Y,p-.071*Y+.11*Z,p-.035*Y+.18*Z,p+.221*Z],.013,B,9)
bell=p+Z*.261-Y*.031
ring(bell,Y,.032,.0063,P,25,6)
lathe(bell,-Y,[(.005,.021),(.035,.026),(.044,.052),(.057,.072),(.069,.078),(.082,.081),(.113,.083),(.156,.094),(.179,.103),(.209,.13),(.223,.141),(.232,.146),(.24,.146),(.24,.13),(.201,.099),(.168,.083),(.111,.069),(.071,.062)],B,48,False,False)
for h,r in [(.054,.066),(.084,.082),(.099,.083),(.211,.133),(.227,.144)]:
    ring(bell-h*Y,Y,r,.0033,L,42,6)
stem(bell-.128*Y,bell-.245*Y,.011,E)
ring(bell-.236*Y,Z,.021,.007,P,17)
rope(bell-.24*Y,bell-.413*Y,.011,H)
for i in range(4):ring(bell-(.383+.009*i)*Y,Y,.017,.005,H,16,5)
pts=[bell-.432*Y+.024*Y*cos(i*tau/28.)+.014*X*sin(i*tau/28.) for i in range(29)]
tube(pts,.005,H,6)
# A pair of elliptical coils, with gaps between the layered turns.
for s in [-1.,1.]:
    c=V((s*1.436,deck(7.413,s*1.436)+.044,7.413))
    path=[]
    for j in range(392):
        a=j*tau/53.
        r=.083+.000457*j
        delta=X*r*(cos(a)+.043*sin(6.*a))+Z*(r*1.164*sin(a)+.013*cos(3.*a))
        p=c+delta
        p.y=deck(p.z,p.x)+.028+.008*cos(a*2.)+.005*sin(a*3.)+.029*j/391.
        path.append(p)
    tube(path,.0132,H,9,twist=119.)
    last=path[-1]
    end=V((1.459*s,deck(8.48)+.215,8.48))
    for k in range(45):
        u=(k+1)/45.
        pt=last.lerp(end,u)+X*(.167*s*sin(pi*u))
        pt.y=max(deck(pt.z,pt.x)+.025,pt.y-.137*sin(pi*u))
        path.append(pt)
    tube(path[-46:],.0126,H,9,twist=127.)
shape.finish('BellAndWarps')
# Bow detailing. The gammoning binds the bowsprit inboard of the dolphin striker.
shape=Part()
for side in [-1.,1.]:
    z=-9.65;x=side*.381
    base=V((x,deck(z,x)-.036,z))
    box(base+.204*Y,(.154,.451,.178),C)
    box(base+.41*Y,(.179,.045,.212),P)
    box(base+.44*Y,(.16,.02,.194),B)
    stem(base+.322*Y-.193*Z,base+.322*Y+.193*Z,.039,P,16,.014)
    for i in range(3):
        p=base+Y*(.197+.043*i)
        pts=[p+X*.131*cos(tau*j/29.)+Z*.15*sin(tau*j/29.) for j in range(30)]
        tube(pts,.022,H,7,twist=68.)
    rope(base+Y*.249+Z*.136,base+X*(-side*.232)-Z*1.178+Y*.421,.018,H)
    for h in [.117,.341,.437]:
        screw(base+h*Y+Z*.099,Z,.014,B)
origin=V((0,1.96,-8.58))
sprit=V((0,4.18,-16.614))-origin
for f in [.469,.71]:
    p=origin+sprit*f
    for k in range(12):
        ring(p+sprit.normalized()*.027*k,sprit,.188-.107*f,.0143,H,20,6)
    for i in (-1.,1.):
        p2=p+X*i*(.176-.108*f)
        tube([p2,p2+Y*.041+sprit*.014,p2+sprit*.036],.0095,T,7)
# Oxidised bronze bow shroud tangs and a small safety net below the spar.
for side in (-1.,1.):
    rail=V((side*1.038,2.854,-8.86))
    tip=V((0,4.18,-16.614))
    def net(f,u):
        P=rail.lerp(tip,f)
        Q=origin.lerp(tip,f+.041*(1.-f))
        return P.lerp(Q,u)-Y*(.098+.077*sin(pi*u))*(1.-f)
    for k in range(9):
        tube([net(.234+.027*i,k/8.) for i in range(28)],.0097 if k in [0,8] else .0052,T,5)
    for j in range(22):
        tube([net(.237+.031*j,k/8.) for k in range(9)],.0071,T,5)
shape.finish('Foredeck')
# A blue rolled canvas on the weather side, bundled in linen ties.
shape=Part()
centre3=V((-.91,deck(-1.86)+.61+.231,-1.85))
for r,y in [(.137,.0),(.096,.165)]:
    p=centre3+Y*y
    n=44
    slices=48
    start=len(shape.p)
    straps=[-.831,-.082,.806]
    for j in range(slices+1):
        t=j/slices
        z=-1.143+2.286*t
        tension=sum([math.exp(-((z-a)/.062)**2) for a in straps])
        for i in range(n):
            theta=tau*i/n
            rad=r*(1.-tension*.147+.054*cos(5*theta-z*2.)+.031*sin(11.*theta+sin(z*5.))+.019*cos(theta*14.-z*6.))
            length=z+.03*cos(theta*3.)*(abs(t-.5)*2.)**5
            shape.add(p+V((cos(theta)*rad,sin(theta)*rad*.91,length)))
        if j:
            lo=start+n*(j-1);hi=lo+n
            for i in range(n):
                k=(i+1)%n
                shape.face([lo+i,lo+k,hi+k,hi+i],N if y==0. else A)
    for s in (-1.,1.):
        q=p+s*Z*1.131
        stem(q-.007*Z,q+.007*Z,r*.91,N if y==0 else A,25)
        ring(q+s*.007*Z,Z,r*.66,.013,N if y==0 else A,23,5)
for z in straps:
    for shift in [-.021,.012]:
        pts=[centre3+Z*(z+shift)+Y*(.045+.183*sin(i*tau/36.))+X*.128*cos(i*tau/36.) for i in range(37)]
        tube(pts,.014,H,8,twist=112.)
shape.finish('StormCanvas')
bpy.data.objects['CompassRose'].rotation_euler.x=.401
for ob in scene.objects:
    ob.select_set(True)
bpy.context.view_layer.objects.active=bpy.data.objects['TurnedHelm']
bpy.ops.wm.save_as_mainfile(filepath=str(folder/'Aurora-Fittings.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(art/'fittings.glb'),export_format='GLB',export_yup=True,
    export_apply=True,export_normals=True,export_tangents=False,export_texcoords=True,export_materials='EXPORT', export_animations=False)
print('Export complete')
