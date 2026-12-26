"""Original weighted collision apron, in ship-local metres. No external art.
godot --headless --script res://tools/hull/export_mat_shell.gd -- /tmp/bow.f32
blender -b --python tools/blender/damagecontrol_mat.py -- /tmp/bow.f32 art/damagecontrol_mat.glb
"""
import bpy, math, sys, array, pathlib
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from math import sin, cos, pi, atan2
args=sys.argv[sys.argv.index("--")+1:]
a=array.array('f'); a.frombytes(pathlib.Path(args[0]).read_bytes())
ref=[tuple(a[i:i+3]) for i in range(0,len(a),3)]
bvh=BVHTree.FromPolygons(ref,[tuple(range(i,i+3)) for i in range(0,len(ref),3)],all_triangles=True)
def rail(z):
    f=(z+11.32)/21.5
    return .052+2.879*sin(pi*f**1.068*.849)**.803,1.821+1.248*(f-.554)**2*3.69
# Isolate exactly the loft's 68 x 22 broad shell panels. Narrow catheads,
# the stock anchor and strakes should not become spikes in the fabric.
contour=[(-.028,-2.66,0,-.89),(.24,-2.29,0,-.68),(.587,-1.412,0,-.50),(.821,-.74,0,-.384),(.896,-.376,0,-.341),(.959,.052,0,-.30),(.968,.115,0,-.291),(.97,.158,0,-.285),(.972,.209,0,-.278),(.975,.229,0,-.276),(.982,.012,.177,-.257),(1,0,.294,-.222),(1.009,0,.47,-.173),(1.012,0,.607,-.132),(1.015,0,.715,-.096),(1.028,0,.733,-.075),(1.028,0,.763,-.071),(1.013,0,.779,-.068),(1.012,0,.813,-.059),(1.01,0,.83,-.054),(1.006,0,.882,-.034),(1.001,0,.921,-.016),(1,0,1,0)]
shellv=[];shellf=[]
for side in [-1,1]:
    base=len(shellv)
    for j in range(24):
        f=j/68; z=-11.32+21.5*f;b,h=rail(z);rise=abs(2*f-1)**3
        for w,y,hh,shift in contour:
            shellv.append((side*b*max(.019,w)*(1-rise*max(0,-y)*.235),h*hh+y+rise*max(0,-y)*.632,z+shift*(2*f-1)*(1+.67*(1-f))))
    for j in range(23):
        for i in range(22):
            a=base+j*23+i;shellf.extend([(a,a+1,a+23),(a+1,a+24,a+23)])
skin=BVHTree.FromPolygons(shellv,shellf,all_triangles=True)
from functools import lru_cache
low_edges=[(shellv[i],shellv[j]) for f in shellf for i,j in zip(f,(*f[1:],f[0])) if min(shellv[i][1],shellv[j][1])<-.2]
@lru_cache(None)
def low_at(z):
    return min(a[1]+(b[1]-a[1])*(z-a[2])/(b[2]-a[2]) for a,b in low_edges if (a[2]-z)*(b[2]-z)<0)
def port(y,z):
    b,h=rail(z)
    hit=skin.ray_cast((-6,y,z),(1,0,0),7)[0]
    x=hit.x if hit is not None and hit.x<0 else -b
    # The head passes *outside* the cap, rubbing strakes and rig, not through them.
    t=max(0.,min(1.,(y+.3)/1.7))
    return min(x,-b*(1+.051*t)+.23*(1-t)) if y>-.3 else x
def grad(p):
    if p<=.65:return p/.65,0.
    return 1.,(p-.65)/.35
