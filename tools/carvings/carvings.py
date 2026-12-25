"""Aurora: fire-gilt quarter scrolls, sunburst and matching bow trailboards.
Run blender --factory-startup -b -t 2 --python native/tools/carvings/carvings.py
Coordinates measure metres from the vessel centre in the ship's local frame.
"""
from pathlib import Path
from math import sin, cos, sqrt, pi, tau, hypot
from mathutils import Vector
import bpy

here = Path(__file__).resolve().parent
target = here.parents[1]/'art'/'carvings.glb'
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
scene.render.engine = 'CYCLES'
scene.cycles.samples = 32
bpy.context.preferences.filepaths.save_version = 0


def finish(name, color, metal, rough):
    def linear(ch):
        c = int(ch, 16) / 255.
        return ((c+.055)/1.055)**2.4 if c>.04045 else c/12.92
    rgba = tuple(linear(color[j:j+2]) for j in (0,2,4)) + (1.,)
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.diffuse_color = rgba
    shader = mat.node_tree.nodes['Principled BSDF']
    shader.inputs['Base Color'].default_value = rgba
    shader.inputs['Roughness'].default_value = rough
    shader.inputs['Metallic'].default_value = metal
    return mat


oak = finish('Ebonised pearwood', '50251a', .038, .361)
bronze = finish('Antique bronze', 'ac6631', .79, .398)
gold = finish('Gilt relief', 'e7ae53', .854, .305)
leaf = finish('Burnished ridges', 'f5cc77', .91, .242)


def mix(a,b,t):
    return a+(b-a)*t


def sample(table, x):
    for (a,p),(b,q) in zip(table,table[1:]):
        if x<=b:
            return mix(p,q,(x-a)/(b-a))
    return table[-1][1]


# Hull charts allow a carving to be drawn in its own tangent plane. Each
# depth sample follows the ship's actual sheer and rake, including the stem.
def aft(u,v,d):
    z = sample([(.87,9.958),(1.39,10.007),(1.796,10.048),(2.115,10.084)],v)
    return (u,v,z+d)


def forward(u,v,d):
    station = -10.944 + u
    f = (station+11.32)/21.50
    half = .052+2.879*sin(pi*f**1.068*.849)**.803
    sheer = 1.821+1.248*(f-.554)**2*3.69
    band = .55+v/sheer
    breadth = sample([(.294,1.),(.47,1.009),(.607,1.012),(.715,1.015)],band)
    offset = sample([(.294,-.222),(.47,-.173),(.607,-.132),(.715,-.096)],band)
    z = station+offset*(2*f-1)*(1+.67*(1-f))
    return (half*breadth+.932*d,band*sheer,z-.36*d)


class Block:
    def __init__(self, chart, mirror):
        self.flip = (chart == forward) != (mirror < 0)
        self.chart = chart
        self.side = mirror
        self.p,self.f,self.c,self.m,self.uv = [],[],[],[],[]

    def vertex(self,u,v,d,tint):
        x,y,z = self.chart(u,v,d)
        self.p.append((self.side*x,-z,y))
        self.uv.append((u,v))
        # Vertex-baked cavity shading and slight mottling on the gilt.
        f = tint*(.952+.022*sin(81*u-36*v)+.024*cos(134*v+53*u))
        self.c.append((f,f*.994,f*.978,1.))
        return len(self.p)-1

    def face(self,idx,mat):
        self.f.append(idx[::-1] if self.flip else idx)
        self.m.append(mat)

    def commit(self,title):
        mesh = bpy.data.meshes.new(title)
        mesh.from_pydata(self.p,[],self.f)
        colors = mesh.color_attributes.new(name='Burnishing',type='FLOAT_COLOR',domain='POINT')
        for pt,rgb in zip(colors.data,self.c):
            pt.color = rgb
        mesh.color_attributes.active_color = colors
        uv = mesh.uv_layers.new(name='Carving chart')
        palette = list(dict.fromkeys(self.m))
        for mat in palette:
            mesh.materials.append(mat)
        for face,mat in zip(mesh.polygons,self.m):
            face.material_index = palette.index(mat)
            face.use_smooth = True
            for li in face.loop_indices:
                uv.data[li].uv = self.uv[mesh.loops[li].vertex_index]
        mesh.update()
        assert not mesh.validate(), 'Carving mesh needed repairs'
        obj = bpy.data.objects.new(title,mesh)
        scene.collection.objects.link(obj)
        print(title,len(self.p),'points',len(self.f),'faces')


