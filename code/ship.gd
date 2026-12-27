extends Node3D
## Aurora, a two-masted gaff schooner. The deck and hull are baked meshes.
## Spar transforms, halyards, sail patches and control lines follow one rig.

# Same stock hull buffers and finish order; offline variant removes only six
# two-bay deck boards and their caulking. The stock scene is not also loaded.
const SHIP = preload("res://art/hold_inspection_hull.res")
const HOLD_HATCH := preload("res://art/hold_inspection_gear.glb")
const HOLD_WATER = preload("res://code/hold_inspection_water.gd")
var _hold_next_refresh := -1.
var _hold_last_refresh := -1.
var hold_lid:MeshInstance3D
var hold_lining:MeshInstance3D
var _hold_water:MeshInstance3D
# Live scene: damage owns the command and the phase on the fixed ship clock.
# The unbound path is for fitting studies / earlier source ships without the
# optional ingress solver. It cannot change gameplay water or hull condition.
var _hold_source:RefCounted
var _hold_physical := false
var _hold_command := false
var _hold_travel := 0.
var _hold_clock := -1.
var _hold_volume := 0.
var _hold_mask_checked := false
var _hold_ocean:ShaderMaterial
var _hold_mask_on := false
const SPARS = [preload("res://art/spars0.res"),preload("res://art/spars1.res")]
const BOOM_JAWS = preload("res://art/foundation_ship_boom.glb")
const TACK_BAIL := Vector3(0.,.197,.382) # top bearing face, jaw-local
const DAMAGE_PRESSURE := [1.,.95,.71,.045]
const ROLLED_REMAINDER := [1.,.97,.80,.39]
const BLOWN_CORNER = preload("res://art/immersion_torn_clew.glb")
const FOREDECK = preload("res://art/immersion_foredeck_contact.gd")
const SHEET_HALVES := 6
const SHEET_STEP := 1./60.
const SHEET_RADIUS_JIB := .016
# Authored common lift pump. Dimensions in metres, round-trip phase in [0,1).
const BILGE_GEAR = preload("res://art/seamanship_bilge_pump.glb")
const BILGE_FOOT := Vector3(-.42,1.68908,2.52)
const BILGE_PIVOT := Vector3(-.27,.96,0.)
const BILGE_ARM := .27
const BILGE_LINK := .18
var pump_gear:Node3D
var pump_brake:MeshInstance3D
var pump_link:MeshInstance3D
var pump_spear:MeshInstance3D
var _bilge_last_phase := -1.
var station_foley # No observer, mixer bus or voices needed for an untouched vessel.

# Leave the normal ship mesh and its material bindings completely alone until
# the first actual leak. Only one 1104-triangle finish is replaced; no copy
# of the combined deck, standing rig, spars or fittings is made.
const BOW_SHELL_PATH := "res://art/embodiment_bow_shell.res"
var _baked_ship: MeshInstance3D
var _split_shell: MeshInstance3D
var _closed_bottom: ShaderMaterial
var _bottom_surface := -1
var _bow_open := 0.

const RUDDER = preload("res://art/expanse_rudder.glb")
const RUDDER_STATION := 9.985
const MAX_RUDDER_ANGLE := 32.0 * PI / 180.0
# DoubleSheaveBlock is in metres and its pivot is the actual axle centre.
const SHEAVE_TRACK := .030
const SHEET_RADIUS := .009
const SHEAVE_RADIUS := .062 # 53 mm groove root + 9 mm rope radius
const UPPER_STROP := .288 # boom underside to axle, fixed length
const LOWER_STROP := .264 # deck eye to axle
const RUNNING_LINE = preload("res://shaders/rigging_detail.gdshader")
const TIMBER = preload("res://shaders/ship_material.gdshader")
const CANVAS = preload("res://shaders/ship_sail.gdshader")
const ENSIGN = preload("res://shaders/ship_flag.gdshader")
const LINEN = preload("res://art/rough_linen_Diffuse.jpg")
const LINEN_NORMAL = preload("res://art/rough_linen_nor_gl.jpg")
const LINEN_FUZZ = preload("res://art/rough_linen_Rough.jpg")
const SURFACES = [
    [preload("res://art/lacquered_cherry_wood_Diffuse.jpg"),preload("res://art/lacquered_cherry_wood_nor_gl.jpg"),preload("res://art/lacquered_cherry_wood_Rough.jpg")],
    [preload("res://art/teak_veneer_Diffuse.jpg"),preload("res://art/teak_veneer_nor_gl.jpg"),preload("res://art/teak_veneer_Rough.jpg")],
    [preload("res://art/blue_painted_planks_Diffuse.jpg"),preload("res://art/blue_painted_planks_nor_gl.jpg"),preload("res://art/blue_painted_planks_Rough.jpg")]
]
const RIG = [
    [1.72,3.95,14.48,17.41,1.06,9.71,21.73],
    [-5.35,3.14,12.76,15.51,.55,6.34,18.58]
]
# As sail is reduced the flying jib rolls away first. Hold the inner
# staysail open longest to keep the centre of effort nearer the mast.
const HEADSAIL_SET = [Vector2(.451,.872),Vector2(.207,.629),Vector2(.031,.459)]

const STOWED_LIMIT := .045

class Fabric:
    var material: ShaderMaterial
    var mesh: MeshInstance3D

    func shape(a:Vector3,b:Vector3,c:Vector3,d:Vector3,area:float,side:float,t:float,storm:float) -> void:
        mesh.visible = area > .003
        if not mesh.visible:
            return
        material.set_shader_parameter("tack",a)
        material.set_shader_parameter("clew",b)
        material.set_shader_parameter("throat",c)
        material.set_shader_parameter("peak",d)
        material.set_shader_parameter("cloth",area)
        material.set_shader_parameter("side",side)
        material.set_shader_parameter("sim_time",t)
        material.set_shader_parameter("storm",storm)

class Mast:
    var mount: Node3D
    var main: Fabric
    var top: Fabric
    var boom_mesh: MeshInstance3D
    var boom_jaws: Node3D
    var jaw_rest: Transform3D
    var tack_lashing: MeshInstance3D
    var gaff: MeshInstance3D
    var peak_lift: MeshInstance3D
    var throat_lift: MeshInstance3D
    var throat_rope: MeshInstance3D
    var peak_block: MeshInstance3D
    var bridle: Array[MeshInstance3D]=[]
    var lacing: MultiMesh
    var bays: int
    var last_height: float = -1.
    var last_lift: float = -1.
    var stays: Array[MeshInstance3D]=[]
    var lanyards: Array[MeshInstance3D]=[]
    var tackles: Array[MeshInstance3D]=[]
    var blocks: Array[MeshInstance3D]=[]
    var strops: Array[MeshInstance3D]=[]
    var bends: Array[MeshInstance3D]=[]
    var sheet_tail: MeshInstance3D
    var boom_eye: Vector3
    var winch: Vector3
    var foot: Vector3
    var clew: Vector3
    var throat: Vector3
    var peak: Vector3
    var head: Vector3
    var pad: Vector3

class Jib:
    var sail: Fabric
    var foot: Vector3
    var head: Vector3
    var clew: Vector3
    var sheets: Array[MeshInstance3D]=[]
    var thimble: MeshInstance3D
    var rolled: MeshInstance3D
    var loose_root: Node3D
    var recovered: MultiMesh
    var corner: Node3D
    var cord:=PackedVector3Array()
    var old_cord:=PackedVector3Array()
    var lengths:=PackedFloat32Array()
    var previous_floor:=PackedFloat64Array()
    var last_t:=-1.
    var credit:=0.
    var stowed:=false
    var stowed_set:=0.
    var last_set:=1.
    var reseed_clew:=false

