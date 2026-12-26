"""Create Aurora's adult humpback, in metres. Blender 4.3+.

    blender --background --factory-startup --python tools/whale/humpback.py

Y is up, +X points to the animal's right, -Z points forward. Each design
section is a closed curve. Flipper articulation is stored in the first UV
channel. The fully painted editable .blend and a one-draw GLB use the same
vertices. There are no external textures or Python dependencies.
"""
import math
from math import pi, sin, cos, exp, sqrt, floor
from pathlib import Path
from random import Random
from functools import lru_cache

import bpy
import bmesh
from mathutils import Vector as V, noise

HOME = Path(__file__).resolve().parent
EXPORT = HOME.parents[1] / 'art' / 'fauna'
EXPORT.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.context.scene.unit_settings.system = 'METRIC'
rng = Random(482614)
noise.seed_set(41836)
TAU = pi * 2


def sat(t):
    return min(1.0, max(0.0, t))


def smooth(a, b, t):
    t = sat((t-a)/(b-a))
    return t*t*(3.-2.*t)


def bell(q):
    return exp(-q*q)


def grain(p, scale):
    return noise.noise((p[0]*scale+28., p[1]*scale+7.,
                        p[2]*scale-16.), noise_basis='PERLIN_ORIGINAL')


def blend(a, b, x):
    return tuple(lo+(hi-lo)*x for lo, hi in zip(a, b))


def pigment(color, t):
    return tuple(sat(x*t) for x in color)


# Input values to vertex paint are linear sRGB.
BACK = (.021, .0315, .043)
SLATE = (.044, .059, .073)
IVORY = (.625, .655, .604)
FLANK = (.088, .112, .121)
MOUTH = (.0031, .004, .0053)
SHELL = (.395, .343, .248)
marine = bpy.data.materials.new('North Atlantic • wet hide')
marine.use_nodes = True
nodes = marine.node_tree.nodes
bsdf = nodes.get('Principled BSDF')
bsdf.inputs['Roughness'].default_value = .30
bsdf.inputs['Coat Weight'].default_value = .27
bsdf.inputs['Coat Roughness'].default_value = .162
vc = nodes.new("ShaderNodeVertexColor")
vc.layer_name = 'Pigment'
vc.location = (-420, 220)
marine.node_tree.links.new(vc.outputs['Color'], bsdf.inputs['Base Color'])


def g_to_b(p):
    return p[0], -p[2], p[1]


class Part:
    """One independently editable anatomical component or detail group."""

    def __init__(self, name):
        self.name = name
        self.xyz = []
        self.colors = []
        self.faces = []
        self.uv = []

    def v(self, p, color, fold=0., kind=0.):
        self.xyz.append(g_to_b(p))
        self.colors.append((*color, 1.))
        # glTF's origin is at the top-left of the image.
        self.uv.append((fold, 1.-kind))
        return len(self.xyz)-1

    def loft(self, rings, close=True):
        for r1, r2 in zip(rings, rings[1:]):
            n = len(r1)
            for i in range(n):
                j = (i+1) % n
                self.faces.append((r1[i], r2[i], r2[j], r1[j]))
        if close:
            self.faces.append(tuple(reversed(rings[0])))
            self.faces.append(tuple(rings[-1]))

    def finish(self):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata(self.xyz, [], self.faces)
        me.update()
        if me.validate(verbose=True):
            raise ValueError("Invalid surface: "+self.name)
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(me)
        bm.free()
        for poly in me.polygons:
            poly.use_smooth = True
        me.materials.append(marine)
        colors = me.color_attributes.new(name='Pigment', type='FLOAT_COLOR', domain='POINT')
        for i, c in enumerate(self.colors):
            colors.data[i].color = c
        me.color_attributes.active_color = colors
        layer = me.uv_layers.new(name='Articulation')
        for q in me.loops:
            layer.data[q.index].uv = self.uv[q.vertex_index]
        obj = bpy.data.objects.new(self.name, me)
        bpy.context.collection.objects.link(obj)
        obj.select_set(True)
        return obj


