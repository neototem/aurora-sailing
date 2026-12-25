"""Aurora's foredeck hardware and handrails, dimensions in metres.

blender -b --factory-startup --python-exit-code 1 --python foredeck.py

The .blend retains separate editable fittings. The runtime export is joined
into a single object, with one surface per shared material. Design axes match
hull/loft.mjs and blender/fittings.py: X starboard, Y up, Z aft.
"""
from pathlib import Path
from math import sin, cos, pi, tau, radians, sqrt
from mathutils import Vector as V
import bpy
import bmesh

here = Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
X, Y, Z = (V(t) for t in [(1, 0, 0), (0, 1, 0), (0, 0, 1)])


def material(name, code, metallic, finish):
    # Keep the palette in sync with the main deck fitting kit.
    rgb = [int(code[i:i+2], 16) / 255 for i in (0, 2, 4)]
    col = tuple(c/12.92 if c < .04045 else ((c+.055)/1.055)**2.4 for c in rgb) + (1.,)
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    inputs = mat.node_tree.nodes["Principled BSDF"].inputs
    inputs["Base Color"].default_value = col
    inputs["Metallic"].default_value = metallic
    inputs["Roughness"].default_value = finish
    mat.diffuse_color = col
    return mat


bronze = material('Patinated bronze', '7c522d', .843, .411)
brass = material('Brass', 'd7a150', .92, .223)
polish = material('Bright brass', 'edc37b', .89, .17)
iron = material('Blackened steel', '272628', .712, .348)
wood = material('Rosewood', '692e16', 0., .276)
ebony = material('Ebony', '331b13', 0., .273)
hemp = material('Manila', 'bd9055', 0., .753)
palette = [bronze, brass, polish, iron, wood, ebony, hemp]


class Kit:
    """Profiles run counterclockwise around their axis, with real-size UVs."""
    def __init__(self):
        self.pts = []
        self.faces = []
        self.attrs = []

    def row(self, points):
        start = len(self.pts)
        self.pts.extend((p.x, -p.z, p.y) for p in points)
        return list(range(start, len(self.pts)))

    def face(self, idx, m, uv=None, smooth=False):
        self.faces.append(idx)
        self.attrs.append((palette.index(m), uv, smooth))

    def skin(self, rows, mats, closed=True, smooth=True, edge_mats=None):
        ids = [self.row(pts) for pts in rows]
        if not isinstance(mats, list):
            mats = [mats] * (len(rows)-1)
        if closed:
            for i in (0, -1):
                q = rows[i]
                u = (q[1]-q[0]).normalized()
                v = (q[-1]-q[0])
                v = (v - u.dot(v)*u).normalized()
                st = [((p-q[0]).dot(u), (p-q[0]).dot(v)) for p in q]
                order = 1 if i == -1 else -1
                self.face(ids[i][::order], mats[i], st[::order])
        # Keep U continuous across bevels. A varying circumference would
        # create one UV seam per row instead of one per lathed part.
        reference = rows[len(rows)//2]
        arc = [0.]
        for k in range(len(reference)):
            arc.append(arc[-1] + (reference[(k+1)%len(reference)]-reference[k]).length)
        along = 0.
        for i in range(len(rows) - 1):
            low, high = ids[i:i+2]
            ds = (rows[i+1][0]-rows[i][0]).length
            for j in range(len(low)):
                k = (j+1) % len(low)
                mat = edge_mats.get(j, mats[i]) if edge_mats else mats[i]
                self.face([low[j], low[k], high[k], high[j]], mat,
                          [(arc[j], along), (arc[j+1], along),
                           (arc[j+1], along+ds), (arc[j], along+ds)], smooth)
            along += ds

    def finish(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.pts, [], self.faces)
        for m in palette:
            mesh.materials.append(m)
        tex = mesh.uv_layers.new(name="UVMap")
        for poly, (index, uv, smooth) in zip(mesh.polygons, self.attrs):
            poly.material_index = index
            poly.use_smooth = smooth
            if uv:
                for j, value in zip(poly.loop_indices, uv):
                    tex.data[j].uv = value
        mesh.update()
        model = bmesh.new()
        model.from_mesh(mesh)
        for edge in model.edges:
            if edge.is_manifold and edge.calc_face_angle() > radians(49):
                edge.smooth = False
        model.to_mesh(mesh)
        model.free()
        mesh.calc_loop_triangles()
        obj = bpy.data.objects.new(name, mesh)
        scene.collection.objects.link(obj)
        print(name, len(mesh.loop_triangles), "triangles")
        self.__init__()


kit = Kit()


def basis(axis):
    d = axis.normalized()
    u = d.cross(Z if abs(d.y) > .85 else Y).normalized()
    return d, u, d.cross(u)


def turned(p, axis, profile, mat, n=16, close=True, flat=False):
    d, u, v = basis(axis)
    rays = [u*cos(tau*i/n)+v*sin(tau*i/n) for i in range(n)]
    kit.skin([[p+h*d+r*q for q in rays] for h, r in profile], mat, close, not flat)


def tube(points, radius, mat, n=8):
    rows = []
    for i, p in enumerate(points):
        axis = (points[min(i+1, len(points)-1)]-points[max(0, i-1)]).normalized()
        u = basis(axis)[1] if not i else (u-u.dot(axis)*axis).normalized()
        v = axis.cross(u)
        rows.append([p+radius*(u*cos(tau*k/n)+v*sin(tau*k/n)) for k in range(n)])
    kit.skin(rows, mat)


def screw(p, direction, r=.009, mat=polish, detail=True):
    d, u, v = basis(direction)
    turned(p, d, [(-.35*r, r), (.1*r, r), (.36*r, .78*r)], mat, 10 if detail else 6)
    if detail:
        angle = 2.*sin(p.x*4.97 + p.z*17.37 + p.y*1.83)
        along = cos(angle)*u + sin(angle)*v
        cross = d.cross(along)
        edges = [along*(i*r*.60)+cross*(j*r*.089) for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]]
        kit.skin([[p+d*r*h+pt for pt in edges] for h in (.31, .41)], iron, smooth=False)


