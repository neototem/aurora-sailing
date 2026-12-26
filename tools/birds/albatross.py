"""Create the wandering albatross and both game meshes with Blender 4.3.

Input axes are those of Aurora (metres, y up, -z forward). The continuous
airfoil, its overlapping remiges, and the dorsal and ventral coverts share
one set of stations. UV2 marks the surface and drives the runtime rig.
"""
import bpy
import math
import random
from array import array
from pathlib import Path
from math import sin, cos, pi, sqrt, exp
from mathutils import Vector

ROOT = Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = "METRIC"
scene.name = "Diomedea exulans"
scene.render.engine = "CYCLES"
scene.world = bpy.data.worlds.new("Open sky")
scene.world.color = (.14,.19,.25)
rng = random.Random(771277)
BODY, SKIN, VANE, TAIL, BILL, CORNEA, TOE, EYE, LID, DARK = range(10)
TAU = 2*pi


def lerp(a,b,t): return a+(b-a)*t

def clamp(x,a=0,b=1): return max(a,min(x,b))

def smooth(a,b,t):
    u=clamp((t-a)/(b-a))
    return u*u*(3-2*u)

def rgb(hexcode):
    return Vector(((hexcode>>16)/255, ((hexcode>>8)&255)/255, (hexcode&255)/255))

def pigment(col, tone=1.0):
    return tuple(clamp(x*tone) for x in col)

def profile(stations, z):
    """Cubic Hermite interpolation, component-wise monotone tangents."""
    if z<=stations[0][0]:
        return stations[0][1:]
    for i, b in enumerate(stations[1:]):
        if z<=b[0]:
            a=stations[i]
            prev=stations[max(0,i-1)]
            after=stations[min(len(stations)-1,i+2)]
            h=b[0]-a[0]
            t=(z-a[0])/h
            def hermite(k):
                slope=(b[k]-a[k])/h
                def tangent(v):
                    if v*slope<0 or not slope: return 0.
                    return 2*slope*v/(slope+v)
                prev_d=(a[k]-prev[k])/(a[0]-prev[0]) if i else slope
                next_d=(after[k]-b[k])/(after[0]-b[0]) if b!=after else slope
                d1=tangent(prev_d)
                d2=tangent(next_d)
                return lerp(a[k],b[k],t*t*(3-2*t))+h*t*(1-t)*((1-t)*d1-t*d2)
            return tuple(hermite(k) for k in range(1,len(a)))
    return stations[-1][1:]

def steps(stations,count):
    for a,b in zip(stations,stations[1:]):
        for i in range(count):
            yield lerp(a[0],b[0],i/count)
    yield stations[-1][0]

def game_to_blender(p):
    x,y,z=p
    return (x,-z,y)

def blender_to_game(p):
    x,y,z=p
    return (x,z,-y)


class Part:
    """All artwork remains separable in Blender; one indexed surface in game."""
    def __init__(self, name):
        self.name=name
        self.xyz=[]
        self.properties=[]
        self.faces=[]
        parts.append(self)
    def v(self,point,uv,col,kind,zone=0.):
        idx=len(self.xyz)
        self.xyz.append(game_to_blender(point))
        self.properties.append((*uv,float(kind),zone,*col))
        return idx
    def face(self,verts,invert=False):
        self.faces.append(tuple(reversed(verts)) if invert else tuple(verts))
    def strip(self,a,b,invert=False,closed=False):
        for j in range(len(a) if closed else len(a)-1):
            k=(j+1)%len(a)
            self.face((a[j],a[k],b[k],b[j]),invert)
    def cap(self,row,invert):
        self.face(row,invert)
    def export(self,collection,shade):
        if not self.faces: return
        mesh=bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.xyz,[],self.faces)
        mesh.update()
        mesh.validate(verbose=True)
        mesh.polygons.foreach_set('use_smooth',[True]*len(mesh.polygons))
        mesh.update()
        obj=bpy.data.objects.new(self.name,mesh)
        collection.objects.link(obj)
        obj.data.materials.append(shade)
        color=mesh.color_attributes.new(name="Pigment",type='BYTE_COLOR',domain='POINT')
        uv=mesh.uv_layers.new(name="Vane")
        rig=mesh.uv_layers.new(name="Rig")
        for index,d in enumerate(self.properties):
            color.data[index].color_srgb=(*d[-3:],1.)
        for loop in mesh.loops:
            props=self.properties[loop.vertex_index]
            uv.data[loop.index].uv=props[:2]
            rig.data[loop.index].uv=props[2:4]
        mesh.calc_loop_triangles()
        offset=len(rows)//13
        for v,props in zip(mesh.vertices,self.properties):
            n=blender_to_game(v.normal)
            if v.normal.length_squared<.95:
                raise ValueError('%s invalid normal %d' % (self.name,v.index))
            rows.extend((*blender_to_game(v.co),*n,*props))
        for tri in mesh.loop_triangles:
            a,b,c=tri.vertices
            # Godot's front winding is clockwise.
            indices.extend((offset+a,offset+c,offset+b))