var _sail_stage := 0
var _restore_caps:Array=[]
var _rudder_factor := 1.
var _damaged_canvas := {}
var rudder_blade: Node3D
var finishes: Array[ShaderMaterial]=[]
var running: Array[ShaderMaterial]=[]
var lanterns: Array[OmniLight3D]=[]
var masts: Array[Mast]=[]
var jibs: Array[Jib]=[]
var flag_material: ShaderMaterial
var cloth_grid: ArrayMesh
var loop_shape: TorusMesh
var lacing_finish: ShaderMaterial
var furled_shape: CylinderMesh
var halyard_shape: CylinderMesh
var gaff_shape: CylinderMesh
var sheave_shape: SphereMesh
var sheet_shape: CylinderMesh
var _last_storm:float = -1.
var _contact_heights:=PackedByteArray()
var _fallen_tube:CylinderMesh

func _ready() -> void:
    name = "Aurora"
    _prepare_finishes()
    _baked_ship = _baked(self,SHIP,"Hull and standing rigging")
    # The hull loft includes the fixed sternpost. Only the blade, its straps
    # and pintles turn; the two gudgeons stay on the post at full helm.
    var rudder_gear := RUDDER.instantiate() as Node3D
    rudder_gear.name = "Steering gear"
    rudder_gear.position.z = RUDDER_STATION
    add_child(rudder_gear)
    rudder_blade = rudder_gear.get_node("RudderBlade")
    _build_bilge_pump()
    _build_hold_hatch()
    cloth_grid = _grid(72,64)
    loop_shape = TorusMesh.new()
    loop_shape.outer_radius = 1.
    loop_shape.inner_radius = .848
    loop_shape.rings = 16
    loop_shape.ring_segments = 6
    # The tube deformation shader assumes a straight chord, not a closed
    # torus. Keep robands/mast hoops on the static rope surface instead.
    lacing_finish = finishes[3].duplicate()
    lacing_finish.set_shader_parameter("rigging_kind",5)
    loop_shape.material = lacing_finish
    furled_shape = _pole(12)
    furled_shape.top_radius = .51
    var wrapped := StandardMaterial3D.new()
    wrapped.albedo_color = Color("#bca888")
    wrapped.normal_enabled = true
    wrapped.normal_texture = LINEN_NORMAL
    wrapped.uv1_scale = Vector3(1.,19.,1.)
    wrapped.roughness = .831
    furled_shape.material = wrapped
    # Two shared tube templates: taut lines need few axial sections; sheets
    # get extra loops to preserve the eased curve in deck-camera close-ups.
    halyard_shape = _pole(10)
    halyard_shape.rings = 5
    sheet_shape = _pole(12)
    sheet_shape.rings = 11
    gaff_shape = _pole(24)
    gaff_shape.top_radius = .72
    sheave_shape = SphereMesh.new()
    sheave_shape.radial_segments = 12
    sheave_shape.rings = 7
    for idx in 2:
        _mast(idx)
    for idx in 3:
        _jib(idx)
    _flag()
    _stern()
    update_ship(0.,1.,-1.,-.367,-1.43,0.,0.)

func _prepare_finishes() -> void:
    for i in 10:
        var mat:=ShaderMaterial.new()
        mat.shader = TIMBER
        var kind := 2 if i==5 else (0 if i==0 else 1)
        mat.set_shader_parameter("surface_type",i)
        mat.set_shader_parameter("grain",SURFACES[kind][0])
        mat.set_shader_parameter("bump",SURFACES[kind][1])
        mat.set_shader_parameter("wear",SURFACES[kind][2])
        finishes.append(mat)
    # Procedural line, wire, gaff, block and lanyard meshes have no baked
    # vertex paint. Use corresponding finishes with a physical UV scale.
    for kind in [3,4,0,0,3]:
        var part: ShaderMaterial
        var slot := running.size()
        if slot in [0, 1, 4]:
            part = ShaderMaterial.new()
            part.shader = RUNNING_LINE
            part.set_shader_parameter("line_type", 2 if slot == 4 else slot)
        else:
            part = finishes[kind].duplicate()
            part.set_shader_parameter("rigging_kind", slot + 1)
        running.append(part)

func _baked(parent:Node3D,mesh:ArrayMesh,title:String) -> MeshInstance3D:
    var obj:=_add_mesh(parent,mesh,title)
    for i in mesh.get_surface_count():
        obj.set_surface_override_material(i,finishes[int(mesh.surface_get_name(i))])
    return obj

func _add_mesh(parent:Node3D,mesh:Mesh,title:String) -> MeshInstance3D:
    var obj:=MeshInstance3D.new()
    obj.name=title
    obj.mesh=mesh
    obj.layers=1
    obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
    parent.add_child(obj)
    return obj

func _grid(nx:int,ny:int,loss:int=0,layout:int=0) -> ArrayMesh:
    var row:=nx+1
    var xyz:=PackedVector3Array()
    var uv:=PackedVector2Array()
    var normals:=PackedVector3Array()
    var indices:=PackedInt32Array()
    for j in (ny+1):
        var b:=float(j)/ny
        var edge:=_torn_leech(b,loss,layout) if loss>0 else 1.
        for i in (nx+1):
            var a:=float(i)/nx*edge
            xyz.push_back(Vector3(0,b,a))
            normals.push_back(Vector3.LEFT)
            uv.push_back(Vector2(a,b))
            if i<nx and j<ny:
                var k:=j*row+i
                indices.append_array(PackedInt32Array([k,k+row,k+1,k+1,k+row,k+row+1]))
    var arrays:=[]
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX]=xyz
    arrays[Mesh.ARRAY_NORMAL]=normals
    arrays[Mesh.ARRAY_TEX_UV]=uv
    arrays[Mesh.ARRAY_INDEX]=indices
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return mesh

# Boundary of the surviving sail in its original bolt coordinates. A tear
# enters from the leech, opens along the weave, then joins another missing
# panel. No alpha discard, extra shader, fake overlay or new draw call.
func _torn_leech(v:float,stage:int,layout:int) -> float:
    var k:=float(layout)
    var centre:=.49+.10*sin(2.7*k+.4)
    var h:=.17+.015*cos(k)
    var tooth:=.026*sin(v*67.+3.*k)+.015*sin(v*139.-k)
    var gash:=1.-smoothstep(.014,h,absf(v-centre)+tooth*.44)
    var missing:=.26*gash
    if stage>=2:
        var upper:=1.-smoothstep(.085,.225,absf(v-(.78-.04*cos(k)))+tooth)
        var lower:=1.-smoothstep(.043,.17,absf(v-(.235+.04*sin(k)))+tooth*.75)
        missing=maxf(.59*gash,maxf(.51*upper,.40*lower))
    if stage>=3:
        # The leech and clew have carried away. A strip below the gaff and
        # ragged pennants still hang off the luff; the rig has no taut belly.
        var head_strip:=smoothstep(.92,.996,v)
        var tongue:=1.-smoothstep(.005,.055,absf(v-(.69+.046*sin(k)))+tooth*.34)
        var remnant:=.13+.11*sin(7.*v+k)*sin(7.*v+k)+tooth+.16*tongue
        missing=maxf(missing,1.-lerpf(remnant,.88,head_strip))
    return clampf(1.-missing,.062,1.)

func _ripped_mesh(stage:int,layout:int) -> ArrayMesh:
    if stage==0: return cloth_grid
    var key:=stage*8+layout
    if not _damaged_canvas.has(key):
        _damaged_canvas[key]=_grid(34,44,stage,layout)
    return _damaged_canvas[key]

# Approach this grip from *forward* of the aft coachroof. Coordinates are
# ship-local, so nothing is reparented during heel or floating-origin shifts.
func bilge_interaction_point() -> Vector3:
    return Vector3(-1.43,1.65011,2.03)

