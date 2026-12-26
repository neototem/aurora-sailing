extends Control
## Live, north-up chart. Every vector and label samples the same instrument,
## log or weather function used by the sailing solver. Distances are nautical.
const Climate=preload("res://code/passage/climate.gd")
const FONT=preload("res://art/NotoSans.ttf")
const BOLD=preload("res://art/NotoSansBold.ttf")
const PAPER=preload("res://shaders/passage/chart.gdshader")
const INK:=Color("091e29")
const RAIL:=Color("0c2632")
const TEXT:=Color("f5f1e2")
const LIGHT:=Color("adc9ca")
const SOFT:=Color("79a1a9")
const THREAD:=Color("30515a")
const GOLD:=Color("ffce86")
const MINT:=Color("75e8d7")
const PALE:=Color("d7e8e6")
const NM:=1852.
const KN:=3600./NM
const BAR:=96.
const FOOT:=79.
const SIDEBAR:=428.
const BANDS:=[.005,.01,.02,.05,.1,.2,.25,.5,1.,2.,5.,10.,20.,50.,100.]
const LAYERS:=["Вітер","Течія","Шлях"]
var nav
var pilot
var logbook
var life
var sun_clock
var map:=ColorRect.new()
var paper:=ShaderMaterial.new()
var region:=Rect2()
var plot_center:=Vector2.ZERO
var scale_m:=1.
var height_m:=2.25*NM
var center_x:=0.
var center_z:=0.
var follow:=true
var field:=0
var _interval:=-1.
var _pitch:=.25
var _bar:Rect2
var _home:Rect2
var _layer:Rect2
var _exit:Rect2
var _clear:Rect2
var _pointer:=Vector2(-1.,-1.)
var _anchor:=Vector2.ZERO
var _drag:=false
var _moved:=false
var _start_x:=0.
var _start_z:=0.
var _pad:=-1
var _controller:=false
var _pressure_labels:Array[Vector2]=[]

func setup(model,steering,trace,animals,clock)->void:
	nav=model
	pilot=steering
	logbook=trace
	life=animals
	sun_clock=clock
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible=false
	map.mouse_filter=Control.MOUSE_FILTER_IGNORE
	paper.shader=PAPER
	map.material=paper
	map.show_behind_parent=true
	add_child(map)
	resized.connect(refresh)
	set_process(false)

func open(pad:=-1)->void:
	visible=true
	_pad=pad
	_controller=pad>=0
	_drag=false
	_moved=false
	_interval=0.
	_pointer=Vector2(-1.,-1.)
	refresh()
	if _controller:_pointer=plot_center
	set_process(true)

func close()->void:
	visible=false
	_drag=false
	set_process(false)

func home()->void:
	follow=true
	refresh()

func advance_layer()->void:
	field=(field+1)%LAYERS.size()
	refresh()

func _process(dt:float)->void:
	if _controller and _pad>=0:
		var axis:=Vector2(Input.get_joy_axis(_pad,JOY_AXIS_LEFT_X),Input.get_joy_axis(_pad,JOY_AXIS_LEFT_Y))
		if axis.length()>.17:
			_pointer=(_pointer+axis*dt*527.).clamp(region.position+Vector2.ONE,region.end-Vector2.ONE)
			queue_redraw()
		var slide:=Vector2(Input.get_joy_axis(_pad,JOY_AXIS_RIGHT_X),Input.get_joy_axis(_pad,JOY_AXIS_RIGHT_Y))
		if slide.length()>.19:
			center_x+=slide.x*height_m*dt*.61
			center_z+=slide.y*height_m*dt*.61
			follow=false
			refresh()
	_interval+=dt
	if _interval>.097:
		_interval=0.
		refresh()

func _phase()->Vector3:
	var t:float=nav.time
	return Vector3(fposmod(t/397.+.000057*center_x+.000109*center_z,1.),
		fposmod(t/631.-.000108*center_x+.000036*center_z,1.),
		fposmod(t/1117.+.000038*center_x-.000057*center_z,1.))*TAU