def block(p, up, width, depth, corner, profile, mats, n=3):
    """Cast plate with plan-view fillets and a stepped, bevelled section."""
    d, u, v = basis(up)
    rows = []
    for h, rebate in profile:
        pts = []
        for j in range(4):
            a = j*pi/2
            center = p + h*d + u*(width/2-corner)*(1 if j in (0,3) else -1)
            center += v*(depth/2-corner)*(1 if j < 2 else -1)
            for i in range(n+1):
                angle = a + i*pi/(2*n)
                pts.append(center + (u*cos(angle)+v*sin(angle))*(corner-rebate))
        rows.append(pts)
    kit.skin(rows, mats)


def sheer(z):
    t = (z+11.32)/21.5
    s = min(1., max(0., (z-2.)/6.))
    return 1.821 + 1.248*(t-.554)**2*3.69 + .221*s*s*(3.-2.*s)


def deck(z, x=0.):
    return sheer(z) - .266 + .086*(1.-x*x/9.) + .008


def rail(z, s):
    t = max(0., min(1., (z+11.32)/21.5))
    half = .052 + 2.879*sin(pi*t**1.068*.849)**.803
    return V((s*half, sheer(z), z))


def station(j, s):
    return rail(-10.77 + 20.95*j/24., s)


def posts(s):
    for j in range(25):
        p = station(j, s)
        close = j < 5 or j > 20
        radius = (.038 if j%4 == 0 else .024) + .0022
        n = 16 if close else 10
        # Original heptagonal sockets end 114 mm above the sheer. Fit a
        # cast flange, a turned shaft and a bored keeper around the lifeline.
        profile = [(.060,.069), (.086,.074), (.102,.074), (.107,.070),
                   (.114,.070), (.120,.064), (.121,radius+.010),
                   (.134,radius+.006), (.149,radius+.006), (.154,radius),
                   (.292,radius), (.299,radius+.006), (.309,radius+.006),
                   (.314,radius+.009), (.346,radius+.009), (.355,radius+.004),
                   (.361,radius), (.551,radius), (.559,radius+.005),
                   (.570,radius+.005), (.581,.048), (.606,.048)]
        metals = [bronze, bronze, brass, bronze, brass, bronze, bronze, brass,
                  polish, brass, bronze, brass, brass, bronze, brass, polish,
                  brass, polish, bronze, brass, bronze]
        turned(p, Y, profile, metals, n, False)
        d = (rail(p.z+.07,s) - rail(p.z-.07,s)).normalized()
        out = Y.cross(d).normalized()*s
        for side in (-1.,1.):
            screw(p+side*.056*out+Y*.120, Y, .006, brass, close)
        if close or j%4 == 0:
            screw(p + Y*.331 - out*(radius+.009), -out, .011)
        if close:
            # A locking screw on the inboard face of each top saddle.
            screw(p + Y*.593 - out*.048, -out, .008)
    kit.finish(("Starboard" if s > 0 else "Port")+" | Stanchions")