def path(p0,*curves,n=10):
    """Connected cubic Beziers. Control points are measured on the hull."""
    a = Vector(p0)
    pts = [a]
    for x1,y1,x2,y2,x3,y3 in curves:
        b,c,d = Vector((x1,y1)),Vector((x2,y2)),Vector((x3,y3))
        for j in range(1,n+1):
            t = j/n
            r = 1.-t
            pts.append(a*r**3+b*(3*r*r*t)+c*(3*r*t*t)+d*t**3)
        a=d
    return pts


# Cross-sections for the undercut molding, gouged leaf and finer fillet.
molding = [(-1.,-.10,.38,oak),(-.98,.32,.46,bronze),(-.84,.63,.74,bronze),
           (-.64,.81,.86,gold),(-.26,.966,1.,leaf),(.0,1.,1.,leaf),
           (.26,.966,1.,gold),(.64,.81,.86,bronze),(.84,.63,.74,bronze),
           (.98,.32,.46,oak),(1.,-.1,.38,oak)]
feather = [(-1.,-.05,.47,bronze),(-.93,.32,.69,gold),(-.78,.66,.95,gold),
           (-.53,.496,.63,bronze),(-.35,.65,.76,gold),(-.106,.971,1.,leaf),
           (.0,1.,1.,gold),(.29,.67,.87,gold),(.45,.53,.72,bronze),
           (.66,.457,.59,gold),(.82,.68,.95,gold),(.968,.25,.7,bronze),
           (1.,-.05,.45,bronze)]
wire = [(-1.,.0,.6,bronze),(-.73,.75,.86,gold),(0.,1.,1.,leaf),
        (.73,.75,.86,bronze),(1.,.0,.6,bronze)]
dark = [(-1.,-.032,.5,oak),(-.99,.63,.66,oak),(-.84,.883,.87,bronze),
        (-.66,.94,.89,oak),(0.,1.,1.,oak),(.66,.94,.89,bronze),
        (.84,.883,.87,oak),(.99,.63,.66,oak),(1.,-.032,.5,oak)]


def stroke(line, radius, h, shape=molding, base=-.004):
    def ev(v,t):
        return v(t) if callable(v) else v
    previous = []
    for i,p in enumerate(line):
        t = i/(len(line)-1)
        tangent = (line[min(i+1,len(line)-1)]-line[max(i-1,0)]).normalized()
        normal = Vector((-tangent.y,tangent.x))
        w = max(.0007,ev(radius,t))
        b = ev(base,t)
        relief = max(.001,ev(h,t))
        now = []
        for q,k,light,mat in shape:
            uv = p+normal*(q*w)
            now.append(part.vertex(uv.x,uv.y,b+k*relief,light))
        if i:
            for j in range(len(now)-1):
                part.face([previous[j],now[j],now[j+1],previous[j+1]],shape[j][3])
            part.face([previous[-1],now[-1],now[0],previous[0]],oak)
        else:
            part.face(now,bronze)
        previous=now
    part.face(previous[::-1],bronze)


def acanthus(p0,curve,w,h,b=-.004):
    # The leaf widens behind the root and tails off to a thin tip.
    def swell(t):
        return max(.018,sin(pi*t)**.72*(1.35-.75*t))
    stroke(path(p0,curve,n=16),lambda t:w*swell(t),
           lambda t:h*(.23+.77*swell(t)),feather,b)


def dome(x,y,rx,ry,h,base=0.,half=False,n=28):
    """Low convex cabochon with proud rolled lip."""
    previous=[]
    for rad,k,light,material in [(1.,0.,.46,bronze),(.99,.26,.616,bronze),
                                (.93,.39,1.,gold),(.84,.34,.74,bronze),
                                (.76,.64,.93,gold),(.55,.84,1.,gold),(.27,.96,1.,leaf)]:
        ring=[]
        for j in range(n+int(half)):
            angle=(pi if half else tau)*j/n
            ring.append(part.vertex(x+rx*rad*cos(angle),y+ry*rad*sin(angle),base+k*h,light))
        if previous:
            for i in range(n):
                j=(i+1)%len(ring)
                part.face([previous[i],previous[j],ring[j],ring[i]],material)
        previous=ring
    center = part.vertex(x,y,h+base,1.)
    for i in range(n):
        part.face([previous[i],previous[(i+1)%len(previous)],center],gold)