func refresh()->void:
	if not visible or not is_node_ready():return
	region=Rect2(0,BAR,size.x-SIDEBAR,size.y-BAR-FOOT)
	plot_center=region.get_center()
	_bar=Rect2(region.end.x+32,size.y-82.,SIDEBAR-64.,51.)
	_home=Rect2(region.end.x-249,26,111,43)
	_layer=Rect2(region.end.x-410,26,148,43)
	_exit=Rect2(region.end.x-126,26,102,43)
	_clear=Rect2(region.end.x+SIDEBAR-138,314,106,38)
	scale_m=height_m/maxf(1.,region.size.y)
	map.position=region.position
	map.size=region.size
	if follow:
		center_x=nav.absolute_x()
		center_z=nav.absolute_z()
	for band in BANDS:
		_pitch=band
		if band*NM/scale_m>=108.:break
	var grid:=_pitch*NM
	var extent:=region.size*scale_m
	var off:=Vector2(fposmod(center_x-extent.x*.5,grid),fposmod(center_z-extent.y*.5,grid))/grid
	paper.set_shader_parameter("centre_phase",_phase())
	paper.set_shader_parameter("extent_m",extent)
	paper.set_shader_parameter("grid_pitch",extent/grid)
	paper.set_shader_parameter("grid_offset",off)
	paper.set_shader_parameter("automatic",float(nav.climate.auto_weather))
	paper.set_shader_parameter("fixed_pressure",nav.climate.pressure)
	paper.set_shader_parameter("contours",2. if height_m<9700. else 4.)
	paper.set_shader_parameter("atmospheric_ink",(1.-smoothstep(13500.,53500.,height_m))*(1. if field==0 else .38))
	queue_redraw()

func project(x:float,z:float)->Vector2:
	return plot_center+Vector2(x-center_x,z-center_z)/scale_m

func _mark(p:Vector2)->void:
	if not region.has_point(p):return
	var delta:=(p-plot_center)*scale_m
	pilot.set_mark(center_x+delta.x,center_z+delta.y)
	refresh()

func zoom(factor:float,p:Vector2)->void:
	if not region.has_point(p):p=plot_center
	var next:=clampf(height_m*factor,130.,148160.)
	if not follow or p.distance_to(plot_center)>12.:
		var offset:=(p-plot_center)*((height_m-next)/region.size.y)
		center_x+=offset.x
		center_z+=offset.y
		follow=false
	height_m=next
	refresh()

func handle(event:InputEvent)->String:
	if event is InputEventKey and event.pressed and not event.echo:
		var k:int=event.physical_keycode if event.physical_keycode else event.keycode
		match k:
			KEY_ESCAPE,KEY_TAB:return "chart"
			KEY_F11:return "fullscreen"
			KEY_P:return "pilot"
			KEY_M:return "mute"
			KEY_BACKSPACE,KEY_HOME,KEY_SPACE:home()
			KEY_DELETE:pilot.remove_mark()
			KEY_ENTER,KEY_KP_ENTER:_mark(_pointer)
			KEY_EQUAL,KEY_KP_ADD:zoom(.714,plot_center)
			KEY_MINUS,KEY_KP_SUBTRACT:zoom(1.4,plot_center)
			KEY_L:advance_layer()
			KEY_F5:return "save"
			KEY_F9:return "load"
			KEY_1,KEY_KP_1:return "weather0"
			KEY_2,KEY_KP_2:return "weather1"
			KEY_3,KEY_KP_3:return "weather2"
			KEY_4,KEY_KP_4:return "weather3"
			KEY_5,KEY_KP_5:return "weather4"
			KEY_Y:return "clock"
		refresh()
	elif event is InputEventJoypadButton and event.pressed:
		if not _controller:_pointer=plot_center
		_controller=true
		_pad=event.device
		match event.button_index:
			JOY_BUTTON_START,JOY_BUTTON_BACK,JOY_BUTTON_B:return "chart"
			JOY_BUTTON_A:_mark(_pointer)
			JOY_BUTTON_X:pilot.remove_mark()
			JOY_BUTTON_Y:return "pilot"
			JOY_BUTTON_LEFT_SHOULDER:zoom(1.4,_pointer)
			JOY_BUTTON_RIGHT_SHOULDER:zoom(.714,_pointer)
			JOY_BUTTON_LEFT_STICK:home()
			JOY_BUTTON_RIGHT_STICK:advance_layer()
	elif event is InputEventMouse:
		_controller=false
		var p:Vector2=get_global_transform_with_canvas().affine_inverse()*event.position
		_pointer=p
		if event is InputEventMouseButton:
			if event.button_index==MOUSE_BUTTON_LEFT:
				if event.pressed:
					if _exit.has_point(p):return "chart"
					if _bar.has_point(p):return "pilot"
					if _home.has_point(p):home()
					if _layer.has_point(p):advance_layer()
					if _clear.has_point(p) and pilot.marked:pilot.remove_mark()
					_drag=region.has_point(p)
					_anchor=p
					_moved=false
					_start_x=center_x
					_start_z=center_z
				else:
					if _drag and not _moved and p.distance_to(_anchor)<6.:_mark(p)
					_drag=false
			elif event.pressed and region.has_point(p):
				match event.button_index:
					MOUSE_BUTTON_RIGHT:pilot.remove_mark()
					MOUSE_BUTTON_MIDDLE:home()
					MOUSE_BUTTON_WHEEL_UP:zoom(pow(.754,event.factor),p)
					MOUSE_BUTTON_WHEEL_DOWN:zoom(pow(1.32626,event.factor),p)
		elif _drag and event is InputEventMouseMotion:
			var drag:=p-_anchor
			if drag.length()>=5. or _moved:
				_moved=true
				follow=false
				center_x=_start_x-drag.x*scale_m
				center_z=_start_z-drag.y*scale_m
				refresh()
		queue_redraw()
	elif event is InputEventMagnifyGesture:
		zoom(1./maxf(.05,event.factor),_pointer)
	return ""

