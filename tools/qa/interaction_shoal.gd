extends SceneTree
## godot --headless --path . --script res://tools/qa/interaction_shoal.gd
## Natural turn across the first school, followed by sailing away. Compares
## frame/LOD rates and a 1 km recenter during the pass, without resetting fish.
const Fish=preload("res://code/marine_life.gd")
const WaterShader=preload("res://shaders/water.gdshader")
var failures:=0

func check(condition:bool,label:String)->void:
 if not condition:
  failures+=1
  printerr("FAIL: ",label)

func _initialize()->void:
 call_deferred("run")

func run()->void:
 var fore:=Vector2.UP
 var side:=Vector2.RIGHT
 var slow:=Fish.disturbance(side*8.,fore,side,0.).length()
 var fast:=Fish.disturbance(side*8.,fore,side,1.).length()
 var trailing:=side*(.33*33.)+fore*(10.93-33.)
 var in_wake:=Fish.disturbance(trailing,fore,side,1.).length()
 var quiet:=Fish.disturbance(trailing+side*8.,fore,side,1.).length()
 check(slow<.001 and fast>.30,"broad shoulder responds to boat speed")
 check(in_wake>.22 and quiet<.01,"narrow moving wake, not a rectangle")
 check(Fish.disturbance(trailing,fore,side,0.).length()<.001,"no wake from a stopped boat")
 check(Fish.disturbance(side*2.,fore,side,0.).dot(side)>.30,"motionless hull still has local clearance")
 var shoals:Array=[]
 var materials:Array=[]
 for i in 3:
  var a:=Fish.new();root.add_child(a);shoals.append(a)
  var m:=ShaderMaterial.new();m.shader=WaterShader;materials.append(m)
  a.update_school(4.83,Vector2.ZERO,fore,6.,0.,2,m)
 var position:=Vector2.ZERO;var shift:=Vector2.ZERO
 var peak_split:=0.;var max_rate_error:=0.;var max_origin_error:=0.
 var max_depth:=0.;var min_beam:=INF;var peak_response:=0.;var crossing_depth:=INF;var crossing_samples:=0
 for frame in range(1,3601):
  var t:=frame/120.
  var heading:=fore.rotated(.88*smoothstep(.0,2.,t))
  var speed:=6.0 if t<15. else lerpf(6.,1.2,smoothstep(15.,20.,t))
  position+=heading*speed/120.
  var storm:=smoothstep(17.,19.,t)*(1.-smoothstep(22.,24.,t))
  shoals[0].update_school(t+4.83,position,heading,speed,storm,2,materials[0])
  if frame==600:
   shift=Vector2(1000.,-1000.)
   shoals[1].translate_domain(shift)
  # Switch to Economy (18 visible), then restore Ultra: all 28 must agree.
  shoals[1].update_school(t+4.83,position-shift,heading,speed,storm,0 if t>3. and t<12. else 2,materials[1])
  if frame%4==0:
   shoals[2].update_school(t+4.83,position,heading,speed,storm,1,materials[2])
  var tangent:=Vector2(-heading.y,heading.x)
  var low:=INF;var high:=-INF
  for i in Fish.SWIMMERS:
   var burst:Vector2=shoals[0].scatter[i]
   low=minf(low,burst.dot(tangent));high=maxf(high,burst.dot(tangent))
   max_origin_error=maxf(max_origin_error,burst.distance_to(shoals[1].scatter[i]))
   if frame%4==0:
    max_rate_error=maxf(max_rate_error,burst.distance_to(shoals[2].scatter[i]))
   peak_response=maxf(peak_response,burst.length())
  peak_split=maxf(peak_split,high-low)
  min_beam=minf(min_beam,absf((Vector2(shoals[0].center)-position).dot(tangent)))
  max_depth=maxf(max_depth,shoals[0].alarm)
  var rel:Vector2=shoals[0].center-position
  if absf(rel.dot(heading))<6. and absf(rel.dot(tangent))<2.:
   crossing_samples+=1;crossing_depth=minf(crossing_depth,shoals[0].depth)
  if frame==940:
   var stored:PackedVector2Array=shoals[0].scatter.duplicate()
   var response:float=shoals[0].alarm
   for _i in 30:
    shoals[0].update_school(t+4.83,position,heading,speed,storm,2,materials[0])
   check(stored==shoals[0].scatter and response==shoals[0].alarm,"paused shoal does not evolve")
  if frame==2340:
   check(shoals[0].visibility<=.001,"squall hides deep fish")
 var residual:=0.
 for v:Vector2 in shoals[0].scatter:residual=maxf(residual,v.length())
 check(crossing_samples>30 and crossing_depth>=3.22,"school sounds below upright keel on crossing")
 check(min_beam<3.5,"fixture crosses the school")
 check(peak_split>.8 and peak_response>.72,"individuals break alignment instead of translating together")
 check(max_depth>.35,"sustained passage triggers a sounding response")
 check(residual<.025,"school spacing recovers after boat leaves")
 check(max_rate_error<.105,"trajectory stable across 30/120 Hz")
 check(max_origin_error<.0005,"rebase and tier cannot alter local escape")
 print("SHOAL: still/cruising cue %.3f/%.3f, wake arm/off %.3f/%.3f, closest beam %.2fm, crossing depth %.2fm (%d samples), peak split %.3fm, individual %.3fm, alarm %.3f, residual %.4fm, frame error %.4fm, origin error %.6fm, failures %d"%[slow,fast,in_wake,quiet,min_beam,crossing_depth,crossing_samples,peak_split,peak_response,max_depth,residual,max_rate_error,max_origin_error,failures])
 for shoal in shoals:shoal.free()
 quit(1 if failures else 0)