def sunrise():
    y = 1.786
    # Carved pearwood lunette with a chamfered bronze outer lip.
    prev=[]
    for radius,depth,tint,mat in [(1.,-.005,.56,oak),(1.,.014,.7,oak),
                  (.976,.022,.83,bronze),(.958,.023,.91,gold),
                  (.931,.02,.65,bronze),(.869,.023,.91,oak),(.54,.026,.9,oak)]:
        ring = [part.vertex(.334*radius*cos(pi*j/48),y+.246*radius*sin(pi*j/48),depth,tint)
                for j in range(49)]
        if prev:
            for i in range(48):
                part.face([prev[i],prev[i+1],ring[i+1],ring[i]],mat)
        prev=ring
    center = part.vertex(0.,y,.024,.91)
    for i in range(48):
        part.face([prev[i],prev[i+1],center],oak)
    # Individually carved and fluted rays alternate in length and depth.
    for i in range(15):
        a = pi*(i+.5)/15.
        r = .887 if i%2 else .715
        d = Vector((.334*cos(a),.246*sin(a)))
        t = Vector((-sin(a),cos(a)))
        start = Vector((0.,y))+d*.313
        tip = Vector((0.,y))+d*r
        points=[]
        for j in range(13):
            f=j/12
            points.append(start.lerp(tip,f)+t*.008*sin(pi*f)*cos(a))
        w=.0186 if i%2 else .013
        stroke(points,lambda f:w*(.032+.968*(1.-f)**.59),lambda f:.026-.012*f,feather,.020)
    dome(0.,y,.119,.106,.071,.016,True,48)
    stroke([Vector((mix(-.47,.47,j/36),y-.002)) for j in range(37)],
           lambda t:.015*(.23+.77*sin(pi*t)**.33),lambda t:.096-.066*abs(2*t-1.)**2)
    for side in [-1,1]:
        def P(x,v): return Vector((x*side,v))
        arc = [P(.515+.245*t,1.805+.011*sin(pi*t)) for t in [i/20 for i in range(21)]]
        stroke(arc,lambda t:.009*sin(pi*t)**.64,.027,wire)
        line=path((.213,1.793),(.382,1.79,.35,1.928,.46,1.928),
                  (.551,1.928,.557,1.811,.481,1.818),
                  (.428,1.821,.427,1.875,.468,1.875),n=10)
        stroke([P(v.x,v.y) for v in line],lambda t:.021-.011*t,.041)
        dome(.467*side,1.874,.019,.019,.042,-.004,n=16)
        acanthus((.509*side,1.868),(.588*side,1.964,.737*side,1.856,.964*side,1.858),
                 .031,.037)
        dome(.796*side,1.806,.011,.011,.023,-.002,n=12)


def clasp(x,y,r,depth):
    """A stepped bronze ferrule where the inset bead meets a carving."""
    previous=[]
    n=24
    profile=[(.79,-.003,.46,oak),
             (.86,depth*.61,.54,oak),(.99,depth-.018,.6,bronze),
             (1.,depth-.006,.83,bronze),(.94,depth-.001,1.,gold),
             (.81,depth-.001,.93,leaf),(.77,depth-.006,.61,bronze),
             (.63,depth-.007,.58,bronze),(.51,depth+.003,.86,gold),
             (.31,depth+.012,1.,gold)]
    for radius,z,light,mat in profile:
        ring=[part.vertex(x+r*radius*cos(tau*j/n),y+r*radius*sin(tau*j/n),z,light)
              for j in range(n)]
        if previous:
            for i in range(n):
                j=(i+1)%n
                part.face([previous[i],previous[j],ring[j],ring[i]],mat)
        previous=ring
    center=part.vertex(x,y,depth+.016,1.)
    for i in range(n):
        part.face([previous[i],previous[(i+1)%n],center],leaf)


