extends SceneTree
## Run with the full, imported game checkout on Godot 4.7.2:
## godot --headless --audio-driver Dummy --path . --script res://tools/qa/integration/render_profiles.gd -- --qa
## Tests render-state transitions, not GPU timing/FPS or visual quality.
var failures: Array[String] = []
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, reason: String) -> void:
	if not ok:
		failures.append(reason)
func _run() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	var forward_plus := RenderingServer.get_current_rendering_method() == "forward_plus"
	for tier in [2, 0, 1, 2]:
		game.quality = tier
		game.apply_quality()
		check(not root.use_taa, "profile enabled TAA on deformed waves")
		check(is_equal_approx(root.scaling_3d_scale, [0.67,0.83,1.0][tier]), "wrong scaling factor")
		check(root.scaling_3d_mode == (Viewport.SCALING_3D_MODE_FSR if tier < 2 and forward_plus else Viewport.SCALING_3D_MODE_BILINEAR), "wrong spatial upscaler")
		check(root.msaa_3d == [Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X][tier], "wrong root sample count")
		var spatial_aa := Viewport.SCREEN_SPACE_AA_FXAA if tier == 0 else (Viewport.SCREEN_SPACE_AA_SMAA if tier == 2 and forward_plus else Viewport.SCREEN_SPACE_AA_DISABLED)
		check(root.screen_space_aa == spatial_aa, "wrong spatial anti-aliasing tier")
		check(not game.water.mirror.use_taa and game.water.mirror.msaa_3d == Viewport.MSAA_DISABLED, "unjustified reflection AA enabled")
		check(game.water.mat.get_shader_parameter("use_mirror") == (tier > 0), "reflection shader tier mismatch")
		check(game.water.mirror.render_target_update_mode == (SubViewport.UPDATE_ALWAYS if tier > 0 else SubViewport.UPDATE_DISABLED), "reflection update tier mismatch")
		check(game.sky.sun.shadow_enabled, "profile disabled the actual ship shadow")
		check(game.sky.sun.directional_shadow_mode == (DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if tier == 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS), "shadow split mode not restored")
	var frozen_time: float = game.nav.time
	game.action("pause")
	check(game.paused and game.water.mirror.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "pause omitted reflection settling frames")
	for frame in game.REFLECTION_SETTLE_FRAMES - 1:
		game._process(0.)
	check(game.water.mirror.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "reflection disabled before settling")
	game._process(0.)
	check(game.water.mirror.render_target_update_mode == SubViewport.UPDATE_DISABLED, "static paused mirror still draws")
	game.action("light")
	check(game.water.mirror.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "paused lighting change failed to refresh mirror")
	for frame in game.REFLECTION_SETTLE_FRAMES:
		game._process(0.)
	check(game.water.mirror.render_target_update_mode == SubViewport.UPDATE_DISABLED, "mirror did not settle after paused lighting change")
	game._on_viewport_size_changed()
	check(game.water.mirror.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "paused viewport resize did not refresh mirror projection")
	game.action("quality") # High -> Low while frozen
	check(game.quality == 0 and game.water.mirror.render_target_update_mode == SubViewport.UPDATE_DISABLED, "low tier rendered reflection while paused")
	game.action("quality") # Low -> Medium while frozen
	check(game.quality == 1 and game.water.mirror.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "medium tier did not refresh reflection while paused")
	for frame in game.REFLECTION_SETTLE_FRAMES:
		game._process(0.)
	check(game.water.mirror.render_target_update_mode == SubViewport.UPDATE_DISABLED, "medium tier did not stop static reflection")
	check(is_equal_approx(game.nav.time, frozen_time), "quality or resize advanced paused simulation")
	game.action("resume")
	check(not game.paused and game.water.mirror.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "resume failed to restore reflection updates immediately")
	for player in game.sound.voices.values():
		player.stop()
	await create_timer(0.25).timeout
	game.queue_free()
	await process_frame
	await create_timer(0.15).timeout
	if failures.is_empty():
		print("AURORA_RENDER_PROFILES_OK tiers=4 paused_refresh=light,resize,quality resume=ok")
		quit(0)
	else:
		for failure in failures:
			printerr("Aurora render profile: ", failure)
		quit(1)