def frame(axis):
    z = V(axis).normalized()
    x = V((0, 0, 1)).cross(z)
    if x.length < .01:
        x = V((1, 0, 0)).cross(z)
    x.normalize()
    return x, z.cross(x), z


def oval(part, center, orientation, scale, color, kind=0., fold=0., n=10, m=6):
    """Small callosities, eyes and lids, each aligned to the skin normal."""
    across, along, up = frame(orientation)
    r, s, h = scale
    rings = []
    for j in range(m+1):
        v = (j/m-.5)*3.045
        shade = .84+.16*sin(v)
        level = V(center)+up*(h*sin(v))
        ring = []
        for i in range(n):
            t = TAU*i/n
            p = level + cos(v)*(across*(r*sin(t))+along*(s*cos(t)))
            ring.append(part.v(p, pigment(color, shade), fold, kind))
        rings.append(ring)
    part.loft(rings)


def ridge(part, path, radius, color, n=7, kind=0.):
    rings = []
    for k, p in enumerate(path):
        axis = path[min(k+1, len(path)-1)]-path[max(0, k-1)]
        x, y, _ = frame(axis)
        ring = []
        rad = radius(k/(len(path)-1)) if callable(radius) else radius
        for i in range(n):
            a = TAU*i/n
            ring.append(part.v(p+rad*(x*sin(a)+y*cos(a)), color, 0., kind))
        rings.append(ring)
    part.loft(rings)


def section(table, z):
    """Slope-limited cubic interpolation for each half-breadth / height curve."""
    i = min(len(table)-2, max(0, next((k for k, row in enumerate(table)
                                       if row[0] >= z), len(table)-1)-1))
    left, right = table[i], table[i+1]
    h = right[0]-left[0]
    t = sat((z-left[0])/h)

    def tangent(j, col):
        def slope(k):
            return (table[k+1][col]-table[k][col]) / (table[k+1][0]-table[k][0])
        if j == 0 or j == len(table)-1:
            return slope(0 if j == 0 else j-1)
        a, b = slope(j-1), slope(j)
        return 0. if a*b <= 0 else 2*a*b/(a+b)

    values = []
    for k in range(1, len(left)):
        x = left[k]*(1.-t*t*(3.-2.*t))+right[k]*t*t*(3.-2.*t)
        x += h*t*(1.-t)*((1.-t)*tangent(i, k)-t*tangent(i+1, k))
        values.append(x)
    return values


# Design datum z, half-beam, dorsal height, ventral height, widest point.
STATIONS = [
    (-6.62, .039, -.102, -.146, -.122),
    (-6.60, .179, -.047, -.204, -.122),
    (-6.53, .360, .020, -.341, -.125),
    (-6.39, .525, .088, -.460, -.142),
    (-6.07, .733, .159, -.611, -.172),
    (-5.52, .910, .265, -.804, -.221),
    (-4.91, 1.100, .398, -.951, -.293),
    (-4.22, 1.238, .635, -1.134, -.347),
    (-3.48, 1.322, 1.063, -1.289, -.326),
    (-3.06, 1.355, 1.198, -1.325, -.249),
    (-2.54, 1.405, 1.249, -1.362, -.142),
    (-1.84, 1.438, 1.318, -1.421, -.088),
    (-1.13, 1.434, 1.365, -1.446, -.047),
    (-.16, 1.323, 1.371, -1.378, -.010),
    (.91, 1.144, 1.246, -1.213, -.032),
    (2.15, .887, 1.115, -1.009, -.034),
    (3.10, .658, 1.021, -.865, -.026),
    (3.66, .539, .866, -.740, -.011),
    (4.19, .448, .683, -.620, .001),
    (5.43, .288, .485, -.489, -.012),
    (6.15, .224, .361, -.349, -.024),
    (6.61, .243, .223, -.248, -.032),
    (6.93, .165, .121, -.166, -.029),
    (7.21, .047, .021, -.088, -.036)
]


@lru_cache(maxsize=1200)
def body_curve(z):
    return section(STATIONS, z)


def lip(z):
    return 1.42+.124*bell((z+4.27)/.93)-.05*bell((z+5.68)/.93)-.17*smooth(-3.5,-2.7,z)


