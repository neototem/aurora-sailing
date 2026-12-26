"""Sculpt and export Aurora's Atlantic bottlenose dolphin.

Run in Blender 4.3+: blender -b --factory-startup --python-exit-code 1 -P tursiops.py
The surface is lofted in metres. The head, eyes, blowhole, flippers, dorsal fin
and flukes all belong to one closed shell. Loops around anatomical features
can be edited individually in the saved Blender model.

The custom UV map stores the wet cornea mask in U and flipper flex in V.
Pigment is a point colour attribute named Skin. In Godot the rostrum faces
-Z and the level body pivot is 1.17 m behind the tip of the lower jaw.
"""
from pathlib import Path
from math import acos, atan2, ceil, cos, exp, hypot, pi, sin, sqrt, tau
from bisect import bisect_right
import bpy
import bmesh

ROOT = Path(__file__).resolve().parent
OUT = ROOT.parents[1] / "art" / "fauna" / "dolphin_bottlenose.glb"
PIVOT = 1.17
N = 64

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'


def clamp(x):
    return min(max(x, 0.), 1.)


def smooth(a, b, x):
    f = clamp((x - a)/(b - a))
    return f*f*(3. - 2.*f)


def mix(a, b, t):
    return a + (b - a)*t


def tint(a, b, f):
    return tuple(mix(x, y, f) for x, y in zip(a, b))


def colour(code):
    return tuple(((int(code[i:i+2],16)/255+.055)/1.055)**2.4 for i in (0, 2, 4))


def pchip(keys):
    """Shape-preserving cubic loft through the artist's stations."""
    xs, ys = zip(*keys)
    d = [(ys[i+1]-ys[i])/(x-xs[i]) for i,x in enumerate(xs[1:])]
    m = [d[0]]
    for a,b in zip(d,d[1:]):
        m.append(0. if a*b <= 0. else 2.*a*b/(a+b))
    m.append(d[-1])

    def f(x):
        i = max(0, min(len(d)-1, bisect_right(xs,x)-1))
        h = xs[i+1]-xs[i]
        q = clamp((x-xs[i])/h)
        return mix(ys[i],ys[i+1],q*q*(3-2*q))+h*q*(1-q)*((1-q)*m[i]-q*m[i+1])
    return f


# Distance from rostrum, half-beam, dorsal line and ventral line in profile.
# The projecting jaw and the small concavity before the melon are important
# to the silhouette. The rear stock is pinched laterally between two keels.
stations = [
    (.000, .000, -.114, -.114), (.003,.013,-.107,-.123),
    (.009, .023, -.104, -.130), (.016,.029,-.104,-.135),
    (.023, .035, -.091, -.139), (.035,.044,-.080,-.143),
    (.068, .053, -.071, -.148), (.126,.063,-.067,-.154),
    (.181, .074, -.063, -.161), (.215,.081,-.061,-.165),
    (.237, .088, -.057, -.168), (.248,.094,-.049,-.169),
    (.267, .101, -.014, -.171), (.298,.112, .038,-.173),
    (.342, .125,  .084, -.178), (.403,.146, .120,-.187),
    (.465, .164,  .140, -.197), (.529,.179, .155,-.207),
    (.640, .204,  .194, -.223), (.796,.230, .233,-.238),
    (.976, .243,  .252, -.247), (1.141,.242,.251,-.241),
    (1.346,.228,  .238, -.219), (1.566,.203,.213,-.185),
    (1.786,.168,  .180, -.157), (1.918,.137,.152,-.135),
    (2.039,.102,  .122, -.125), (2.178,.068,.087,-.121),
    (2.286,.046,  .056, -.110), (2.368,.044,.030,-.092),
    (2.454,.052,  .006, -.069), (2.537,.061,-.010,-.054),
    (2.603,.052, -.019, -.045), (2.641,.031,-.024,-.041),
    (2.655,.017, -.027, -.036), (2.667,.000,-.031,-.031)
]
width, roof, keel = [pchip([(r[0],r[i]) for r in stations]) for i in (1,2,3)]
lip = pchip([(.000,-.105), (.014,-.105), (.030,-.108), (.069,-.109),
             (.169,-.111), (.247,-.119), (.302,-.121), (.348,-.109),
             (.385,-.091), (.412,-.089)])