def tube(mesh, points, radius, color, kind, n=8):
    pts=[Vector(p) for p in points]
    rows=[]
    for i,pt in enumerate(pts):
        tangent=(pts[min(i+1,len(pts)-1)]-pts[max(0,i-1)]).normalized()
        x=tangent.cross(Vector((0.,1.,0.)) if abs(tangent.y)<.88 else Vector((1.,0.,0.))).normalized()
        y=tangent.cross(x)
        row=[]
        t=i/(len(pts)-1)
        r=radius[i] if isinstance(radius,list) else radius
        for j in range(n):
            a=j*TAU/n
            p=pt+r*(x*cos(a)+y*sin(a))
            row.append(mesh.v(p,(j/n,t),color,kind))
        if rows: mesh.strip(rows[-1],row,False,True)
        rows.append(row)
    mesh.cap(rows[0],True)
    mesh.cap(rows[-1],False)

def ovoid(mesh, center, size, color, kind, n=18, m=11, slope=0.0):
    """Latitude about x, with a small rake in the x-z plane for orbital rims."""
    p=Vector(center)
    vx=Vector((cos(slope),0,sin(slope)))
    vy=Vector((0,1,0))
    vz=Vector((-sin(slope),0,cos(slope)))
    a,b,c=size
    rows=[]
    for i in range(m+1):
        v=lerp(-1.538,1.538,i/m)
        row=[]
        for j in range(n):
            u=j*TAU/n
            q=p+vx*(a*sin(v))+cos(v)*(vy*(b*cos(u))+vz*(c*sin(u)))
            row.append(mesh.v(q,(j/n,i/m),color,kind))
        if rows: mesh.strip(rows[-1],row,False,True)
        rows.append(row)
    mesh.cap(rows[0],True)
    mesh.cap(rows[-1],False)

# z, half breadth, crown or dorsal line, keel.
PROFILE=[
    (-.466,.005,.085,.075),(-.452,.028,.117,.044),(-.423,.050,.148,.023),
    (-.380,.060,.162,.018),(-.343,.061,.158,.017),(-.304,.055,.142,.008),
    (-.263,.053,.121,-.010),(-.206,.064,.107,-.056),(-.153,.095,.112,-.091),
    (-.086,.117,.119,-.113),(.010,.122,.111,-.121),(.089,.116,.101,-.107),
    (.178,.096,.084,-.083),(.270,.074,.068,-.045),(.347,.057,.055,-.018),
    (.394,.038,.042,-.002),(.426,.007,.023,.015)
]

def body_color(z,dy,x,t):
    # The mature white mantle still retains a soot grey scalloped saddle.
    shoulder=smooth(.29,.85,dy)*smooth(.095,.13,abs(x)+.048)
    mottled=.5+.5*sin(147*z+9*sin(t*21))
    saddle=smooth(-.185,-.021,z)*(1.-smooth(.106,.27,z))*shoulder*(.57+.43*mottled)
    chin=(1.-smooth(-.36,-.27,z))*smooth(.017,.61,-dy)
    base=rgb(0xece9df).lerp(rgb(0xfbf9f2),.34*clamp(dy)+.16*chin)
    return base.lerp(rgb(0x797e82),saddle*.63)

