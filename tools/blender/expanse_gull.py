"""Original adult oceanic gull, in metres. Blender 4.3:
blender -b -t 2 -P tools/blender/expanse_gull.py -- --out art [--portrait /path/to.png]
+x is right, +y is beak, +z is dorsal. GLTF translates +y to Godot -z.
One coloured manifold-parts mesh per LOD; the game's wing shader deflects the
continuous humerus/hand sections rather than separating their skin at a hinge.
"""
import argparse
import math
import os
import sys
import bpy
import bmesh
from mathutils import Vector

ap = argparse.ArgumentParser()
ap.add_argument("--out", required=True)
ap.add_argument("--portrait")
args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])
os.makedirs(args.out, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)

# sRGB study palette; glTF carries linear, not display-encoded, vertex colours.
def rgb(h):
    vals = [int(h[i:i+2],16)/255. for i in (0,2,4)]
    return tuple(x/12.92 if x <= .04045 else ((x+.055)/1.055)**2.4 for x in vals)+(1.,)

CHALK, WARM, MANTLE, SLATE, EDGE, SABLE, BILL, GAPE, ONYX, PALE = [
    rgb(c) for c in ("e5e4dc","d3d3c9","a9b2b7","979fa7","cacdc8","333b40",
                    "d7ae57","9f7c42","202427","ece9df")]
mat=bpy.data.materials.new("FeatherPigment")
mat.use_nodes=True
bs=mat.node_tree.nodes.get("Principled BSDF")
bs.inputs["Roughness"].default_value=.84
attr=mat.node_tree.nodes.new("ShaderNodeVertexColor")
attr.layer_name="Pigment"
mat.node_tree.links.new(attr.outputs["Color"],bs.inputs["Base Color"])

