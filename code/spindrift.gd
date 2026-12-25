extends Node3D
## World-anchored spindrift. Reconstruct each breaking crest at the instant
## of ejection from the same circulating FFT textures used by the ocean.
const PROGRAM := preload("res://shaders/spindrift.gdshader")
const FULL_COUNT := 24576
const MEDIUM_COUNT := 12288
var _sea: ShaderMaterial
var _material := ShaderMaterial.new()
var _field := MultiMeshInstance3D.new()

func setup(ocean_material: ShaderMaterial) -> void:
	_sea = ocean_material
	_material.shader = PROGRAM
	for key in [&"swells", &"chop", &"ripples", &"normals_a", &"normals_b", &"detail"]:
		_material.set_shader_parameter(key, _sea.get_shader_parameter(key))
	if _field.is_inside_tree(): return
	# Each instance uses a GPU hash of INSTANCE_ID. No random buffers or
	# per-frame instance updates are needed when the camera travels.
	var quad := QuadMesh.new()
	quad.material = _material
	var field := MultiMesh.new()
	field.transform_format = MultiMesh.TRANSFORM_3D
	field.mesh = quad
	field.instance_count = FULL_COUNT
	# Ensure the draw buffer is resident even on backends that defer
	# allocation until at least one instance transform has been supplied.
	var transforms := PackedFloat32Array()
	transforms.resize(FULL_COUNT * 12)
	for i in FULL_COUNT:
		transforms[i * 12] = 1.
		transforms[i * 12 + 5] = 1.
		transforms[i * 12 + 10] = 1.
	field.buffer = transforms
	field.custom_aabb = AABB(Vector3(-149, -13, -149), Vector3(298, 26, 298))
	_field.name = "Windblown crests"
	_field.multimesh = field
	_field.layers = 2
	_field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_field.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_field.visible = false
	add_child(_field)

func update_spindrift(_dt: float, t: float, sea: float, storm: float, wind: Vector3, camera: Camera3D, quality: int) -> void:
	var strength := smoothstep(0.66, 2.32, sea) * smoothstep(4.0, 16.0, wind.length())
	_field.visible = quality > 0 and strength > 0.002
	if not _field.visible: return
	var medium := quality == 1
	_field.multimesh.visible_instance_count = MEDIUM_COUNT if medium else FULL_COUNT
	var eye := camera.global_position
	_field.global_position = Vector3(eye.x, 0, eye.z)
	for key in [&"night", &"long_waves", &"phase", &"intensity", &"origin", &"heading", &"sun_color", &"to_sun"]:
		_material.set_shader_parameter(key, _sea.get_shader_parameter(key))
	for key in [&"shift_a", &"shift_b", &"shift_c"]:
		var shift = _sea.get_shader_parameter(key)
		_material.set_shader_parameter(key, shift if shift is Vector2 else Vector2.ZERO)
	_material.set_shader_parameter("clock", t)
	_material.set_shader_parameter("wind", wind)
	_material.set_shader_parameter("storm", storm)
	_material.set_shader_parameter("strength", strength * (1.4 if medium else 1.0))