def handrail(s):
    # Cross section of a shaped cap rail with a thin brass rubbing strip
    # along the lower edge. Preserve the exact broken-line station spacing.
    profile = [(.056,0.), (.054,.024), (.040,.042), (.018,.051),
               (-.018,.051), (-.040,.042), (-.054,.024), (-.056,0.),
               (-.053,-.014), (-.0514,-.019), (-.049,-.024),
               (-.045,-.034), (-.029,-.045), (.029,-.045), (.045,-.034),
               (.049,-.024), (.0514,-.019), (.053,-.014)]
    points = [station(j,s)+Y*.641 for j in range(25)]
    rows = []
    for j, p in enumerate(points):
        a = (p-points[max(j-1,0)]).normalized()
        b = (points[min(j+1,24)]-p).normalized()
        d = (a+b).normalized()
        u = Y.cross(d).normalized()
        v = d.cross(u)
        def contour(offset, scale):
            return [p+d*offset+(u*x+v*y)*scale for x,y in profile]
        rows.append(contour(0.,1.))
        if j in (0, 4, 10, 16, 21):
            # Short scarphed joint cuffs with flush screw heads.
            length = .104 if j == 0 else .053
            cuff = [(-length-.013, .85), (-length-.008, 1.035),
                    (-length, 1.107), (-length+.012, 1.107), (-length+.017, 1.062),
                    (length-.017, 1.062), (length-.012, 1.107), (length, 1.107),
                    (length+.008,1.035), (length+.012,.88)]
            kit.skin([contour(h,k) for h,k in cuff],
                     [bronze,brass,polish,brass,bronze,brass,polish,brass,bronze])
            for delta in (-1.,1.):
                screw(p+.054*v+delta*(length-.029)*d, v, .009, brass)
        elif j in (3,5):
            # A polished chafe guard under each headsail sheet.
            kit.skin([contour(t,k) for t,k in [(-.069,.89),(-.06,1.06),(.06,1.06),(.069,.89)]],
                     [brass,bronze,brass])
            for side in (-1.,1.):
                screw(p+side*d*.042+v*.054, v, .007)
    kit.skin(rows,wood,edge_mats={8:ebony,9:brass,15:brass,16:ebony})
    kit.finish(("Starboard" if s > 0 else "Port")+" | Cap rail")


for sign in [-1., 1.]:
    posts(sign)
    handrail(sign)