func bilge_prompt_point() -> Vector3:
    return BILGE_FOOT+Vector3(-.75,1.42,0.)

func bilge_keepout_rect() -> Rect2:
    # Physical sweep plus shoulder clearance; aft half overlaps the existing
    # fixed coachroof keepout. Never replace the real deck's walkable mask.
    return Rect2(-1.76,2.20,1.71,.50)

# Access is from starboard, clear of the port hinges. Local coords travel with
# the real hull; the fixed prompt remains reachable with the cover raised.
func hold_inspect_point() -> Vector3:
    return Vector3(.92,1.642,.77)

func hold_inspect_prompt_point() -> Vector3:
    return Vector3(.558,1.769,.77)

func hold_inspect_obstacle() -> Rect2:
    return Rect2(-.80,.19,1.60,1.31)

func _build_hold_hatch() -> void:
    var gear:=HOLD_HATCH.instantiate() as Node3D
    gear.name="InspectionHatch"
    add_child(gear)
    var wood:=ShaderMaterial.new()
    wood.shader=preload("res://shaders/hold_inspection_timber.gdshader")
    wood.set_shader_parameter("grain",SURFACES[1][0])
    wood.set_shader_parameter("wear",SURFACES[1][2])
    for part in gear.find_children("*","MeshInstance3D",true,false):
        for j in part.mesh.get_surface_count():
            if part.get_active_material(j).resource_name=="Oiled timber and pitch":
                part.set_surface_override_material(j,wood)
    hold_lid=gear.get_node("HatchLid")
    hold_lining=gear.get_node("HoldLining")
    hold_lining.visible=false

func is_hold_hatch_open() -> bool:
    # Prompt and interaction use intent immediately, not a delayed pose.
    return bool(_hold_source.hatch_target) if _hold_physical else _hold_command

func set_hold_hatch_open(open:bool) -> void:
    if _hold_physical:
        _hold_source.set_hatch_target(open)
    else:
        _hold_command=open

func hold_hatch_taking_water() -> bool:
    # The observer cannot produce ingress. Paint only admitted water in the
    # latest real physics step, not an open lid, rain or accumulated bilge.
    return _hold_physical and float(_hold_source.last_hatch_flow_m3s)>0.

func _secure_hold_hatch() -> void:
    if _hold_physical:_hold_source.secure_hatch()
    _hold_command=false
    _hide_seated_hatch()

func _hide_seated_hatch() -> void:
    _hold_next_refresh=-1.
    _hold_last_refresh=-1.
    _hold_travel=0.
    if hold_lid!=null:hold_lid.rotation.z=0.
    if hold_lining!=null:hold_lining.visible=false
    if is_instance_valid(_hold_water):_hold_water.call("conceal")
    if is_instance_valid(_hold_ocean) and _hold_mask_on:
        _hold_ocean.set_shader_parameter("hold_inspect_ocean_mask",false)
    _hold_mask_on=false

func _exit_tree() -> void:
    # A scene may retain its water material after the inspected ship leaves.
    # On teardown child nodes may already have left the tree; no host lookup,
    # camera interaction or damage reset is necessary. Re-entry starts seated.
    _secure_hold_hatch()
    _hold_source=null
    _hold_physical=false
    _hold_clock=-1.
    _hold_mask_checked=false
    _hold_ocean=null

func _step_hold_hatch(t:float) -> void:
    var was_ajar:=_hold_travel>0.
    if _hold_physical:
        _hold_command=bool(_hold_source.hatch_target)
        _hold_travel=float(_hold_source.hatch_travel)
    else:
        var dt:=clampf(t-_hold_clock,0.,.12) if _hold_clock>=0. else 0.
        _hold_clock=t
        _hold_travel=move_toward(_hold_travel,1. if _hold_command else 0.,dt/.77)
    if _hold_travel<=0.:
        if was_ajar:_hide_seated_hatch()
        return
    # Rotation is about the real fore-and-aft axis through both fixed pins.
    hold_lid.rotation.z=smoothstep(0.,1.,_hold_travel)*PI*.5
    hold_lining.visible=true
    var host:=get_parent()
    if not _hold_mask_checked and host!=null and "water" in host:
        var material=host.water.mat
        if is_instance_valid(material):
            _hold_mask_checked=true
            # The model component can also be inspected without the optional
            # exterior mask shader. Never write an absent uniform.
            for u in material.shader.get_shader_uniform_list():
                if u.name=="hold_inspect_ocean_mask":
                    _hold_ocean=material;break
    if _hold_ocean!=null:
        _hold_ocean.set_shader_parameter("hold_inspect_world_to_ship",global_transform.affine_inverse())
        if not _hold_mask_on:
            _hold_ocean.set_shader_parameter("hold_inspect_ocean_mask",true)
            _hold_mask_on=true
    if _hold_volume<=0.:
        if _hold_water!=null:_hold_water.call("conceal")
        _hold_next_refresh=-1.
        return
    if _hold_water==null:
        _hold_water=HOLD_WATER.new()
        _hold_water.name="InspectedHoldWater"
        add_child(_hold_water)
    # Rendering a moving free surface is deliberately capped at 15 Hz;
    # ship mass, intake and heel are still advanced by the unaltered solver.
    if _hold_water!=null and (t>=_hold_next_refresh or t<_hold_last_refresh):
        _hold_last_refresh=t
        _hold_next_refresh=t+1./15.
        # Recover the exact roll in the game's yaw*pitch*roll convention;
        # never replace the force solver's roll with a camera/horizon angle.
        var heel:=atan2(transform.basis.x.y,transform.basis.y.y)
        _hold_water.call("refresh",_hold_volume,heel)

func _build_bilge_pump() -> void:
    pump_gear=BILGE_GEAR.instantiate() as Node3D
    pump_gear.name="BilgePump"
    pump_gear.position=BILGE_FOOT
    add_child(pump_gear)
    pump_brake=pump_gear.get_node("PumpBrake")
    pump_link=pump_gear.get_node("PumpLink")
    pump_spear=pump_gear.get_node("PumpSpear")
    pump_brake.position=BILGE_PIVOT
    for mesh in [pump_link,pump_spear]:
        # Sub-3 cm metalwork vanishes before it aliases in exterior shots.
        mesh.visibility_range_end=28.
        mesh.visibility_range_end_margin=3.
    _bilge_pose(0.)

func _bilge_pose(phase:float) -> void:
    if not is_finite(phase): return
    var p:=fposmod(phase,1.)
    if is_equal_approx(_bilge_last_phase,p): return
    _bilge_last_phase=p
    # Exactly 240 mm stroke between dead centres. The upper pin follows an
    # arc; its 180 mm connecting fork must tilt, not scale or clip the spear.
    var angle:=asin((.12/BILGE_ARM)*cos(TAU*p))
    pump_brake.rotation.z=angle
    var pin:=BILGE_PIVOT+Vector3(BILGE_ARM*cos(angle),BILGE_ARM*sin(angle),0.)
    var low:=Vector3(0.,pin.y-sqrt(BILGE_LINK*BILGE_LINK-pin.x*pin.x),0.)
    pump_spear.position=low
    pump_link.position=low
    pump_link.rotation.z=atan2(-pin.x,pin.y-low.y)