def skin(z, a, detail=False):
    r, top, bottom, center = body_curve(z)
    x = r*sin(a)
    angle = abs(a)
    h = top-center if cos(a) >= 0 else center-bottom
    y = center+h*cos(a)
    # Low broad snout with a central ridge and heavy scalloped lower lips.
    if z < -2.31:
        snout = smooth(-6.63, -6.06,z)*(1.-smooth(-4.51,-2.62,z))
        y += snout*(.121*bell(x/.195)+.033*bell((abs(x)-r*.76)/.168))*max(0.,cos(a))
        jaw = smooth(-6.62,-6.27,z)*(1.-smooth(-3.31,-2.49,z))
        x *= 1.+jaw*(.052*bell((angle-1.72)/.343)-.013*bell((angle-lip(z))/.041))
        y += .052*jaw*bell((angle-1.72)/.46)
        # The sheath of the blowholes forms a double hump on the crown.
        y += .08*bell((z+3.09)/.274)*bell((abs(x)-.144)/.154)*max(.0,cos(a))
    y += .082*bell(a/.285)*bell((z-3.02)/.87)
    # The tailstock is laterally compressed with a raised median keel.
    y += .063*smooth(3.35,4.71,z)*(1.-smooth(6.,6.56,z))*cos(a)*bell(sin(a)/.37)
    groove, throat = 0., 0.
    if detail:
        # Expandable throat grooves run from the lower jaw to the umbilicus.
        throat = smooth(-6.62,-5.91,z)*(1.-smooth(-.22,1.63,z))*smooth(1.771,2.202,angle)
        pleat = (pi-angle)*76.+.30*cos(z*1.47+2.28*angle)+.116*sin(z*3.05)
        groove = .5+.5*cos(pleat)
        amount = throat*(.0055-.013*groove-.014*groove**3)
        x += sin(a)*amount
        y += cos(a)*amount
    return V((x,y,z)), throat, groove


def body_normal(z, a):
    p = skin(z, a)[0]
    one = skin(z+.004, a)[0]-p
    two = skin(z, a+.004)[0]-p
    return one.cross(two).normalized()


def make_torso():
    whale = Part('01   Head, trunk and tailstock')
    # Extra sections at the broad end of the rostrum prevent a pointed tip.
    zs = [-6.62,-6.611,-6.60,-6.58,-6.55,-6.515,-6.47,-6.418,-6.36]
    zs += [-6.29+13.5*i/151 for i in range(152)]
    rings = []
    for z in zs:
        ring = []
        # Denser rings under the jaw resolve the throat grooves.
        for i in range(176):
            a = pi*(i/88.-1.)
            a += .282*sin(a)
            p, throat, groove = skin(z,a,True)
            n = grain(p, 1.92)+.50*grain(p,4.82)+.33*grain(p,11.1)
            marbling = grain(p, .872)+.371*n
            ventral = smooth(1.81,2.32,abs(a)+marbling*.52)
            ivory = smooth(2.31,2.67,abs(a)+n*.53+.32*marbling)
            ivory *= (1.-.976*smooth(.4,2.31,z))*(.863+.136*sin(.73*z))
            color = blend(BACK,SLATE,sat(.385+.61*n+.39*marbling))
            color = blend(color,FLANK,ventral*(.4+.18*n))
            color = blend(color,IVORY,ivory)
            shade = (1.+.12*marbling+.135*n)*(1.-throat*(.19*groove+.48*groove**3))
            # A few soft circular scars from old attachment sites.
            for px, py, pz, rs in SCARS:
                if abs(p.z-pz) > 1.8*rs:
                    continue
                d = sqrt((p.x-px)**2+(p.y-py)**2+(p.z-pz)**2)/rs
                shade += (.77*bell((d-.89)/.235)+.08*bell(d))*(1.+n*.19)
            ring.append(whale.v(p, pigment(color,shade)))
        rings.append(ring)
    whale.loft(rings)
    return whale.finish()


