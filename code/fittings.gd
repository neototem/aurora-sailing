extends Node3D
const SCENE=preload("res://art/fittings.glb")
const FOREDECK=preload("res://art/foredeck.glb")
const BINNACLE=preload("res://art/ultimate_binnacle.glb")
const DETAIL=preload("res://shaders/fittings.gdshader")
const GRAIN=preload("res://art/teak_veneer_Diffuse.jpg")
const NORMAL=preload("res://art/teak_veneer_nor_gl.jpg")
const WEAR=preload("res://art/teak_veneer_Rough.jpg")
var helm:MeshInstance3D
var dial:MeshInstance3D
var inclination:Basis
var rose:=0.
var ready_dial:=false
var surfaces:Dictionary={}
var damp:=-2.

func _ready() -> void:
	var assembly:=SCENE.instantiate()
	add_child(assembly)
	helm=assembly.get_node("TurnedHelm")
	dial=assembly.get_node("CompassRose")
	inclination=dial.basis
	var foredeck:=FOREDECK.instantiate()
	add_child(foredeck)
	for item in assembly.get_children()+foredeck.get_children():
		if not item is MeshInstance3D:continue
		for i in item.mesh.get_surface_count():
			var source:StandardMaterial3D=item.get_active_material(i)
			var label:=source.resource_name
			if not surfaces.has(label):
				var m:=ShaderMaterial.new()
				m.shader=DETAIL
				var type:=0
				if label in ["Rosewood","Oak","Ebony"]: type=1
				elif source.metallic>.5: type=2
				elif label in ["Manila","Weathered tar","Sailcloth","Sailcloth blue"]: type=3
				elif label in ["Crimson enamel","Compass ivory"]: type=4
				m.set_shader_parameter("kind",type)
				m.set_shader_parameter("paint",source.albedo_color)
				m.set_shader_parameter("metal",source.metallic)
				m.set_shader_parameter("finish",source.roughness)
				m.set_shader_parameter("veneer",GRAIN)
				m.set_shader_parameter("pores",NORMAL)
				m.set_shader_parameter("wear",WEAR)
				surfaces[label]=m
			item.set_surface_override_material(i,surfaces[label])

	# The steel hood, lamp and crystal follow the fixed inclined gimbal;
	# unlike the compass card they must NEVER counterrotate with heading.
	var weather_case:=BINNACLE.instantiate() as Node3D
	weather_case.name="BinnacleWeatherGear"
	assembly.add_child(weather_case)
	weather_case.transform=dial.transform
	for child in weather_case.find_children("*","MeshInstance3D",true,false):
		if child.name in [&"WatchCrystal",&"LampGlass"]:
			child.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func update_hardware(dt:float, heading:float, rudder:float, storm:float) -> void:
	# Counterrotate the marked card in its inclined magnetic binnacle.
	rose=lerp_angle(rose,heading,1.-exp(-5.1*dt)) if ready_dial else heading
	ready_dial=true
	dial.basis=inclination*Basis(Vector3.UP,rose)
	helm.rotation.z=-rudder*2.477
	if absf(damp-storm)>.007:
		damp=storm
		for mat in surfaces.values(): mat.set_shader_parameter("damp",storm)