def toe_board(s):
    # Protective beading along the inside of the elevated forecastle sheer.
    # The wider dark rubbing piece stays outboard of the deck's margin plank.
    shape = [(.022,-.064), (.028,-.021), (.056,.038), (.083,.031),
             (.088,.025), (.088,.014), (.083,.009), (.082,-.018),
             (.084,-.022), (.082,-.031), (.053,-.061)]
    rows = []
    for i in range(21):
        z = -11.32 + 21.5*(i+1)/68.
        origin = rail(z,s)
        scale = .45 if i in (0,20) else 1.
        pts = [origin - s*X*x*scale + Y*y for x,y in shape]
        rows.append(pts if s > 0 else pts[::-1])
    kit.skin(rows,wood,edge_mats=({4:brass, 8:ebony} if s>0 else {5:brass, 1:ebony}))
    for i in range(1,12):
        z = -10.98+i*.457
        d = rail(z+.07,s)-rail(z-.07,s)
        inward = -s*Y.cross(d).normalized()
        p = rail(z,s) - s*X*.088 + Y*.018
        screw(p,inward,.006,bronze, i<6)


def rose(c, d, radius):
    a, u, v = basis(d)
    for j in range(8):
        angle = j*pi/4
        n = v*cos(angle)+u*sin(angle)
        across = d.cross(n)
        length = radius * (.92 if not j%2 else .56)
        pt = kit.row([c+n*length, c+across*radius*.15, c+a*.0022, c-across*radius*.15])
        kit.face([pt[0],pt[1],pt[2]],brass)
        kit.face([pt[0],pt[2],pt[3]],polish)
    turned(c,d,[(0.,.128*radius),(.003,.11*radius)],polish,12)


def stem():
    p = V((0,3.69,-11.65))
    axis = V((0,4.3,-.822)).normalized()
    turned(p,axis,[(-.269,.098), (-.260,.114), (-.243,.114), (-.238,.108),
                    (-.092,.108), (-.084,.116), (-.068,.116), (-.061,.111),
                    (-.035,.111), (-.029,.122), (-.014,.125), (-.005,.124),
                    (.008,.114), (.011,.087), (.015,.084), (.016,.074),
                    (.012,.072), (.012,.065)],
           [bronze,brass,bronze,wood,bronze,brass,polish,bronze,bronze,brass,
            brass,polish,bronze,brass,polish,bronze,ebony], 32)
    rose(p+axis*.013,axis,.068)
    d,u,v = basis(axis)
    for j in range(10):
        radial = u*cos(j*tau/10) + v*sin(j*tau/10)
        screw(p - axis*.048 + radial*.111, radial, .008, brass, False)
    kit.finish("Stem | Compass cap")


def bitts(s):
    # Existing bitts have 179 x 212 mm square caps. Replace the visible
    # outline with a filleted bronze casting and fitted, screwed cover.
    z = -9.65
    p = V((s*.381, deck(z,s*.381)-.044,z))
    block(p,Y,.202,.233,.021,
          [(.382,.009), (.389,.002), (.397,.001), (.402,.005), (.436,.005),
           (.439,.001), (.450,.001), (.458,.009), (.459,.015), (.456,.018)],
          [bronze,brass,bronze,bronze,brass,brass,polish,brass,bronze],5)
    block(p,Y,.158,.19,.016,[(.454,.001),(.457,.001),(.459,.004)], [ebony,wood],4)
    for i in (-1.,1.):
        for j in (-1.,1.):
            screw(p + i*.061*X + j*.078*Z + Y*.459, Y, .0097, polish)
    turned(p,Y,[(.458,.054),(.462,.054),(.464,.050),(.463,.043),
                (.461,.041),(.461,.035)], [bronze,brass,polish,bronze,ebony],32)
    rose(p+Y*.462,Y,.035)
    # Through-pin and its bronze end bosses.
    pivot = p + .322*Y
    for end in (-1.,1.):
        d = Z*end
        turned(pivot,d,[(.078,.047),(.098,.053),(.105,.052),(.111,.046),
                        (.158,.043),(.166,.048),(.181,.048),(.187,.043),
                        (.195,.043),(.201,.037),(.202,.026)],
               [bronze,brass,bronze,bronze,brass,polish,brass,bronze,brass,bronze], 20)
        screw(pivot+d*.202,d,.014,polish)
    # A small iron shoe follows the deck camber under each timber.
    up = V((.019*p.x, 1., .20)).normalized()
    block(p+Y*.043,up,.218,.243,.017,
          [(-.018,.002),(.019,.002),(.024,.007)], [iron,bronze])
    for i in (-1.,1.):
        for j in (-1.,1.):
            screw(p+.043*Y+up*.025+i*.091*X+j*.10*up.cross(X),up,.008,brass)
    # A forward fairlead receives the existing line and turns it below deck.
    center = V((s*.113, deck(-10.925,s*.113), -10.925))
    up = V((0.,1.,.229)).normalized()
    turned(center,up,[(-.013,.056),(.008,.060),(.016,.055),(.018,.043),
                      (.025,.039),(.027,.031),(.024,.025),(.016,.024)],
           [bronze,brass,bronze,brass,polish,bronze,iron],24)
    a = p - X*(s*.232) - Z*1.178 + Y*.421
    b = a - X*(s*.008) - Z*.058 + Y*.007
    c = center + up*.128
    e = center + up*.011
    path = []
    for j in range(17):
        t = j/16.
        path.append(a*(1-t)**3 + b*(3*t*(1-t)**2) + c*(3*t*t*(1-t)) + e*t**3)
    tube(path,.0182,hemp,10)
    # Three tight turns of small stuff on the incoming part.
    direction = (a-(p+Y*.249+Z*.136)).normalized()
    for i in range(3):
        k = a-direction*(.096+i*.008)
        turned(k,direction,[(-.004,.017),(-.002,.0215),(.002,.0215),(.004,.017)],ebony,12)
    kit.finish(("Starboard" if s>0 else "Port")+" | Bitt and fairlead")


