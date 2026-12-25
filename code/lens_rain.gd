extends CanvasLayer
## Sparse water beads on the camera glass. The 3D image is sampled only
## inside tiny local patches, before the instruments and pause menu.
const LENS := preload("res://shaders/lens_rain.gdshader")
const COUNT := 108
var _optics := ShaderMaterial.new()
var _drops: MultiMeshInstance2D
var _wetness := 0.0
var _wind := 0.0

func _ready() -> void:
	layer = 5
	visible = false

func _build() -> void:
	_optics.shader = LENS
	var patch := MultiMesh.new()
	patch.transform_format = MultiMesh.TRANSFORM_2D
	patch.mesh = QuadMesh.new()
	patch.instance_count = COUNT
	for i in COUNT:
		patch.set_instance_transform_2d(i, Transform2D.IDENTITY)
	# The vertex shader positions the patches in viewport space.
	patch.custom_aabb = AABB(Vector3(-1.,-1.,-1.), Vector3(16386.,16386.,2.))
	_drops = MultiMeshInstance2D.new()
	_drops.name = "Camera glass"
	_drops.material = _optics
	_drops.multimesh = patch
	add_child(_drops)

func update_lens(dt: float, t: float, storm: float, wind: Vector3, camera: Camera3D, impact: float, quality: int) -> void:
	var active := quality == 2 and storm > 0.42
	if not active:
		if visible:
			visible = false
			_wetness = 0.
		return
	if not _drops: _build()
	var view := int(camera.get("view"))
	var axis := camera.global_basis
	var across := clampf(wind.dot(axis.x) / 22., -1., 1.)
	_wind = lerpf(_wind, across, 1. - exp(-dt * 1.2)) if visible else across
	_wetness = maxf(_wetness * exp(-dt * 0.82), impact)
	var exposure := 0.88 + clampf(wind.dot(axis.z) * 0.009, -0.13, 0.12)
	var strength := smoothstep(0.42, 0.94, storm) * exposure
	var levels := Vector3(0.29, 1.0, 0.82)
	_optics.set_shader_parameter("clock", t)
	_optics.set_shader_parameter("window_size", get_viewport().get_visible_rect().size)
	_optics.set_shader_parameter("drift", _wind)
	_optics.set_shader_parameter("amount", strength * levels[view])
	_optics.set_shader_parameter("splash", _wetness)
	_drops.multimesh.visible_instance_count = 32 if view == 0 else COUNT
	visible = true
