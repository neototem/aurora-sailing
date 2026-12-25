extends Node3D
## The lamp assembly uses the schooner's own metre coordinates. The two
## screened sidelights run steadily. The oil lamps vary independently.
const ASSEMBLY = preload("res://art/lamps.glb")
const LENS = preload("res://shaders/lamps.gdshader")
# Name, centre, tint, range, source energy, lens radiance, oil phase.
const SOURCES := [
    ["LensPort",      Vector3(-3.015,2.814,.578), Color("#ff5839"), 2.45,.42,3.73,-1.],
    ["LensStarboard", Vector3( 3.015,2.814,.578), Color("#50cd97"), 2.45,.40,4.36,-1.],
    ["LensMain",      Vector3( .360,3.126,1.934), Color("#ffc179"), 4.50,.83,4.21,.47],
    ["LensFore",      Vector3(-.349,2.648,-5.57), Color("#ffb970"), 3.85,.74,3.96,2.813],
    ["LensCompass",   Vector3( .708,3.920,7.760), Color("#ffd295"), 1.90,.23,1.34,4.201]
]
var lights: Array[OmniLight3D] = []
var lenses: Array[ShaderMaterial] = []
var previous_night := -1.
var previous_storm := -1.

func _ready() -> void:
    var assembly := ASSEMBLY.instantiate()
    add_child(assembly)
    var materials := {}
    for spec in SOURCES:
        var light := OmniLight3D.new()
        light.name = spec[0].trim_prefix("Lens")+" lamp"
        light.position = spec[1]
        light.light_color = spec[2]
        light.omni_range = spec[3]
        light.omni_attenuation = .89
        light.light_specular = .45
        light.shadow_enabled = false
        light.light_cull_mask = 1
        light.light_energy = 0.
        light.visible = false
        add_child(light)
        lights.append(light)
        var lens := ShaderMaterial.new()
        lens.shader = LENS
        lens.set_shader_parameter("flame",spec[2])
        lens.set_shader_parameter("hood",spec[0]=="LensCompass")
        materials[spec[0]] = lens
        lenses.append(lens)
    for holder in assembly.find_children("*","MeshInstance3D",true,false):
        var fixture := holder as MeshInstance3D
        fixture.layers = 1
        for surface in fixture.mesh.get_surface_count():
            var base := fixture.get_active_material(surface) as StandardMaterial3D
            if base and materials.has(base.resource_name):
                var mat:ShaderMaterial = materials[base.resource_name]
                mat.set_shader_parameter("glass",base.albedo_color)
                fixture.set_surface_override_material(surface,mat)
    update_lamps(0.,0.,0.)

func update_lamps(t:float,night:float,storm:float) -> void:
    var lit := clampf(night,0.,1.)
    var change := not is_equal_approx(lit,previous_night)
    var weather := absf(storm-previous_storm)>.01
    if not change and not weather and lit<=.0:
        return
    for i in lights.size():
        var spec:Array = SOURCES[i]
        var phase:float = spec[6]
        if weather:
            lenses[i].set_shader_parameter("humidity",storm)
        if not change and (phase<0. or lit==.0):
            continue
        var output := lit
        if phase>=.0:
            var wick := .61*sin(t*5.73+phase)+.24*sin(t*8.71+phase*1.7)+.15*sin(t*13.96-phase)
            output *= 1.+wick*(.039+.024*storm)
        lights[i].visible = output>.0001
        lights[i].light_energy = output*spec[4]
        lenses[i].set_shader_parameter("fuel",output*spec[5])
    previous_night = lit
    if weather:
        previous_storm = storm
