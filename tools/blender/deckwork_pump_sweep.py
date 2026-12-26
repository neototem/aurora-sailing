"""Blender CPU geometry QA; root, Godot trace JSON, optional study JPEG.
At each recorded simulation pose, independently intersect triangles of both
arms against all four actual pump meshes, and against the other arm. Measure
nearest actual leather-to-wood distance in brake-local space.
"""
import bpy, math, sys, json, pathlib
from mathutils import Vector as V, Matrix
from mathutils.bvhtree import BVHTree
root,trace,*out=sys.argv[sys.argv.index('--')+1:];root=pathlib.Path(root)
run=json.load(open(trace));rows=run["poses"];bpy.ops.wm.read_factory_settings(use_empty=True)
for p in ['seamanship_bilge_pump','deckwork_pump_gloves']:
    bpy.ops.import_scene.gltf(filepath=str(root/'art'/(p+'.glb')))
cv=Matrix(((1,0,0),(0,0,-1),(0,1,0)))
def mat(tf):
    m=(cv@Matrix(tf[:3]).transposed()@cv.transposed()).to_4x4();m.translation=cv@V(tf[3]);return m
def getgeom(ob):
    me=ob.data;me.calc_loop_triangles();return [v.co.copy() for v in me.vertices],[tuple(t.vertices) for t in me.loop_triangles]
def tree(v,t):return BVHTree.FromPolygons(v,t,all_triangles=True)
gear=['PumpCasting','PumpBrake','PumpLink','PumpSpear']
arms=[['Brake'+part+side for part in ('Mitten','Upper','Lower')] for side in ['L','R']]
geom={n:getgeom(bpy.data.objects[n]) for n in gear+sum(arms,[])+['BrakeYoke']}
local={n:tree(*geom[n]) for n in gear}
triangles=run['static_triangles']
if not triangles:raise ValueError('Missing actual static hull triangles')
dv=[cv@V(pt) for tri in triangles for pt in tri];dt=[(i,i+1,i+2) for i in range(0,len(dv),3)]
deck=tree(dv,dt)
layers={};gap=[999,999];gap_max=[0,0];bad={};count=0
for row in rows:
    t={n:mat(v) for n,v in row['parts'].items()}
    wv={n:[t[n]@v for v in geom[n][0]] for side in arms for n in side if n in t}
    wb={n:tree(v,geom[n][1]) for n,v in wv.items()}
    for s,side in enumerate(arms):
        for n in side:
            if n not in t:continue
            for k in gear:
                m=t[k].inverted()@t[n]
                pts=[m@v for v in geom[n][0]]
                b=tree(pts,geom[n][1]);hits=local[k].overlap(b)
                if hits:bad[n+'/'+k]=bad.get(n+'/'+k,0)+1
                if k=='PumpBrake' and n==side[0]:
                    dist=min(local[k].find_nearest(v)[3] for v in pts)
                    gap[s]=min(gap[s],dist);gap_max[s]=max(gap_max[s],dist)
    for n,b in wb.items():
        if deck.overlap(b):bad[n+'/static_deck']=bad.get(n+'/static_deck',0)+1
    if deck.overlap(tree([t['BrakeYoke']@v for v in geom['BrakeYoke'][0]],geom['BrakeYoke'][1])):
        bad['BrakeYoke/static_deck']=bad.get('BrakeYoke/static_deck',0)+1
    for k in gear:
        ym=t[k].inverted()@t['BrakeYoke'];yv=[ym@v for v in geom['BrakeYoke'][0]]
        if local[k].overlap(tree(yv,geom['BrakeYoke'][1])):bad['yoke/'+k]=bad.get('yoke/'+k,0)+1
    for a in arms[0]:
        for b in arms[1]:
            if a in wb and b in wb and wb[a].overlap(wb[b]):bad[a+'/'+b]=bad.get(a+'/'+b,0)+1
    count+=1
print('DECKWORK_TRIANGLE_SWEEP poses=',count,'static_triangles=',len(triangles),'intersections=',bad,'closest_leather_min/max_m=',list(zip(gap,gap_max)),flush=True)
if out:
    # CPU scene study from the measured eye, not a GPU performance screenshot.
    row=rows[len(rows)//4]
    for n,v in row['parts'].items():bpy.data.objects[n].matrix_world=mat(v)
    if row.get('bones'):
        bpy.ops.import_scene.gltf(filepath=str(root/'art/embodiment_sailor.glb'))
        rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE')
        rig.matrix_world=mat(row['body'])
        for k,v in row['bones'].items():rig.pose.bones[k].matrix=mat(v)@rig.data.bones[k].matrix_local
    dk=bpy.data.meshes.new('Actual nearby triangles');dk.from_pydata(dv,[],dt);dk.update()
    hull=bpy.data.objects.new('Hull/coachroof study cut',dk);bpy.context.collection.objects.link(hull)
    m=bpy.data.materials.new('Neutral oak study material');m.diffuse_color=(.23,.14,.08,1);dk.materials.append(m)
    sc=bpy.context.scene;sc.world=bpy.data.worlds.new('Study');sc.world.color=(.21,.23,.26)
    bpy.ops.object.camera_add();eye=bpy.context.object
    # Imported meshes convert a Godot basis, but a Blender camera already looks -Z with +Y up.
    cm=(cv@Matrix(row['eye'][:3]).transposed()).to_4x4();cm.translation=cv@V(row['eye'][3]);eye.matrix_world=cm
    eye.data.lens_unit='FOV';eye.data.sensor_fit='VERTICAL';eye.data.angle=math.radians(66);sc.camera=eye
    for pos,power in [((-2,5,1.3),110),((0,5,3),170),((-1.2,3.6,4),80)]:
        bpy.ops.object.light_add(type='AREA',location=cv@V(pos));l=bpy.context.object;l.data.energy=power;l.data.size=1.6;l.rotation_euler=((cv@V((-1.2,2.6,2.52)))-l.location).to_track_quat('-Z','Y').to_euler()
    bpy.ops.mesh.primitive_plane_add(size=16,location=(0,0,1.65));bpy.context.object.name='Neutral study floor'
    floor=bpy.data.materials.new('Study surface');floor.diffuse_color=(.12,.14,.15,1);bpy.context.object.data.materials.append(floor)
    sc.render.engine='CYCLES';sc.cycles.use_denoising=False;sc.cycles.samples=24;sc.render.resolution_x=960;sc.render.resolution_y=600;sc.render.resolution_percentage=100
    sc.render.image_settings.file_format='JPEG';sc.render.filepath=out[0];bpy.ops.render.render(write_still=True)
if bad or max(gap_max)>.005 or count<100:raise RuntimeError('Grip sweep failed')
