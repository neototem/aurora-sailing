extends Node
## Uses Godot's SDL gamepad layout. A connected pad takes over only after
## intentional input, so stick drift cannot steal focus from another player.
signal command(action: String)

const BUTTONS := {
	JOY_BUTTON_START: "pause",
	JOY_BUTTON_A: "horizon",
	JOY_BUTTON_Y: "camera",
	JOY_BUTTON_X: "hide",
	JOY_BUTTON_RIGHT_STICK: "reset",
	JOY_BUTTON_LEFT_STICK: "sheet_mode",
	JOY_BUTTON_DPAD_LEFT: "weather0",
	JOY_BUTTON_DPAD_DOWN: "weather1",
	JOY_BUTTON_DPAD_RIGHT: "weather2",
	JOY_BUTTON_DPAD_UP: "light",
}
var device := -1
var focused := true

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	Input.joy_connection_changed.connect(_connection_changed)

func _connection_changed(id: int, connected: bool) -> void:
	if not connected and device == id:
		device = -1

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		focused = false
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		focused = true

static func intentional(e: InputEvent) -> bool:
	if e is InputEventJoypadButton:
		return e.pressed
	if e is InputEventJoypadMotion:
		var trigger: bool = e.axis == JOY_AXIS_TRIGGER_LEFT or e.axis == JOY_AXIS_TRIGGER_RIGHT
		return e.axis_value > .09 if trigger else absf(e.axis_value) > .20
	return false

func _input(e: InputEvent) -> void:
	if focused and intentional(e):
		device = e.device

# The pause panel handles its own D-pad, Start, A and B before this stage.
func _unhandled_input(e: InputEvent) -> void:
	if not focused or not (e is InputEventJoypadButton) or not e.pressed: return
	# Holding B makes Up/Down a sheet pair. The same unmodified buttons
	# still operate light/weather. Never emit their discrete command too.
	if e.button_index in [JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN] and Input.is_joy_button_pressed(e.device,JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		return
	if e.button_index in [JOY_BUTTON_X,JOY_BUTTON_Y] and Input.is_joy_button_pressed(e.device,JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		command.emit("observe" if e.button_index==JOY_BUTTON_X else "species")
		return
	if e.button_index==JOY_BUTTON_A and Input.is_joy_button_pressed(e.device,JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		command.emit("deck_walk")
		return
	if BUTTONS.has(e.button_index):
		get_viewport().set_input_as_handled()
		command.emit(BUTTONS[e.button_index])

# Positive = pay out. A modifier leaves both analog triggers available for
# sail area, shoulders for zoom and the helm/camera sticks independent.
func sheet_input(paused:bool) -> float:
	if not focused or paused: return 0.
	var k := 0.
	# Do not reinterpret Command/Ctrl keyboard shortcuts as line handling.
	if not Input.is_key_pressed(KEY_META) and not Input.is_key_pressed(KEY_CTRL):
		k = float(Input.is_physical_key_pressed(KEY_K))-float(Input.is_physical_key_pressed(KEY_J))
	if k != 0. or device < 0 or not Input.is_joy_button_pressed(device,JOY_BUTTON_B): return k
	return float(Input.is_joy_button_pressed(device,JOY_BUTTON_DPAD_DOWN))-float(Input.is_joy_button_pressed(device,JOY_BUTTON_DPAD_UP))

func walk_input()->Vector2:
	if not focused: return Vector2.ZERO
	var wish:=Vector2.ZERO
	if not Input.is_key_pressed(KEY_CTRL) and not Input.is_key_pressed(KEY_META) and not Input.is_key_pressed(KEY_ALT):
		wish=Vector2(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),
			float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	if wish!=Vector2.ZERO:return wish.normalized()
	if device<0:return Vector2.ZERO
	wish=Vector2(_axis(JOY_AXIS_LEFT_X),_axis(JOY_AXIS_LEFT_Y))
	return wish.normalized()*_response(wish.length(),.2)

func _axis(axis: JoyAxis) -> float:
	return Input.get_joy_axis(device, axis)

func _response(strength: float, deadzone: float) -> float:
	var u := clampf((strength - deadzone) / (.97 - deadzone), 0., 1.)
	return u * (.61 + .39 * u)

func sample(dt: float, paused: bool, camera, observer=null) -> Vector2:
	if device < 0 or not focused or paused or (camera.walking and not camera.free_look):
		return Vector2.ZERO
	var wheel := _axis(JOY_AXIS_LEFT_X)
	var steering := signf(wheel) * _response(absf(wheel), .16)
	var raise_sail := _response(_axis(JOY_AXIS_TRIGGER_RIGHT), .07)
	var lower_sail := _response(_axis(JOY_AXIS_TRIGGER_LEFT), .07)
	# Radial response retains the feel of diagonal camera movements.
	var look := Vector2(_axis(JOY_AXIS_RIGHT_X), _axis(JOY_AXIS_RIGHT_Y))
	var amount := _response(look.length(), .18)
	var out := Input.is_joy_button_pressed(device, JOY_BUTTON_LEFT_SHOULDER)
	var toward := Input.is_joy_button_pressed(device, JOY_BUTTON_RIGHT_SHOULDER)
	if observer!=null and observer.watching:
		observer.pad_look(dt,look.normalized()*amount,float(out)-float(toward))
		return Vector2(steering,raise_sail-lower_sail)
	if amount > 0.:
		var horizon: bool = camera.view == 0
		var delta := look.normalized() * amount * dt * minf(1., camera.zoom)
		camera.orbit = wrapf(camera.orbit + delta.x * (1.87 if horizon else 2.27), -PI, PI)
		camera.tilt = clampf(camera.tilt + delta.y * (1.19 if horizon else -1.55),
			-.335 if horizon else -1.14, 1.354)
	if out != toward:
		camera.dolly((7.8 if out else -7.8) * dt)
	return Vector2(steering, raise_sail - lower_sail)