for sign in [-1.,1.]:
    toe_board(sign)
    bitts(sign)
stem()


def ratchet(axis):
    # One way saw teeth, eased at their crests to catch a narrow highlight.
    samples = 18
    rays = []
    for i in range(samples):
        for f, r in [(.0,.210),(.05,.235),(.19,.235),(.96,.210)]:
            a = tau*(i+f)/samples
            rays.append(r*(cos(a)*Y+sin(a)*Z))
    kit.skin([[axis+X*x+q*scale for q in rays] for x,scale in
              [(-.035,.974),(-.03,1.),(.03,1.),(.035,.974)]],
             [bronze,iron,bronze], smooth=False)
    for s in (-1.,1.):
        d = s*X
        turned(axis,d,[(.033,.192),(.04,.191),(.044,.186),(.0445,.179),
                       (.05,.174),(.062,.172)], [iron,brass,bronze,polish,bronze], 36)
    # Pawl pivot behind the drum, with a stop dog bearing on one tooth.
    pivot = axis + Z*.278 + Y*.076
    block(pivot-Y*.114,Y,.169,.145,.015,
          [(-.055,.003),(.036,.003),(.042,.007)], [iron,bronze])
    for s in (-1.,1.):
        block(pivot + X*s*.053-Y*.014,Y,.034,.109,.011,
              [(-.08,.003),(.039,.001),(.048,.006)], [iron,bronze])
        d = X*s
        turned(pivot,d,[(0.,.027),(.073,.027),(.080,.033),(.087,.028)],bronze,14)
        screw(pivot+.087*d,d,.014)
    tip = axis+Y*.191+Z*.127
    d = (tip-pivot).normalized()
    up = X.cross(d).normalized()
    rows = []
    for t, width in [(-.23,.036),(.06,.04),(.46,.026),(.9,.028),(1.,.015)]:
        rows.append([pivot.lerp(tip,t) + i*X*.033+j*up*width
                     for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]])
    kit.skin(rows, [iron,iron,bronze,iron], smooth=False)


