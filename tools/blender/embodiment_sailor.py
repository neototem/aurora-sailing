"""Original first-person lower uniform. blender -b -P this.py -- output.glb [study.png]"""
import bpy, math, sys, random
from mathutils import Vector
from math import cos,sin,pi
args=sys.argv[sys.argv.index("--")+1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
V=[]; F=[]; W=[]; C=[]; mats=[]; MI=[]
def bl(p):return (p[0],-p[2],p[1])
def vert(p,w,c):
 V.append(bl(p));W.append(w);C.append((*c,1));return len(V)-1
def face(v,m):F.append(tuple(v));MI.append(m)
def tint(c,k):return tuple(min(1,max(0,n*k)) for n in c)
for name,rough in [('Indigo serge and ticking',.92),('Dubbed oxhide',.45),('Welt and brass',.59)]:
 m=bpy.data.materials.new(name);m.use_nodes=True;bs=m.node_tree.nodes.get('Principled BSDF');bs.inputs['Roughness'].default_value=rough
 n=m.node_tree.nodes.new('ShaderNodeVertexColor');n.layer_name='Dye';m.node_tree.links.new(n.outputs['Color'],bs.inputs['Base Color']);mats.append(m)
# All sections in metres; original pattern, no scan or downloaded resource.
def loft(stations,n, fn,m):
 rings=[]
 for j,row in enumerate(stations):
  ring=[]
  for i in range(n):
   a=2*pi*i/n;p,w,c=fn(row,a,i,j);ring.append(vert(p,w,c))
  rings.append(ring)
 for lo,hi in zip(rings,rings[1:]):
  for i in range(n):face([lo[i],hi[i],hi[(i+1)%n],lo[(i+1)%n]],m)
 face(rings[0],m);face(rings[-1][::-1],m)
def clamp(x):return max(0,min(1,x))
indigo=(.030,.047,.065);wool=(.078,.103,.12);leather=(.059,.036,.023)
bones={'Waist':(0,.89,.09)}
for k,side in [('L',-1),('R',1)]:
 x=.101*side
 for nm,y,z in [('Thigh',.89,.08),('Shin',.475,.052),('Boot',.094,.07)]:bones[nm+k]=(x,y,z)
 def skin(y):
  hip=clamp((y-.73)/.18)*.68;knee=clamp((y-.40)/.17);boot=clamp((.215-y)/.12)
  return {'Waist':hip,'Thigh'+k:(1-hip)*knee,'Shin'+k:(1-hip)*(1-knee)*(1-boot),'Boot'+k:(1-hip)*(1-knee)*boot}
 # asymmetric last: narrow waist over heel block, full toe-box with flattened inside.
 def shoe(row,a,i,j):
  y,rx,rz,zc,top=row;v=sin(a);u=cos(a)
  widen=1+.10*max(0,-v)-.22*math.exp(-((v-.36)/.28)**2)
  return (x+rx*u*widen-side*.008*max(-v,0),y+top*(1+v)*.5,zc+rz*v),{'Boot'+k:1},tint(leather,1+.08*u-.11*v)
 loft([(.018,.050,.143,.008,0),(.023,.058,.150,.007,0),(.033,.057,.149,.007,0),(.039,.054,.146,.007,.004)],36,shoe,2)
 # Separate black stacked heel and tap meet the deck. Small swept toe spring.
 def sole(row,a,i,j):
  y,rx,rz,z=row;return (x+rx*cos(a),y,z+rz*sin(a)),{'Boot'+k:1},(.018,.014,.012)
 loft([(0,.043,.041,.109),(.023,.048,.044,.11)],26,sole,2)
 loft([(.002,.05,.069,-.056),(.021,.055,.079,-.059)],30,sole,2)
 loft([(.037,.054,.146,.008,0),(.049,.056,.142,.009,.004),(.062,.054,.127,.013,.020),(.071,.051,.103,.025,.039),(.080,.048,.079,.040,.058),(.109,.046,.059,.059,.040),(.14,.045,.055,.064,.019),(.17,.048,.057,.067,.012),(.23,.055,.061,.067,.008),(.25,.055,.063,.066,.006)],36,shoe,1)
 def trousers(row,a,i,j):
  y,rx,rz,zc=row
  crease=(.042*cos(6*a+7*y+side)+.018*cos(13*a-9*y))*(1-.3*y)
  xx=x+side*max(y-.5,0)*.018+(1+crease)*rx*cos(a)
  zz=zc+(1+crease)*rz*sin(a)
  c=tint(indigo,1+.10*sin(6*a+7*y)+.13*cos(2*a)+(.22 if abs(sin(a))<.09 else 0))
  return (xx,y+.006*sin(2*a+side)*(1-y),zz),skin(y),c
 loft([(.173,.057,.059,.068),(.18,.067,.067,.068),(.196,.063,.064,.068),(.211,.06,.059,.063),(.229,.071,.068,.061),(.24,.069,.064,.068),(.259,.068,.065,.063),(.31,.076,.08,.068),(.37,.077,.083,.063),(.421,.069,.079,.056),(.449,.077,.077,.052),(.469,.081,.085,.05),(.493,.077,.078,.049),(.517,.084,.087,.049),(.575,.088,.094,.06),(.65,.098,.106,.065),(.74,.103,.117,.072),(.823,.108,.12,.083),(.894,.096,.112,.09)],32,trousers,0)
def waist(row,a,i,j):
 y,rx,rz,zc=row;f=.028*cos(11*a+y*5)+.013*sin(5*a+y*2);c=tint(indigo,.96+.09*cos(8*a)+.05*sin(a));return (rx*cos(a)*(1+f),y,zc+rz*sin(a)*(1+f)),{'Waist':1},c
loft([(.79,.142,.102,.085),(.813,.176,.12,.089),(.842,.188,.13,.091),(.90,.174,.129,.10),(.964,.162,.121,.102)],40,waist,0)
# Hem and shaped skirt of a short wool work jacket; back cut longer, front open lap.
def coat(row,a,i,j):
 y,rx,rz,zc=row;flute=.024*cos(7*a+y)+.014*sin(13*a);front=max(0,-sin(a))
 notch=.060*front*math.exp(-(cos(a)/.24)**2)*max(0,1-(y-.85)/.26)
 c=tint((.026,.041,.051),1+.1*cos(7*a)+(.35 if front>.85 and abs(cos(a))<.1 else 0))
 return (rx*cos(a)*(1+flute),y+.019*front+notch,zc+rz*sin(a)*(1+flute)),{'Waist':1},c
loft([(.854,.191,.14,.104),(.863,.194,.142,.104),(.875,.19,.137,.104),(.943,.181,.13,.103),(1.01,.17,.127,.108),(1.11,.182,.131,.12),(1.22,.195,.14,.145),(1.30,.179,.131,.159),(1.39,.142,.087,.162)],40,coat,0)
# Raised button stand and four domed horn buttons on jacket front.
def centerz(y):return -.029+max(0,y-.98)*.14
for y in [.954,1.035,1.115,1.195]:
 x=-.018;z=centerz(y)-.005
 def button(row,a,i,j):
  dz,r=row
  return (x+r*cos(a),y+r*sin(a),z-dz),{'Waist':1},(.104,.081,.047)
 # cap normal points forward (-Z) on this section
 loft([(0,.008),(.0015,.009),(.003,.006)],12,button,2)
# Wide-legged indigo serge has a narrow doubled side seam and a dark boot welt.
for k,side in [('L',-1),('R',1)]:
 x=.101*side
 def welt(row,a,i,j):
  y,rx,rz,z=row;v=sin(a)
  return (x+rx*cos(a)*(1+.10*max(0,-v)-.22*math.exp(-((v-.36)/.28)**2))-side*.008*max(0,-v),y,z+rz*v),{'Boot'+k:1},(.031,.021,.014)
 loft([(.030,.0574,.1495,.007),(.033,.0579,.1497,.007)],40,welt,2)
mesh=bpy.data.meshes.new('Original sailor tailoring');mesh.from_pydata(V,[],F);mesh.update()
ob=bpy.data.objects.new('Deck clothing',mesh);bpy.context.collection.objects.link(ob)
for m in mats:ob.data.materials.append(m)
color=mesh.color_attributes.new(name='Dye',type='BYTE_COLOR',domain='POINT')
for i,c in enumerate(C):color.data[i].color=c
for p,mi in zip(mesh.polygons,MI):p.material_index=mi;p.use_smooth=True
arm=bpy.data.armatures.new('Contact joints');rig=bpy.data.objects.new('DeckSailor',arm);bpy.context.collection.objects.link(rig);bpy.context.view_layer.objects.active=rig;bpy.ops.object.mode_set(mode='EDIT')
for name,p in bones.items():
 b=arm.edit_bones.new(name);b.head=bl(p);b.tail=bl((p[0],p[1]+.075,p[2]))
bpy.ops.object.mode_set(mode='OBJECT');groups={k:ob.vertex_groups.new(name=k) for k in bones}
for i,ws in enumerate(W):
 for k,w in ws.items():
  if w>.000001:groups[k].add([i],w,'REPLACE')
ob.parent=rig;md=ob.modifiers.new('Joint deformation','ARMATURE');md.object=rig
bpy.ops.export_scene.gltf(filepath=args[0],export_format='GLB',export_animations=False,export_yup=True,export_extras=False)
if len(args)>1:
 s=bpy.context.scene;s.render.engine='CYCLES';s.cycles.device='CPU';s.cycles.use_denoising=False;s.cycles.samples=16;s.render.resolution_x=550;s.render.resolution_y=550;s.render.resolution_percentage=100
 bpy.ops.mesh.primitive_plane_add(size=20);plane=bpy.context.object;pm=bpy.data.materials.new('Study floor');pm.diffuse_color=(.24,.20,.16,1);plane.data.materials.append(pm)
 s.world=bpy.data.worlds.new('Study world');s.world.color=(.35,.35,.35)
 bpy.ops.object.light_add(type='AREA',location=(1.5,2.4,3));bpy.context.object.data.energy=280;bpy.context.object.data.shape='DISK';bpy.context.object.data.size=3
 bpy.ops.object.camera_add(location=(1.3,1.7,1.6));cam=bpy.context.object;cam.rotation_euler=(Vector((0,0,.67))-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='ORTHO';cam.data.ortho_scale=1.8;s.camera=cam
 if len(args)>2:
  # Optional Godot-evaluated bone deformation and camera in sailor-local metres.
  import json
  from mathutils import Matrix
  pose=json.load(open(args[2]))
  conv=Matrix(((1,0,0,0),(0,0,-1,0),(0,1,0,0),(0,0,0,1)))
  def matrix(cols):return Matrix([tuple(a)+(0 if i<3 else 1,) for i,a in enumerate(cols)]).transposed()
  for name,mat in pose['bones'].items():rig.pose.bones[name].matrix=conv@matrix(mat)@conv.inverted()@arm.bones[name].matrix_local
  cam.matrix_world=conv@matrix(pose['camera']);cam.data.type='PERSP';cam.data.sensor_fit='VERTICAL';cam.data.angle=math.radians(pose['fov'])
  s.render.resolution_x=720;s.render.resolution_y=450
 s.render.filepath=args[1];bpy.ops.render.render(write_still=True)