SCARS = []
for _ in range(47):
    z = rng.uniform(-5.4, 5.4)
    p = skin(z,rng.uniform(-1.87,1.87))[0]
    SCARS.append((*p,rng.uniform(.075,.205)))


def tubercle(part, z, a, w, h, shade):
    p = skin(z, a)[0]
    norm = body_normal(z,a)
    xx, yy, _ = frame(norm)
    rings = []
    h *= .71
    w *= .82
    # A raised follicle with a depressed centre and the dark hair socket.
    for radius, height, value in [(1.54,-.19,.66),(1.223,.11,.788),(.592,.698,.98),
                                  (.311,.925,1.11),(.157,1.,.984),(.080,.81,.39)]:
        col = pigment(SLATE,value*shade)
        ring = []
        for i in range(10):
            angle = i*TAU/10
            pos = p + norm*(h*height)+w*radius*(xx*sin(angle)+1.20*yy*cos(angle))
            ring.append(part.v(pos,col))
        rings.append(ring)
    part.loft(rings)
    return p + norm*h, norm


def cirripede(part,p,norm,r,fold=0.):
    xx,yy,up = frame(norm)
    phase = rng.random()*TAU
    ivory = pigment(blend(SHELL, IVORY,rng.uniform(.1,.82)), .6)
    r *= .85
    rings = []
    for radius,height,value in [(1.,-.44,.44),(.99,.24,.73),(.582,.847,.95),
                                (.341,.746,1.1),(.191,.391,.178)]:
        ring = []
        for i in range(10):
            a = TAU*i/10+phase
            pos = p+up*(r*height)+r*(radius*(1.+.056*(i%2)))*(xx*sin(a)+yy*cos(a))
            ring.append(part.v(pos,pigment(ivory,value*(.91+.09*(i%2))),fold,.375))
        rings.append(ring)
    part.loft(rings)


def make_face():
    details = Part('02   Tubercles and shell clusters')
    anatomy = Part('03   Lips, paired blowholes and eyes')
    # Uneven central row of tubercles set into the median crest.
    for i in range(10):
        z = -6.42+2.39*(i/9)+rng.uniform(-.038,.038)
        tubercle(details,z,rng.uniform(-.026,.026),rng.uniform(.067,.104),
                  rng.uniform(.065,.098),rng.uniform(.86,1.23))
    for side in [-1.,1.]:
        # Two irregular lateral rows on rostrum and lower jaw.
        for j in range(14):
            z = -6.478+.192*j+rng.uniform(-.042,.042)
            a = side*(.958+.132*sin(j*1.40)+rng.uniform(-.078,.078))
            pos, normal = tubercle(details,z,a,rng.uniform(.068,.121),
                                   rng.uniform(.054,.118),rng.uniform(.76,1.19))
            if j in [2,8,9]:
                cirripede(details,pos-normal*.019,normal,rng.uniform(.028,.045))
        for j in range(10):
            z = -6.41+.226*j+rng.uniform(-.043,.043)
            a = side*rng.uniform(1.88,2.10)
            pos, normal = tubercle(details,z,a,rng.uniform(.068,.116),
                                   rng.uniform(.071,.105),rng.uniform(.78,1.14))
            if j < 6:
                for scale in [1.,.64,.456]:
                    of = V((0.,rng.uniform(-.04,.04),rng.uniform(-.041,.041)))
                    cirripede(details,pos+of-normal*.013,normal,scale*.051)
        for _ in range(17):
            z = rng.uniform(-6.499,-5.1)
            a = side*rng.uniform(2.3,2.94)
            cirripede(details,skin(z,a)[0],body_normal(z,a),rng.uniform(.023,.057))
        # Gape, above a pale, raised lip seam.
        path, jaw = [], []
        for j in range(58):
            z = -6.61+3.916*j/57.
            a = side*lip(z)
            p = skin(z,a)[0]
            normal = body_normal(z,a)
            path.append(p+normal*.002)
            jaw.append(skin(z, a+side*.052)[0]+normal*.004)
        ridge(anatomy,path,lambda u:.005+.020*sin(pi*u)**.48,MOUTH,9,.25)
        ridge(anatomy,jaw,lambda u:.004+.015*sin(pi*u)**.48,(.062,.068,.072),7)
        # Eye, sclera, 8-cm amber iris, upper and lower eyelids.
        z, a = -2.552, side*1.433
        p = skin(z,a)[0]
        n = body_normal(z,a)
        oval(anatomy,p,n,(.108,.162,.028),pigment(BACK,.62),n=18)
        oval(anatomy,p+n*.023,n,(.052,.083,.026),MOUTH,.50,n=16)
        oval(anatomy,p+n*.041,n,(.031,.041,.012),(.082,.048,.017),.50,n=16)
        oval(anatomy,p+n*.044,n,(.024,.032,.012),(.0013,.0017,.0028),.50,n=16)
        for upper in [1.,-1.]:
            path = []
            for j in range(18):
                t = j/17
                path.append(p+n*.028+V((0.,upper*.056*sin(pi*t)-.004,.231*(t-.471))))
            ridge(anatomy,path,lambda u:.005+.014*sin(pi*u),SLATE,8)
        # Reniform nostrils on two raised fleshy rims.
        rims = []
        for k in range(28):
            t = TAU*k/28.
            z = -3.099+.192*sin(t)
            a = side*(.097+.051*cos(t)+.032*sin(t))
            center = skin(z,a)[0]
            rims.append(center+body_normal(z,a)*.018)
        ridge(anatomy,rims+[rims[0]],.021,SLATE,8)
        opening=skin(-3.1,.097*side)[0]
        oval(anatomy,opening+V((0,.019,0)),body_normal(-3.1,.097*side),
             (.059,.197,.015),MOUTH,.25,n=20)
    print('BLOW',tuple(skin(-3.1,.097)[0]))
    details.finish()
    anatomy.finish()