func _width(s:String,px:int,bold:=false)->float:
	return (BOLD if bold else FONT).get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x

func _text(p:Vector2,s:String,px:=16,color:=TEXT,bold:=false,align:=0.)->void:
	var at:=p-Vector2(_width(s,px,bold)*align,0.)
	draw_string(BOLD if bold else FONT,at.round(),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func _caps(p:Vector2,s:String,c:=SOFT)->void:
	for a in s:
		_text(p,a,12,c,true)
		p.x+=_width(a,12,true)+1.64

func _line(a:Vector2,b:Vector2,c:=THREAD,w:=1.)->void:
	draw_line(a,b,c,w,true)

func _degrees(radians:float)->String:
	return "%03d°"%posmod(roundi(rad_to_deg(radians)),360)

func _distance(m:float)->String:
	if m<370.:return "%d м"%roundi(m)
	return ("%.2f милі"%(m/NM)).replace(".",",")

func _speed(v:float)->String:
	return _fmt(v*KN)+" вуз."

func _fmt(v:float)->String:
	return ("%.1f"%v).replace(".",",")

func _button(rect:Rect2,label:String,lit:=false)->void:
	var hover:=rect.has_point(_pointer)
	draw_rect(rect,Color(GOLD,.12) if lit else Color(PALE,.09 if hover else .027))
	draw_rect(rect,GOLD if hover else Color(GOLD,.69) if lit else THREAD,false,1.)
	_text(rect.get_center()+Vector2(0,5),label,15,GOLD if lit else PALE,true,.5)

func _arrow(p:Vector2,v:Vector2,c:Color,w:float,wind:=false)->void:
	var f:=v.normalized()
	var n:=f.orthogonal()
	var tip:=p+v*.5
	var root:=p-v*.5
	_line(root,tip,c,w)
	_line(tip,tip-f*6.+n*3.5,c,w)
	_line(tip,tip-f*6.-n*3.5,c,w)
	if wind:
		var i:=0
		while 15.+i*8.<v.length() and i<3:
			_line(root+f*i*4.,root+f*(i*4.-3.5)+n*5.,c,w)
			i+=1

func _field()->void:
	if field==2:return
	var pitch:=118.
	var cols:=maxi(1,roundi(region.size.x/pitch))
	var rows:=maxi(1,roundi(region.size.y/pitch))
	var spacing:=region.size/Vector2(cols,rows)
	for j in rows:
		for i in cols:
			var p:=region.position+spacing*Vector2(.5+i,.5+j)
			var delta:=(p-plot_center)*scale_m
			var x:=center_x+delta.x
			var z:=center_z+delta.y
			var v:=Vector2.ZERO
			if field==0:
				var profile:=Climate.front_at(x,z,nav.time)
				var bearing:float=profile.z if nav.climate.auto_weather else nav.wind_dir
				var power:float=profile.y if nav.climate.auto_weather else nav.wind
				v=Vector2(sin(bearing),-cos(bearing))*(12.+power*1.15)
				_arrow(p,v,Color(PALE,.47),1.35,true)
			else:
				var drift:=Climate.drift(x,z,nav.time)
				v=drift.normalized()*(9.+27.*drift.length())
				_arrow(p,v,Color(MINT,.79),1.69)
	if nav.climate.auto_weather and height_m<12500.:_label_isobars()

func _label_isobars()->void:
	_pressure_labels.clear()
	var step:=2. if height_m<9700. else 4.
	for j in 4:
		var y:=region.position.y+region.size.y*(.17+.22*j)
		var z:=center_z+(y-plot_center.y)*scale_m
		var a:=Climate.pressure_at(center_x+(22.-plot_center.x)*scale_m,z,nav.time)
		for x in range(42,int(region.end.x)-39,20):
			var b:=Climate.pressure_at(center_x+(x-plot_center.x)*scale_m,z,nav.time)
			var level:=ceilf(minf(a,b)/step)*step
			if level>minf(a,b) and level<maxf(a,b) and absf(b-a)>.0001:
				var p:=Vector2(float(x)-20.+20.*(level-a)/(b-a),y)
				var okay:=p.distance_to(plot_center)>132. and p.x>51.
				for old in _pressure_labels:
					if old.distance_to(p)<251.:okay=false
				if okay:
					_pressure_labels.append(p)
					draw_rect(Rect2(p-Vector2(22,11),Vector2(44,22)),Color(INK,.83))
					_text(p+Vector2(0,5),str(roundi(level)),13,Color(MINT,.93),false,.5)
			a=b

func _ticks()->void:
	var grid:=NM*_pitch
	var step:=grid/scale_m
	var x:=fposmod(plot_center.x-fposmod(center_x,grid)/scale_m,step)
	while x<region.end.x:
		for dir in [-1.,1.]:
			var pt:=Vector2(x,region.position.y if dir>0 else region.end.y)
			_line(pt,pt+Vector2(0.,dir*9.),SOFT,1.3)
		x+=step
	var y:=region.position.y+fposmod(plot_center.y-region.position.y-fposmod(center_z,grid)/scale_m,step)
	while y<region.end.y:
		for dir in [-1.,1.]:
			var pt:=Vector2(0 if dir>0 else region.end.x,y)
			_line(pt,pt+Vector2(dir*8.,0.),SOFT,1.3)
		y+=step

func _rose(p:Vector2)->void:
	draw_circle(p,57.,Color(INK,.53),true,-1.,true)
	draw_arc(p,48.,0.,TAU,96,Color(SOFT,.61),1.,true)
	draw_arc(p,37.,0.,TAU,96,Color(SOFT,.22),1.,true)
	for i in 36:
		var d:=Vector2.UP.rotated(TAU*float(i)/36.)
		_line(p+d*(40. if i%3==0 else 44.),p+d*48.,Color(LIGHT,.7),1.)
	var needle:=PackedVector2Array([p+Vector2.UP*25.,p+Vector2(6.,5.),p+Vector2(0.,0.),p+Vector2(-6.,5.)])
	draw_colored_polygon(needle,GOLD)
	draw_colored_polygon(PackedVector2Array([p+Vector2.DOWN*24.,p+Vector2(5.,7.),p+Vector2(0.,3.),p+Vector2(-5.,7.)]),SOFT)
	_text(p+Vector2(0,-29),"N",13,GOLD,true,.5)

func _track()->void:
	var points:=PackedVector2Array()
	var last:=Vector2.INF
	var margin:=region.grow(45.)
	var home_pt:=project(nav.absolute_x(),nav.absolute_z())
	for i in logbook.track_x.size():
		var p:=project(logbook.track_x[i],logbook.track_z[i])
		if p.distance_squared_to(last)<4.:continue
		if not margin.has_point(p) and not margin.has_point(last):
			if points.size()>=2:draw_polyline(points,MINT,2.,true)
			points.clear()
		else:
			if points.is_empty() and last.is_finite():points.append(last)
			points.append(p)
		last=p
	if last.is_finite():
		if points.is_empty():points.append(last)
		points.append(home_pt)
	if points.size()>=2:
		draw_polyline(points,Color(INK,.44),4.,true)
		draw_polyline(points,MINT,2.,true)
	var n:int=life.seen.size()
	var used:Array[Vector2]=[]
	for i in range(n-1,maxi(-1,n-25),-1):
		var record:Dictionary=life.seen[i]
		var sp:=project(record.x,record.z)
		if not region.grow(-18.).has_point(sp) or sp.distance_to(home_pt)<26.:continue
		var close:=false
		for prev in used:
			if prev.distance_to(sp)<21.:close=true
		if close:continue
		used.append(sp)
		draw_circle(sp,4.,Color(INK,.8),true,-1,true)
		draw_arc(sp,4.8,.0,TAU,24,MINT,1.4,true)
		draw_circle(sp,1.7,MINT,true,-1,true)
		if _pointer.distance_to(sp)<13.:
			_badge(sp+Vector2(0.,-27.),record.name+"     "+record.time)
	if pilot.marked:
		var goal:=project(pilot.mark_x,pilot.mark_z)
		var d:=goal-home_pt
		if d.length()>14.:
			var direction:=d.normalized()
			# Restrict dash count to the part of the line on the chart,
			# even if the camera was zoomed in after a very long passage.
			var t0:=maxf(0.,(plot_center-home_pt).dot(direction)-region.size.length()*.6)
			var t1:=minf(d.length(),(plot_center-home_pt).dot(direction)+region.size.length()*.6)
			if t1>t0:draw_dashed_line(home_pt+direction*t0,home_pt+direction*t1,GOLD,2.,10.,false,true)
		if region.grow(-12.).has_point(goal):
			draw_circle(goal,10.,INK,true,-1,true)
			draw_arc(goal,10.,0.,TAU,32,GOLD,2.,true)
			draw_circle(goal,4.,GOLD,true,-1,true)
			if goal.distance_to(home_pt)>48.:_badge(goal+Vector2(0,-35.),_distance(pilot.vector_to(nav).length()),GOLD)
	if not region.grow(-20.).has_point(home_pt):return
	var f:=Vector2(nav.fwd)
	var nrm:=f.orthogonal()
	var radius:=clampf(_pitch*NM/scale_m,105.,170.)
	draw_arc(home_pt,radius,0.,TAU,180,Color(PALE,.21),1.,true)
	for k in 36:
		var tick:=Vector2.UP.rotated(k*TAU/36.)
		_line(home_pt+tick*radius,home_pt+tick*(radius-(9. if k%9==0 else 4.)),Color(PALE,.45))
	var ground:Vector2=nav.ground_velocity
	if ground.length()>.2:
		var v:=ground.normalized()*maxf(35.,minf(ground.length()*90./scale_m,radius))
		_line(home_pt,home_pt+v,Color(MINT,.78),2.)
		draw_circle(home_pt+v,2.6,MINT,true,-1,true)
	_line(home_pt+f*15.,home_pt+f*69.,GOLD,1.35)
	draw_circle(home_pt,20.,Color(INK,.91),true,-1,true)
	draw_arc(home_pt,20.,0.,TAU,60,GOLD,1.15,true)
	draw_colored_polygon(PackedVector2Array([home_pt+f*15.,home_pt-f*10.+nrm*8.5,home_pt-f*6.,home_pt-f*10.-nrm*8.5]),GOLD)
	if home_pt.distance_to(_pointer)>120.:
		_badge(home_pt+Vector2(0.,48.),"АВРОРА   ·   "+_degrees(nav.heading),TEXT)

func _badge(p:Vector2,text:String,color:=TEXT)->void:
	var w:=_width(text,14,true)+24.
	p=p.clamp(region.position+Vector2(w*.5+8.,20.),region.end-Vector2(w*.5+8.,20.))
	draw_rect(Rect2(p-Vector2(w*.5,15.),Vector2(w,30.)),Color(INK,.92))
	_text(p+Vector2(0,5),text,14,color,true,.5)

func _panel()->void:
	var edge:=region.end.x
	var x:=edge+32.
	var r:=size.x-32.
	var y:=100.
	var c=nav.climate
	draw_rect(Rect2(edge,0,SIDEBAR,size.y),RAIL)
	_line(Vector2(edge,0),Vector2(edge,size.y),THREAD)
	_caps(Vector2(x,42),"ВАХТОВИЙ ЖУРНАЛ",GOLD)
	_text(Vector2(r,44),sun_clock.clock_text(),22,TEXT,true,1.)
	_line(Vector2(x,73),Vector2(r,73))
	_caps(Vector2(x,y+4),"КУРС")
	_caps(Vector2(x+136,y+4),"У ВОДІ")
	_caps(Vector2(r-95,y+4),"НАД ДНОМ")
	_text(Vector2(x,y+39),_degrees(nav.heading),25,TEXT,true)
	_text(Vector2(x+136,y+39),_speed(nav.speed),20,TEXT,true)
	_text(Vector2(r,y+39),_speed(nav.ground_velocity.length()),20,MINT,true,1.)
	_text(Vector2(x,y+73),"Шлях від початку",16,LIGHT)
	_text(Vector2(r,y+73),_distance(nav.miles*NM),16,TEXT,true,1.)
	_text(Vector2(x,y+102),"Течія",16,LIGHT)
	var flow:Vector2=c.current
	_text(Vector2(r,y+102),_degrees(atan2(flow.x,-flow.y))+"    "+_speed(flow.length()),16,TEXT,true,1.)
	_line(Vector2(x,y+129),Vector2(r,y+129))
	_caps(Vector2(x,y+166),"ПУНКТ ПРИЗНАЧЕННЯ",GOLD)
	if pilot.marked:
		var dist:float=pilot.vector_to(nav).length()
		_text(Vector2(x,y+200),_degrees(pilot.bearing_to(nav))+"     "+_distance(dist),24,GOLD,true)
		_text(Vector2(x,y+236),pilot.description(),16,LIGHT)
		_button(_clear,"Прибрати")
	else:
		_text(Vector2(x,y+200),"Оберіть точку на карті",21,TEXT,true)
		_text(Vector2(x,y+236),pilot.description()+"   ·   "+_degrees(pilot.holding if pilot.active else nav.heading),16,LIGHT)
	_line(Vector2(x,y+263),Vector2(r,y+263))
	_caps(Vector2(x,y+300),"ПОГОДА")
	var tendency:float=c.tendency
	var trend:=" ↑" if tendency>.45 else " ↓" if tendency<-.45 else ""
	_text(Vector2(r,y+302),_fmt(c.pressure)+" гПа"+trend,17,PALE,true,1.)
	_text(Vector2(x,y+338),c.description(),23,TEXT,true)
	_text(Vector2(r,y+338),_fmt(nav.wind)+" м/с",17,TEXT,true,1.)
	_text(Vector2(x,y+370),"Вітер з "+_degrees(nav.wind_dir+PI),16,LIGHT)
	_text(Vector2(r,y+370),"За Бофортом  "+str(_beaufort(nav.wind))+" б.",15,LIGHT,false,1.)
	_line(Vector2(x,y+396),Vector2(r,y+396))
	_caps(Vector2(x,y+432),"ПРОГНОЗ ЗА КУРСОМ" if c.auto_weather else "СТАЛА ПОГОДА")
	if c.auto_weather:
		for i in 3:
			var t:float=[30.,60.,120.][i]
			var p:=Climate.prediction(nav.absolute_x()+nav.ground_velocity.x*t,nav.absolute_z()+nav.ground_velocity.y*t,nav.time+t)
			var desc:="Шквал" if p.rain>.67 else "Дощ" if p.rain>.17 else "Туман" if p.fog>.5 else "Хмарно" if p.cloud>.22 else "Ясно"
			var row:=y+465.+i*28.
			_text(Vector2(x,row),"+%d с"%roundi(t),16,LIGHT)
			_text(Vector2(x+97,row),desc,16,GOLD if p.rain>.5 else TEXT)
			_text(Vector2(r,row),_fmt(p.wind)+" м/с",16,PALE,true,1.)
	else:
		_text(Vector2(x,y+468),"Прогноз доступний під час зміни погоди.",15,LIGHT)
		_text(Vector2(x,y+503),"4    Увімкнути погодні фронти",16,GOLD,true)
	_line(Vector2(x,y+550),Vector2(r,y+550))
	_caps(Vector2(x,y+585),"СПОСТЕРЕЖЕННЯ")
	var count:int=life.seen.size()
	if not count:_text(Vector2(x,y+621),"Спостерігайте за поверхнею моря",15,LIGHT)
	var rows:=clampi(floori((_bar.position.y-y-610.)/27.),0,6)
	for i in mini(rows,count):
		var item:Dictionary=life.seen[count-1-i]
		var at:=y+618+i*27.
		_text(Vector2(x,at),item.time,15,SOFT)
		_text(Vector2(x+74,at),item.name,15,TEXT)
		_text(Vector2(r,at),"%03d°"%item.bearing,15,MINT,true,1.)
	var cover:=_bar.has_point(_pointer)
	draw_rect(_bar,Color("ffdfac") if cover else GOLD)
	var key:="Y" if _controller else "P"
	var label:="Вимкнути автокермо" if pilot.active else "Іти до точки" if pilot.marked else "Утримувати курс"
	_text(_bar.get_center()+Vector2(0,6),key+"     "+label,17,INK,true,.5)

func _beaufort(speed:float)->int:
	var scale:=0
	for cut in [.3,1.6,3.4,5.5,8.,10.8,13.9,17.2,20.8,24.5,28.5,32.7]:
		if speed<cut:return scale
		scale+=1
	return scale

func _overlay()->void:
	draw_rect(Rect2(0.,0.,region.size.x,BAR),INK)
	draw_rect(Rect2(0.,region.end.y,region.size.x,FOOT),INK)
	_line(Vector2(0.,BAR),Vector2(region.end.x,BAR))
	_line(Vector2(0.,region.end.y),region.end)
	_text(Vector2(35,57),"Карта переходу",31,TEXT,true)
	if region.size.x>990.:
		_text(Vector2(336,54),"АВРОРА    /    ДЕНЬ %02d"%(sun_clock.days+1),14,SOFT,true)
	_button(_layer,("R3" if _controller else "L")+"   "+LAYERS[field],true)
	_button(_home,"До судна",follow)
	_button(_exit,"B    Назад" if _controller else "Tab   Назад")
	var centre_y:=region.end.y+FOOT*.5
	var scale_len:=_pitch*NM/scale_m
	var unit:=_distance(_pitch*NM)
	var bar:=Vector2(36.,centre_y+9.)
	for i in 4:
		draw_rect(Rect2(bar+Vector2(float(i)*scale_len*.25,0.),Vector2(scale_len*.25,5.)),PALE if i%2==0 else SOFT)
	_line(bar-Vector2(0,4),bar+Vector2(0,6),PALE)
	_line(bar+Vector2(scale_len,-4),bar+Vector2(scale_len,6),PALE)
	_text(bar-Vector2(0,11),unit,14,LIGHT,true)
	var msg:="A  Точка      X  Прибрати      RS  Зсув      LB / RB  Масштаб      L3  До судна" if _controller else "ЛКМ  Точка      Перетягування  Зсув      ПКМ  Прибрати      Колесо  Масштаб"
	if not _controller and region.size.x>1160.:msg+="      F5  Зберегти      F9  Завантажити"
	if region.size.x>960.:_text(Vector2(region.end.x-34.,centre_y+6.),msg,15,LIGHT,false,1.)
	var base:=Vector2(35,region.end.y-37)
	var note:="Вітер   ·   куди дме" if field==0 else "Напрям течії" if field==1 else "Слід шхуни"
	var suffix:="     Ізобари, гПа" if nav.climate.auto_weather and height_m<12500. else ""
	var tw:=_width(note+suffix,14)+31.
	draw_rect(Rect2(base-Vector2(10.,22.),Vector2(tw,33.)),Color(INK,.76))
	_text(base,note+suffix,14,PALE)
	_rose(Vector2(90.,BAR+91.))

func _cursor()->void:
	if not region.grow(-7.).has_point(_pointer) or _drag and _moved:return
	var delta:=(_pointer-plot_center)*scale_m
	var line:=Vector2(center_x-nav.absolute_x(),center_z-nav.absolute_z())+delta
	for i in 4:
		var dir:=Vector2.RIGHT.rotated(PI*.5*i)
		_line(_pointer+dir*6.,_pointer+dir*15.,GOLD,1.6)
	draw_arc(_pointer,3.,0.,TAU,24,GOLD,1.,true)
	var tag:=_degrees(atan2(line.x,-line.y))+"    "+_distance(line.length())
	var off:=Vector2(-93. if _pointer.x>region.end.x-182. else 93.,-28. if _pointer.y>BAR+50. else 28.)
	_badge(_pointer+off,tag)

func _draw()->void:
	if not visible or region.size.y<=0:return
	_ticks()
	_field()
	_track()
	_overlay()
	_cursor()
	_panel()