func _open_bow(fraction:float) -> void:
    if fraction==_bow_open: return
    _bow_open=fraction
    if fraction<=0.:
        if _split_shell!=null:
            _split_shell.visible=false
            _baked_ship.set_surface_override_material(_bottom_surface,finishes[6])
        return
    if _split_shell==null:
        _bottom_surface=SHIP.surface_find_by_name("6")
        _split_shell=_baked(self,load(BOW_SHELL_PATH) as ArrayMesh,"Sprung port bow shell")
        # Keep all other packed surfaces of the 21.5m schooner on their original
        # shared buffers. Collapse ONLY the replaced lower shell before raster:
        # no depth, shadow, alpha overdraw, or opaque skin behind the open split.
        var dormant:=Shader.new()
        dormant.code="shader_type spatial; void vertex(){POSITION=vec4(2.0,2.0,2.0,1.0);}"
        _closed_bottom=ShaderMaterial.new()
        _closed_bottom.shader=dormant
    if not _split_shell.visible or _baked_ship.get_surface_override_material(_bottom_surface)!=_closed_bottom:
        _baked_ship.set_surface_override_material(_bottom_surface,_closed_bottom)
        _split_shell.visible=true
    _split_shell.set_blend_shape_value(0,fraction)

# The collision apron is never loaded or drawn on an undamaged, unused ship.
const MAT_PATH := "res://art/damagecontrol_mat.glb"
const MAT_KEYS := [0.,.11,.22,.33,.44,.55,.65,.73,.82,.91,1.]
var _apron:MeshInstance3D
var _apron_pose := 0.

func mat_interaction_point() -> Vector3:
    return Vector3(-.68,2.414493,-8.20)

func mat_prompt_point() -> Vector3:
    return Vector3(-1.2425,2.87,-8.20)

func _haul_apron(fraction:float) -> void:
    if not is_finite(fraction): return
    var p:=clampf(fraction,0.,1.)
    if p==_apron_pose:return
    _apron_pose=p
    if p<=0.:
        if _apron!=null:_apron.visible=false
        return
    if _apron==null:
        var rig:Node3D=(load(MAT_PATH) as PackedScene).instantiate()
        rig.name="Port bow collision mat"
        add_child(rig)
        _apron=rig if rig is MeshInstance3D else rig.find_children("*","MeshInstance3D",true,false)[0]
        # Imported bounds default to the rolled-up form. Include entire pull
        # under the keel so the deployed sheet never disappears mid-voyage.
        for i in _apron.mesh.get_surface_count():
            var src:=_apron.mesh.surface_get_material(i) as StandardMaterial3D
            if src==null or src.resource_name=="Tarred hemp":continue
            var flax:=src.duplicate() as StandardMaterial3D
            flax.albedo_texture=LINEN
            flax.normal_enabled=true;flax.normal_texture=LINEN_NORMAL;flax.normal_scale=.4
            _apron.set_surface_override_material(i,flax)
        _apron.custom_aabb=AABB(Vector3(-2.1,-2.9,-10.1),Vector3(4.2,6.1,3.1))
    _apron.visible=true
    var hi:=1
    while hi<MAT_KEYS.size()-1 and p>float(MAT_KEYS[hi]):hi+=1
    var t:=inverse_lerp(float(MAT_KEYS[hi-1]),float(MAT_KEYS[hi]),p)
    for i in MAT_KEYS.size()-1:
        var weight:=t if i==hi-1 else (1.-t if i==hi-2 else 0.)
        if _apron.get_blend_shape_value(i)!=weight:_apron.set_blend_shape_value(i,weight)

# A failed jib that was still rolled keeps its actual area at failure. A
# released clew has no cap. This history is not derivable from today's trim.
func jib_stow_checkpoint()->Array:
    var caps:=[]
    for jib in jibs:caps.append(jib.stowed_set if jib.stowed else -1.)
    return caps

static func valid_jib_checkpoint(caps)->bool:
    if not caps is Array or caps.size()!=HEADSAIL_SET.size():return false
    for cap in caps:
        if typeof(cap)!=TYPE_FLOAT or not is_finite(cap):return false
        if cap!=-1. and (cap<0. or cap>=STOWED_LIMIT):return false
    return true

func restore_jib_checkpoint(caps:Array,canvas:float)->void:
    # An accepted voyage restore starts with the inspection hatch secured.
    _secure_hold_hatch()
    _restore_caps=caps.duplicate()
    if _restore_caps.is_empty():
        # Earlier files have no tear-time history. Use the SAVED hoist, not
        # the outgoing voyage's last rendered pose, to choose a stable fallback.
        for span:Vector2 in HEADSAIL_SET:
            var area:=smoothstep(span.x,span.y,canvas)
            _restore_caps.append(area if area<STOWED_LIMIT else -1.)

func apply_damage(state) -> void:
    if state!=_hold_source:
        _hold_source=state
        _hold_physical=(state.has_method(&"set_hatch_target") and state.has_method(&"secure_hatch")
            and &"hatch_target" in state and &"hatch_travel" in state and &"last_hatch_flow_m3s" in state)
    if is_hold_hatch_open() or _hold_travel>0.:
        var flooded=state.get("flood")
        if flooded!=null:_hold_volume=float(flooded)*state.MAX_FLOOD_M3
    var hauled=state.get("mat_progress")
    if hauled!=null:
        _haul_apron(float(hauled))
        var host:=get_parent()
        var deck_eye=host.get("camera") if host!=null else null
        var in_sheet_hands:bool=is_instance_valid(deck_eye) and "sheet_station" in deck_eye and deck_eye.sheet_station.gripping
        if station_foley!=null or float(hauled)>0. or state.get("pump_active")==true or state.get("mat_working")==true or in_sheet_hands:
            # A geometry study, editor preview, or detached rig can present
            # sample damage; only the live scene's physical state makes noise.
            if host!=null and "damage_model" in host and host.damage_model==state:
                if station_foley==null: station_foley=preload("res://code/seafarer_station_foley.gd").new()
                station_foley.observe(self,state)
    # Same aggregate opening as the pressure-driven flow solver: port is a
    # representative bow seam, not a claim that the solver resolves each side.
    if state.has_method("breach_area_m2"):
        _open_bow(clampf(float(state.breach_area_m2())/.125,0.,1.))

    # Physics advances phase only while a sailor operates the brake. Pausing,
    # walking away or a dry stroke never manufactures water in the renderer.
    var phase=state.get("pump_phase")
    if phase!=null and pump_gear!=null: _bilge_pose(float(phase))
    # State belongs to seamanship simulation; never sample a second random
    # failure, mutate gameplay, or multiply the sail-force calculation here.
    _rudder_factor=clampf(float(state.steering_factor()),0.,1.)
    var stage:=clampi(int(state.stage(state.sail)),0,3)
    var restoring:=not _restore_caps.is_empty()
    if stage==_sail_stage and not restoring:return
    if restoring:
        for i in jibs.size():
            var jib:=jibs[i]
            var cap:float=_restore_caps[i]
            jib.stowed=stage==3 and cap>=0.
            jib.stowed_set=cap if jib.stowed else 0.
            jib.last_t=-1.
            jib.credit=0.
            jib.loose_root.visible=false
            jib.thimble.visible=true
            jib.reseed_clew=stage==3 and not jib.stowed
        _restore_caps.clear()
    elif stage==3:
        for jib in jibs:
            # A furled corner is at its stay, not flying over the foredeck.
            jib.stowed=jib.last_set<STOWED_LIMIT
            jib.stowed_set=jib.last_set
    else:
        for jib in jibs:
            jib.last_t=-1.
            jib.stowed=false
            jib.loose_root.visible=false
            jib.thimble.visible=true
    _sail_stage=stage
    for i in masts.size():
        masts[i].main.mesh.mesh=_ripped_mesh(stage,i)
        masts[i].top.mesh.mesh=_ripped_mesh(stage,2+i)
    for i in jibs.size():
        jibs[i].sail.mesh.mesh=_ripped_mesh(stage,2+(i%2))

func set_rig_quality(profile:int) -> void:
    if pump_gear!=null:
        for mesh in [pump_link,pump_spear]:
            mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if profile==0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
    for mast in masts:
        mast.boom_jaws.visible=profile>0
        mast.tack_lashing.visible=profile>0

