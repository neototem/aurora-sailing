"""Aurora inspection hatch in ship-local SI metres. No downloaded geometry.
blender -b --factory-startup --python-exit-code 1 --python hatch.py [-- study.png]"""
from pathlib import Path
import bpy, math, sys,json
from mathutils import Vector
from collections import defaultdict
from math import sin,cos,pi
root=Path(__file__).resolve().parents[3]
bpy.ops.wm.read_factory_settings(use_empty=True)
Z0=-11.32+29*21.5/53;Z1=-11.32+31*21.5/53;ZC=(Z0+Z1)/2;AX=-.543;AY=1.764
def g(v):return (v[0],-v[2],v[1])
def mat(name,c,rough,metal=0):
 m=bpy.data.materials.new(name);m.use_nodes=True;s=m.node_tree.nodes.get("Principled BSDF")
 s.inputs["Base Color"].default_value=(*c,1);s.inputs["Roughness"].default_value=rough;s.inputs["Metallic"].default_value=metal
 m.diffuse_color=(*c,1);m.use_backface_culling=False;return m
oak=[mat('Oiled oak '+str(i),c,.65) for i,c in enumerate([(.27,.136,.059),(.225,.108,.050),(.30,.154,.077),(.243,.118,.05)])]
lining=[mat('Bilge timber '+str(i),c,.84) for i,c in enumerate([(.103,.062,.030),(.137,.081,.039),(.111,.066,.034),(.153,.092,.044)])]
bronze=mat('Rubbed bronze',(.30,.175,.068),.37,.78);iron=mat('Blackened strap',(.055,.068,.062),.51,.66);pitch=mat('Pitched joint',(.037,.025,.019),.83)
parts=defaultdict(list);bucket='HatchCoaming'
def add(o,m):o.data.materials.append(m);parts[bucket].append(o);return o
def box(p,d,m,bevel=0):
 bpy.ops.mesh.primitive_cube_add(size=1,location=g(p));o=bpy.context.object;o.dimensions=(d[0],d[2],d[1])
 bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 if bevel:
  b=o.modifiers.new('Dressed edges','BEVEL');b.width=bevel;b.segments=2;bpy.ops.object.modifier_apply(modifier=b.name)
 return add(o,m)
def shaft(p,q,r,m,N=12):
 a,b=Vector(g(p)),Vector(g(q));d=b-a
 bpy.ops.mesh.primitive_cylinder_add(vertices=N,radius=r,depth=d.length,location=(a+b)/2);o=bpy.context.object;o.rotation_euler=d.to_track_quat('Z','Y').to_euler();return add(o,m)
# Two timber ledges, headers and lined shaft down to the true +1.05 m roof.
for side in (-1,1):
 box((side*.535,1.682,ZC),(.075,.18,Z1-Z0+.102),oak[0],.009)
 box((side*.531,1.760,ZC),(.055,.016,Z1-Z0+.060),pitch,.003)
 z=Z0-.021 if side<0 else Z1+.021
 box((0,1.682,z),(1.045,.18,.075),oak[1],.009)
 box((0,1.760,z),(1.03,.016,.062),pitch,.003)
 box((side*.525,1.34,ZC),(.032,.594,Z1-Z0+.036),lining[1])
 box((0,1.34,z),(1.03,.594,.033),lining[3])
for z in [ZC-.25,ZC+.25]:
 for k in [-.057,.057]:shaft((AX,AY,z+k-.024),(AX,AY,z+k+.024),.0225,bronze)
 shaft((AX,AY,z-.086),(AX,AY,z+.086),.009,iron)
box((.558,1.755,.77),(.042,.039,.113),bronze,.004)
bucket='HatchLid'
for i in range(6):
 x=-.537+(i+.5)*1.074/6;box((x,1.805,ZC),(1.074/6-.002,.065,Z1-Z0+.034),oak[[1,0,2,1,3,0][i]],.0035)
# Full backing tongue blocks light even between six individual boards.
box((0,1.777,ZC),(1.076,.020,Z1-Z0+.035),pitch,.004)
for z in [ZC-.25,ZC+.25]:
 box((0,1.750,z),(.964,.045,.077),oak[1],.005);box((-.315,1.840,z),(.49,.014,.057),iron,.0045)
 shaft((AX,AY,z-.031),(AX,AY,z+.031),.022,bronze);box((AX+.010,1.803,z),(.030,.080,.050),iron,.003)
 for x in [-.46,-.31,-.11]:shaft((x,1.840,z),(x,1.851,z),.009,bronze,10)
box((.435,1.840,.77),(.101,.012,.083),iron,.007)
for z in [.746,.794]:shaft((.432,1.845,z),(.461,1.845,z),.012,bronze)
for i in range(24):
 def pt(a):return (.396+.049*cos(a),1.854,.77+.029*sin(a))
 shaft(pt(i*2*pi/24),pt((i+1)*2*pi/24),.0065,bronze,7)
bucket='HoldLining'
a=json.loads((root/'tools/qa/hold_architecture/hold_reference.json').read_text())
zs=a['z_m'];bs=[b*53/52.646 for b in a['unscaled_chine_half_breadth_m']]
def beam(z):
 for i in range(len(zs)-1):
  if z<=zs[i+1]:return bs[i]+(bs[i+1]-bs[i])*(z-zs[i])/(zs[i+1]-zs[i])
 return bs[-1]
