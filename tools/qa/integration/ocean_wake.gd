extends SceneTree
## Deterministic material-history check. No imported models, renderer, or frame timing needed.
## godot --headless --path . --script res://tools/qa/integration/ocean_wake.gd
const OCEAN = preload("res://code/ocean.gd")
var failures: Array[String] = []

func check(condition: bool, description: String) -> void:
 if not condition: failures.append(description)

func make_ocean():
 var water = OCEAN.new()
 water.track.resize(24)
 water.track_uniform.resize(24)
 water.mat.shader=water.WATER
 return water

func tick(water, t: float, centre: Vector2, forward: Vector2, speed: float) -> void:
 water.sea_clock=t
 water.update_wake(centre,forward,speed)

func straight(water, times: Array) -> void:
 for t: float in times:
  tick(water,t,Vector2(3.*t,0.),Vector2.RIGHT,3.)

func _initialize() -> void:
 check(OCEAN.reflection_extent(Vector2i(960,540),2)==Vector2i(653,367),"small high-tier mirror sizing")
 check(OCEAN.reflection_extent(Vector2i(1920,1080),2)==Vector2i(1280,720),"1080p high-tier cap")
 check(OCEAN.reflection_extent(Vector2i(1920,1080),1)==Vector2i(640,360),"medium mirror sizing")
 var fine=make_ocean()
 var coarse=make_ocean()
 var times: Array=[]
 for k in 207: times.append(k/100.)
 straight(fine,times)
 straight(coarse,[0.,.33,.95,2.06])
 for i in 24:
  var a: Vector4=fine.track_uniform[i]
  var b: Vector4=coarse.track_uniform[i]
  check((a-b).length()<.00015,"disagrees across frame rates at %d" % i)
  check(is_finite(a.x) and is_finite(a.z) and a.z>=0.,"invalid deposit")
  if i>1:
   check(absf(a.z-fine.track_uniform[i-1].z-.54)<.00015,"nonuniform deposit interval")

 var frozen: PackedVector4Array=fine.track.duplicate()
 tick(fine,2.06,Vector2(3.*2.06,0.),Vector2.RIGHT,3.)
 check(frozen==fine.track,"pause changed wake history")
 # Turn about the stern: only the new live station should know today's heading.
 var stern:=Vector2(3.*2.06-OCEAN.WAKE_STERN,0.)
 tick(fine,2.12,stern+Vector2.UP*OCEAN.WAKE_STERN,Vector2.UP,3.)
 check(fine.track[3]==frozen[3],"turn dragged a previous deposit")
 var reset:=Vector2(100.,200.)
 tick(fine,2.15,reset,Vector2.UP,0.)
 for s: Vector4 in fine.track_uniform:
  check(is_zero_approx(s.w) and Vector2(s.x,s.y).distance_to(reset-Vector2.UP*OCEAN.WAKE_STERN)<.0001,"teleport left ghost foam")
 # Stopped vessel should leave no fresh emissive/white surface behind it.
 for i in 300: tick(fine,2.15+i/20.,reset,Vector2.UP,0.)
 for s: Vector4 in fine.track_uniform: check(is_zero_approx(s.w),"stationary vessel produced foam")
 tick(fine,.1,reset*.2,Vector2.RIGHT,0.)
 for s: Vector4 in fine.track_uniform: check(is_zero_approx(s.z) and is_zero_approx(s.w),"rewind retained old samples")
 fine.plane.free()
 fine.flip.free()
 fine.mirror.free()
 fine.free()
 coarse.plane.free()
 coarse.flip.free()
 coarse.mirror.free()
 coarse.free()
 if failures.is_empty():
  print("OCEAN_WAKE_OK rate_invariance stations=24 pause turn teleport stop rewind mirror_extent")
  quit(0)
 else:
  for failure in failures: printerr(failure)
  quit(1)
