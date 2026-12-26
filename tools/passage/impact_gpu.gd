extends SceneTree
## Isolate a single dolphin-sized crossing in an initially motionless GPU
## wave tank. This is the production compute pipeline, not a CPU emulator.
const Wake=preload("res://code/wake.gd")
var wake=Wake.new()
var material:=ShaderMaterial.new()
var frame_data:=PackedByteArray()
var errors:=PackedStringArray()
var elapsed:=0.
func _initialize():
	call_deferred("go")
func check(result:bool,why:String):
	if not result:errors.append(why)
func _read(i:int):
	frame_data=wake.rd.texture_get_data(wake.fields[i],0)
func snap()->PackedByteArray:
	RenderingServer.call_on_render_thread(_read.bind(wake.cursor))
	RenderingServer.force_sync()
	return frame_data.duplicate()
func advance(count:int):
	for i in count:
		elapsed+=1./60.
		wake.simulate(elapsed,Vector2.ZERO,Vector2.UP,0.,0.,0.,2)
	await process_frame
	await RenderingServer.frame_post_draw
func metrics(d:PackedByteArray)->Array:
	var peak:=0.
	var foam:=0.
	var air:=0.
	var rim:=0.
	var sum:=0.
	var absolute:=0.
	for y in range(206,306):
		for x in range(206,306):
			var offset:=(y*512+x)*8
			var h:=d.decode_half(offset)
			var a:=d.decode_half(offset+6)
			var f:=d.decode_half(offset+4)
			if not is_finite(h+a+f) or minf(a,f)<0. or maxf(a,f)>1.:
				check(false,"invalid field value")
				return [0.,0.,0.,0.,1.]
			sum+=h
			absolute+=absf(h)
			peak=maxf(peak,absf(h))
			foam=maxf(foam,f)
			air=maxf(air,a)
			if Vector2(x+.5-256.,y+.5-256.).length()>7.:
				rim=maxf(rim,absf(h))
	return [peak,foam,air,rim,absf(sum)/maxf(absolute,.000001)]
func go():
	root.add_child(wake)
	wake.configure(material)
	await advance(1)
	await advance(2)
	if not wake.active:
		printerr("A rendering device with compute is required")
		quit(1)
		return
	var still:=snap()
	check(still.size()==512*512*8,"field dimensions")
	check(metrics(still)[0]<.000001,"calm tank")
	wake.inject(Vector2.ZERO,.57,.84)
	check(wake.impulses.size()==1,"queued a hit")
	wake.simulate(elapsed,Vector2.ZERO,Vector2.UP,0.,0.,0.,2)
	check(wake.impulses.size()==1 and snap()==still,"paused hit is not consumed")
	await advance(1)
	var immediate:=metrics(snap())
	check(wake.impulses.is_empty(),"drain the source once")
	check(immediate[0]>.005 and immediate[1]>.7 and immediate[2]>.7,"surface displacement, whitecap, gas")
	check(immediate[4]<.005,"no net volume addition")
	await advance(65)
	var spread:=metrics(snap())
	check(spread[3]>immediate[3]+.001,"outward propagation")
	await advance(180)
	var after:=metrics(snap())
	check(after[2]<immediate[2] and after[2]>after[1],"decay and persistence below the foam")
	check(after[0]<spread[0],"damped free wave")
	print("Impact response [|h|,white,air,rim,relative volume residual] at 1,66,246 ticks: ",immediate," / ",spread," / ",after)
	wake.queue_free()
	await process_frame
	if errors.is_empty():print("PASS physical water entry, propagation, air lifetime and pause")
	else:printerr("FAIL ",errors)
	quit(int(not errors.is_empty()))