def body(model,detail):
    n=36 if detail else 12
    rings=[]
    for z in steps(PROFILE,4 if detail else 1):
        w,top,bottom=profile(PROFILE,z)
        row=[]
        for k in range(n):
            t=TAU*k/n
            x=w*cos(t)
            vertical=sin(t)
            y=lerp(bottom,top,(vertical+1)*.5)
            col=body_color(z,vertical,x,t)
            row.append(model.v((x,y,z),(k/n,z),col,BODY))
        if rings: model.strip(rings[-1],row,False,True)
        rings.append(row)
    model.cap(rings[0],True); model.cap(rings[-1],False)


def bill_mesh(model, j, detail, lip=False):
    # Dorsal ridges on each plate converge at the pronounced nail of the bill.
    n=26 if detail else 8
    rows=[]
    for z in steps(j,2 if detail else 1):
        w,top,base=profile(j,z)
        row=[]
        for k in range(n):
            t=k*TAU/n
            xx=cos(t)
            yy=sin(t)
            y=lerp(base,top,.5+.5*yy)
            # Keratin plates meet at a nearly flat cutting edge.
            if not lip:
                facing=1 if base>.045 else -1
                meet=smooth(-.614,-.589,z)*smooth(.029,.050,base if facing>0 else top)
                if yy*facing<0.:
                    y=lerp(y,base if facing>0 else top,meet*min(1.,abs(yy)*1.53)*.91)
            nail=1.-smooth(-.595,-.573,z)
            c=rgb(0xce7a75).lerp(rgb(0xf4ceb1),nail)
            c=c.lerp(rgb(0xffbfaa),.38*max(yy,0.))
            c=c.lerp(rgb(0xba5662),.23*smooth(-.488,-.451,z))
            row.append(model.v((w*xx,y,z),(k/n,z),rgb(0x592826) if lip else c,DARK if lip else BILL))
        if rows:model.strip(rows[-1],row,False,True)
        rows.append(row)
    model.cap(rows[0],True); model.cap(rows[-1],False)

def beak(mesh,detail):
    upper=[
      (-.629,.0008,.026,.023),(-.624,.005,.047,.027),(-.615,.010,.060,.036),
      (-.601,.014,.071,.047),(-.582,.016,.074,.054),(-.553,.0165,.076,.055),
      (-.508,.018,.079,.056),(-.471,.022,.091,.055),(-.448,.028,.105,.053),
      (-.421,.034,.106,.052),(-.397,.034,.089,.049)]
    lower=[
      (-.611,.0009,.037,.035),(-.605,.007,.046,.030),(-.593,.0095,.050,.029),
      (-.578,.012,.052,.034),(-.524,.015,.054,.036),(-.485,.019,.053,.032),
      (-.451,.023,.051,.028),(-.420,.029,.050,.024),(-.401,.032,.049,.040)]
    bill_mesh(mesh,upper,detail)
    bill_mesh(mesh,lower,detail)
    # Dark tomial surface seals the junction between the two plates.
    bill_mesh(mesh,[
        (-.610,.004,.042,.036),(-.602,.009,.048,.039),(-.592,.0105,.055,.044),
        (-.578,.012,.057,.048),(-.524,.014,.058,.051),(-.485,.016,.057,.050),
        (-.451,.020,.055,.047),(-.422,.023,.055,.046)],detail,True)
    if not detail: return
    for side in [-1,1]:
        # Paired lateral tubes just ahead of the feathering distinguish tubenoses.
        tube(mesh,[(side*.011,.081,-.494),(side*.013,.083,-.481),
                   (side*.017,.086,-.467),(side*.019,.090,-.451)],
             [.0058,.0061,.0057,.0045],rgb(0xd28e80),BILL,15)
        ovoid(mesh,(side*.0132,.080,-.494),(.0027,.0036,.0039),
              rgb(0x431d1e),DARK,14,9,-side*.97)

