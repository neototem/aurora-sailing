extends RefCounted
## Wave overwash on the exposed teak, not below-decks flooding. Each port and
## starboard cross-section tracks how far a connected salt film and its damp
## footprint have travelled inboard from an actually overtopped cap rail.
const STATIONS := 17
const STEM := -11.32
const STERN := 10.18
# tools/hull/loft.mjs: the upper edge of the solid cap is +.011 + .082;
# the higher stanchions and lifelines are open and do not exclude water.
const CAP_TOP := .093
const GRAVITY := 9.81
const SAMPLE_PERIOD := .10
const DRY_MARGIN := .13
var rail := PackedVector3Array()
var film := PackedFloat32Array()
var damp := PackedFloat32Array()
var last := -1.0
var active := false
var panel := Image.create_empty(STATIONS,2,false,Image.FORMAT_RGH)
var texture:ImageTexture

func setup(ship) -> void:
	for side:float in [-1.,1.]:
		for j in STATIONS:
			var z := lerpf(STEM,STERN,float(j)/(STATIONS-1))
			var cap:Vector3 = ship._rail(z,side)
			rail.append(cap+Vector3.UP*CAP_TOP)
	film.resize(rail.size())
	damp.resize(rail.size())
	texture = ImageTexture.create_from_image(panel)
	ship.finishes[9].set_shader_parameter("deck_fronts",texture)
	ship.finishes[9].set_shader_parameter("deck_wash_active",false)

# Stance loads an area of deck, not a single shader pixel. Interpolate the
# physical wet front between actual hull stations and integrate a narrow sole
# patch at its edge. Output: coverage by free film and by retained damp teak.
func sole_cover(p:Vector2)->Vector2:
	if not active or rail.size()!=2*STATIONS or p.y<STEM or p.y>STERN:return Vector2.ZERO
	var along:=(p.y-STEM)/(STERN-STEM)*(STATIONS-1)
	var a:=clampi(floori(along),0,STATIONS-2)
	var u:=along-a
	if p.x<lerpf(rail[a].x,rail[a+1].x,u) or p.x>lerpf(rail[STATIONS+a].x,rail[STATIONS+a+1].x,u):return Vector2.ZERO
	var result:=Vector2.ZERO
	for side in 2:
		var k:=side*STATIONS+a
		var sign_x:=float(side*2-1)
		var rail_dist:=lerpf(absf(rail[k].x),absf(rail[k+1].x),u)+DRY_MARGIN-sign_x*p.x
		var water:=lerpf(film[k],film[k+1],u)
		var timber:=lerpf(damp[k],damp[k+1],u)
		# About a handbreadth from the first wetted edge to full sole contact.
		result=result.max(Vector2(smoothstep(-.055,.055,water-rail_dist),smoothstep(-.055,.055,timber-rail_dist)))
	return result

# A finite runout rather than a full fluid solver. Local entry speed follows
# the available gravity head; deck camber and a low rail oppose uphill flow.
# Once disconnected from the sea the free film drains before the timber dries.
func advance_station(index:int, dt:float, head:float, inboard_rise:float) -> void:
	var beam := absf(rail[index].x)
	var old := film[index]
	var sheet := old
	if head > 0.:
		var jet := sqrt(2.*GRAVITY*head)
		var max_run := minf(2.*beam, head / maxf(.07,.16+inboard_rise))
		var fed := minf(max_run, old+.71*jet*dt)
		sheet = maxf(fed,old-(.50+.30*old)*dt)
	else:
		sheet = maxf(0.,old-(.50+.30*old+.45*maxf(0.,inboard_rise))*dt)
	film[index] = sheet
	damp[index] = maxf(sheet,damp[index]-.074*dt)

func update(ship,water,nav,speed:float,analytic_share:float) -> void:
	var t:float = nav.time
	var dt := t-last
	var reset := last<0. or dt<0. or dt>.41
	if not reset and dt<SAMPLE_PERIOD-.000001: return
	last = t
	var was_active := active
	active = false
	if reset:
		film.fill(0.)
		damp.fill(0.)
	var tilt := ship.transform as Transform3D
	for i in rail.size():
		var p := rail[i]
		var beam := absf(p.x)
		if not reset:
			var q := tilt*p
			var surface:float = water.skin_height(Vector2(q.x,q.z),p,speed,nav.pos,nav.fwd,analytic_share)
			# Sheer height at the cap, not the lower deck bed nor the lifeline.
			var head := surface-q.y
			var rise := -signf(p.x)*tilt.basis.x.y+.0191*beam*tilt.basis.y.y
			advance_station(i,dt,head,rise)
		active = active or damp[i]>.0001
		# Signed FRONT coordinates in hull metres, never world coordinates.
		# The extra margin keeps the dry edge dry under filtering/raggedness.
		panel.set_pixel(i%STATIONS,0 if i<STATIONS else 1,
			Color(beam+DRY_MARGIN-film[i],beam+DRY_MARGIN-damp[i],0.,1.))
	if active: texture.update(panel)
	if active!=was_active:
		ship.finishes[9].set_shader_parameter("deck_wash_active",active)