Z0,Z1=-9.84,-7.42
def at(p,u,v):
    # u longitudinal, v top-to-foot. Partially gathered during launch.
    # Lower bunched behind the cathead. Below its flukes the forward
    # downhaul spreads the folded leading gores across the broken strake.
    spread=max(0.,min(1.,(p-.48)/.24));spread=spread*spread*(3-2*spread)
    z=(Z0+(Z1-Z0)*u)*spread+(-7.75+.33*u)*(1-spread)
    b,h=rail(z); drop,seat=grad(p)
    top=(h+.105)*(1-drop)+(.18+.035*(z+8.63))*drop-.50*seat
    depth=.17+.62*drop+.04*seat
    # Trim each corner; smooth camber and diminishing folds under pressure.
    z+=(.055*(1-2*u))*abs(2*v-1)**5
    depth=min(depth,top-low_at(round(z,3)+.000013)-.14)
    y=top-v*depth
    fold=(.027+.068*(1-spread)+.046*(1-drop))*sin(u*8*pi+.6*sin(v*pi))**2*sin(v*pi)
    belly=(1-seat)*(.055+.050*sin(pi*u)*sin(pi*v))+.012
    x=port(y,z)-.011-belly-fold*(1-.90*seat)
    if seat:
        # Plank contact: no imported hull decoration under the painted waterline.
        hit=skin.ray_cast((-6,y,z),(1,0,0),7)[0]
        if hit is not None and hit.x<0:
            x=min(x,hit.x-.018)
    return Vector((x,y,z))
def tube(path,r,n=6):
    rings=[];norm=Vector((0,0,1))
    for j,c in enumerate(path):
        t=(path[min(len(path)-1,j+1)]-path[max(j-1,0)]).normalized()
        proj=norm-t*norm.dot(t)
        if proj.length<.001:proj=t.cross(Vector((0,1,0)))
        norm=proj.normalized();side=t.cross(norm)
        rings.append([c+r*(norm*cos(2*pi*i/n)+side*sin(2*pi*i/n)) for i in range(n)])
    return rings

def geom(p):
    verts=[];faces=[];mat=[]
    def add(rows,material,wrap=False):
        base=len(verts);n=len(rows[0]);verts.extend(v for row in rows for v in row)
        for j in range(len(rows)-1):
            for k in range(n if wrap else n-1):
                i=base+j*n+k;l=base+j*n+(k+1)%n
                faces.append((i,l,l+n,i+n) if wrap else (i,i+n,l+n,l));mat.append(material(j,k) if callable(material) else material)
    # Woven gores and narrow doubled selvages in a single double-sided draw.
    add([[at(p,i/32,j/10) for i in range(33)] for j in range(11)],lambda j,k:1 if j in (0,9) or k in (0,31) else (2 if k in (7,15,23) else 0))
    # Sewn bolt rope around all four sides, with a heavier weighted foot.
    for v in [0,1]:add(tube([at(p,k/32,v)+Vector((-.008 if v==0 else -.022,0,0)) for k in range(33)],.014 if v==0 else .025),3,True)
    for u in [0,1]:add(tube([at(p,u,k/10) for k in range(11)],.015),3,True)
    for u,st in [(0,-10.77+20.95/24),(1,-10.77+20.95*4/24)]:
        upper,lower=at(p,u,0),at(p,u,1)
        b,h=rail(st)
        # Head pennant belayed round the foot of an existing stanchion.
        topst=-7.73 if u==0 else st
        bt,ht=rail(topst)
        start=Vector((-bt+.24,ht+.15,topst)) if u==0 else Vector((-bt-.028,ht+.118,topst))
        cp=Vector((-bt-.14,ht+.15,topst))
        path=[start,cp]
        for k in range(1,19):
            t=k/18; q=cp.lerp(upper,t)
            # Lead the head line down beside the aft edge of the anchor before
            # traversing the shell. The flukes and cathead remain separate.
            htrav=max(0.,min(1.,(t-.36)/.64));htrav=htrav*htrav*(3.-2*htrav)
            q.z=cp.z+(upper.z-cp.z)*htrav
            q.x=min(q.x,port(q.y,q.z)-(.12 if q.y>-.05 else .036)-.018*sin(pi*t)) if k<18 else upper.x
            path.append(q)
        add(tube(path,.012),3,True)
        # A fore and an aft hauling part lead round the actual hull and keel.
        end=Vector((b+.028,h+.118,st));side=Vector((b+.124,h+.111,st))
        a0=atan2(lower.x,lower.y-.45); a1=atan2(side.x,side.y-.45)-2*pi
        path=[lower]
        for k in range(1,80):
            t=k/80;theta=(a0*(1-2*t)-pi*2*t) if t<=.5 else (-pi*(2-2*t)+a1*(2*t-1)); z=lower.z*(1-t)+st*t
            direct=Vector((sin(theta),cos(theta),0));center=Vector((0,.45,z))
            hit=skin.ray_cast(center+direct*7,-direct,7)[0]
            if hit is None:
                if abs(theta+pi)>.16:raise ValueError(('no side bearing',z,theta))
                # At the open centre strip of the loft, bridge the two garboards.
                # Intersect both sides of the strip and pass below the lower one.
                feet=[skin.ray_cast((x,-5,z),(0,1,0),8)[0] for x in (-.075,-.045,.045,.075)]
                ymin=min(q.y for q in feet if q is not None)-.055
                hit=center+direct*((ymin-.45)/direct.y)
            # Account for cap/strake protrusions and chord error, then terminate
            # at exact eye rather than leaving a detached ring.
            q=hit+direct*(.085+.050*sin(pi*t))
            if abs(theta+pi)<.24:
                # Fair a single continuous bight round the open centre-strip
                # instead of taking two disconnected garboard ray hits.
                w=max(0.,min(1.,(.24-abs(theta+pi))/.14));w=w*w*(3.-2*w)
                q.y=q.y*(1-w)+(low_at(round(z,3)+.000013)-.065+.36*q.x*q.x)*w
            if q.y>-.05:
                side_sign=1 if direct.x>0 else -1
                q.x=side_sign*max(abs(q.x),-port(q.y,z)+.134)
            if t<.045:
                floor=lower.lerp(q,min(1.,t/.045));q=floor if abs(floor.x)>abs(q.x) else q
            path.append(q)
        path.extend([side,end]);add(tube(path,.011),3,True)
    return [(v.x,-v.z,v.y) for v in verts],faces,mat

bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
poses=[0,.11,.22,.33,.44,.55,.65,.73,.82,.91,1.]
v,f,mi=geom(0);m=bpy.data.meshes.new("Canvas apron, bound hems and hauling parts");m.from_pydata(v,[],f);m.update()
o=bpy.data.objects.new("CollisionApron",m);bpy.context.collection.objects.link(o);bpy.context.view_layer.objects.active=o;o.select_set(True)
for name,color in [('Oiled flax',(.254,.191,.107)),('Sewn perimeter',(.185,.12,.056)),('Felled seam',(.326,.255,.149)),('Tarred hemp',(.109,.075,.039))]:
    ma=bpy.data.materials.new(name);ma.diffuse_color=(*color,1);ma.use_nodes=True
    bs=ma.node_tree.nodes.get('Principled BSDF');bs.inputs['Base Color'].default_value=(*color,1);bs.inputs['Roughness'].default_value=.91;m.materials.append(ma)
uv=m.uv_layers.new(name='Flax warp along bolt rope')
for poly,i in zip(m.polygons,mi):
    poly.material_index=i;poly.use_smooth=True
    for j in poly.loop_indices:
        k=m.loops[j].vertex_index
        uv.data[j].uv=(3.22*(k%33)/32,1.12*(k//33)/10) if k<363 else (k%6/6,k//6/3)

o.shape_key_add(name="Basis")
pkeys=[v]
for j,phase in enumerate(poses[1:]):
    v,_,_=geom(phase)
    pkeys.append(v)
    key=o.shape_key_add(name="Haul%02d"%j);key.data.foreach_set('co',[n for pos in v for n in pos]);key.value=0
if '--audit' in args:
    from collections import Counter
    ct=Counter(); samples={}
    for j in range(101):
        t=j/100
        hi=next(k for k in range(1,len(poses)) if poses[k]>=t)
        w=(t-poses[hi-1])/(poses[hi]-poses[hi-1])
        coords=[(x[0]*(1-w)+y[0]*w,x[2]*(1-w)+y[2]*w,-x[1]*(1-w)-y[1]*w) for x,y in zip(pkeys[hi-1],pkeys[hi])]
        tree=BVHTree.FromPolygons(coords,f)
        for face,hitface in tree.overlap(bvh):
            pt=Vector(coords[f[face][0]]);q=Vector(ref[hitface*3])
            cause='unknown'
            for st in (-10.77+20.95/24,-10.77+20.95*4/24):
                b,h=rail(st)
                if abs(abs(pt.x)-b)<.17 and abs(pt.y-h)<.20 and abs(pt.z-st)<.12:cause='belay'
            if cause=='unknown' and abs(pt.z+7.73)<.12 and pt.y>2.55 and pt.x<-.8:cause='belay'
            if cause=='unknown':
                cause=('section',next((i for i,e in enumerate([320,512,704,764,824,938,1424,1538,2024]) if face<e),9))
                if cause not in samples:samples[cause]=(j,face,tuple(pt),tuple(q))
            ct[cause]+=1
    print('OVERLAP COUNTS',ct,'SAMPLES',samples)
    if samples:raise RuntimeError('Unexpected hull/anchor contact during haul')
bpy.ops.export_scene.gltf(filepath=str(pathlib.Path(args[1]).resolve()),export_format='GLB',use_selection=True,export_morph=True,export_morph_normal=True,export_animations=False)
print('APRON',len(v),'vertices',len(f),'quads',len(poses)-1,'normalized poses')

if '--study' in args:
    # Dry inspection of the actual hull meshes; not Godot gameplay imagery.
    hull=bpy.data.meshes.new('Measured bow');hull.from_pydata([(x,-z,y) for x,y,z in ref],[],[tuple(range(i,i+3)) for i in range(0,len(ref),3)]);hull.update()
    other=bpy.data.objects.new('Actual bow',hull);bpy.context.collection.objects.link(other)
    def material(name,color):
        m=bpy.data.materials.new(name);m.diffuse_color=(*color,1.);return m
    for c in [(.09,.14,.17),(.28,.085,.041),(.22,.157,.092)]:hull.materials.append(material('Study hull',c))
    for face in hull.polygons:
        c=face.center;face.material_index=1 if c.z<.04 else (2 if c.z>2.35 else 0)
    scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.samples=12;scene.cycles.use_denoising=False
    scene.world.use_nodes=True;scene.world.node_tree.nodes.get('Background').inputs[0].default_value=(.76,.82,.85,1)
    scene.world.node_tree.nodes.get('Background').inputs[1].default_value=.8
    for loc,energy,size in [((-7,9,6),650,6),((-3,4,-1),230,4)]:
        lamp=bpy.data.lights.new('Study softbox','AREA');lamp.energy=energy;lamp.shape='DISK';lamp.size=size
        node=bpy.data.objects.new('Study light',lamp);bpy.context.collection.objects.link(node);node.location=loc
        node.rotation_euler=(Vector((0,8.6,.6))-node.location).to_track_quat('-Z','Y').to_euler()
    cam=bpy.data.objects.new('Port view',bpy.data.cameras.new('Port view'));bpy.context.collection.objects.link(cam);cam.location=(-7,10.1,2.55)
    cam.rotation_euler=(Vector((-.45,8.62,.43))-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='ORTHO';cam.data.ortho_scale=5.0;scene.camera=cam
    scene.render.resolution_x=560;scene.render.resolution_y=600;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG'
    for keyno,label in [(4,'lowering'),(10,'seated')]:
        for key in m.shape_keys.key_blocks:key.value=0
        m.shape_keys.key_blocks[keyno].value=1.
        scene.render.filepath='/tmp/mat-study-'+label+'.png';bpy.ops.render.render(write_still=True)