def eyes(mesh,detail):
    for side in [-1,1]:
        slope=-side*.20
        if not detail:
            ovoid(mesh,(side*.053,.103,-.399),(.006,.010,.014),rgb(0x292529),DARK,7,5,slope)
            continue
        # Orbital feathers are painted continuously over the facial loft.
        ovoid(mesh,(side*.0526,.104,-.402),(.0058,.0101,.0135),rgb(0x271f1d),LID,20,12,slope)
        ovoid(mesh,(side*.0545,.104,-.402),(.0055,.0091,.0094),rgb(0x462c20),EYE,26,17,slope)
        ovoid(mesh,(side*.0561,.104,-.4025),(.0046,.0067,.0068),rgb(0x0e0e11),CORNEA,20,13,slope)
        # Wet lower eyelid, flush with the base of the iris.
        contour=[]
        for j in range(12):
            a=lerp(.25,2.94,j/11)
            z=-.402+.0092*cos(a)
            y=.104-.0084*sin(a)
            x=.0558+.0019*cos(a)
            contour.append((side*x,y,z))
        tube(mesh,contour,.00054,rgb(0x855051),LID,6)

def feet(mesh,detail):
    for side in [-1,1]:
        # Feet tuck against the belly uphill of the white tail fan.
        tube(mesh,[(side*.040,-.037,.237),(side*.043,-.029,.314),
            (side*.039,-.021,.356),(side*.038,-.013,.382)],
            [.012,.011,.007,.009],rgb(0xdd9c92),TOE,8 if detail else 5)
        toes=[]
        for k in [-1,0,1]:
            path=[(side*.038,-.013,.375),
                  (side*(.038+k*.012),-.010,.419),
                  (side*(.038+k*.019),-.006,.468-.009*abs(k))]
            ids=[mesh.v(x,(k*.5+.5,i*.5),rgb(0xe2a597),TOE) for i,x in enumerate(path)]
            if toes:
                mesh.strip(toes.pop(),ids,side>0)
            toes.append(ids)
            if detail:
                tube(mesh,path,[.004,.003,.002],rgb(0xc07872),TOE,6)
                x,y,z=path[-1]
                tube(mesh,[(x,y,z-.004),(x,y,z),(x,y+.001,z+.006)],
                     [.0025,.002,.0005],rgb(0x564644),DARK,5)

# Span station, leading edge, trailing edge, section datum, thickness ratio.
# The long arm sweeps aft at the elbow and forward to a projecting carpal joint.
# The last seven tenths of a metre taper to a thin recurved hand.
WING=[
 (.036,-.135,.155,.060,.193),(.086,-.154,.168,.060,.186),
 (.150,-.147,.177,.052,.156),(.266,-.129,.186,.048,.133),
 (.392,-.106,.188,.048,.124),(.520,-.105,.172,.049,.116),
 (.674,-.125,.144,.049,.110),(.841,-.153,.104,.048,.105),
 (.980,-.173,.071,.046,.099),(1.052,-.164,.060,.044,.092),
 (1.172,-.139,.059,.042,.089),(1.288,-.108,.066,.039,.082),
 (1.404,-.069,.081,.037,.076),(1.498,-.021,.097,.037,.067),
 (1.566,.037,.115,.043,.056),(1.594,.079,.123,.046,.045),
 (1.610,.116,.128,.049,.040)]
def foil(s,u,upper):
    lead,trail,datum,ratio=profile(WING,s)
    chord=trail-lead
    t=clamp(u)
    thickness=(.2969*sqrt(t)-.126*t-.3516*t*t+.2843*t**3-.1036*t**4)*5*ratio
    # Slight positive camber, washing out towards the hand.
    camber=.027*(4*t*(1-t))*(1.-.6*smooth(.83,1.61,s))
    twist=.034*(s-.81)*(t-.34)
    y=datum+chord*(camber+twist+upper*thickness)
    if u>1.: y-=(u-1.)*.036
    return y,lead+chord*u