func _sail(parent:Node3D,title:String,kind:int,depth:float,strips:float,phase:float) -> Fabric:
    var panel:=Fabric.new()
    panel.mesh=_add_mesh(parent,cloth_grid,title)
    panel.mesh.custom_aabb=AABB(Vector3(-5,1,-18),Vector3(10,22,31))
    var mat:=ShaderMaterial.new()
    mat.shader=CANVAS
    mat.set_shader_parameter("flax",LINEN)
    mat.set_shader_parameter("weave",LINEN_NORMAL)
    mat.set_shader_parameter("fuzz",LINEN_FUZZ)
    mat.set_shader_parameter("belly",depth)
    mat.set_shader_parameter("panels",strips)
    mat.set_shader_parameter("seed",phase)
    mat.set_shader_parameter("sail_type",kind)
    panel.material=mat
    panel.mesh.material_override=mat
    return panel

func _pole(segments:int) -> CylinderMesh:
    var m:=CylinderMesh.new()
    m.radial_segments=segments
    m.rings=0
    m.height=1.
    m.top_radius=1.
    m.bottom_radius=1.
    return m

func _line(parent:Node3D,kind:int=0,is_sheet:bool=false) -> MeshInstance3D:
    var shape:=gaff_shape if kind==2 else (sheet_shape if is_sheet else halyard_shape)
    var m:=_add_mesh(parent,shape,"Gaff" if kind==2 else "Line")
    m.material_override=running[kind]
    if kind == 4:
        m.set_instance_shader_parameter("sag_ratio", .004)
    if kind != 2:
        # Deformation is in metres, but the mesh is unit-radius and _span
        # scales it to 15–26 mm. Cover the 0.48-m shader deflection cap.
        m.custom_aabb = AABB(Vector3(-34., -.55, -34.), Vector3(68., 1.1, 68.))
    return m

func _sheave(parent:Node3D) -> MeshInstance3D:
    var block:=_add_mesh(parent,sheave_shape,"Tackle")
    block.scale=Vector3(.22,.354,.175)
    block.material_override=running[3]
    return block

func _span(rod:MeshInstance3D,start:Vector3,end:Vector3,radius:float) -> void:
    var axis:=end-start
    var length_sq := axis.length_squared()
    rod.visible = length_sq > .00000001
    if not rod.visible:
        return
    var n := axis / sqrt(length_sq)
    # Transport the last radial reference instead of switching between world
    # axes at a magic angle (which snaps the visible lay through a quarter-turn).
    var reference := rod.transform.basis.x.normalized()
    var tangent := reference - n * n.dot(reference)
    if tangent.length_squared() < .0001:
        tangent = n.cross(Vector3.RIGHT if absf(n.x) < .8 else Vector3.FORWARD)
    tangent = tangent.normalized()
    rod.transform=Transform3D(Basis(tangent*radius,axis,tangent.cross(n)*radius),(start+end)*.5)

func _prepare_lacing(rig:Mast) -> void:
    # One instanced draw per mast for both spar lashings and sliding hoops.
    var loops:=MultiMeshInstance3D.new()
    loops.name="Mast hoops and robands"
    loops.layers=1
    rig.lacing=MultiMesh.new()
    rig.lacing.transform_format=MultiMesh.TRANSFORM_3D
    rig.lacing.mesh=loop_shape
    rig.lacing.instance_count=rig.bays*2+12
    loops.multimesh=rig.lacing
    rig.mount.add_child(loops)

func _lace(rig:Mast,lower:Vector3,a:Vector3,b:Vector3,lift:float) -> void:
    # All coordinates below are mast-local. A change of tack rotates the
    # parent as a unit, so only a change of set needs new instance data.
    if absf(rig.last_height-a.y)<.0005 and absf(rig.last_lift-lift)<.0002:
        return
    rig.last_height=a.y
    rig.last_lift=lift
    var foot_axis:=(lower-rig.foot).normalized()
    var upper_axis:=(b-a).normalized()
    var above:=foot_axis.cross(Vector3.RIGHT)
    var index:=0
    for j in range(1,rig.bays+1):
        var u:=float(j)/rig.bays
        var base:=rig.foot.lerp(lower,u)-above*.067
        var radius:=lerpf(.154,.119,u)
        var frame:=Basis(Vector3.RIGHT*radius,foot_axis*.14,-above*.168)
        rig.lacing.set_instance_transform(index,Transform3D(frame,base))
        var ring:=Basis(Vector3.RIGHT,upper_axis,Vector3.RIGHT.cross(upper_axis))
        var turn:=ring.scaled(Vector3.ONE*lerpf(.148,.115,u))
        rig.lacing.set_instance_transform(index+1,Transform3D(turn,a.lerp(b,u)))
        index+=2
    for j in 12:
        var hoop:=rig.foot.lerp(a,(j+.5)/12.)
        var radius:=hoop.z+.028
        var frame:=Basis.from_scale(Vector3(radius,.182,radius))
        rig.lacing.set_instance_transform(index+j,Transform3D(frame,Vector3(0,hoop.y,0)))

func _mast(idx:int) -> void:
    var rig:=Mast.new()
    var v:Array=RIG[idx]
    var main:=idx==0
    var y:float=v[1]
    var w:float=v[5]
    rig.mount=Node3D.new()
    rig.mount.name="Main rig" if main else "Fore rig"
    rig.mount.position.z=v[0]
    add_child(rig.mount)
    rig.boom_mesh=_baked(rig.mount,SPARS[idx],"Boom")
    rig.foot=Vector3(0,y+.023,.231)
    rig.clew=Vector3(0,y+v[4],w)
    rig.throat=Vector3(0,v[2],.179)
    rig.peak=Vector3(0,v[3],w*.729)
    rig.head=Vector3(0,v[6],.049)
    # Fore pad sits ON the coachroof (top y=2.428 m), not underneath it.
    rig.pad=Vector3(0,2.694,9.37) if main else Vector3(0,2.486,-.728)
    # The ring at 81% of the baked spar is below the sail-foot corner;
    # follow the real boom, including topping lift during a tack.
    rig.boom_eye=Vector3(0,y-.09+.81*float(v[4])-.122,.81*w+.064)
    var rail:=_rail(8.53 if main else -.7,1. if main else -1.)
    var winch_x:=rail.x-(.652 if main else -.652)
    rig.winch=Vector3(winch_x,rail.y-.266+.086*(1.-winch_x*winch_x/9.)+.19,rail.z+.181)
    rig.bays=12 if main else 9
    _prepare_lacing(rig)
    rig.main=_sail(rig.mount,"Gaff sail",0,w*.131,float(rig.bays),.856+idx*1.977)
    rig.top=_sail(rig.mount,"Topsail",1,w*.104,8. if main else 6.,1.47+idx*.791)
    rig.gaff=_line(rig.mount,2)
    rig.boom_jaws=BOOM_JAWS.instantiate() as Node3D
    rig.boom_jaws.name="Boom jaws and parrel"
    # Exact centreline of the original tapered boom in tools/hull/loft.mjs.
    rig.jaw_rest=Transform3D(Basis(Vector3.RIGHT,-atan2(float(v[4])+.019,w+.46)),Vector3(0,y-.099,0))
    rig.tack_lashing=_line(rig.mount,4)
    rig.tack_lashing.name="Tack lashing"
    rig.tack_lashing.visibility_range_end=28.
    rig.mount.add_child(rig.boom_jaws)
    for hardware in rig.boom_jaws.find_children("*","MeshInstance3D",true,false):
        hardware.visibility_range_end=28.
    rig.peak_lift=_line(rig.mount)
    rig.throat_lift=_line(rig.mount)
    rig.throat_rope=_line(rig.mount)
    rig.peak_block=_sheave(rig.mount)
    rig.peak_block.scale=Vector3(.182,.31,.151)
    for j in 2:
        rig.bridle.append(_line(rig.mount))
    for j in 4:
        rig.stays.append(_line(self,1))
        rig.lanyards.append(_line(self,4))
        rig.tackles.append(_line(self))
        rig.tackles[j].set_instance_shader_parameter("sag_ratio",.0008)
    for j in 2:
        rig.blocks.append(preload("res://art/kraken_sheet_block.gd").mount(self, j == 1))
    for j in 2:
        rig.strops.append(_line(self,4))
    # Two moving upper bights, a return on the lower wheel, then the lower
    # turning sheave which leads the working end to the actual deck winch.
    for j in 4:
        var lower:=j>=2
        var detail:=rig.blocks[1 if lower else 0].get_child(0) as Node3D
        var bend:=_line(detail,0,true)
        bend.name="Reeved sheet"
        bend.custom_aabb=AABB(Vector3(-.083,-.083,-.083),Vector3(.166,.166,.166))
        bend.position.x=[-SHEAVE_TRACK,SHEAVE_TRACK,SHEAVE_TRACK,-SHEAVE_TRACK][j]
        if lower: bend.rotation.z=PI
        # Imported lower shell is inverted; express the wheel path in its local frame.
        bend.transform=detail.transform.affine_inverse()*bend.transform
        bend.set_instance_shader_parameter("bend_radians",PI)
        rig.bends.append(bend)
    rig.sheet_tail=_line(self,0,true)
    var deck_eye:=_add_mesh(self,loop_shape,"Sheet padeye")
    deck_eye.position=rig.pad
    deck_eye.rotation.x=PI*.5
    deck_eye.scale=Vector3(.051,.104,.061)
    # Bronze padeye, bolted through the deck.
    var eye_finish:=StandardMaterial3D.new()
    eye_finish.albedo_color=Color("#846744")
    eye_finish.metallic=.71
    eye_finish.roughness=.44
    deck_eye.material_override=eye_finish
    masts.append(rig)

