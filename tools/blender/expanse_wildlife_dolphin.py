"""Original Delphinus delphis field model, metres. Blender -b -P this_file -- output.glb.
+Y nose, +Z up; glTF export converts this to Godot -Z forward.
NOAA species reference (anatomy/markings, no outside art or textures):
https://www.fisheries.noaa.gov/species/short-beaked-common-dolphin
"""
import bpy, bmesh, sys, math
from math import sin, cos, exp, pi
from mathutils import Vector
from bisect import bisect_right
bpy.ops.wm.read_factory_settings(use_empty=True)
V, F, C = [], [], []
def v(x,y,z,c):
    V.append((x,y,z)); C.append(tuple(c)+(1,)); return len(V)-1
def rings(rows):
    for a,b in zip(rows,rows[1:]):
        for i in range(len(a)):
            j=(i+1)%len(a); F.append((a[i],a[j],b[j],b[i]))
    F.append(tuple(reversed(rows[0]))); F.append(tuple(rows[-1]))
def mix(a,b,t):
    t=max(0,min(1,t)); return tuple(x+(y-x)*t for x,y in zip(a,b))
def smooth(a,b,x):
    t=max(0,min(1,(x-a)/(b-a))); return t*t*(3-2*t)
# Sculpted elliptical body stations, measured from tail to rostrum:
# (longitudinal, half-width, half-height, centre height).
P=[(-1.16,.014,.024,-.058),(-1.04,.049,.040,-.059),(-.90,.044,.074,-.049),
   (-.72,.066,.102,-.041),(-.56,.100,.138,-.032),(-.37,.149,.173,-.014),
   (-.16,.193,.207,.002),(.07,.218,.236,.020),(.29,.211,.238,.028),
   (.48,.172,.214,.036),(.62,.134,.184,.043),(.72,.114,.153,.041),
   (.79,.101,.116,.025),(.83,.087,.075,-.004),(.865,.077,.048,-.044),
   (.93,.061,.039,-.049),(1.015,.039,.026,-.043),(1.073,.011,.012,-.036)]
def sample(y):
    i=max(0,min(len(P)-2,bisect_right([p[0] for p in P],y)-1))
    a,b=P[i:i+2]; l=b[0]-a[0]; t=(y-a[0])/l; aa=P[max(i-1,0)]; bb=P[min(i+2,len(P)-1)]
    return [(2*t**3-3*t*t+1)*a[k]+(t**3-2*t*t+t)*l*(b[k]-aa[k])/(b[0]-aa[0])+
            (-2*t**3+3*t*t)*b[k]+(t**3-t*t)*l*(bb[k]-a[k])/(bb[0]-a[0]) for k in (1,2,3)]
back=(.040,.057,.065); black=(.012,.021,.027); pearl=(.66,.69,.66)
def pattern(y,n):
    # V of the cape dips below the dorsal; pale peduncle and warm fore-flank
    # meet beneath it rather than dividing the side into horizontal stripes.
    cape=.46-.76*exp(-((y+.025)/.225)**2)-.49*smooth(.58,1.,y)
    warm=smooth(.12,.54,y+.25*n)
    side=mix((.28,.355,.368),(.52,.397,.215),warm)
    base=mix(pearl,side,smooth(-.74,-.35,n))
    base=mix(base,back,smooth(cape-.052,cape+.043,n))
    # Eye-to-flipper stripe curves gently as it crosses the anterior panel.
    if y>.24:
        line=-.45+.75*(y-.25)
        stripe=(1-smooth(.018,.10,abs(n-line)))*smooth(.24,.39,y)*(1-smooth(.68,.78,y))
        base=mix(base,black,.70*stripe)
    return base
Y=sorted(set([p[0] for p in P]+[-1.16+j*2.233/52 for j in range(53)]))
body=[]
for y in Y:
    w,h,zc=sample(y); ring=[]
    for j in range(40):
        a=2*pi*j/40; n=sin(a)
        ring.append(v(w*cos(a),y,zc+h*n,pattern(y,n)))
    body.append(ring)