def quarters():
    # This deeper carved base cradles the pre-existing S-shaped brass bead.
    centerline=[Vector((1.014+t*.645,1.312+.43*t+.084*sin(t*tau))) for t in [i/56 for i in range(57)]]
    def support(t):
        p = centerline[round(56*t)]
        return 10.088+.069*t-aft(0.,p.y,0.)[2]
    stroke(centerline,lambda t:.042+.009*cos(pi*t),support,dark)
    # Quarter knees. Spiral at the top folds into the long turned rail.
    cap=path((1.659,1.742),(1.626,1.876,1.503,1.955,1.378,1.923),
             (1.233,1.884,1.204,1.758,1.281,1.69),
             (1.362,1.62,1.465,1.712,1.414,1.783),
             (1.387,1.821,1.327,1.799,1.346,1.756))
    stroke(cap,lambda t:.046-.033*t,lambda t:.143-.102*t)
    dome(1.346,1.756,.027,.027,.052,-.003,n=20)
    acanthus((1.53,1.855),(1.338,1.959,1.206,1.909,1.055,1.967),.035,.048)
    acanthus((1.284,1.66),(1.18,1.632,1.152,1.742,1.081,1.811),.048,.061)
    low=path((1.565,1.599),(1.557,1.315,1.466,1.19,1.324,1.184),
             (1.169,1.172,1.138,1.33,1.242,1.355),
             (1.33,1.383,1.364,1.281,1.293,1.266))
    stroke(low,lambda t:.041-.027*t,lambda t:.102-.067*t)
    dome(1.293,1.266,.025,.025,.048,-.003,n=20)
    acanthus((1.51,1.36),(1.514,1.21,1.414,1.135,1.374,1.066),.045,.05)
    acanthus((1.217,1.529),(1.386,1.541,1.422,1.41,1.457,1.333),.036,.048)
    # Return beneath the last letter, with a pinstripe framing ODESA.
    line=path((1.016,1.324),(.957,1.165,.82,1.193,.709,1.218),
              (.635,1.235,.53,1.248,.46,1.231),n=12)
    stroke(line,lambda t:.027*(1.-.91*t),lambda t:.11-.093*t)
    acanthus((1.042,1.346),(.987,1.132,.935,1.159,.826,1.123),.028,.042)
    dome(.424,1.23,.016,.016,.028,-.002,n=16)
    clasp(1.014,1.312,.048,.121)
    clasp(1.659,1.742,.049,.152)


def trailboard():
    # Head of the trailboard mirrors the large transom volute. Sweep the
    # tail along the sheer towards the first porthole under the cathead.
    branch=path((.185,.035),(.27,.099,.32,-.028,.22,-.073),
                (.072,-.15,-.066,.039,.053,.169),
                (.162,.287,.404,.228,.626,.041),
                (.88,-.17,1.169,-.166,1.491,-.056),
                (1.921,.09,2.419,.022,3.042,.005),n=16)
    stroke(branch,lambda t:.013+.052*sin(pi*t)**.56,lambda t:.022+.019*sin(pi*t),dark)
    stroke(branch,lambda t:.009+.024*sin(pi*t)**.63,lambda t:.025+.032*sin(pi*t),molding,.012)
    dome(.183,.034,.038,.038,.057,.004,n=20)
    # The second scroll curls against the first, in a small eddy of leaves.
    spur=path((.584,.063),(.762,.239,1.062,.21,1.096,.079),
              (1.121,-.007,1.02,-.047,.968,.001),
              (.93,.046,.984,.098,1.017,.057))
    stroke(spur,lambda t:.033-.021*t,lambda t:.047-.014*t)
    dome(1.015,.057,.023,.023,.045,-.004,n=16)
    acanthus((.243,-.16),(.391,-.155,.435,-.019,.497,.116),.058,.047)
    acanthus((.502,.074),(.559,-.103,.619,-.147,.79,-.219),.046,.05)
    acanthus((.601,.084),(.762,.114,.802,.003,.916,-.025),.043,.05)
    acanthus((1.082,-.112),(1.164,.067,1.265,.156,1.524,.134),.053,.042)
    acanthus((1.17,-.124),(1.521,-.171,1.691,-.038,1.966,-.066),.041,.043)
    acanthus((1.632,-.013),(1.925,.195,2.119,.09,2.553,.118),.035,.046)
    line=path((1.697,-.136),(2.109,-.035,2.417,-.113,2.949,-.052),n=28)
    stroke(line,lambda t:.011*sin(pi*t)**.48,.026,wire)
    dome(3.063,.004,.023,.023,.041,-.003,n=18)


part=Block(aft,1)
sunrise()
part.commit('Lunette • Aurora')
for s,name in [(-1,'Port'),(1,'Starboard')]:
    part=Block(aft,s)
    quarters()
    part.commit('Quarter scroll • '+name)
    part=Block(forward,s)
    trailboard()
    part.commit('Trailboard • '+name)
bpy.ops.wm.save_as_mainfile(filepath=str(here/'Carvings.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(target),export_format='GLB',
                         export_materials='EXPORT',export_vertex_color='ACTIVE',
                         export_normals=True,export_texcoords=True,export_yup=True)