def wing_color(s,u,upper):
    s+=.009*sin(u*19.)
    edge=rgb(0x28292f)
    hand=rgb(0x191b20)
    pale=rgb(0xf2f0e9)
    bone=rgb(0xd9d8d3)
    if upper>0.:
        # Black primary field that curves into a white, freckled adult saddle.
        umber=clamp(smooth(.35,.68,s)*.32+smooth(.73,1.14,s)*.68)
        black=lerp(.817,.16,smooth(.31,1.17,s))
        vane=lerp(.20,.72,smooth(.51,1.14,s))
        dark=clamp(smooth(black-.05,black+.06,u)+1.-smooth(vane-.161,vane+.03,u))
        dark*=smooth(.074,.32,s)
        dark=max(dark,umber,smooth(.89,1.23,s))
        return pale.lerp(edge.lerp(hand,smooth(1.,1.6,s)),dark)
    pale=pale.lerp(bone,.46*smooth(.51,1.,u))
    border=.93-.074*smooth(.31,1.22,s)
    front=.047+.107*smooth(.61,1.2,s)
    black=max(smooth(border-.023,border+.026,u),1.-smooth(front-.028,front+.031,u))
    black=max(black,smooth(1.32,1.49,s+.044*u))
    return pale.lerp(edge,black*smooth(.081,.190,s))

def section_skin(model,side,detail):
    chord=[0.,.009,.034,.085,.16,.28,.405,.55,.72,.848,.952] if detail else [0.,.037,.145,.37,.68,.866,.983]
    for upper in [1,-1]:
        rings=[]
        for s in steps(WING,3 if detail else 1):
            row=[]
            for u in chord:
                y,z=foil(s,u,upper)
                tint=wing_color(s,u,upper)
                row.append(model.v((side*s,y,z),(u,s),tint,SKIN,upper))
            if rings: model.strip(rings[-1],row,side*upper<0)
            rings.append(row)
        if upper>0: upper_rings=rings
        else:
            # Thickness visible beyond the vanes at grazing incidence.
            for a,b,c,d in zip(rings,rings[1:],upper_rings,upper_rings[1:]):
                model.face((a[-1],b[-1],d[-1],c[-1]),side<0)
            row=upper_rings[-1]+list(reversed(rings[-1][1:]))
            model.cap(row,side<0)

def vanes(model,side,upper,layer,detail):
    # Distal, primary vane roots are swept towards the carpal joint. The
    # coverts overlap in three staggered rows above the true flight feathers.
    if layer==0: edge=(.091,1.603); num=35
    elif layer==1: edge=(.093,1.422); num=29
    elif layer==2: edge=(.098,1.303); num=32
    elif layer==3: edge=(.096,1.193); num=39
    elif layer==4: edge=(.096,.83); num=24
    if not detail: edge=(.936,1.606); num=11
    width=(edge[1]-edge[0])/num
    start=[.438,.277,.129,.052,.043][layer]
    stop=[1.012,.729,.515,.343,.213][layer]
    taper=[.022,.044,.033,.027,.019][layer]
    loft=[.0018,.0036,.0052,.0062,.0074][layer]
    for k in range(num):
        s=edge[0]+(k+.5)*width
        wrist=smooth(.86,1.56,s)
        exposure=(rng.random()-.5)*.017
        aft=smooth(1.41,1.57,s)
        toe=stop+exposure+.055*aft*(1 if layer==0 else -.5)
        root=start+.021*sin(k*3.71+side*1.24)
        if layer==0: root-=.24*wrist
        rs=s-(.057+.21*wrist)*(stop-start)*1.7
        rs=max(.055,rs)
        shade=rng.uniform(.927,1.04)
        shade*=1.-.036*sin(k*1.35+layer)
        low=smooth(.026,.153,s)
        mottled=upper>0 and .32<s<1.117 and layer>0 and rng.random()<.28
        if mottled:shade*=rng.uniform(.57,.96)
        prev=None
        knots=[0.,.31,.63,.858,.934,.983,1.] if detail else [0.,.58,.948,1.]
        for v in knots:
            col=[]
            path_width=width*(.574-.109*wrist*smooth(.69,1.,v))
            path_width*=1.-(.42+.56*wrist)*smooth(.934-.085*wrist,1.046,v)
            sc=lerp(rs,s,v)+.005*sin(v*pi)
            for f in ([-1.,-.49,-.12,.47,1.] if detail else [-1.,-.06,1.]):
                x=clamp(sc+f*path_width,.055,1.6097)
                u=max(.048,lerp(root,toe,v)-taper*f*f*smooth(.51,1.,v))
                y,z=foil(x,u,upper)
                y+=upper*loft*low*(.16+.84*smooth(0.,.392,v))*(1.-.39*f*f-.16*f)
                # A small ridge rises along each secondary rachis.
                y+=upper*(.0009-.00065*wrist)*(1.-abs(f+.09))
                color=wing_color(x,u,upper)
                if layer==0:
                    dusky=smooth(.772,.967,u)*(.94 if upper>0 else .63)
                    color=color.lerp(rgb(0x25262b),dusky)
                    if 1.29<x and upper<0: color=color.lerp(rgb(0x262830),.60*smooth(1.26,1.55,x))
                if layer>=1 and upper>0:
                    spot=smooth(.26,.8,x)*(1.-smooth(.77,1.21,x))
                    color=color.lerp(rgb(0xd9dbd6),.158*spot*smooth(.59,.86,v))
                darken=shade*(.925+.075*smooth(-.9,.58,f))*(.938+.073*v)
                col.append(model.v((side*x,y,z),(.5+.5*f,v),pigment(color,darken),VANE,upper))
            if prev:model.strip(prev,col,side*upper>0)
            prev=col

