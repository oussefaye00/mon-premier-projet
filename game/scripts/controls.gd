class_name Controls
extends Node
## Une seule source pour toutes les commandes : clavier, souris, manette et écran tactile remplissent les mêmes variables.

const KEYS := {
	up = [KEY_W, KEY_UP], down = [KEY_S, KEY_DOWN], left = [KEY_A, KEY_LEFT], right = [KEY_D, KEY_RIGHT],
	sprint = [KEY_SHIFT], jump = [KEY_SPACE], act = [KEY_E, KEY_ENTER], ride = [KEY_F], cam = [KEY_C], map = [KEY_M], book = [KEY_TAB, KEY_B],
	pause = [KEY_ESCAPE, KEY_P], horn = [KEY_H], brake = [KEY_SPACE], walk = [KEY_ALT], fly = [KEY_V], sink = [KEY_X, KEY_CTRL], fast = [KEY_R],
}
const PAD := {
	jump = JOY_BUTTON_A, act = JOY_BUTTON_X, ride = JOY_BUTTON_Y, cam = JOY_BUTTON_RIGHT_STICK, map = JOY_BUTTON_BACK, book = JOY_BUTTON_DPAD_UP,
	pause = JOY_BUTTON_START, horn = JOY_BUTTON_LEFT_STICK, sprint = JOY_BUTTON_B, brake = JOY_BUTTON_RIGHT_SHOULDER, fly = JOY_BUTTON_DPAD_DOWN, sink = JOY_BUTTON_LEFT_SHOULDER, fast = JOY_BUTTON_DPAD_RIGHT,
}
var move := Vector2.ZERO            # x droite, y avant
var look := Vector2.ZERO            # radians à appliquer cette image
var steer := 0.0
var gas := 0.0
var brake := 0.0
var hand := false
var sprint := false
var horn := false
var lift := 0.0                     # en vol : monter, descendre
var touch := false                  # dernier appareil utilisé : tactile
var gamepad := false
var enabled := true                 # faux pendant un dialogue ou un menu
var sensitivity := 1.0
var invert := false
# remplis par les commandes à l'écran
var t_move := Vector2.ZERO
var t_look := Vector2.ZERO
var t_steer := 0.0
var t_gas := 0.0
var t_brake := 0.0
var t_hand := false
var t_sprint := false
var t_horn := false
var t_lift := 0.0
var bot := {}                       # commandes imposées par les tests automatiques
var web := OS.has_feature("web")
var want_mouse := false             # le jeu voudrait diriger la caméra à la souris
var _seen := {}                     # lettre réellement écrite sur chaque touche, apprise à l'usage
const AZERTY := {KEY_W: KEY_Z, KEY_A: KEY_Q}
var _hit := {}
var _mouse := Vector2.ZERO
signal pressed(what: String)


func _ready() -> void:
	process_priority = -100
	for a: String in KEYS:
		if not InputMap.has_action(a):
			InputMap.add_action(a, 0.3)
		for k: int in KEYS[a]:
			var e := InputEventKey.new()
			if k == KEY_M:                      # le M change de place d'un clavier à l'autre : on suit la lettre, pas la position
				e.keycode = k
			else:
				e.physical_keycode = k
			InputMap.action_add_event(a, e)
		if PAD.has(a):
			var j := InputEventJoypadButton.new()
			j.button_index = PAD[a]
			InputMap.action_add_event(a, j)
	touch = DisplayServer.is_touchscreen_available()


func _input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or web and want_mouse and e.button_mask != 0:          # page qui refuse la capture : on regarde en glissant
			_mouse += e.relative
	elif web and want_mouse and e is InputEventMouseButton and e.pressed and e.device != InputEvent.DEVICE_ID_EMULATION and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED             # un navigateur ne l'accepte que pendant un clic
	if e is InputEventScreenTouch and e.pressed:
		_hit["tap"] = true
		touch = true
		gamepad = false
	elif e is InputEventKey:
		touch = false
		gamepad = false
		if e.physical_keycode != KEY_NONE and e.keycode != KEY_NONE:
			_seen[e.physical_keycode] = e.keycode
	elif e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.4):
		touch = false
		gamepad = true


func _unhandled_input(e: InputEvent) -> void:
	if e.is_echo():
		return
	for a in ["jump", "act", "ride", "cam", "map", "book", "pause", "fly", "fast"]:
		if e.is_action_pressed(a):
			hit(a)


## Appui bref, quelle que soit son origine.
func hit(a: String) -> void:
	_hit[a] = true
	pressed.emit(a)


func took(a: String) -> bool:
	if _hit.get(a, false):
		_hit[a] = false
		return enabled
	return false


func clear() -> void:
	_hit.clear()
	t_move = Vector2.ZERO
	t_look = Vector2.ZERO
	t_gas = 0.0
	t_brake = 0.0
	t_steer = 0.0
	t_hand = false
	t_sprint = false
	t_horn = false
	t_lift = 0.0


func _process(dt: float) -> void:
	var m := Vector2(Input.get_axis("left", "right"), Input.get_axis("down", "up"))
	var js := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), -Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if js.length() > 0.2:
		m += js
	m += t_move
	move = m.limit_length(1.0)
	if Input.is_action_pressed("walk"):
		move *= 0.42
	var jl := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if jl.length() < 0.15:
		jl = Vector2.ZERO
	look = (_mouse * 0.0024 + t_look + jl * jl.length() * dt * 2.9) * sensitivity
	if invert:
		look.y = -look.y
	_mouse = Vector2.ZERO
	t_look = Vector2.ZERO
	sprint = Input.is_action_pressed("sprint") or t_sprint
	horn = Input.is_action_pressed("horn") or t_horn
	lift = clampf((1.0 if Input.is_action_pressed("jump") else 0.0) - (1.0 if Input.is_action_pressed("sink") else 0.0) + t_lift, -1.0, 1.0)
	hand = Input.is_action_pressed("brake") or t_hand
	steer = clampf(Input.get_axis("left", "right") + (js.x if absf(js.x) > 0.12 else 0.0) + t_steer, -1.0, 1.0)
	gas = clampf(maxf(Input.get_action_strength("up"), maxf(Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT), t_gas)), 0.0, 1.0)
	brake = clampf(maxf(Input.get_action_strength("down"), maxf(Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT), t_brake)), 0.0, 1.0)
	for k: String in bot:
		set(k, bot[k])
	if not enabled:
		move = Vector2.ZERO; look = Vector2.ZERO; steer = 0.0; gas = 0.0; brake = 0.0; sprint = false; horn = false; hand = false; lift = 0.0


## Nom de la touche à montrer selon l'appareil.
func key(a: String) -> String:
	if gamepad:
		return {jump = "A", act = "X", ride = "Y", cam = "R3", map = "BACK", book = "↑", pause = "START", horn = "L3", sprint = "B", brake = "RB", fly = "↓", sink = "LB", fast = "→"}.get(a, "")
	var k: int = KEYS[a][0]
	var shown: int = _seen.get(k, k)
	if k != KEY_M and not _seen.has(k):
		if OS.has_feature("pc") and DisplayServer.get_name() != "headless":
			shown = DisplayServer.keyboard_get_keycode_from_physical(k)
		elif OS.get_locale_language() == "fr":
			shown = AZERTY.get(k, k)
	var s := OS.get_keycode_string(shown if k != KEY_M else k)
	return {"Space": "Espace", "Shift": "Maj", "Escape": "Échap", "Tab": "Tab", "": OS.get_keycode_string(k)}.get(s, s)