def windlass():
    origin = V((0.,2.547,-8.963))
    # Sleeves match the diameter of the original 328 mm spindle. The
    # 220 mm between the guide rings on each side carries three turns.
    for s in (-1.,1.):
        d = X*s
        turned(origin,d,[(.051,.169),(.069,.175),(.077,.183),(.089,.183),
                         (.095,.177),(.287,.177),(.296,.181),(.313,.181),
                         (.319,.175),(.347,.175),(.356,.197)],
               [bronze,brass,brass,bronze,wood,bronze,brass,polish,ebony,bronze],32,
               False)
        for k in range(12):
            normal = Y*cos(k*tau/12)+Z*sin(k*tau/12)
            screw(origin+d*.224+normal*.177,normal,.008,bronze)
        for j in [-1.,1.]:
            shoulder = origin + d*(.5+j*.11)
            turned(shoulder,d,[(-.046,.168),(-.045,.211),(-.037,.219),(-.031,.226),
                               (-.011,.233),(.011,.233),(.031,.226),(.037,.219),
                               (.045,.211),(.046,.168)],
                   [bronze,brass,polish,bronze,brass,bronze,polish,brass,bronze],32)
        # A three-strand cable leads down through the deck to the locker.
        for strand in range(3):
            path = []
            for j in range(186):
                t = j/185.
                a = t*3.*tau - .5*pi
                b = 21.*tau*t + strand*tau/3.
                radial = Y*sin(a)+Z*cos(a)
                path.append(origin+d*(.444+.112*t+.0087*cos(b))+radial*(.183+.0087*sin(b)))
            tube(path, .0087, hemp, 6)
        # Shaft shoulders and bolted bearing blocks at the ends of the bed.
        axle = origin + d*.742
        turned(origin,d,[(.651,.17),(.664,.187),(.694,.188),(.706,.169),
                         (.771,.169),(.79,.154),(.796,.141),(.800,.129),
                         (.804,.115),(.818,.099),(.832,.082)],
               [bronze,brass,bronze,iron,bronze,brass,polish,bronze,iron,bronze],28)
        turned(origin,d,[(.83,.068),(.851,.065),(.858,.058)], brass,6,True,True)
        turned(origin,d,[(.858,.039),(.86,.038)], iron,6,True,True)
        for k in range(10):
            radial = Y*cos(k*tau/10)+Z*sin(k*tau/10)
            screw(origin+d*.801+radial*.131, d, .009, brass, False)
        circle = [Y*sin(pi*j/22.) + Z*cos(pi*j/22.) for j in range(23)]
        for rad, thickness, metal in [(.192,.052,iron),(.202,.029,bronze)]:
            rows = [[axle + i*d*thickness + q*(rad + j*.009)
                     for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]] for q in circle]
            kit.skin(rows,metal)
        for j in [-1.,1.]:
            center = axle + Z*.202*j
            center.y = deck(center.z,center.x)
            up = V((.019*center.x,1.,.19)).normalized()
            block(center,up,.162,.128,.017,[(-.029,.002),(.041,.002),(.052,.009)],
                  [iron,bronze],2)
            for k in [-1.,1.]:
                bolt = center+up*.052+X*(k*.058)
                turned(bolt,up,[(-.002,.015),(.009,.015),(.012,.012)],brass,6,True,True)
    ratchet(origin)
    kit.finish("Anchor windlass | Drums, bearings and pawl")


windlass()
scene.name = "Aurora - Foredeck"
for obj in scene.objects:
    obj.select_set(True)
bpy.context.view_layer.objects.active = list(scene.objects)[0]
bpy.ops.wm.save_as_mainfile(filepath=str(here/"Foredeck.blend"), compress=True)
# Editing groups are retained in the .blend. Export one identity transform.
bpy.ops.object.join()
obj = bpy.context.view_layer.objects.active
obj.name = "ForedeckMetalwork"
obj.data.name = "ForedeckMetalwork"
obj.data.calc_loop_triangles()
print("FOREDECK TOTAL", len(obj.data.loop_triangles), "triangles", len(obj.data.materials), "materials")
bpy.ops.export_scene.gltf(filepath=str(here.parent.parent/"art"/"foredeck.glb"),
                          export_format='GLB', export_yup=True, export_apply=True,
                          export_normals=True, export_tangents=False, export_texcoords=True,
                          export_materials='EXPORT', export_animations=False)
