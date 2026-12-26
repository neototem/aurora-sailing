extends RefCounted
## Profile controls affect the 3D pass only. The helm and menu stay native.
## Use *spatial* reconstruction: the animated ocean and sail shaders do not
## supply per-vertex motion vectors for a temporal upscaler.
const ECONOMY_WIDTH := 1280.0
const ECONOMY_HEIGHT := 750.0
const TIER_META := &"aurora_3d_tier"

## Width and height are backing-buffer pixels, not logical UI coordinates.
## Keep a spatial scale of at most .67, plus a ceiling on ordinary HiDPI
## displays. .1 is an explicit floor for pathological window sizes.
static func scale_for_extent(extent: Vector2, requested: int) -> float:
	var tier := clampi(requested,0,2)
	if tier!=0: return [.67,.83,1.][tier]
	var scale := minf(.67,minf(ECONOMY_WIDTH/maxf(extent.x,1.),ECONOMY_HEIGHT/maxf(extent.y,1.)))
	return maxf(.1,scale)

static func backing_extent(view: Viewport) -> Vector2:
	# The viewport texture gives final drawable pixel dimensions, including
	# Retina. get_visible_rect() instead uses logical content coordinates.
	# No readback: this only gets width/height from the texture object.
	var extent := view.get_texture().get_size()
	if view is Window and view.content_scale_mode==Window.CONTENT_SCALE_MODE_CANVAS_ITEMS:
		# Aurora uses canvas_items/expand. Include the window upper bound
		# while a newly-created/reconfigured texture is still settling.
		extent=Vector2(maxf(extent.x,view.size.x),maxf(extent.y,view.size.y))
	elif extent.x<=0. or extent.y<=0.:
		if view is Window: extent=Vector2(view.size)
		elif view is SubViewport: extent=Vector2(view.size)
	return extent

static func apply_scale(view: Viewport, requested: int) -> void:
	var scale:=scale_for_extent(backing_extent(view),requested)
	if not is_equal_approx(view.scaling_3d_scale,scale):
		view.scaling_3d_scale=scale

static func _resize(view: Viewport) -> void:
	apply_scale(view,int(view.get_meta(TIER_META,2)))

static func apply(view: Viewport, sun: DirectionalLight3D, requested: int, authored_sun_angle: float) -> void:
	var tier := clampi(requested, 0, 2)
	var reduced := tier < 2
	var forward_plus := RenderingServer.get_current_rendering_method() == "forward_plus"
	view.use_taa = false
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if reduced and forward_plus else Viewport.SCALING_3D_MODE_BILINEAR
	# One callback per viewport, regardless of how often players press Q.
	view.set_meta(TIER_META,tier)
	var resize_callback := _resize.bind(view)
	if not view.size_changed.is_connected(resize_callback):
		view.size_changed.connect(resize_callback,CONNECT_DEFERRED)
	apply_scale(view,tier)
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