rings(body)
# Closed foil sections taper into a swept point. Rows describe chord centre,
# chord length and foil thickness rather than flat double-sided triangles.
def blade(samples,orient,upper,lower):
    rows=[]
    for x,y,z,chord,thick in samples:
        row=[]
        for j in range(16):
            a=2*pi*j/16; k=cos(a); n=sin(a)
            t=thick*n*(1+.23*k)
            c=mix(lower,upper,.5+.5*n)
            row.append(v(x+(t if orient=='dorsal' else 0),y+.5*chord*k,z+(t if orient!='dorsal' else 0),c))
        rows.append(row)
    rings(rows)
blade([(0,-.005,.195,.42,.030),(0,-.012,.25,.355,.024),(0,-.035,.33,.251,.019),
       (0,-.062,.413,.151,.013),(0,-.102,.472,.066,.007),(0,-.129,.49,.012,.0015)],'dorsal',back,back)
for s in (-1,1):
    def sided(a): return [(s*x,y,z,c,t) for x,y,z,c,t in a]
    blade(sided([(.139,.37,-.048,.25,.032),(.198,.33,-.070,.235,.028),
                 (.276,.26,-.112,.204,.025),(.352,.18,-.168,.144,.019),
                 (.409,.118,-.197,.078,.011),(.443,.06,-.209,.012,.0017)]),'fin',back,(.16,.21,.215))
    blade(sided([(.008,-1.047,-.055,.19,.030),(.071,-1.036,-.057,.24,.038),
                 (.155,-1.052,-.062,.228,.032),(.239,-1.086,-.074,.170,.024),
                 (.311,-1.136,-.084,.094,.014),(.367,-1.184,-.089,.014,.002)]),'fluke',back,(.19,.245,.25))
# Thin closed lip seams and tiny eyes; all keep a single material and draw.
def ellipsoid(x,y,z,rx,ry,rz,col):
    rows=[]
    for k in range(9):
        lat=-1.56+3.12*k/8
        rows.append([v(x+rx*cos(lat)*cos(j*pi/8),y+ry*cos(lat)*sin(j*pi/8),z+rz*sin(lat),col) for j in range(16)])
    rings(rows)
for s in (-1,1):
    w,h,zc=sample(.673)
    ellipsoid(s*w*.993,.673,zc+.009,.009,.016,.012,black)
    rows=[]
    for j in range(17):
        y=.708+.359*j/16; w,h,zc=sample(y); nz=mix((-.58,),(-.15,),smooth(.71,.93,y))[0]
        x=s*w*math.sqrt(1-nz*nz); z=zc+nz*h
        rows.append([v(x+.003*cos(a*pi/4),y,z+.0036*sin(a*pi/4),black) for a in range(8)])
    rings(rows)
# Small oval blowhole on the dorsal crown, not a cartoon smile.
w,h,zc=sample(.55); ellipsoid(0,.55,h+zc-.001,.018,.006,.002,black)
mesh=bpy.data.meshes.new('Delphinus_FoilSkin');mesh.from_pydata(V,[],F);mesh.update()
attr=mesh.color_attributes.new('FieldPigment','FLOAT_COLOR','POINT')
for item,col in zip(attr.data,C):item.color=col
bm=bmesh.new();bm.from_mesh(mesh);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(mesh);bm.free()
for p in mesh.polygons:p.use_smooth=True
ob=bpy.data.objects.new('ShortBeakedCommonDolphin',mesh);bpy.context.collection.objects.link(ob)
mat=bpy.data.materials.new('Hourglass_Skin');mat.use_nodes=True
bs=mat.node_tree.nodes.get('Principled BSDF');bs.inputs['Roughness'].default_value=.265
vc=mat.node_tree.nodes.new('ShaderNodeVertexColor');vc.layer_name='FieldPigment';mat.node_tree.links.new(vc.outputs['Color'],bs.inputs['Base Color'])
ob.data.materials.append(mat)
out=sys.argv[sys.argv.index('--')+1]
bpy.ops.export_scene.gltf(filepath=out,export_format='GLB',export_yup=True,export_normals=True,export_texcoords=False,export_animations=False,export_materials='EXPORT')
print('ORIGINAL_DELPHINUS',len(V),'vertices',sum(len(p.vertices)-2 for p in mesh.polygons),'triangles',out)