cape = colour('435969')
slate = colour('6f8491')
pearl = colour('cacdca')
gullet = colour('d9d6c8')
dark = colour('374856')
mouth = colour('15212a')
black = colour('0c1116')
silver = colour('98a7ae')
dusky = colour('526473')
warm = colour('ad9f95')


def section(s):
    return width(s), .5*(roof(s)+keel(s)), .5*(roof(s)-keel(s))


def cross(s):
    return .135*(1.-smooth(.184,.334,s))-.414*smooth(1.82,2.31,s)


def width_at(s, y):
    w, c, r = section(s)
    v = (y-c)/r
    return w*sqrt(max(0.,1.-v*v))*(1.+v*v*cross(s))


def pigment(s, y, v):
    # A charcoal dorsal cape, smoky lateral band and warm mottled underside.
    # No sharp yellow hourglass, which belongs to Delphinus.
    shoulder = exp(-((s-.59)/.24)**2)
    flank = .31+.049*sin(4.31*s+.41)-.184*shoulder
    col = tint(slate, cape, smooth(flank-.35, flank+.49, v))
    col = tint(col, dark, .29*smooth(.57,1.,v))
    pale = -.54+.091*sin(4.4*s-1.11)-.11*shoulder
    col = tint(col, pearl, 1.-smooth(pale-.29,pale+.22,v))
    col = tint(col, gullet, (1.-smooth(.353,.689,s))*(1.-smooth(-.88,-.54,v)))
    # Soft rising blaze between the flipper axilla and the tail stock.
    stripe = -.288-.155*sin(2.84*s-1.2)+.13*smooth(1.47,2.15,s)
    col = tint(col, silver, .44*exp(-((v-stripe)/.24)**2)*smooth(.9,1.5,s))
    col = tint(col, dark, .34*exp(-((v-stripe-.174)/.155)**2)*smooth(1.07,1.69,s))
    # A subdued eye patch continuing to the narrow root of the flipper.
    h = y+.063+.268*(s-.469)
    stripe = exp(-(h/(.024+.012*smooth(.45,.7,s)))**2)
    col = tint(col, dark, stripe*.68*smooth(.414,.46,s)*(1.-smooth(.66,.85,s)))
    eye = exp(-((s-.464)/.076)**2-((y+.064)/.047)**2)
    col = tint(col, dark, .965*eye)
    # Snout shading, lip and chin.
    if s < .42:
        jaw = 1.-smooth(.33,.409,s)
        col = tint(col, gullet, jaw*(1.-smooth(lip(s)-.018,lip(s)+.002,y)))
        col = tint(col, dark, .73*jaw*smooth(lip(s)-.007,lip(s)+.014,y))
        col = tint(col, warm, .19*jaw*exp(-((y-lip(s)+.011)/.009)**2))
    return col


vertices, faces, pigments, motion = [], [], [], []


def add(x,y,s,col,cornea=0.,flex=0.):
    vertices.append((x,PIVOT-s,y))
    pigments.append(col+(1.,))
    motion.append((cornea,flex))
    return len(vertices)-1


def link(a,b):
    for i in range(len(a)):
        faces.append((a[i-1],a[i],b[i],b[i-1]))


def close(edge,centre):
    for i in range(len(edge)):
        faces.append((edge[i-1],edge[i],centre))