def fan(model,detail):
    count=14 if detail else 8
    for i in range(count):
        s=(i+.5)/count*2.-1.
        width=(.131/count)*1.36
        shade=rng.uniform(.951,1.025)
        root=.217+.017*abs(s)
        extent=.552-.056*s*s
        for d in [1,-1]:
            prev=None
            for v in ([0.,.35,.62,.86,.96,.984,1.] if detail else [0.,.67,.92,1.]):
                row=[]
                for u in ([-1.,-.43,.0,.49,1.] if detail else [-1.,.0,1.]):
                    edge=(1.-.329*smooth(.954,1.,v))
                    x=s*lerp(.03,.118,v)+u*width*edge
                    z=lerp(root,extent,v)-.005*u*u*v**5
                    y=.026-.017*v-.011*s*s+.008*sin(pi*v)
                    y+=d*(.003-.0016*v+.0013*(1.-u*u))
                    col=rgb(0xf2f0e9).lerp(rgb(0x5c5d61),smooth(.874,.965,v)*(.43+.31*abs(s)))
                    row.append(model.v((x,y,z),(.5+.5*u,v),pigment(col,shade),TAIL,d))
                if prev:model.strip(prev,row,d>0)
                prev=row


def surface_mat():
    material=bpy.data.materials.new("Pelagic / plumage")
    material.use_nodes=True
    tree=material.node_tree
    paint=tree.nodes.new("ShaderNodeVertexColor")
    paint.layer_name='Pigment'
    paint.location=(-510,230)
    bsdf=tree.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value=.75
    tree.links.new(paint.outputs['Color'],bsdf.inputs['Base Color'])
    return material

shader=surface_mat()
with (ROOT/"albatross.meshdata").open('wb') as stream:
    for near in [True,False]:
        parts=[]
        rows=array('f')
        indices=array('I')
        collection=bpy.data.collections.new('Adult / articulated flight' if near else 'Distance proxy')
        scene.collection.children.link(collection)
        collection.hide_viewport=collection.hide_render=not near
        body(Part('Mantle, nape, keel'),near)
        eyes(Part('Orbit and nictitating rim'),near)
        beak(Part('Mandibles, nail and paired nostrils'),near)
        feet(Part('Tarsi and webbing'),near)
        fan(Part('Rectrices'),near)
        for s,name in [(1,'Right'),(-1,'Left')]:
            section_skin(Part(name+' wing / aerofoil'),s,near)
            for layer,label in enumerate(['Remiges','Greater coverts','Median coverts','Lesser coverts','Scapulars']):
                if layer>0 and not near:break
                groups=Part(name+' / '+label)
                vanes(groups,s,1,layer,near)
                if layer<=2:vanes(groups,s,-1,layer,near)
        for part in parts:part.export(collection,shader)
        print(collection.name,len(rows)//13,'verts',len(indices)//3,'tris')
        stream.write(array('I',[len(rows)//13,len(indices)]).tobytes())
        rows.tofile(stream)
        indices.tofile(stream)
# Use a studio material preview when the file is opened for editing.
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            area.spaces.active.shading.color_type='VERTEX'
            area.spaces.active.shading.show_cavity=True
            area.spaces.active.region_3d.view_distance=4.8
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/"Albatross.blend"),compress=True)