def fin_outline(t):
    # The dorsal fin is set on a shallow hump, with a raked tip.
    front = 2.16 + 1.605*t**1.05
    rear = 3.967-.254*sin(pi*t)-.10*t
    top = .957 + .570*t - .057*t*t
    return front,rear,top


def dorsal():
    part = Part('04   Falcate dorsal fin')
    rings = []
    for j in range(18):
        t = j/17.
        front,rear,y = fin_outline(t)
        ring = []
        for i in range(24):
            a = TAU*i/24
            z = front+(rear-front)*(.5+.5*cos(a))
            x = .147*max(.074,(1.-t**.91))*sin(a)*(1.04-.34*cos(a))
            yy = y-.278*smooth(3.03,3.842,z)*(1.-t)
            p=V((x,yy,z))
            ring.append(part.v(p,pigment(BACK,1.21+.38*grain(p,3.))))
        rings.append(ring)
    part.loft(rings)
    part.finish()


def flipper_point(t, a, side):
    # Span from shoulder to tapered tip, swept aft and canted down.
    # The leading-edge scallops are part of the silhouette.
    s = max(0.,sin(pi*t))
    knobs = sum(exp(-((t-u)/r)**2)*h for u,r,h in [
        (.14,.029,.08),(.214,.03,.109),(.308,.035,.142),
        (.417,.03,.154),(.519,.034,.127),(.608,.030,.122),
        (.681,.024,.098),(.751,.023,.088),(.821,.020,.068),
        (.876,.018,.057),(.929,.013,.043),(.958,.012,.023)])
    base = V((side*(1.077+3.685*t-.615*t*t),-.184-.98*t-.309*s,
              -1.886+2.727*t+1.125*t*t))
    width = .046+.267*(1.-t)+.264*s**.486
    xz = (width*cos(a)-knobs*max(.0,-cos(a))**4)
    chord = V((-side*(2.727+2.25*t),-.823+.670*t,3.685-1.23*t)).normalized()
    depth = (.118*(1.-t)+.022+.069*s**.625)*sin(a)*(1.-.295*cos(a))
    return base + chord*xz+V((0.,depth,0.))