def skin(s,j):
    w, c, r = section(s)
    u = min(j,N-j)
    side = 1. if j < N//2 else -1.
    a = pi*u/(N//2)
    # Gather longitudinal edges around the mouth without introducing an
    # unconnected ribbon. Indent the centre line to form the lip crease.
    influence = smooth(.007,.023,s)*(1.-smooth(.378,.417,s))
    mouth_a = acos(min(.96,max(-.96,(lip(s)-c)/r)))
    q = abs(u-16)/16.
    q = .098*q+.902*q**1.75
    sign = -1. if u<16 else 1.
    a = mix(a,mouth_a+sign*q*(mouth_a if u<16 else pi-mouth_a),influence)
    v = cos(a)
    y = c+r*v
    x = w*sin(a)*(1.+v*v*cross(s))
    d = abs(u-16)
    strength = influence*(1.-smooth(.372,.398,s))
    x -= min(x*.24,.0083)*strength*exp(-.985*d*d)
    col = pigment(s,y,v)
    col = tint(col,mouth,strength*exp(-.964*d*d))
    if .222<s<.34 and y>-.080:
        # The crease between melon and rostrum recedes toward the cheek.
        col = tint(col,dark,.48*exp(-((s-.241-.053*(1.-v))/.012)**2))
    return add(x*side,y,s,col)


# A blocked-out rectangle is replaced by an arbitrary succession of anatomical
# cross-sections. The rim reuses the torso's vertex indices, so the fins never
# separate from the skin or show a hard shading seam at the root.
patches = {
    'dorsal': (1.139,1.739,-3,3),
    'pectoral R': (.626,.884,18,23),
    'pectoral L': (.626,.884,41,46),
    'fluke R': (2.318,2.643,12,20),
    'fluke L': (2.318,2.643,44,52),
    'eye R': (.414,.526,16,21),
    'eye L': (.414,.526,43,48),
    'spiracle': (.43,.545,-4,4),
}
# Use finer longitudinal resolution for the face and fin junctions.
S = set([.002,.005,.009,.013,.016,.019,.023,.028,.037,.052,.073,.097,.129,
         .165,.186,.204,.217,.225,.231,.237,.244,.248,.256,.265,.273,.286,
         .300,.316,.332,.349,.364,.375,.382,.389,.396,.402,.408,
         2.649,2.655,2.662])
for a,b,n in [(.414,.526,12),(.526,.626,5),(.626,.884,10),(.884,1.139,8),
              (1.139,1.739,21),(1.739,2.318,19),(2.318,2.643,14)]:
    S.update(round(mix(a,b,i/n),6) for i in range(n+1))
for a,b,_,_ in patches.values():
    S.update([a,b])
S = sorted(S)
holes = set()
rings = [[skin(s,i) for i in range(N)] for s in S]


def border(name):
    a,b,j0,j1 = patches[name]
    i0,i1 = S.index(a),S.index(b)
    for i in range(i0,i1):
        for j in range(j0,j1):
            holes.add((i,j%N))
    pairs = ([(i,j0) for i in range(i0,i1)] + [(i1,j) for j in range(j0,j1)] +
             [(i,j1) for i in range(i1,i0,-1)] + [(i0,j) for j in range(j1,j0,-1)])
    edge = [rings[i][j%N] for i,j in pairs]
    angles = [atan2(2*(j-j0)/(j1-j0)-1,2*(S[i]-a)/(b-a)-1) for i,j in pairs]
    return edge, [(cos(a),sin(a)) for a in angles]


def dorsal():
    edge, angles = border('dorsal')
    # Rise, leading and trailing stations, foil half-thickness, root blend.
    for y,a,b,r,blend in [
        (.246,1.155,1.728,.049,.09),
        (.255,1.180,1.690,.037,.30),
        (.271,1.203,1.661,.034,.61),
        (.289,1.229,1.635,.032,.92),
        (.313,1.261,1.611,.031,1.),
        (.344,1.296,1.597,.028,1.),
        (.375,1.332,1.593,.025,1.),
        (.405,1.371,1.596,.022,1.),
        (.433,1.409,1.602,.019,1.),
        (.458,1.448,1.611,.016,1.),
        (.476,1.481,1.621,.014,1.),
        (.494,1.521,1.636,.011,1.),
        (.508,1.560,1.650,.009,1.),
        (.519,1.601,1.663,.007,1.),
        (.524,1.631,1.666,.004,1.),
        (.526,1.647,1.661,.002,1.)]:
        loop = []
        for u,v in angles:
            s = mix(a,b,(1.+u)*.5)
            x = v*r*(1.-.483*u)
            h = mix(roof(s)-.002,y,blend)
            col = tint(cape,dark,.68*smooth(.237,.49,y)+.15*u)
            col = tint(col,slate,.25*smooth(.69,.978,u))
            loop.append(add(x,h,s,col))
        link(edge,loop)
        edge = loop
    close(edge, add(0.,.5265,1.656,dark))


def pectoral(side, suffix):
    edge,angles = border('pectoral '+suffix)
    # Swept sickle with a convex leading edge and sharpened trailing edge.
    for amt,x,y,a,b,r in [
        (.00,.213,-.124,.647,.87,.042),
        (.06,.232,-.141,.660,.864,.034),
        (.12,.250,-.158,.678,.870,.032),
        (.20,.276,-.181,.706,.895,.029),
        (.32,.310,-.211,.749,.927,.026),
        (.43,.348,-.241,.803,.966,.024),
        (.55,.385,-.269,.861,1.006,.021),
        (.67,.421,-.293,.927,1.052,.019),
        (.79,.452,-.312,.995,1.096,.015),
        (.87,.475,-.323,1.056,1.133,.012),
        (.94,.492,-.331,1.108,1.159,.008),
        (.98,.499,-.334,1.138,1.168,.005),
        (1.,.502,-.335,1.157,1.169,.002)]:
        loop = []
        for u,v in angles:
            h = -side*v*r*(1.-.366*u)
            s = mix(a,b,(1.+u)*.5)
            col = tint(dark,slate,.44+.16*amt-.39*v*side)
            col = tint(col,silver,.33*smooth(.67,1.,u))
            loop.append(add(side*(x+.44*h),y+h-.009*u*(1.-amt),s,col,0.,amt))
        link(edge,loop)
        edge = loop
    close(edge, add(side*.503,-.335,1.165,dusky,0.,1.))


def fluke(side,suffix):
    edge,angles = border('fluke '+suffix)
    for x,y,a,b,r in [
        (.054,-.032,2.334,2.676,.028),
        (.070,-.032,2.351,2.687,.024),
        (.092,-.031,2.372,2.693,.023),
        (.126,-.030,2.396,2.693,.022),
        (.160,-.028,2.417,2.688,.020),
        (.198,-.026,2.441,2.685,.019),
        (.234,-.024,2.469,2.686,.018),
        (.272,-.023,2.504,2.690,.016),
        (.302,-.025,2.539,2.697,.014),
        (.331,-.030,2.584,2.706,.012),
        (.353,-.037,2.632,2.715,.010),
        (.370,-.048,2.680,2.724,.008),
        (.378,-.054,2.702,2.729,.005),
        (.381,-.057,2.717,2.730,.003)]:
        loop = []
        for u,v in angles:
            s=mix(a,b,(1.+u)*.5)
            h=y-v*side*r*(1.-.495*u)
            col=tint(cape,dusky,.47+.31*smooth(.24,.38,x))
            col=tint(col,silver, .77*smooth(.0,.65,v*side))
            col=tint(col,slate, .62*smooth(.58,1.,u))
            loop.append(add(side*x,h,s,col))
        link(edge,loop)
        edge=loop
    close(edge,add(.382*side,-.058,2.725,slate))


def eye(side,suffix):
    edge,angles=border('eye '+suffix)
    for rx,ry,elev,colour_code,gloss in [
        (.044,.028,-.001,'354959',0), (.036,.021,-.003,'354755',0),
        (.028,.016,-.0035,'202c35',0),(.025,.014,-.001,'495b63',0),
        (.023,.0125,.000,'64727a',0),(.021,.011,.000,'34434d',.05),
        (.019,.010,-.001,'10161b',.16),(.017,.0098,-.0003,'141c21',.93),
        (.012,.009,.0012,'40352c',1),(.0097,.0081,.0022,'665443',1),
        (.0083,.0072,.0028,'35271c',1),(.0076,.0056,.003,'0a1116',1),
        (.003,.0025,.0039,'060e12',1)]:
        loop=[]
        for u,v in angles:
            s=.464+u*rx
            y=-.062-side*ry*v*(1.-.372*u*u)+.111*(s-.464)
            x=width_at(s,y)+elev
            loop.append(add(side*x,y,s,colour(colour_code),gloss))
        link(edge,loop)
        edge=loop
    close(edge,add(side*(width_at(.464,-.062)+.004),-.062,.464,black,1.))


def blowhole():
    edge,angles=border('spiracle')
    for width_,length,elev,colour_code in [
        (.053,.033,.001,'495d6c'),(.046,.024,.002,'465b6b'),
        (.039,.018,.003,'42596b'),(.032,.011,.0038,'4c6170'),
        (.028,.008,.003,'31414b'),(.026,.005,.000,'172127'),
        (.024,.003,-.003,'15191e')]:
        loop=[]
        for u,v in angles:
            s=.482+length*u+.009*v*v
            x=v*width_
            w,c,r=section(s)
            y=c+r*sqrt(max(0.,1.-(x/w)**2))+elev
            loop.append(add(x,y,s,colour(colour_code)))
        link(edge,loop)
        edge=loop
    close(edge,add(0.,roof(.482)-.005,.482,black))


dorsal()
blowhole()
for side,suffix in [(1.,'R'),(-1.,'L')]:
    pectoral(side,suffix)
    fluke(side,suffix)
    eye(side,suffix)
for i in range(len(rings)-1):
    for j in range(N):
        if (i,j) not in holes:
            k=(j+1)%N
            faces.append((rings[i][j],rings[i+1][j],rings[i+1][k],rings[i][k]))
close(rings[0],add(0.,-.114,.0,gullet))
close(rings[-1],add(0.,-.031,2.667,dusky))

# Discard unused interior rings of the grafts. No open seams or overlapping
# shells remain in the exported mesh. Check the topology at generation time.
used = sorted(set(i for f in faces for i in f))
index = {old:new for new,old in enumerate(used)}
mesh = bpy.data.meshes.new("Tursiops • continuous skin")
mesh.from_pydata([vertices[i] for i in used],[],[[index[i] for i in f] for f in faces])
attr=mesh.color_attributes.new(name='Skin',type='FLOAT_COLOR',domain='POINT')
for i,j in enumerate(used):
    attr.data[i].color=pigments[j]
uv=mesh.uv_layers.new(name='Flex')
for loop in mesh.loops:
    uv.data[loop.index].uv=motion[used[loop.vertex_index]]
model=bmesh.new()
model.from_mesh(mesh)
bmesh.ops.recalc_face_normals(model,faces=list(model.faces))
assert all(e.is_manifold and e.is_contiguous for e in model.edges)
assert len(model.verts)-len(model.edges)+len(model.faces)==2
assert min(f.calc_area() for f in model.faces)>1.e-9
assert model.calc_volume(signed=True)>0.
print('Closed skin volume: %.2f litres'%(model.calc_volume()*1000))
model.to_mesh(mesh)
model.free()
for face in mesh.polygons:
    face.use_smooth=True
mesh.update()
mesh.calc_loop_triangles()
print('Continuous surface',len(mesh.vertices),'points',len(mesh.loop_triangles),'triangles')

skin_mat=bpy.data.materials.new("Atlantic bottlenose • countershading")
skin_mat.use_nodes=True
nodes=skin_mat.node_tree.nodes
bsdf=nodes["Principled BSDF"]
bsdf.inputs["Roughness"].default_value=.267
bsdf.inputs["Coat Weight"].default_value=.232
bsdf.inputs["Coat Roughness"].default_value=.159
paint=nodes.new('ShaderNodeVertexColor')
paint.layer_name='Skin'
paint.location=(-280,300)
skin_mat.node_tree.links.new(paint.outputs['Color'],bsdf.inputs["Base Color"])
obj=bpy.data.objects.new('Tursiops',mesh)
scene.collection.objects.link(obj)
mesh.materials.append(skin_mat)
bpy.context.view_layer.objects.active=obj
obj.select_set(True)
for name,a,b in [('Rostrum',0,.255),('Melon',.24,.63),('Flippers',.625,1.18),
                 ('Torso',.62,1.37),('Dorsal',1.14,1.74),('Peduncle',1.7,2.43),
                 ('Flukes',2.32,2.74)]:
    group=obj.vertex_groups.new(name=name)
    selected=[]
    for v in mesh.vertices:
        x,y,z=v.co
        s=PIVOT-y
        if not a<=s<=b:continue
        if name=='Flippers' and abs(x)<.19:continue
        if name=='Dorsal' and z<roof(s)-.016:continue
        selected.append(v.index)
    group.add(selected,1.,'REPLACE')
scene.world=bpy.data.worlds.new('Marine backdrop')
scene.world.color=(.133,.216,.296)
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        view=area.spaces.active
        view.region_3d.view_distance=3.43
        view.shading.color_type='VERTEX'
        view.shading.show_specular_highlight=True
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'Tursiops.blend'),compress=True)
OUT.parent.mkdir(parents=True,exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUT),export_format='GLB',export_yup=True,
    export_normals=True,export_texcoords=True,export_materials='EXPORT',
    export_vertex_color='ACTIVE',export_animations=False,export_skins=False,
    export_tangents=False,export_extras=False)