def width(z,y):return beam(z)*min(1,max(0,(y+1.4)/.70))
vs=[];fs=[];mi=[]
def quad(a,b,c,d,i):
 j=len(vs);vs.extend([a,b,c,d]);fs.extend([(j,j+1,j+2),(j,j+2,j+3)]);mi.extend([i,i])
runs=sorted(set(zs+[Z0,Z1]));yy=[-1.4,-1.26,-1.12,-.98,-.84,-.70,-.48,-.26,-.04,.18,.40,.62,.84,1.05]
for z0,z1 in zip(runs,runs[1:]):
 for s in [-1,1]:
  for j in range(len(yy)-1):
   u,v=yy[j:j+2]
   q=[(s*width(z0,u),u,z0),(s*width(z1,u),u,z1),(s*width(z1,v),v,z1),(s*width(z0,v),v,z0)]
   if s<0:q.reverse()
   quad(*q,[0,2,1,0,3,2,0][j%7])
  # Actual shaft passes through underside roof, never through planks.
  h=.516 if Z0<=z0 and z1<=Z1 else 0
  q=[(s*h,1.05,z0),(s*h,1.05,z1),(s*beam(z1),1.05,z1),(s*beam(z0),1.05,z0)]
  if s>0:q.reverse()
  quad(*q,0)
# Bow opening of 0.342 m2 > maximum simulated 0.125 m2 breach. No
# fictitious sealed compartment intervenes between forebay and main cell.
for z in (zs[0],zs[-1]):
 yf=sorted(set(yy+[-.74,.16]))
 for u,v in zip(yf,yf[1:]):
  cut=.19 if z==zs[0] and -.74<=u and v<=.16 else 0
  for s in (-1,1):
   q=[(s*cut,u,z),(s*width(z,u),u,z),(s*width(z,v),v,z),(s*cut,v,z)]
   if (s<0)!=(z==zs[-1]):q.reverse()
   quad(*q,1)
mesh=bpy.data.meshes.new('Bilge lining');mesh.from_pydata([g(p) for p in vs],[],fs)
for m in lining:mesh.materials.append(m)
for f,i in zip(mesh.polygons,mi):f.material_index=i
mesh.update();o=bpy.data.objects.new('Ceiling strakes',mesh);bpy.context.collection.objects.link(o);parts[bucket].append(o)
def join(name,objs,origin):
 bpy.ops.object.select_all(action='DESELECT')
 for o in objs:o.select_set(True)
 bpy.context.view_layer.objects.active=objs[0]
 if len(objs)>1:bpy.ops.object.join()
 o=bpy.context.object;bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
 bpy.context.scene.cursor.location=g(origin);bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
 o.name=name;o.data.name=name;return o
objects={n:join(n,os,(AX,AY,ZC) if n=='HatchLid' else (0,0,0)) for n,os in parts.items()}
# Bake palette to vertex colour: timber/metal bins rather than a draw for
# every board. Use linear-space corner colors (glTF's COLOR_0).
wc=mat('Oiled timber and pitch',(1,1,1),.72)
hc=mat('Deck metal',(1,1,1),.46,.74)
for m in [wc,hc]:
 n=m.node_tree.nodes.new('ShaderNodeVertexColor');n.layer_name='Palette'
 m.node_tree.links.new(n.outputs['Color'],m.node_tree.nodes.get('Principled BSDF').inputs['Base Color'])
for o in objects.values():
 me=o.data;col=me.color_attributes.new(name='Palette',type='BYTE_COLOR',domain='CORNER')
 mids=[]
 for f in me.polygons:
  m=me.materials[f.material_index]
  for k in f.loop_indices:col.data[k].color=m.diffuse_color
  mids.append(int(m in (bronze,iron)))
 me.materials.clear();me.materials.append(wc)
 if any(mids):me.materials.append(hc)
 for f,i in zip(me.polygons,mids):f.material_index=i
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=str(root/'art/hold_inspection_gear.glb'),export_format='GLB',use_selection=True)
for n,o in objects.items():
 o.data.calc_loop_triangles();print(n,len(o.data.loop_triangles),'triangles')
if '--' in sys.argv:
 # CPU study from deck stance, not a game/hardware screenshot.
 path=sys.argv[sys.argv.index('--')+1];objects['HatchLid'].rotation_euler.y=-math.radians(90)
 def aim(o,p):o.rotation_euler=(Vector(g(p))-o.location).to_track_quat('-Z','Y').to_euler()
 bpy.ops.object.camera_add(location=g((.72,3.04,.87)));cam=bpy.context.object;aim(cam,(0,-.4,.84));cam.data.lens=30;cam.data.clip_start=.01
 bpy.context.scene.camera=cam
 bpy.ops.object.light_add(type='AREA',location=g((.75,4.2,1.65)));lamp=bpy.context.object;lamp.data.energy=200;lamp.data.shape='DISK';lamp.data.size=2.;aim(lamp,(0,-.8,.83))
 sc=bpy.context.scene;sc.render.engine='CYCLES';sc.cycles.device='CPU';sc.cycles.samples=16;sc.cycles.use_denoising=False
 sc.render.resolution_x=560;sc.render.resolution_y=420;sc.render.resolution_percentage=100
 sc.render.filepath=path;bpy.ops.render.render(write_still=True)
