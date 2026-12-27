extends CanvasLayer

## The ship and horizon stay unobstructed. The menu is composited after the
## camera pass, so changing render resolution never resamples the instruments.
signal command(action: String)

var _face: InstrumentFace

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	_face = InstrumentFace.new()
	add_child(_face)
	_face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_face.request.connect(func(key: String) -> void: command.emit(key))

func status(text:String)->void:
	_face.message=text
	_face.message_at=_face._seconds()
	_face.queue_redraw()

func display_state(state: Dictionary) -> void:
	_face.display(state)


class InstrumentFace extends Control:
	signal request(action: String)

	const REGULAR := preload("res://art/NotoSans.ttf")
	const BOLD := preload("res://art/NotoSansBold.ttf")
	const PAD := preload("res://code/controls.gd")
	const MENU_KEYS := {
		JOY_BUTTON_DPAD_UP: KEY_UP, JOY_BUTTON_DPAD_DOWN: KEY_DOWN,
		JOY_BUTTON_DPAD_LEFT: KEY_LEFT, JOY_BUTTON_DPAD_RIGHT: KEY_RIGHT,
		JOY_BUTTON_A: KEY_ENTER, JOY_BUTTON_B: KEY_ESCAPE, JOY_BUTTON_START: KEY_ESCAPE
	}
	const KEYS := [["На палубу", "E"], ["Прилади", "H"], ["Пауза", "Esc"], ["Камера", "C"], ["Хвилі", "3", "2", "1"],
		["Вітрила", "S", "W"], ["Кермо", "D", "A"]]
	const PAD_KEYS := [["На палубу", "B+A"], ["Прилади", "X"], ["Пауза", "Start"], ["Камера", "Y"], ["Огляд", "RS"],
		["Вітрила", "LT", "RT"], ["Кермо", "LS"]]
	const BONE := Color("fff9e9")
	const GOLD := Color("ffd18c")
	const LIGHT := Color("bcced0")
	const EDGE := Color(0.69, 0.82, 0.83, 0.23)
	const DARK := Color("0b202d")
	const OCEAN := ["Легкий вітер", "Свіжий вітер", "Шторм"]
	const LIGHTING := ["Світанок", "День", "Захід сонця", "Місячна ніч"]
	const CAMERAS := ["Зовнішня", "З носа", "Від штурвала"]
	const QUALITY := ["Економна", "Збалансована", "Висока"]
	const STANDARD_ITEMS := ["resume", "weather0", "weather1", "weather2", "light", "camera",
		"quality", "mute", "fullscreen", "save", "load", "reset", "quit"]
	const CONFIRM_ITEMS := ["load_cancel", "load_confirm"]
	# Only selectable, drawn items live in this model. In particular, a sound
	# boat must not have an invisible repair selection between Reset and Quit.
	var ITEMS: Array = STANDARD_ITEMS.duplicate()
	const PANEL_WIDTH := 570.0
	const MARGIN := 43.0
	const INNER := PANEL_WIDTH - MARGIN * 2.0

	var state: Dictionary = {}
	var menu := false
	var confirming_load := false
	var window_focused := true
	var next_gauge_draw := 0.0
	var hint_until := INF
	var gamepad := false
	var pad_device := -1
	var stick_latched := false
	var message := ""
	var message_at := -30.0
	var zones := {}
	var choice := 0
	var held := -1
	var bottom_gradient: GradientTexture1D
	var side_gradient: GradientTexture1D

	func _ready() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		bottom_gradient = _gradient(Color(0.009, 0.031, 0.052, 0.63))
		side_gradient = _gradient(Color(0.008, 0.026, 0.051, 0.59))
		RenderingServer.frame_post_draw.connect(_first_frame, CONNECT_ONE_SHOT)
		Input.joy_connection_changed.connect(_joy_connection)

	func _first_frame() -> void:
		# Shader compilation can occupy the whole first draw on a new GPU.
		hint_until = _seconds() + 11.0
		queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
			window_focused = false
			held = -1
			if confirming_load:
				choice = 0 # A/Enter on return may only cancel, never replace a voyage.
				queue_redraw()
		elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
			window_focused = true

	func _joy_connection(id: int, connected: bool) -> void:
		if not connected and pad_device == id:
			pad_device = -1
			_set_gamepad(false)

	func _left_stick() -> Vector2:
		if pad_device < 0: return Vector2.ZERO
		return Vector2(Input.get_joy_axis(pad_device, JOY_AXIS_LEFT_X),
			Input.get_joy_axis(pad_device, JOY_AXIS_LEFT_Y))

	func _set_gamepad(enabled: bool) -> void:
		if gamepad == enabled: return
		gamepad = enabled
		if enabled and confirming_load:
			choice = 0 # Do not inherit a pointer selection on the destructive button.
		stick_latched = false
		held = -1
		hint_until = maxf(hint_until, _seconds() + 7.)
		queue_redraw()

	func _gradient(c: Color) -> GradientTexture1D:
		var g := Gradient.new()
		g.set_color(0, c)
		g.set_color(1, Color(c, 0.0))
		g.add_point(0.42, Color(c, c.a * 0.45))
		var tex := GradientTexture1D.new()
		tex.gradient = g
		return tex

	func _seconds() -> float:
		return Time.get_ticks_msec() / 1000.0

	func display(next: Dictionary) -> void:
		var now := _seconds()
		var show_menu := bool(next.paused)
		if next.get("walking",false)!=state.get("walking",false):
			hint_until=now+7.
		if not state.is_empty() and not show_menu and not menu and not next.hidden:
			var msg := ""
			if state.get("walking",false)!=next.get("walking",false):
				msg = "На палубі" if next.walking else "Біля штурвала"
			elif next.get("watching",false)!=state.get("watching",false):
				msg = "" if next.get("watching",false) else "Назад до шхуни"
			elif next.get("pilot",false)!=state.get("pilot",false):
				msg = "Автокермо   ·   "+next.mode_text if next.pilot else next.mode_text
			elif next.get("auto_weather",false)!=state.get("auto_weather",false) or next.get("fog",false)!=state.get("fog",false) or state.weather != next.weather:
				msg = "Погодні фронти" if next.get("auto_weather",false) else "Морський туман" if next.get("fog",false) else OCEAN[next.weather]
			elif state.get("dynamic",false)!=next.get("dynamic",false) or state.light!=next.light and not next.get("dynamic",false):
				msg = "Зміна доби" if next.get("dynamic",false) else LIGHTING[next.light]
			elif state.camera != next.camera:
				msg = "Камера  ·  " + CAMERAS[next.camera]
			elif state.get("horizon",false) != next.get("horizon",false):
				msg = "Рівний горизонт" if next.horizon else "Рух палуби"
			elif state.get("helm",{}).get("manual_sheet",false) != next.get("helm",{}).get("manual_sheet",false):
				msg = "Шкоти: вручну" if next.helm.manual_sheet else "Шкоти: автоматично"
			elif state.quality != next.quality:
				msg = "Графіка  ·  " + QUALITY[next.quality]
			elif state.muted != next.muted:
				msg = "Звук вимкнено" if next.muted else "Звук увімкнено"
			if not msg.is_empty():
				message = msg
				message_at = now
		var changed:bool = state.is_empty() or menu != show_menu or state.get("helm",{}).get("manual_sheet",false) != next.get("helm",{}).get("manual_sheet",false)
		# Button commands are discrete, not readings. Never delay a camera,
		# weather, light, mute or quality change behind the 30Hz gauge rate.
		if not state.is_empty():
			for key in ["hidden","camera","light","weather","quality","muted","horizon","walking","wheel_reach","dynamic","auto_weather","fog","pilot","watching","subject","glimpse"]:
				if state.get(key) != next.get(key):
					changed = true
					break
		if menu != show_menu:
			menu = show_menu
			confirming_load = false
			ITEMS = STANDARD_ITEMS.duplicate()
			mouse_filter = MOUSE_FILTER_STOP if menu else MOUSE_FILTER_IGNORE
			mouse_default_cursor_shape = CURSOR_ARROW
			held = -1
			# A turn in progress must not select a menu item on entry.
			stick_latched = menu and _left_stick().length() >= .35
			choice = 0
			zones.clear()
			message_at = -30.0
			if not menu:
				hint_until = maxf(hint_until, now + 5.0)
		visible = menu or not bool(next.hidden)
		# The horizon and vessel render at full framerate. Rebuild the compass
		# and text draw list at instrument rate; hidden means no canvas overdraw.
		if not visible:
			state = next.duplicate()
			return
		if not menu and not changed and now < next_gauge_draw:
			return
		state = next.duplicate()
		_sync_menu_items()
		next_gauge_draw = now + 1.0 / 30.0
		queue_redraw()

	func _area(i: int) -> Rect2:
		return zones.get(ITEMS[i], Rect2())

	func _item_at(p: Vector2) -> int:
		for i in ITEMS.size():
			if _area(i).has_point(p):
				return i
		return -1

	func _gui_input(e: InputEvent) -> void:
		if not menu or not window_focused:
			return
		if e is InputEventMouseMotion:
			if gamepad: return
			var i := _item_at(e.position)
			if i >= 0:
				choice = i
			mouse_default_cursor_shape = CURSOR_POINTING_HAND if i >= 0 else CURSOR_ARROW
			queue_redraw()
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			var target := _item_at(e.position)
			if e.pressed:
				held = target
				if target >= 0:
					choice = target
			else:
				var hit := held
				held = -1
				if hit == target and hit >= 0:
					_activate(ITEMS[hit])
			accept_event()
			queue_redraw()

	func _input(e: InputEvent) -> void:
		if menu and not window_focused:
			get_viewport().set_input_as_handled()
			return
		if PAD.intentional(e):
			pad_device = e.device
			_set_gamepad(true)
		elif (e is InputEventKey or e is InputEventMouseButton) and e.pressed:
			_set_gamepad(false)
		elif e is InputEventMouseMotion and e.relative.length_squared() > 9.0:
			if menu or e.button_mask != 0:
				_set_gamepad(false)
		if not menu: return
		if e is InputEventJoypadButton:
			get_viewport().set_input_as_handled()
			if e.pressed:
				_menu_key(MENU_KEYS.get(e.button_index, KEY_NONE), false, true)
			return
		if e is InputEventJoypadMotion:
			if e.device != pad_device or e.axis not in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]: return
			var stick := _left_stick()
			if stick.length() < .35:
				stick_latched = false
			elif stick.length() > .73 and not stick_latched:
				stick_latched = true
				if absf(stick.x) > absf(stick.y):
					_menu_key(KEY_RIGHT if stick.x > 0. else KEY_LEFT, false, true)
				else:
					_menu_key(KEY_DOWN if stick.y > 0. else KEY_UP, false, true)
			return
		if e is InputEventKey and e.pressed and not e.meta_pressed:
			_menu_key(e.physical_keycode if e.physical_keycode else e.keycode, e.echo, false)

	func _repair_available()->bool:
		var d:Dictionary=state.get("damage",{})
		return not d.is_empty() and (minf(d.sail,minf(d.rudder,d.hull))<.999 or d.flood>.001)

	func _sync_menu_items()->void:
		if confirming_load:return
		var available:=_repair_available()
		if available==ITEMS.has("repair"):return
		var selected:String=ITEMS[choice]
		held=-1 # a button-down belongs to the old item set, never a different row
		if available:
			ITEMS.insert(ITEMS.find("quit"),"repair")
		else:
			ITEMS.erase("repair")
			zones.erase("repair")
		# After repair keep selection on the adjacent, benign Reset Camera row;
		# never put it on Quit where repeated A/Enter might exit the game.
		choice=ITEMS.find("reset" if selected=="repair" else selected)

	func _load_dialog(open: bool) -> void:
		confirming_load = open
		held = -1
		zones.clear() # Old mouse-downs/positions cannot click through between pages.
		ITEMS = CONFIRM_ITEMS.duplicate() if open else STANDARD_ITEMS.duplicate()
		choice = 0 if open else ITEMS.find("load")
		_sync_menu_items()
		mouse_default_cursor_shape = CURSOR_ARROW
		queue_redraw()

	func _activate(item: String) -> void:
		match item:
			"load": _load_dialog(true)
			"load_cancel": _load_dialog(false)
			"load_confirm":
				_load_dialog(false)
				request.emit("pause_load")
			_: request.emit(item)

	func _menu_key(key: int, echo: bool, from_pad: bool) -> void:
		if confirming_load:
			match key:
				KEY_ESCAPE: _load_dialog(false)
				KEY_RIGHT, KEY_DOWN: choice = 1
				KEY_LEFT, KEY_UP: choice = 0
				KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
					if not echo: _activate(ITEMS[choice])
				_: pass # In particular F9 cannot confirm itself.
			get_viewport().set_input_as_handled()
			queue_redraw()
			return
		match key:
			KEY_ESCAPE:
				if not from_pad: return # Handled by the scene.
				request.emit("resume")
			KEY_UP:
				choice = 0 if choice >= 1 and choice <= 3 else posmod(choice - 1, ITEMS.size())
				if choice == 3:
					choice = 1 + int(state.weather)
			KEY_DOWN:
				if choice == 0:
					choice = 1 + int(state.weather)
				elif choice <= 3:
					choice = 4
				else:
					choice = (choice + 1) % ITEMS.size()
			KEY_RIGHT, KEY_LEFT:
				if ITEMS[choice] in ["save", "load"]:
					choice = ITEMS.find("load" if key == KEY_RIGHT else "save")
				elif choice >= 1 and choice <= 3:
					choice = 1 + posmod(choice - 1 + (1 if key == KEY_RIGHT else -1), 3)
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				if not echo:
					_activate(ITEMS[choice])
			KEY_F5, KEY_F9:
				if not echo: _activate("save" if key == KEY_F5 else "load")
			_:
				return
		get_viewport().set_input_as_handled()
		queue_redraw()

	func _width(s: String, px: int, bold := false) -> float:
		var font := BOLD if bold else REGULAR
		return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x

	# Text anchors are baseline positions. 0 = left, 0.5 = middle, 1 = right.
	func _text(x: float, y: float, s: String, px: int, c: Color = BONE,
			bold := false, anchor := 0.0, shadow := false) -> void:
		var f := BOLD if bold else REGULAR
		var p := Vector2(roundf(x - anchor * _width(s, px, bold)), roundf(y))
		if shadow:
			draw_string(f, p + Vector2(0, 2), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0.005, 0.02, 0.04, c.a * 0.65))
		draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, c)

	func _caps(x: float, y: float, s: String, c: Color = LIGHT) -> void:
		for letter in s:
			_text(x, y, letter, 12, c, true)
			x += _width(letter, 12, true) + 1.7

	func _stroke(p: Vector2, q: Vector2, color: Color, w := 1.3) -> void:
		draw_line(p, q, color, w, true)

	func _key(x: float, y: float, s: String, strength := 1.0, key_width := 28.0, bright := false) -> void:
		var rect := Rect2(x, y, key_width, 26)
		var key_color := GOLD if bright else BONE
		var fill := Color(0.025, 0.075, 0.104, strength * 0.41)
		var edge := Color(key_color, 0.53 * strength)
		if gamepad and s in ["A", "B", "X", "Y", "LS", "RS"]:
			draw_circle(rect.get_center(), 13, fill, true, -1, true)
			draw_circle(rect.get_center(), 13, edge, false, 1.2, true)
		else:
			draw_rect(rect, fill)
			draw_rect(rect, edge, false, 1.0, true)
		_text(x + key_width * 0.5, y + 18, s, 14, Color(key_color, strength), true, 0.5)

	# In the simulation wind_dir is where the air travels. A helm vane points
	# into the apparent wind: subtract the vessel velocity, then reverse.
	# Screen space uses starboard +X and ahead -Y.
	func _wind_from() -> Vector2:
		var helm: Dictionary = state.get("helm", {})
		if helm.has("wind_from"):
			return helm.wind_from
		var relative := float(state.wind_dir) - float(state.heading)
		var breeze := float(state.wind)
		return Vector2(-sin(relative) * breeze, cos(relative) * breeze - float(state.speed))

	func _compass(center: Vector2, wind_from: Vector2) -> void:
		var heading := float(state.heading)
		draw_circle(center, 53, Color(0.017, 0.05, 0.073, 0.20), true, -1, true)
		draw_arc(center, 53, 0, TAU, 144, Color(BONE, 0.65), 1.1, true)
		for i in 72:
			var a := i * TAU / 72.0 - heading
			var d := Vector2(sin(a), -cos(a))
			var length := 10.0 if i % 9 == 0 else (6.0 if i % 3 == 0 else 3.3)
			_stroke(center + d * 50, center + d * (50 - length), Color(BONE, 0.92 if i % 3 == 0 else 0.48), 1.8 if i % 9 == 0 else 1.0)
		var north := Vector2(-sin(heading), -cos(heading))
		var perp := north.orthogonal()
		draw_colored_polygon(PackedVector2Array([center + north * 51, center + north * 41 + perp * 3.6, center + north * 41 - perp * 3.6]), BONE)
		_stroke(center + Vector2(0, -63), center + Vector2(0, -41), BONE, 2.1)
		if wind_from.length_squared() > 0.0625:
			var tip := wind_from.normalized()
			var wing := tip.orthogonal()
			draw_colored_polygon(PackedVector2Array([center + tip * 64, center + tip * 50 + wing * 5,
					center + tip * 53, center + tip * 50 - wing * 5]), GOLD)
		_text(center.x, center.y - 5, "КУРС", 11, Color(BONE, 0.83), true, 0.5)
		_text(center.x + 3, center.y + 21, "%03d°" % posmod(roundi(rad_to_deg(heading)), 360), 23, BONE, true, 0.5, true)

	func _reading(x: float, y: float, title: String, value: String, unit: String) -> void:
		_caps(x, y - 14, title, Color(BONE, 0.87))
		_text(x, y + 25, value, 30, BONE, true, 0, true)
		_text(x + 8 + _width(value, 30, true), y + 24, unit, 16, BONE, false, 0, true)

	func _format(n: float, digits := 1) -> String:
		return ("%.*f" % [digits, n]).replace(".", ",")

	func _shortcuts(now: float) -> void:
		var elapsed := now - message_at
		var x := size.x - 42
		var y := size.y - 65
		if elapsed < 2.4:
			var opacity := clampf(minf(elapsed / 0.15, (2.4 - elapsed) / 0.4), 0.0, 1.0)
			_text(x, y - 54 if size.x < 1540.0 else y + 19, message, 19, Color(BONE, opacity), true, 1, true)
			return
		var alpha := clampf((hint_until - now) * 1.4, 0.0, 1.0)
		var glimpse:String=state.get("glimpse","")
		if not glimpse.is_empty():
			var hint:="B + X" if gamepad else "F"
			_text(x,y-39,glimpse+"     "+hint+"   Спостерігати",17,GOLD,true,1.,true)
		elif alpha>.005:
			var intro:="LS  Кермо     RT / LT  Вітрила     Y  Камера     Start  Пауза" if gamepad else "A / D  Кермо     W / S  Вітрила     C  Камера     E  Палуба     Esc  Пауза"
			_text(x,y-39,intro,15,Color(BONE,alpha),false,1.,true)
		var station:String=state.get("clock","")+"      "+str(state.get("weather_name",""))+"     "+str(roundi(state.get("pressure",1013.)))+" гПа"
		_text(x,y-5,station,18,BONE,true,1.,true)
		var chart_key:="Back   Карта" if gamepad else "Tab   Карта"
		var note:="B + X   Тварини" if gamepad else "P   Автокермо      F   Тварини"
		if state.get("pilot",false):
			note=state.mode_text+"   %03d°"%posmod(roundi(rad_to_deg(state.ordered)),360)
		_text(x,y+26,chart_key+"       "+note,15,GOLD if state.get("pilot",false) else LIGHT,false,1.,true)

	func _viewing()->void:
		draw_set_transform(Vector2(0, size.y), -PI * 0.5)
		draw_texture_rect(bottom_gradient, Rect2(0, 0, 141, size.x), false)
		draw_set_transform(Vector2.ZERO)
		_text(43,size.y-59,state.subject,28,BONE,true,0.,true)
		_text(43,size.y-29,"%d м від шхуни     ·     "%roundi(state.distance_m)+state.clock,16,LIGHT,false,0.,true)
		var note:="RS   Ракурс      LB / RB   Масштаб      B + Y   Далі      B + X   Назад" if gamepad else "Миша   Ракурс      G   Далі      F   Назад"
		_text(size.x-43,size.y-41,note,16,BONE,true,1.,true)

	func _helm_strip(y: float, helm: Dictionary) -> void:
		# Place all three lines directly below their corresponding numerals.
		# Positive helm means starboard; carry angle and side in text as well.
		var rud := float(helm.rudder)
		var rtl := "прямо" if absf(rud) < .04 else (("праворуч" if rud > 0. else "ліворуч"))
		var middle := Vector2(194, y + 34)
		_stroke(middle-Vector2(32,0),middle+Vector2(32,0),Color(LIGHT,.55),1.)
		_stroke(middle-Vector2(0,2),middle+Vector2(0,2),LIGHT,1.)
		var mark := middle+Vector2(rud*32,0)
		_stroke(mark-Vector2(0,3),mark+Vector2(0,3),GOLD,2.4)
		_text(160, y + 54, "Кермо: " + rtl, 13, LIGHT, false, 0, true)
		var angle := float(helm.angle)
		var side_name := "праворуч" if angle > 0. else "ліворуч"
		var degree := roundi(absf(rad_to_deg(angle)))
		var direction := "%d° · %s" % [degree,side_name] if degree > 3 and degree < 177 else ("У ніс" if degree <= 3 else "У корму")
		_text(299, y + 48, direction, 15, LIGHT, false, 0, true)
		var label := "Наповнені"
		if float(helm.canvas) < .045:
			label = "Прибрані"
		elif bool(helm.get("luff",false)) and not bool(helm.backed):
			label = "Заполіскують"
		elif bool(helm.get("stall",false)) and not bool(helm.backed):
			label = "Зрив потоку"
		elif absf(angle) < .49 and float(helm.load) < .78:
			label = "Заполіскують"
		elif bool(helm.backed):
			label = "Гік переходить"
		elif float(helm.load) < .76:
			label = "Набирають вітер"
		_text(480, y + 48, label, 15, GOLD if label in ["Заполіскують","Зрив потоку"] else LIGHT, false, 0, true)
		var manual := bool(helm.get("manual_sheet",false))
		var sheet_hint := "Шкоти: авто  ·  L3" if gamepad else "Шкоти: авто  ·  V"
		if manual:
			sheet_hint = "Гік %d° / ліміт %d°   ·   %s" % [roundi(rad_to_deg(helm.boom_angle)),
				roundi(rad_to_deg(helm.sheet_limit)), "B + ↑/↓" if gamepad else "J / K"]
		_text(480, y + 67, sheet_hint, 13, GOLD if manual else LIGHT, false, 0, true)

	func _instruments() -> void:
		var d:Dictionary=state.get("damage",{})
		if not d.is_empty() and int(d.stage)>0:
			var info:="Вітрила %d%%   ·   Кермо %d%%   ·   Корпус %d%%"%[roundi(d.sail*100.),roundi(d.rudder*100.),roundi(d.hull*100.)]
			if d.flood>=.005: info+="   ·   Затоплення %d%%"%roundi(d.flood*100.)
			draw_rect(Rect2(25,24,28+_width(info,14,true),36),Color(DARK,.86))
			_text(39,47,info,14,GOLD,true)
		# Walking leaves the helm. No full instrument panel follows the crew
		# down the side deck. The wheel interaction reappears only within reach.
		if state.get("watching",false):
			_viewing()
			return
		if state.get("walking",false):
			var at_helm:bool=state.get("wheel_reach",false)
			if at_helm or _seconds()<hint_until:
				var keys:="LS: крок  ·  RS: огляд" if gamepad else "WASD: крок  ·  Миша: огляд"
				var grab:="B + A" if gamepad else "E"
				var hint:=keys+"   ·   "+(grab+": взяти штурвал" if at_helm else "До штурвала треба підійти")
				var w:=_width(hint,15,true)
				draw_rect(Rect2(25,size.y-65,w+28,38),Color(DARK,.75))
				_text(39,size.y-41,hint,15,BONE,true)
			return
		draw_set_transform(Vector2(0, size.y), -PI * 0.5)
		draw_texture_rect(bottom_gradient, Rect2(0, 0, 158, size.x), false)
		draw_set_transform(Vector2.ZERO)
		var y := size.y - 76
		var wind_from := _wind_from()
		_compass(Vector2(83, y), wind_from)
		_reading(160, y, "ХІД", _format(float(state.speed) * 1.9438445), "вуз.")
		_reading(299, y, "ВИМПЕЛЬНИЙ ВІТЕР", _format(wind_from.length()), "м/с")
		var helm: Dictionary = state.get("helm", {})
		_reading(480, y, "ВІТРИЛА", str(roundi(float(helm.get("canvas",state.trim)) * 100.0)), "%")
		if not helm.is_empty():
			_helm_strip(y,helm)
		_shortcuts(_seconds())

	func _emblem(origin: Vector2) -> void:
		var lines := [
			[Vector2(0, 36), Vector2(43, 36), Vector2(37, 41), Vector2(6, 41), Vector2(0, 36)],
			[Vector2(16, 32), Vector2(16, 1), Vector2(3, 32), Vector2(16, 32)],
			[Vector2(21, 32), Vector2(21, 13), Vector2(31, 18), Vector2(39, 32), Vector2(21, 32)],
			[Vector2(21, 8), Vector2(36, 17), Vector2(21, 5)]
		]
		for points in lines:
			for i in range(1, points.size()):
				_stroke(origin + points[i - 1], origin + points[i], GOLD, 1.6)

	func _row(top: float, key: String, icon: String, title: String, value: String) -> void:
		var area := Rect2(MARGIN, top, INNER, 44)
		zones[key] = area
		var selected: bool = ITEMS[choice] == key
		if selected:
			draw_rect(area, Color(GOLD, 0.15 if held == choice else 0.078))
			draw_rect(Rect2(MARGIN, top + 5, 2, 34), GOLD)
		if gamepad:
			if selected:
				_key(MARGIN + 12, top + 9, "A", 1., 51, true)
			else:
				draw_circle(Vector2(MARGIN + 37, top + 22), 2.5, EDGE, true, -1, true)
		else:
			_key(MARGIN + 12, top + 9, icon, 0.85, 51, selected)
		_text(MARGIN + 81, top + 28, title, 17, BONE)
		var x := PANEL_WIDTH - MARGIN - 16.0
		if not value.is_empty():
			_text(x - 20, top + 28, value, 16, GOLD if selected else LIGHT, false, 1)
			_stroke(Vector2(x - 5, top + 20), Vector2(x, top + 25), LIGHT)
			_stroke(Vector2(x, top + 25), Vector2(x - 5, top + 30), LIGHT)
		_stroke(area.end, Vector2(MARGIN, top + 44), EDGE, 1)

	func _checkpoint_button(key: String, label: String, area: Rect2) -> void:
		zones[key] = area
		var selected: bool = ITEMS[choice] == key
		draw_rect(area, Color(GOLD, .18 if selected else .05))
		draw_rect(area, GOLD if selected else EDGE, false, 1.)
		_text(area.get_center().x, area.get_center().y + 6, label, 17, GOLD if selected else BONE, selected, .5)

	func _confirmation_panel() -> void:
		# Keep confirmation away from the Load row: even a rapid double-click
		# on its top edge must not hit the newly opened destructive action.
		var top := roundf(size.y * .5) - 139.
		_caps(MARGIN, top, "ЗБЕРЕЖЕНИЙ ПЕРЕХІД", GOLD)
		_text(MARGIN, top + 47, "Завантажити перехід?", 31, BONE, true)
		_text(MARGIN, top + 86, "Незбережені зміни цього плавання буде втрачено.", 17, LIGHT)
		var w := (INNER - 10.) * .5
		_checkpoint_button("load_cancel", "Скасувати", Rect2(MARGIN, top + 117, w, 51))
		_checkpoint_button("load_confirm", "Завантажити", Rect2(MARGIN + w + 10., top + 117, w, 51))
		_text(MARGIN, top + 198, "← / →   Вибрати     A   Підтвердити     B   Назад" if gamepad else "← / →   Вибрати     Enter   Підтвердити     Esc   Назад", 15, LIGHT)

	func _pause_panel() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.014, 0.037, 0.056, 0.22))
		draw_texture_rect(side_gradient, Rect2(PANEL_WIDTH, 0, 190, size.y), false)
		draw_rect(Rect2(0, 0, PANEL_WIDTH, size.y), Color(0.025, 0.083, 0.116, 0.932))
		draw_rect(Rect2(PANEL_WIDTH - 1, 0, 1, size.y), EDGE)
		if confirming_load:
			_confirmation_panel()
			return
		var y := roundf((size.y - 830.0) * 0.5)
		_emblem(Vector2(MARGIN + 2, y + 2))
		_caps(MARGIN + 66, y + 16, "ШХУНА «АВРОРА»", GOLD)
		_text(MARGIN + 64, y + 57, "Пауза", 38, BONE, true)
		_text(PANEL_WIDTH - MARGIN, y + 49, _format(state.miles, 2) + " мор. миль", 16, LIGHT, false, 1)
		var button := Rect2(MARGIN, y + 88, INNER, 57)
		zones["resume"] = button
		draw_rect(button, Color("ffdb9f") if choice == 0 and held < 0 else Color("eec789"))
		_text(MARGIN + 24, y + 123, "Продовжити плавання", 18, DARK, true)
		_text(button.end.x - 21, y + 122, "B  /  Start" if gamepad else "Esc", 15, DARK, false, 1)
		_caps(MARGIN, y + 174, "СТАН МОРЯ")
		if not gamepad:
			var label := "Фронти ввімкнено" if state.get("auto_weather",false) else "Морський туман" if state.get("fog",false) else "4  Фронти    5  Туман"
			_text(PANEL_WIDTH-MARGIN,y+174,label,15,LIGHT,false,1)
		if gamepad:
			_key(MARGIN + INNER - 113, y + 156, "A", 1., 26, true)
			_text(MARGIN + INNER, y + 174, "Вибрати", 15, BONE, false, 1)
		for i in 3:
			var w := (INNER - 12) / 3.0
			var zone := Rect2(MARGIN + i * (w + 6), y + 188, w, 47)
			zones[ITEMS[i + 1]] = zone
			var chosen: bool = state.weather == i and not state.get("auto_weather",false) and not state.get("fog",false)
			if chosen or choice == i + 1:
				draw_rect(zone, Color(GOLD, 0.16 if chosen else 0.06))
			draw_rect(zone, GOLD if choice == i + 1 else (Color(GOLD, 0.62) if chosen else EDGE), false, 1, true)
			_text(zone.get_center().x, zone.position.y + 29, OCEAN[i], 15, GOLD if chosen else BONE, chosen, 0.5)
		_row(y + 247, "light", "T", "Час доби", ("Авто    "+state.clock) if state.get("dynamic",false) else LIGHTING[state.light])
		_row(y + 291, "camera", "C", "Камера", CAMERAS[state.camera])
		_row(y + 335, "quality", "Q", "Графіка", QUALITY[state.quality])
		_row(y + 379, "mute", "M", "Звук", "Вимкнено" if state.muted else "Увімкнено")
		_row(y + 423, "fullscreen", "F11", "Повний екран", "Увімкнено" if DisplayServer.window_get_mode() >= DisplayServer.WINDOW_MODE_FULLSCREEN else "Вимкнено")
		var half := (INNER - 10.) * .5
		_checkpoint_button("save", "Зберегти" if gamepad else "F5   Зберегти", Rect2(MARGIN, y + 477, half, 46))
		_checkpoint_button("load", "Завантажити" if gamepad else "F9   Завантажити", Rect2(MARGIN + half + 10., y + 477, half, 46))
		_row(y + 533, "reset", "R", "Повернути початковий ракурс", "")
		if ITEMS.has("repair"):
			var repair_area:=Rect2(MARGIN,y+586,INNER,29)
			zones["repair"]=repair_area
			var selected:bool=ITEMS[choice]=="repair"
			draw_rect(repair_area,Color(GOLD,.18 if selected else .07))
			_text(MARGIN+12,y+606,"Тренування: відновити пошкоджене судно",14,GOLD,selected)
		else:
			zones.erase("repair")
		if gamepad:
			_controller_help(y)
		else:
			_keyboard_help(y)
		var quit_rect := Rect2(MARGIN, y + 777, INNER, 51)
		zones["quit"] = quit_rect
		if ITEMS[choice] == "quit":
			draw_rect(quit_rect, Color(GOLD, 0.12))
		draw_rect(quit_rect, GOLD if ITEMS[choice] == "quit" else EDGE, false, 1, true)
		_text(quit_rect.get_center().x, y + 808, "Вийти з гри", 17, BONE, false, 0.5)

	func _keyboard_help(y: float) -> void:
		_caps(MARGIN, y + 629, "КЕРУВАННЯ")
		_text(MARGIN, y + 666, "A / D", 16, GOLD, true)
		_text(MARGIN + 62, y + 666, "Кермо", 16)
		_text(MARGIN + 155, y + 666, "W / S", 16, GOLD, true)
		_text(MARGIN + 220, y + 666, "Вітрила", 16)
		_text(MARGIN + 333, y + 666, "H", 16, GOLD, true)
		_text(MARGIN + 363, y + 666, "Прилади", 16)
		_text(MARGIN, y + 701, "J / K   Шкоти     V   Режим шкотів     E   На палубу", 16, LIGHT)
		_text(MARGIN, y + 729, "Tab   Карта     P   Автокермо     F / G   Тварини", 16, LIGHT)
		_text(MARGIN, y + 757, "4   Фронти     5   Туман     Y   Зміна доби     Миша   Огляд", 15, LIGHT)

	func _arrow(x: float, y: float, d: Vector2) -> void:
		var tip := Vector2(x, y - 5) + d * 6
		_stroke(tip - d * 12, tip, GOLD, 1.6)
		for side in [-1., 1.]:
			_stroke(tip, tip - d * 5 + d.orthogonal() * side * 4.5, GOLD, 1.6)

	func _controller_help(y: float) -> void:
		_caps(MARGIN, y + 629, "ПІД ЧАС ПЛАВАННЯ")
		var left := MARGIN
		var mid := MARGIN + 160.
		var right := MARGIN + 354.
		for entry in [[left, 666., "LS", "Кермо"], [mid, 666., "RT / LT", "Вітрила"],
				[right, 666., "X", "Прилади"], [left, 700., "RS", "Огляд"],
				[mid, 700., "LB / RB", "Масштаб"], [right, 700., "Y", "Камера"],
				[right, 734., "R3", "Скинути"]]:
			var col: float = entry[0]
			var row: float = y + entry[1]
			_text(col, row, entry[2], 16, GOLD, true)
			_text(col + (72. if col == mid else 34.), row, entry[3], 16)
		_arrow(left + 6, y + 734, Vector2.LEFT)
		_arrow(left + 25, y + 734, Vector2.DOWN)
		_arrow(left + 44, y + 734, Vector2.RIGHT)
		_text(left + 64, y + 734, "Хвилі", 16)
		_text(left, y + 757, "A: горизонт · B+A: на палубу · B+↑/↓: шкот · L3: авто/руч.", 14, LIGHT)
		_arrow(mid + 7, y + 734, Vector2.UP)
		_text(mid + 37, y + 734, "Час доби", 16)

	func _draw() -> void:
		if state.is_empty():
			return
		if menu:
			_pause_panel()
		else:
			_instruments()