def flipper(side):
    part = Part('05   Left flipper' if side<0 else '06   Right flipper')
    rings = []
    for j in range(94):
        t = j/93
        ring = []
        for k in range(22):
            a = k*TAU/22.
            p = flipper_point(t,a,side)
            n = grain(p,3.8)+grain(p,11.)*.502
            salt = smooth(.086,.32,t+.065*n)*smooth(-.3,.53,.53-.6*sin(a)+.6*n)
            chalk = smooth(.28,.394,t+.154*n)
            color = blend(BACK, IVORY,sat(.124*salt+chalk*(.712+.12*salt)-.13*n))
            mottled = 1.-.8*smooth(.19,.43,grain(p,8.5)+.31*n)
            ring.append(part.v(p,pigment(color,(1.+.126*n)*mottled),t,.75))
        rings.append(ring)
    part.loft(rings)
    for j in range(22):
        t = rng.uniform(.646,.946)
        a = rng.uniform(2.134,3.523)
        p = flipper_point(t,a,side)
        cirripede(part,p,V((side*.634,1.,-.76)),rng.uniform(.016,.037),t)
    part.finish()


def fluke_outline(t):
    # Concave leading and trailing edges meet at each wingtip. The central
    # notch is cut into the trailing edge and each side has a separate rake.
    forward = 6.10+.39*t+1.226*t**1.92
    trailing = 7.37+.051*sin(t*pi*1.5)-.222*bell(t/.047)-.142*sin(t*pi)
    trailing += .462*t**4+.021*sin(91.*t)+.015*sin(61.*t+.33)+.007*sin(197.*t)
    return forward,max(forward+.019,trailing)


def flukes():
    part = Part('07   Flukes • ventral identification pattern')
    rings = []
    for j in range(159):
        s = 2.*j/158-1.
        t = abs(s)
        start,end = fluke_outline(t)
        ring = []
        for k in range(24):
            a = TAU*k/24.
            q = .5+.5*cos(a)
            x = 2.274*s
            z = start+q*(end-start)
            height = .19*t*t-.104*sin(pi*t)+.046*sin(pi*q)-.037
            height += (.02+.152*(1.-t**1.7))*sin(a)*(1.-.39*cos(a))
            p=V((x,height,z))
            n = grain(p,3.21)+.36*grain(p,12.14)
            coast = min(q,1.-q)-.064-.125*n
            pale = smooth(.016,.101,coast)*smooth(.046,.229,t+.16*n)
            pale *= 1.-smooth(.83,.983,t+.068*n)
            pale *= (1.-smooth(-.58,-.061,sin(a)))
            # Irregular pale swath with distinctive islands of melanism.
            pattern = max(.09,.88-.82*smooth(.16,.41,grain(p,1.718)+.32*n))
            chalk = pale*pattern+.34*smooth(.71,.985,q-.122*n)
            color = blend(BACK,IVORY,sat(chalk+.036*n))
            ring.append(part.v(p,pigment(color,1.+.16*n),0.,.625))
        rings.append(ring)
    part.loft(rings)
    part.finish()


torso = make_torso()
make_face()
dorsal()
flipper(-1.)
flipper(1.)
flukes()
bpy.context.view_layer.objects.active = torso
# Retain editable parts in the artist file with colour attributes displayed.
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type == 'VIEW_3D':
            area.spaces.active.shading.color_type = 'VERTEX'
            area.spaces.active.region_3d.view_distance = 15.
bpy.ops.wm.save_as_mainfile(filepath=str(HOME/'Humpback.blend'),compress=True)
# A rigid local frame is required for the game's articulated swim shader.
bpy.ops.object.join()
torso.name = 'Humpback'
me = torso.data
me.calc_loop_triangles()
print('TRIANGLES',len(me.loop_triangles),'VERTICES',len(me.vertices))
print('BOUNDS',tuple(round(v,3) for v in torso.dimensions))
print('ZERO AREA',sum(1 for f in me.loop_triangles if f.area < 1.e-11))
bpy.ops.export_scene.gltf(filepath=str(EXPORT/'whale.glb'),export_format='GLB',
                          export_apply=True,export_normals=True,export_texcoords=True,
                          export_yup=True,export_vertex_color='ACTIVE',export_animations=False)