func _jib(idx:int) -> void:
    var jib:=Jib.new()
    var delta:float=[0.,.51,1.][idx]
    # Set the inner staysail high on its stay. Its tack must clear the
    # bow rail and its foot must leave a sightline from the foredeck.
    var anchor:=Vector3(0,4.18-1.39*delta,-16.61+5.024*delta)
    jib.head=Vector3(0,18.72-5.95*delta,-5.35)
    var offset:float=[0.,.057,.184][idx]
    jib.foot=anchor.lerp(jib.head,offset)
    var height:float=[5.19,4.784,4.88][idx]
    jib.clew=Vector3(0,height,-9.54+3.262*delta)
    jib.sail=_sail(self,"Headsail "+str(idx+1),2,1.324-.398*delta,9.-idx,idx*1.223)
    jib.rolled=_add_mesh(self,furled_shape,"Wrapped staysail")
    jib.loose_root=Node3D.new()
    jib.loose_root.name="Lost headsail clew "+str(idx+1)
    jib.loose_root.visible=false
    add_child(jib.loose_root)
    jib.thimble=_sheave(self)
    jib.thimble.scale=Vector3(.133,.181,.137)
    for side in 2:
        jib.sheets.append(_line(self,0,true))
    jibs.append(jib)

func _flag() -> void:
    var flag:=_add_mesh(self,_grid(36,14),"Ukrainian ensign")
    flag.custom_aabb=AABB(Vector3(-2.1,3.36,8.1),Vector3(4.2,2.4,4.9))
    flag_material=ShaderMaterial.new()
    flag_material.shader=ENSIGN
    flag_material.set_shader_parameter("fabric_texture",LINEN_NORMAL)
    flag.material_override=flag_material

func _stern() -> void:
    var typeface:Font=preload("res://art/NotoSansBold.ttf")
    for i in 2:
        var plate:=Label3D.new()
        plate.text="A U R O R A" if i==0 else "O D E S A"
        plate.font=typeface
        plate.font_size=142 if i==0 else 81
        plate.position=Vector3(0,1.563,10.051) if i==0 else Vector3(0,1.235,10.02)
        plate.rotation.x=.094
        plate.pixel_size=.00249 if i==0 else .001947
        plate.double_sided=false
        plate.modulate=Color("#efc879")
        plate.outline_size=3
        plate.outline_modulate=Color("#2c1a0b")
        plate.layers=1
        add_child(plate)
    for s in [-1.,1.]:
        var lamp:=OmniLight3D.new()
        lamp.name="Port lamp" if s<0. else "Starboard lamp"
        lamp.position=Vector3(s*1.56,3.875,9.843)
        lamp.light_color=Color("#ffb65a")
        lamp.omni_range=2.41
        lamp.light_energy=.514
        lamp.light_cull_mask=1
        add_child(lamp)
        lanterns.append(lamp)

# Same sheer and beam as the loft. Both the running stays and jib sheet
# fairleads must land on the curving rail, even with a swung-out boom.
func _rail(z:float,s:float) -> Vector3:
    var f:float=clampf((z+11.32)/21.5,0.,1.)
    var x:float=.052+2.879*pow(maxf(.0,sin(PI*pow(f,1.068)*.849)),.803)
    var y:float=1.821+1.248*(f-.554)*(f-.554)*3.69+.221*smoothstep(2.,8.,z)
    return Vector3(x*s,y,z)

func _runners(mast:Mast,index:int,angle:float,drive:float) -> void:
    var z:=mast.mount.position.z
    var head:=Vector3(0,21.92 if index==0 else 18.82,z)
    for j in 4:
        var side:=1. if j<2 else -1.
        var along:=3.41+1.09*(j%2)
        # Ease the two leeward runners forward before the gaff comes
        # across them. The weather pair remain aft under tension.
        var ease:=smoothstep(.116,.53,side*(angle+.282*drive))
        var foot:=_rail(z+lerpf(along,.674+.442*(j%2),ease),side)
        var collar:=foot.lerp(head,.049)
        _span(mast.stays[j],head,collar,.017)
        _span(mast.lanyards[j],foot,collar,.026)
        # Weather runners carry load. The eased leeward runner can bow, but
        # never drapes a great loop: its almost vertical lead sheds most sag.
        mast.stays[j].set_instance_shader_parameter("sag_ratio", lerpf(.003, .042, ease))

# Four load-bearing falls, with two blocks at right angles to avoid crossing.
# In the block's glTF, wheels rotate about X, at X=±.030; the bore radius
# of the groove is .053. The old four full-length rods crossed the wooden
# cheeks/eyes, and their 19%-of-span strops stretched as the boom swung out.
func _sheet_tackle(mast:Mast) -> void:
    var boom_anchor:=mast.mount.transform*(mast.boom_mesh.transform*mast.boom_eye)
    var axis:=(boom_anchor-mast.pad).normalized()
    var up_pin:=boom_anchor-axis*UPPER_STROP
    var lo_pin:=mast.pad+axis*LOWER_STROP
    var lead:=mast.winch-lo_pin
    var across:=(lead-axis*lead.dot(axis)).normalized()
    if across.length_squared()<.5:
        across=axis.cross(Vector3.RIGHT if absf(axis.x)<.8 else Vector3.FORWARD).normalized()
    var lower:=Basis(axis.cross(across),axis,across)
    var upper:=Basis(-across,axis,lower.x)
    mast.blocks[0].transform=Transform3D(upper,up_pin)
    mast.blocks[1].transform=Transform3D(lower,lo_pin)
    _span(mast.strops[0],up_pin+axis*.162,boom_anchor,.013)
    _span(mast.strops[1],mast.pad,lo_pin-axis*.162,.013)
    var ux:=upper.x*SHEAVE_TRACK
    var uz:=upper.z*SHEAVE_RADIUS
    var lx:=lower.x*SHEAVE_TRACK
    var lz:=lower.z*SHEAVE_RADIUS
    # The standing part is seized to the heel tie between the cheeks.
    _span(mast.tackles[0],lo_pin+axis*.066,up_pin-ux-uz,SHEET_RADIUS)
    _span(mast.tackles[1],up_pin-ux+uz,lo_pin+lx+lz,SHEET_RADIUS)
    _span(mast.tackles[2],lo_pin+lx-lz,up_pin+ux+uz,SHEET_RADIUS)
    _span(mast.tackles[3],up_pin+ux-uz,lo_pin-lx-lz,SHEET_RADIUS)
    var side_lead:=lead.dot(across)
    var axial_lead:=lead.dot(axis)
    var turn:=atan2(side_lead,-axial_lead)+asin(clampf(SHEAVE_RADIUS/maxf(.064,lead.length()),0.,1.))
    mast.bends[3].set_instance_shader_parameter("bend_radians",turn)
    var exit_point:=lo_pin-lx-axis*sin(turn)*SHEAVE_RADIUS-across*cos(turn)*SHEAVE_RADIUS
    _span(mast.sheet_tail,exit_point,mast.winch,SHEET_RADIUS)

