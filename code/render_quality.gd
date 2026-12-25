extends RefCounted
## Profile controls affect the 3D pass only. The helm and menu stay native.
## Use *spatial* reconstruction: the animated ocean and sail shaders do not
## supply per-vertex motion vectors for a temporal upscaler.
static func apply(view: Viewport, sun: DirectionalLight3D, requested: int, authored_sun_angle: float) -> void:
	var tier := clampi(requested, 0, 2)
	var reduced := tier < 2
	var forward_plus := RenderingServer.get_current_rendering_method() == "forward_plus"
	view.use_taa = false
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if reduced and forward_plus else Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = [0.67, 0.83, 1.0][tier]
	# FSR1's RCAS convention: larger is gentler. Avoid sharpening foam noise.
	view.fsr_sharpness = 0.55
	view.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][tier]
	# 4x MSAA handles geometry coverage, but subpixel diagonal rigging and
	# authored shader edges still stair-step. High adds measured spatial SMAA
	# without temporal history; keep the cheaper profiles unchanged.
	if tier == 0:
		view.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	elif tier == 2 and forward_plus:
		view.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	else:
		view.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	view.anisotropic_filtering_level = [Viewport.ANISOTROPY_4X, Viewport.ANISOTROPY_8X, Viewport.ANISOTROPY_16X][tier]

	# The only shadow-casting sun tracks a single ship. Keep its shadow range
	# from Atmosphere.quality(); spend extra splits on close rigging only in High.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if tier == 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.118 if tier == 2 else 0.27
	sun.directional_shadow_blend_splits = tier == 2
	# Turn off expensive angular soft shadows below High, not the shadow itself.
	sun.light_angular_distance = authored_sun_angle if tier == 2 else 0.0
	RenderingServer.directional_soft_shadow_filter_set_quality([
		RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
	][tier])