def make(low):
    vs=[]; fs=[]; cs=[]
    def v(p):
        vs.append(p); return len(vs)-1
    def face(vs_, c):
        fs.append(vs_); cs.append(c)
    # Cross-sections perpendicular to the spine. Head and body are continuous.
    def axial(rings,n,paint):
        rows=[]
        for y,z,rx,rz in rings:
            rows.append([v((rx*math.cos(a*math.tau/n),y,z+rz*math.sin(a*math.tau/n))) for a in range(n)])
        for i in range(len(rows)-1):
            for j in range(n):
                k=(j+1)%n
                face((rows[i][j],rows[i][k],rows[i+1][k],rows[i+1][j]),paint(i,(j+.5)*math.tau/n))
        face(tuple(rows[0]),paint(0,0));face(tuple(reversed(rows[-1])),paint(len(rows)-2,0))
    axial([(-.166,.001,.008,.007),(-.128,.007,.025,.022),(-.084,.012,.044,.037),
           (-.022,.014,.054,.046),(.025,.018,.052,.049),(.063,.026,.041,.045),
           (.094,.052,.032,.033),(.117,.065,.038,.039),(.146,.064,.034,.035),
           (.167,.055,.023,.021),(.176,.052,.012,.011)],8 if low else 18,
          lambda i,a: (MANTLE if (i<=4 and math.sin(a)>(.45 if i==4 else .34)) else
                       (WARM if math.sin(a)<-.74 and i<6 else CHALK)))
    axial([(.16,.053,.016,.011),(.181,.052,.013,.010),(.202,.05,.009,.008),
           (.220,.045,.003,.004),(.223,.042,.0008,.001)],6 if low else 12,
          lambda i,a: BILL if math.sin(a)>-.6 else GAPE)
    def ell(cen,rad,n,m,col):
        rows=[]
        for i in range(1,m):
            lat=math.pi*i/m
            rows.append([v(tuple(cen[k]+rad[k]*vv for k,vv in enumerate((math.sin(lat)*math.cos(j*math.tau/n),math.sin(lat)*math.sin(j*math.tau/n),math.cos(lat))))) for j in range(n)])
        a=v((cen[0],cen[1],cen[2]+rad[2]));b=v((cen[0],cen[1],cen[2]-rad[2]))
        for j in range(n):
            k=(j+1)%n;face((a,rows[0][j],rows[0][k]),col);face((b,rows[-1][k],rows[-1][j]),col)
            for i in range(len(rows)-1):
                face((rows[i][j],rows[i+1][j],rows[i+1][k],rows[i][k]),col)
    for s in [-1,1]:
        if not low:
            ell((s*.0318,.144,.071),(.0048,.007,.0063),10,6,WARM)
            ell((s*.0348,.1445,.0715),(.0044,.0055,.0048),10,6,ONYX)
        # Tucked feet are dark tabs just aft of the belly, not dangling rods.
        if not low:ell((s*.018,-.093,-.016),(.007,.025,.005),8,5,SABLE)
        # Lenticular wing sections: leading edge, trailing edge, camber, thickness.
        # Outer third sweeps aft; the hand stays pointed, never palm/finger-shaped.
        stations=[(.031,.062,-.078,.021,.026),(.089,.064,-.094,.033,.026),
                  (.166,.057,-.105,.041,.021),(.234,.037,-.090,.046,.016),
                  (.278,.051,-.068,.051,.016),(.346,.020,-.076,.049,.014),
                  (.408,-.022,-.096,.039,.011),(.462,-.057,-.114,.025,.008),
                  (.506,-.111,-.127,.009,.003),(.523,-.137,-.139,.003,.0008)]
        ns=6 if low else 12
        rows=[]
        for x,front,rear,z,t in stations:
            rr=[]
            for j in range(ns):
                a=math.tau*j/ns
                f=(1.-math.cos(a))*.5
                rr.append(v((s*x,front+(rear-front)*f,z+t*(.54*math.sin(a)+.24*math.sin(math.pi*f))-.014*f)))
            rows.append(rr)
        for i in range(len(rows)-1):
            for j in range(ns):
                k=(j+1)%ns
                dark = i>=7 or (i==6 and j in range(1,ns//2+2))
                col=SABLE if dark else (MANTLE if j<ns//2 else CHALK)
                if not dark and j in (ns//2-1,ns//2):col=EDGE
                face((rows[i][j],rows[i][k],rows[i+1][k],rows[i+1][j]),col)
        face(tuple(rows[0]),CHALK);face(tuple(rows[-1]),SABLE)
        # Separate overlapping tapered pennants build the subtle trailing fringe.
        def feather(start,end,width,z,top,under,drop,blunt=False):
            dx=end[0]-start[0];dy=end[1]-start[1];ln=math.hypot(dx,dy)
            bx,by=-dy/ln,dx/ln
            rr=[]
            for f,width_at in ([(0,.32),(.38,.95),(.74,1.),(.90,.98),(.98,.68),(1.,.18)] if blunt else [(0,.30),(.38,1.),(.74,.74),(.90,.40),(1.,.035)]):
                x=start[0]+f*dx;y=start[1]+f*dy;ww=width*width_at
                zz=z+drop*f
                rr.append([v((s*(x+bx*ww),y+by*ww,zz)),
                           v((s*x,y,zz+.003*(1-f)+.00035)),
                           v((s*(x-bx*ww*.72),y-by*ww*.72,zz)),
                           v((s*x,y,zz-.0018*(1-f)-.00015))])
            for i in range(len(rr)-1):
                for j in range(4):
                    k=(j+1)%4;face((rr[i][j],rr[i][k],rr[i+1][k],rr[i+1][j]),top if j<2 else under)
            face(tuple(rr[0]),top);face(tuple(rr[-1]),top)
        if not low:
            for j in range(8):
                u=j/7; x=.070+.18*u
                feather((x,.001),(x+.020,-.102+.011*u-.008*math.sin(math.pi*u)),
                        .019,.028+.015*u,EDGE if j%3==0 else MANTLE,CHALK,-.014)
            for j in range(6):
                u=j/5
                feather((.255+.134*u,-.014-.018*u),(.315+.188*u,-.091-.043*u),
                        .023-.007*u,.044-.019*u,SLATE if j<3 else SABLE,EDGE if j<3 else SABLE,-.019)
        # Fan of retrices forms a shallowly notched, flattened tail, not a wedge.
        for j in range(2 if low else 5):
            u=j/(1 if low else 4)
            feather((.004+.014*u,-.102),(.003+.059*u,-.210+.011*u),
                    .028 if low else .0165,.009-.003*u,CHALK if j%2==0 else WARM,WARM,-.007,True)
    mesh=bpy.data.meshes.new("GullLO" if low else "GullHI")
    mesh.from_pydata(vs,[],fs);mesh.update()
    mesh.materials.append(mat)
    col=mesh.color_attributes.new(name="Pigment",type="BYTE_COLOR",domain="CORNER")
    for poly,c in zip(mesh.polygons,cs):
        for li in poly.loop_indices:col.data[li].color=c
        poly.use_smooth=True
    # Preserve pigment loops while consistently orienting every closed component.
    bm=bmesh.new();bm.from_mesh(mesh);bmesh.ops.recalc_face_normals(bm,faces=bm.faces[:]);bm.to_mesh(mesh);bm.free()
    obj=bpy.data.objects.new(mesh.name,mesh);bpy.context.collection.objects.link(obj)
    return obj

hi=make(False);lo=make(True)
bpy.ops.object.select_all(action="DESELECT")
for o,name in ((hi,"expanse_gull"),(lo,"expanse_gull_far")):
    o.select_set(True);bpy.context.view_layer.objects.active=o
    bpy.ops.export_scene.gltf(filepath=os.path.join(args.out,name+".glb"),export_format="GLB",
                              use_selection=True,export_yup=True,export_animations=False,
                              export_vertex_color="ACTIVE",export_normals=True,export_texcoords=False,
                              export_tangents=False,export_materials="EXPORT")
    o.select_set(False);print(name, len(o.data.vertices),len(o.data.polygons))
if args.portrait:
    lo.hide_render=True
    scene=bpy.context.scene;scene.render.engine="CYCLES";scene.cycles.samples=40;scene.cycles.use_denoising=False
    scene.world=bpy.data.worlds.new("Overcast")
    scene.world.use_nodes=True;scene.world.node_tree.nodes["Background"].inputs[0].default_value=(.30,.43,.52,1.)
    scene.world.node_tree.nodes["Background"].inputs[1].default_value=.8
    bpy.ops.object.light_add(type="AREA",location=(-2,1.5,3));key=bpy.context.object
    key.data.energy=185;key.data.shape="DISK";key.data.size=3
    key.rotation_euler=(-key.location).to_track_quat("-Z","Y").to_euler()
    bpy.ops.object.camera_add(location=(.65,1.28,.77));cam=bpy.context.object
    cam.rotation_euler=(Vector((0,-.005,.02))-cam.location).to_track_quat("-Z","Y").to_euler()
    cam.data.type="ORTHO";cam.data.ortho_scale=1.14;scene.camera=cam
    scene.render.resolution_x=820;scene.render.resolution_y=480;scene.render.resolution_percentage=100
    scene.render.filepath=args.portrait;bpy.ops.render.render(write_still=True)

