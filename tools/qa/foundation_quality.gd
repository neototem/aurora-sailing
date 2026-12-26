extends SceneTree
## Economy backing-buffer budget: pure dimensions + actual SubViewport state.
## godot --headless --path . --script res://tools/qa/foundation_quality.gd -- --qa
const Quality = preload("res://code/render_quality.gd")
var failures: Array[String] = []
var checks:=0

func _initialize() -> void: call_deferred("run")

func check(ok:bool, why:String)->void:
	checks+=1
	if not ok: failures.append(why)

func flush() -> void:
	await process_frame
	await process_frame

func run() -> void:
	for dims:Vector2 in [Vector2(960,540),Vector2(1280,720),Vector2(1920,1080),Vector2(2408,1506),Vector2(3840,2160),Vector2(3440,1440),Vector2(5120,2880),Vector2(7680,4320),Vector2(2160,3840),Vector2.ZERO]:
		var s:float=Quality.scale_for_extent(dims,0)
		check(s>0. and s<=.67,"invalid Economy scale "+str(dims))
		check(dims.x*s<=1280.0001 and dims.y*s<=750.0001,"drawable budget exceeded "+str(dims))
		check(Quality.scale_for_extent(dims,1)==.83 and Quality.scale_for_extent(dims,2)==1.,"Medium/High changed "+str(dims))
		check(s==Quality.scale_for_extent(dims,-1),"tier clamp")
	var neo:=Vector2(2408,1506)
	var neo_target:=neo*Quality.scale_for_extent(neo,0)
	check(neo_target.x>1198. and neo_target.x<1200. and is_equal_approx(neo_target.y,750.),"Neo fullscreen target")
	check(Quality.scale_for_extent(Vector2(1280,720),0)==.67,"small window was changed")
	var view:=SubViewport.new()
	var sun:=DirectionalLight3D.new()
	view.add_child(sun)
	root.add_child(view)
	view.size=Vector2i(2408,1506)
	await flush()
	Quality.apply(view,sun,0,.53)
	check(Quality.backing_extent(view)==neo,"physical texture extent")
	check(is_equal_approx(view.scaling_3d_scale,750./1506.),"applied Neo scale")
	var connections:=view.size_changed.get_connections().size()
	for i in 10: Quality.apply(view,sun,i%3,.53)
	check(view.size_changed.get_connections().size()==connections,"duplicate resize callbacks")
	Quality.apply(view,sun,0,.53)
	view.size=Vector2i(1280,720)
	await flush()
	check(is_equal_approx(view.scaling_3d_scale,.67),"Economy resize to small window")
	view.size=Vector2i(3840,2160)
	await flush()
	check(is_equal_approx(view.scaling_3d_scale,1./3.),"Economy resize to 4K")
	Quality.apply(view,sun,1,.53)
	view.size=Vector2i(2408,1506)
	await flush()
	check(is_equal_approx(view.scaling_3d_scale,.83),"stale Economy after selecting Medium")
	Quality.apply(view,sun,2,.53)
	view.size=Vector2i(1920,1080)
	await flush()
	check(is_equal_approx(view.scaling_3d_scale,1.),"High no longer native-sized")
	view.queue_free();await flush()
	print("FOUNDATION_RESOLUTION checks=",checks," Neo internal=",neo_target," failures=",failures.size())
	for failed in failures: printerr(failed)
	quit(0 if failures.is_empty() else 1)