# The old rig kept its thimble and two sheets hanging at an empty UV corner
# when a sail blew out. Here the reinforced corner leaves with the sheets.
# Each pair is one twelve-segment rope with a heavy point at the cringle.
# Both fairleads remain fixed in the hull's frame, even on origin rebases.
func _jib_lead(i:int,sgn:float)->Vector3:
    return _rail(-10.77+20.95*float(3+i)/24.,sgn)+Vector3.UP*.633

func _prepare_loose(j:Jib) -> void:
    if j.recovered!=null:return
    if _contact_heights.is_empty():
        _contact_heights=Marshalls.base64_to_raw(FOREDECK.BYTES).decompress(FOREDECK.NX*FOREDECK.NZ,FileAccess.COMPRESSION_DEFLATE)
    if not _fallen_tube:
        _fallen_tube=_pole(8)
        _fallen_tube.cap_top=false;_fallen_tube.cap_bottom=false
        _fallen_tube.material=running[0]
    j.corner=BLOWN_CORNER.instantiate()
    j.loose_root.add_child(j.corner)
    j.recovered=MultiMesh.new()
    j.recovered.transform_format=MultiMesh.TRANSFORM_3D
    j.recovered.mesh=_fallen_tube
    j.recovered.instance_count=SHEET_HALVES*2
    var lines:=MultiMeshInstance3D.new()
    lines.name="Two slack sheets"
    lines.multimesh=j.recovered
    lines.custom_aabb=AABB(Vector3(-14.,-11.,-24.),Vector3(28.,22.,29.))
    lines.set_instance_shader_parameter("sag_ratio",0.)
    j.loose_root.add_child(lines)
    j.cord.resize(SHEET_HALVES*2+1)
    j.old_cord.resize(j.cord.size())
    j.lengths.resize(j.cord.size()-1)
    j.previous_floor.resize(j.cord.size())

func _drop_clew(j:Jib,t:float,i:int) -> void:
    _prepare_loose(j)
    var left:=_jib_lead(i,1.);var right:=_jib_lead(i,-1.)
    # Use the last drawn, actual positions, not the intact FULL-hoist preset.
    var eye:=j.thimble.position
    for n in j.cord.size():
        var half:=0 if n<=SHEET_HALVES else 1
        var f:=float(n if half==0 else n-SHEET_HALVES)/SHEET_HALVES
        var l:Vector3=left if half==0 else eye
        var r:Vector3=eye if half==0 else right
        var pos:=l.lerp(r,f)
        var chord:=l.distance_to(r)
        var along:=(r-l).normalized()
        var gravity:=global_transform.basis.inverse()*Vector3.DOWN
        var sag:float=j.sheets[half].get_instance_shader_parameter("sag_ratio")
        pos+=(gravity-along*gravity.dot(along))*minf(.48,chord*sag)*4.*f*(1.-f)
        j.cord[n]=pos;j.old_cord[n]=pos
        if n>0:j.lengths[n-1]=maxf(.0001,pos.distance_to(j.cord[n-1]))
    j.last_t=t;j.credit=0.
    j.thimble.visible=false
    j.loose_root.visible=true
    for line in j.sheets:line.visible=false

func _foredeck_top(p:Vector3)->float:
    var ix:=roundi((p.x-FOREDECK.X)/FOREDECK.STEP)
    var iz:=roundi((p.z-FOREDECK.Z)/FOREDECK.STEP)
    if ix<0 or ix>=FOREDECK.NX or iz<0 or iz>=FOREDECK.NZ:return -100.
    var b:=int(_contact_heights[iz*FOREDECK.NX+ix])
    return FOREDECK.BASE+(b-1)*FOREDECK.QUANT if b>0 else -100.

func _loose_step(j:Jib,down:Vector3) -> void:
    # Keep the hot iterative solver on typed local buffers. No change to
    # fixed step, visitation order, or segment/contact corrections.
    var cord:=j.cord
    var old_cord:=j.old_cord
    var lengths:=j.lengths
    var previous_floor:=j.previous_floor
    var end:=cord.size()-1
    var gravity_step:=down*(9.81*SHEET_STEP*SHEET_STEP)
    for n in range(1,end):
        var p:=cord[n];var prev:=old_cord[n];old_cord[n]=p
        # Damped in air, more traction at wood contact. Time is simulation
        # time (never render delta), so scene pause cannot uncoil a sheet.
        # The old position is immutable during all ten constraint sweeps.
        var deck:=_foredeck_top(p)
        previous_floor[n]=deck+SHEET_RADIUS_JIB
        var on_deck:=absf(p.y-deck-SHEET_RADIUS_JIB)<.037
        var drag:=.74 if on_deck else .994
        cord[n]=p+(p-prev)*drag+gravity_step
    # Alternating over-relaxation keeps segment elongation bounded without
    # building rope joints, rigid bodies, or sub-stepping the whole scene.
    for rep in 10:
        var forward:=rep%2==0
        for step in end:
            var a:=step if forward else end-1-step
            var b:=a+1
            var left:=cord[a];var right:=cord[b]
            var d:=right-left
            var length:=maxf(.00001,d.length())
            var wa:=0. if a==0 else (.33 if a==SHEET_HALVES else 1.)
            var wb:=0. if b==end else (.33 if b==SHEET_HALVES else 1.)
            var c:=d*(1.34*(length-lengths[a])/(length*(wa+wb)))
            if a>0:cord[a]=left+c*wa
            if b<end:cord[b]=right-c*wb
        for n in range(1,end):
            var p:=cord[n]
            var floor_y:=_foredeck_top(p)+SHEET_RADIUS_JIB
            if p.y>=floor_y:continue
            # Catches deck, forehatch, cap rail and windlass from their real
            # triangle-top field. Don't jump onto a higher rail from below.
            var old:=old_cord[n]
            var old_top:=previous_floor[n]
            if old.y<floor_y-.09 and old_top<floor_y-.10:
                p.x=old.x;p.z=old.z;p.y=maxf(p.y,old_top)
            else:
                p.y=floor_y
            cord[n]=p

