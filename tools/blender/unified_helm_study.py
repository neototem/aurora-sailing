"""CPU study of actual emitted game poses. Arguments: project-root, poses.json, output.jpg.
Run unified_helm_gloves.gd with AURORA_GRIP_STUDY set to absolute path of poses.json.
Intersections are tested against the original 10-handle wheel, not its AABB.
"""
import bpy, math, sys, json, pathlib
from mathutils import Vector as V, Matrix
from mathutils.bvhtree import BVHTree
project,trace,out=sys.argv[sys.argv.index('--')+1:];project=pathlib.Path(project)
poses=json.load(open(trace))
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
def imp(p):bpy.ops.import_scene.gltf(filepath=str(project/'art'/p))
imp('fittings.glb');imp('unified_helm_gloves.glb')
wheel=bpy.data.objects['TurnedHelm'];wheelmesh=wheel.data;wheelmesh.calc_loop_triangles()
wr=BVHTree.FromPolygons([v.co for v in wheelmesh.vertices],[tuple(t.vertices) for t in wheelmesh.loop_triangles],all_triangles=True)
cv=Matrix(((1,0,0),(0,0,-1),(0,1,0)))
def bv(v):return cv@V(v)
def mat(pos,rot):
    m=(cv@Matrix.Rotation(rot,3,'Z')@cv.transposed()).to_4x4();m.translation=bv(pos);return m
def arm_mat(start,end):
    a,b=V(start),V(end);y=(b-a).normalized();x=V((1,0,0))-y*y.x
    if x.length_squared<.05:x=V((0,1,0))-y*y.y
    x.normalize();m=(cv@Matrix((x,b-a,x.cross(y))).transposed()@cv.transposed()).to_4x4();m.translation=bv(a);return m
origin=(0,3.41328001,8.11499977)
obs=[[bpy.data.objects[n+s] for n in ['Mitten','Upper','Lower']] for s in ['L','R']]
cache={}
for side in obs:
    for ob in side:
        me=ob.data;me.calc_loop_triangles()
        v0=[v.co.copy() for v in me.vertices]
        delta=([v.co-v0[i] for i,v in enumerate(me.shape_keys.key_blocks[1].data)] if me.shape_keys else None)
        cache[ob]=(v0,delta,[tuple(t.vertices) for t in me.loop_triangles])
def place(row):
    wheel.matrix_world=mat(origin,row['wheel'])
    for side,(p,a,f,sh,el,wrst) in enumerate(row['hands']):
        hand,up,lo=obs[side]
        hand.matrix_world=mat(p,-a);hand.data.shape_keys.key_blocks[1].value=f
        up.matrix_world=arm_mat(sh,el);lo.matrix_world=arm_mat(el,wrst)
intersections={};max_hits=0;count=0
for k,row in enumerate(poses):
    place(row);inv=wheel.matrix_world.inverted()
    for side in obs:
        for ob in side:
            m=inv@ob.matrix_world;v0,delta,tri=cache[ob]
            f=ob.data.shape_keys.key_blocks[1].value if delta else 0.
            vs=[m@(v+d*f) for v,d in zip(v0,delta)] if delta else [m@v for v in v0]
            hits=wr.overlap(BVHTree.FromPolygons(vs,tri,all_triangles=True))
            if hits:
                intersections[ob.name]=intersections.get(ob.name,0)+1
                if len(hits)>max_hits:max_hits=len(hits);worst=(k,ob.name,row['hands'][0 if ob.name.endswith('L') else 1][:3])
    count+=1
print('TRIANGLE_SWEEP',count,'poses',intersections,'max pairs',max_hits, 'worst',worst if max_hits else '-')
if out!='-':
    place(poses[0]);scene=bpy.context.scene
    for ob in scene.objects:
        if ob.type=='MESH' and ob.name!='TurnedHelm' and ob not in cache:ob.hide_render=True
    def aim(ob,target):ob.rotation_euler=(bv(target)-ob.location).to_track_quat('-Z','Y').to_euler()
    bpy.ops.object.camera_add(location=bv((.23,4.215,8.70)));cam=bpy.context.object;aim(cam,(.205,3.96,8.115))
    cam.data.lens=19;scene.camera=cam
    for p,energy in [((1.5,6.2,10.3),190),((-2.,5.4,9.),310),((0,5.4,6.2),260)]:
        bpy.ops.object.light_add(type='AREA',location=bv(p));light=bpy.context.object;light.data.energy=energy;light.data.shape='DISK';light.data.size=2.;aim(light,(0,3.8,8.1))
    scene.world.color=(.20,.24,.29);scene.render.engine='CYCLES';scene.cycles.samples=12;scene.cycles.use_denoising=False
    scene.render.resolution_x=960;scene.render.resolution_y=600;scene.render.resolution_percentage=100
    scene.render.image_settings.file_format='JPEG';scene.render.filepath=out;bpy.ops.render.render(write_still=True)

if intersections:raise RuntimeError("Hand or sleeve triangles penetrated wheel: "+str(intersections))
