"""Close Aurora's original wheel gloves on the actual tapered ash brake.
Blender -b -P tools/blender/deckwork_pump_gloves.py -- <project root>.
Keeps axis width, cuff, original sleeves/materials and opposed thumbs. Only
contact-side glove vertices move; no runtime deformation or new texture.
"""
import bpy,sys,pathlib,math
root=pathlib.Path(sys.argv[sys.argv.index('--')+1]).resolve()
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(root/'art/unified_helm_gloves.glb'))
wood=[(-.810,.019),(-.807,.026),(-.795,.029),(-.780,.025),(-.670,.022),(-.570,.028),(-.460,.032),(-.240,.035),(-.125,.036),(-.098,.035)]
def radius(x):
    for (a,r),(b,s) in zip(wood,wood[1:]):
        if a<=x<=b:return r+(s-r)*(x-a)/(b-a)
    raise ValueError(x)
def smooth(a,b,x):
    u=max(0.,min(1.,(x-a)/(b-a)));return u*u*(3.-2.*u)
for suffix,mirror,seat in [('L',1,-.435),('R',-1,-.640)]:
    ob=bpy.data.objects['Mitten'+suffix]
    ob.shape_key_clear()
    for v in ob.data.vertices:
        x,z,y=v.co;z=-z
        r=math.hypot(x,z);handle=radius(seat+mirror*y)
        # Leather pads (not the whole hand) wrap farther around narrow wood.
        # Leave the cuff, seam width and sleeve terminal exactly as authored.
        draw=(.0425-handle)*(1-smooth(.060,.142,r))
        allowance=.0031 if suffix=="L" and x*mirror>.010 and z<.018 else .00115
        new=max(handle+allowance,r-draw)
        v.co=(x*new/r,-z*new/r,y)
    ob.data.update()
for ob in bpy.context.scene.objects:
    if ob.type=='MESH':
        ob.name='Brake'+ob.name
# Working upper jacket joins the player's original lower coat to the shoulders.
# Coordinates below are eye-relative in ship axes: +Z faces the fitted brake.
# Panel folds are kept shallow; the neck and shoulder crowns stay below the eye.
vs=[];fs=[]
def loft(rows,n=32):
    start=len(vs)
    for j,(cx,cy,cz,rx,rz) in enumerate(rows):
        for i in range(n):
            a=2*math.pi*i/n; f=1.+.013*math.cos(7*a+.4*j)+.009*math.sin(11*a-.3*j)
            x=cx+rx*math.cos(a)*f;z=cz+rz*math.sin(a)*f
            # Upper chest opens diagonally to the tool: keep the far shoulder
            # behind the head instead of pushing both shoulders at the camera.
            twist=math.radians(24)*smooth(-.665,-.445,cy)
            dx=x+.053;dz=z-.151
            x=-.053+math.cos(twist)*dx+math.sin(twist)*dz
            z=.151-math.sin(twist)*dx+math.cos(twist)*dz
            vs.append((x,-z,cy))
    for j in range(len(rows)-1):
        for i in range(n):
            a=start+j*n+i;b=start+j*n+(i+1)%n
            fs.append((a,a+n,b+n,b))
    fs.append(tuple(start+i for i in range(n)))
    fs.append(tuple(start+(len(rows)-1)*n+i for i in reversed(range(n))))
loft([(0.,-.69,-.15,.164,.110),(.004,-.644,-.125,.18,.12),
      (.018,-.565,-.09,.183,.14),(.043,-.490,-.034,.202,.146),
      (.075,-.418,.016,.206,.15),(.104,-.371,.066,.218,.142),
      (.116,-.326,.091,.201,.128),(.105,-.286,.078,.157,.109),
      (.086,-.263,.065,.119,.092),(.075,-.251,.055,.084,.073),(.071,-.247,.052,.056,.045)])
for side in (-1,1):
    cx=.128+.181*side;cz=.151
    # Rounded set-in sleeve heads, overlapping the real shoulder pin.
    loft([(cx-.008*side,-.402,cz-.012,.048,.054),(cx-.003*side,-.379,cz-.003,.063,.065),
          (cx,-.343,cz,.074,.073),(cx-.005*side,-.315,cz-.006,.074,.074),
          (cx-.018*side,-.286,cz-.012,.067,.063),(cx-.036*side,-.272,cz-.026,.045,.049),
          (cx-.043*side,-.267,cz-.032,.022,.027),(cx-.044*side,-.265,cz-.033,.004,.006)],24)
me=bpy.data.meshes.new('Working wool shoulder panels');me.from_pydata(vs,[],fs);me.update()
yo=bpy.data.objects.new('BrakeYoke',me);bpy.context.collection.objects.link(yo)
me.materials.append(bpy.data.objects['BrakeUpperL'].data.materials[0])
for face in me.polygons:face.use_smooth=True
bpy.ops.export_scene.gltf(filepath=str(root/'art/deckwork_pump_gloves.glb'),export_format='GLB',export_yup=True,export_normals=True,export_animations=False,export_materials='EXPORT')