func _draw_loose(j:Jib,t:float,i:int) -> void:
    if j.last_t<0.:_drop_clew(j,t,i)
    # Retain a proper fixed-step remainder at both 30 and 60 presented FPS.
    # A discontinuous clock seek does NOT cause a many-second mass catch-up.
    var elapsed:=t-j.last_t
    if elapsed<0.:elapsed=0.;j.credit=0.
    j.last_t=t
    j.credit+=minf(elapsed,.20)
    var down:Vector3=(global_transform.basis.inverse()*Vector3.DOWN).normalized()
    var steps:=mini(12,floori((j.credit+.0000001)/SHEET_STEP))
    for _n in steps:_loose_step(j,down)
    j.credit=maxf(0.,j.credit-steps*SHEET_STEP)
    var p:=j.cord[SHEET_HALVES]
    j.corner.position=p
    # The cringle is oriented by the two legs. The torn patch settles flat
    # against wood; when hanging outside the rail, hang it from the eye.
    var axis:Vector3=j.cord[SHEET_HALVES+1]-j.cord[SHEET_HALVES-1]
    var yaw:=atan2(-axis.z,axis.x)
    var floor_y:=_foredeck_top(p)
    var drop:=smoothstep(.09,.53,p.y-floor_y)
    j.corner.rotation=Vector3(lerpf(0.,1.20,drop),yaw,0.)
    for n in j.lengths.size():
        var a:=j.cord[n];var b:=j.cord[n+1];var d:=b-a
        var y:=d.normalized()
        var across:=(Vector3.FORWARD if absf(y.z)<.85 else Vector3.RIGHT).cross(y).normalized()
        if y.length_squared()<.5:y=Vector3.UP;across=Vector3.RIGHT
        # Tiny overlap avoids cracks at segment joints; the centreline tests
        # use the actual physical endpoints rather than the flared endcaps.
        var tr:=Transform3D(Basis(across*SHEET_RADIUS_JIB,y*(d.length()+.006),across.cross(y)*SHEET_RADIUS_JIB),(a+b)*.5)
        j.recovered.set_instance_transform(n,tr)

func update_ship(t:float,trim:float,lateral:float,boom:float,flag:float,rudder:float,storm:float) -> void:
    _step_hold_hatch(t)
    rudder_blade.rotation.y=clampf(rudder,-1.,1.)*MAX_RUDDER_ANGLE*_rudder_factor
    var full:=.041+.959*smoothstep(.0,.724,trim)
    var tops:=smoothstep(.724,1.,trim)
    var wind:=clampf(lateral,-1.,1.)
    # Navigation now supplies signed pressure and the actual inertial boom
    # angle. Do not depower a dead run just because the ensign points forward.
    var canvas_wind:float=wind*DAMAGE_PRESSURE[_sail_stage]
    var eased:=boom
    for i in masts.size():
        var mast:=masts[i]
        var angle:=eased*(1. if i==0 else .773)
        mast.mount.rotation.y=angle
        _runners(mast,i,angle,wind*full)
        # The topping lift holds the main boom clear of the ensign and
        # flagstaff during a tack and while the sails are struck.
        var lift:float=0. if i==1 else -.086*(1.-smoothstep(.04,.207,absf(angle)))
        var rotation:=Basis(Vector3.RIGHT,lift)
        mast.boom_mesh.transform=Transform3D(rotation,mast.foot-rotation*mast.foot)
        var lower_corner:=mast.boom_mesh.transform*mast.clew
        var gaff_a:=mast.foot.lerp(mast.throat,full)
        # A rigid gaff falls parallel to the boom as the halyards pay out.
        var foot_axis:=lower_corner-mast.foot
        var spar_axis:=mast.peak-mast.throat
        var rake:=lerpf(atan2(foot_axis.y,foot_axis.z),atan2(spar_axis.y,spar_axis.z),smoothstep(.041,1.,full))
        var gaff_b:=gaff_a+Vector3(0,sin(rake),cos(rake))*spar_axis.length()
        var end:=gaff_a.lerp(mast.head,tops)
        mast.main.shape(mast.foot,lower_corner,gaff_a,gaff_b,full,canvas_wind,t,storm)
        mast.top.shape(gaff_a,gaff_b,end,end,tops,canvas_wind,t,storm)
        var tip:=gaff_b+(gaff_b-gaff_a).normalized()*.188
        _span(mast.gaff,gaff_a,tip,.122)
        # Independent of hoist. Both the timber jaws and tack lashing stay
        # seated on the baked boom as its topping lift comes up in a tack.
        if mast.boom_jaws.visible:
            mast.boom_jaws.transform=mast.boom_mesh.transform*mast.jaw_rest
            var bail:=mast.boom_jaws.transform*TACK_BAIL
            _span(mast.tack_lashing,bail,mast.foot,.011)
        _span(mast.peak_lift,mast.head,tip,.019)
        _lace(mast,lower_corner,gaff_a,gaff_b,lift)
        # The peak halyard pulls on two straps around the gaff. Its block
        # stays on the windward face as the topsail fills to leeward.
        var block:=gaff_a.lerp(gaff_b,.627).lerp(mast.head,.106)
        block.x=-wind*.177
        mast.peak_block.position=block
        mast.peak_block.quaternion=Quaternion(Vector3.UP,(mast.head-block).normalized())
        _span(mast.throat_lift,mast.head,block,.019)
        for j in 2:
            var connection:=gaff_a.lerp(gaff_b,.443+.357*j)
            _span(mast.bridle[j],block,connection,.017)
        _span(mast.throat_rope,mast.head+Vector3(0,0,.091),gaff_a,.021)
        _sheet_tackle(mast)
    for i in jibs.size():
        var jib:=jibs[i]
        var span:Vector2=HEADSAIL_SET[i]
        var unfurl:=smoothstep(span.x,span.y,trim)
        if _sail_stage==3 and jib.stowed:unfurl=minf(unfurl,jib.stowed_set)
        jib.last_set=unfurl
        var swing:=eased*(.405-.041*i)+wind*(.126-.021*i)
        var clew:=jib.foot+(jib.clew-jib.foot).rotated(Vector3.UP,swing)*unfurl
        clew.y+=unfurl*(.039+.061*storm)*sin(2.06*t+i*.754)
        jib.sail.shape(jib.foot,clew,jib.head,jib.head,unfurl,canvas_wind,t,storm)
        # The remaining canvas winds onto the stay. Its rolled radius
        # follows the square root of the area still gathered there.
        var rolled_canvas:float=ROLLED_REMAINDER[_sail_stage]
        _span(jib.rolled,jib.foot,jib.head,.021+.084*sqrt(1.-unfurl)*rolled_canvas)
        var released:=_sail_stage==3 and not jib.stowed
        if released and not jib.reseed_clew:
            _draw_loose(jib,t,i)
            continue
        jib.thimble.position=clew
        for j in 2:
            var sign_x:float=1. if j==0 else -1.
            var line:=jib.sheets[j]
            # Lead to the cap rail at a stanchion ahead of the foremast.
            var lead:=_jib_lead(i,sign_x)
            _span(line,clew,lead,.016)
            # Preserve bounded, load-dependent curvature with exact eyes.
            var eased_sheet := smoothstep(-.65, .74, -sign_x * wind)
            var ratio := lerpf(.010, .064, eased_sheet)
            var chord := maxf(.01, lead.distance_to(clew))
            var clearance := .23 * (absf(clew.y - lead.y) + .08)
            var dip_limit := lerpf(.028, .186, eased_sheet)
            line.set_instance_shader_parameter("sag_ratio", minf(ratio, minf(clearance, dip_limit) / chord))
        if released:
            # Only on the first restored draw: seed the cosmetic rope from
            # this voyage's actual eye and leads, never from the outgoing rig.
            jib.reseed_clew=false
            _draw_loose(jib,t,i)
    flag_material.set_shader_parameter("sim_time",t)
    flag_material.set_shader_parameter("orientation",flag)
    flag_material.set_shader_parameter("strength",.547+storm*.41)
    if absf(_last_storm-storm)>.001:
        _last_storm=storm
        lacing_finish.set_shader_parameter("wet_weather",storm)
        for material in finishes+running:
            material.set_shader_parameter("wet_weather",storm)
    for i in lanterns.size():
        lanterns[i].light_energy=(.412+.632*storm)*(1.+.046*sin(6.8*t+i*5.)+.042*sin(8.5*t+i*.4))
