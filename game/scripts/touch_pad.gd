class_name TouchPad
extends CanvasLayer
## Commandes à l'écran : joystick sous le pouce gauche, regard au pouce droit, gros boutons, pédales au volant.

class Knob:
	var id := ""
	var at := Vector2.ZERO
	var r := 48.0
	var icon := ""
	var color := Ui.BLUE
	var held := false
	var on := false
	var label := ""
	var finger := -1

var g: Game
var root: Control
var knobs: Array[Knob] = []
var stick := -1                      # doigt du joystick
var origin := Vector2.ZERO
var stick_at := Vector2.ZERO
var look := -1
var run := false
var _mode := ""
var _last := {}
const REACH := 84.0


func _init(game: Game) -> void:
	g = game
	layer = 2


func _ready() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.draw.connect(_draw)
	root.visible = false
	add_child(root)


func shown() -> bool:
	return g.controls.touch and g.mode == Game.PLAY and not g.hud.hidden


func _knob(id: String, at: Vector2, r: float, ico: String, color := Ui.BLUE, label := "") -> Knob:
	for k in knobs:
		if k.id == id:
			k.at = at; k.r = r; k.icon = ico; k.color = color; k.label = label
			return k
	var k := Knob.new()
	k.id = id; k.at = at; k.r = r; k.icon = ico; k.color = color; k.label = label
	knobs.append(k)
	return k


func _layout() -> void:
	var s := Ui.safe(root)
	var u := Prefs.buttons
	var e := s.end
	var want := []
	var put := func(id: String, at: Vector2, r: float, ico: String, color: Color, label := "") -> void:
		_knob(id, at, r, ico, color, label)
		want.append(id)
	put.call("pause", Vector2(e.x - 46, s.position.y + 46), 34.0, "pause", Color(Ui.NIGHT, 0.85))
	if g.coach:
		put.call("ride", e - Vector2(110, 120) * u, 58.0 * u, "logout", Ui.YELLOW if g.coach.open() else Ui.BLUE, "Descendre")
		put.call("cam", Vector2(e.x - 130, s.position.y + 46), 34.0, "videocam", Color(Ui.NIGHT, 0.85))
	elif g.ride:
		put.call("gas", e - Vector2(96, 150) * u, 66.0 * u, "keyboard_double_arrow_up", Ui.GREEN)
		put.call("brake", e - Vector2(244, 104) * u, 58.0 * u, "do_not_disturb_on", Ui.RED)
		put.call("hand", e - Vector2(364, 74) * u, 40.0 * u, "priority_high", Ui.BLUE)
		put.call("horn", e - Vector2(262, 236) * u, 38.0 * u, "campaign", Ui.BLUE)
		put.call("cam", Vector2(e.x - 130, s.position.y + 46), 34.0, "videocam", Color(Ui.NIGHT, 0.85))
		put.call("ride", e - Vector2(80, 290) * u, 40.0 * u, "logout", Ui.BLUE)
	elif g.hero.flying:
		put.call("up", e - Vector2(90, 220) * u, 52.0 * u, "arrow_upward", Ui.BLUE)
		put.call("down", e - Vector2(90, 96) * u, 52.0 * u, "arrow_downward", Ui.BLUE)
		put.call("fast", e - Vector2(216, 96) * u, 46.0 * u, "speed", Ui.GREEN, "%d/%d" % [g.hero.gear + 1, Hero.FLY.size()])
		put.call("fly", e - Vector2(216, 220) * u, 42.0 * u, "directions_walk", Ui.YELLOW, "Se poser")
		put.call("cam", Vector2(e.x - 130, s.position.y + 46), 34.0, "videocam", Color(Ui.NIGHT, 0.85))
	else:
		put.call("fly", e - Vector2(326, 66) * u, 40.0 * u, "keyboard_double_arrow_up", Ui.GREEN, "Voler")
		put.call("jump", e - Vector2(96, 104) * u, 52.0 * u, "arrow_upward", Ui.BLUE)
		put.call("run", e - Vector2(220, 80) * u, 44.0 * u, "directions_run", Ui.BLUE)
		put.call("cam", Vector2(e.x - 130, s.position.y + 46), 34.0, "videocam", Color(Ui.NIGHT, 0.85))
		if not g.hud.prompt.is_empty():
			put.call("act", e - Vector2(170, 218) * u, 62.0 * u, g.hud.prompt.icon, Ui.YELLOW, g.hud.prompt.label)
		if not g.hud.second.is_empty():
			put.call("ride", e - Vector2(70, 250) * u, 44.0 * u, g.hud.second.icon, Ui.YELLOW, "")
	put.call("map", Vector2(e.x - 298, s.position.y + 46), 34.0, "map", Color(Ui.NIGHT, 0.85))
	put.call("book", Vector2(e.x - 214, s.position.y + 46), 34.0, "construction", Color(Ui.NIGHT, 0.85))
	knobs = knobs.filter(func(k: Knob) -> bool: return k.id in want)


func _input(e: InputEvent) -> void:
	if not shown():
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			_down(e.index, e.position)
		else:
			_up(e.index)
	elif e is InputEventScreenDrag:
		if e.index == stick:
			stick_at = e.position
		elif e.index == look:
			g.controls.t_look += e.relative * 0.0042 * (1280.0 / maxf(root.size.x, 1.0))


func _down(i: int, p: Vector2) -> void:
	for k in knobs:
		if p.distance_to(k.at) < k.r + 14.0:
			k.finger = i
			k.held = true
			_press(k)
			return
	if g.hud.on_map(p):              # toucher la mini-carte ouvre la grande
		g.controls.hit("map")
		return
	if p.x < root.size.x * 0.44 and p.y > root.size.y * 0.32 and stick < 0:
		stick = i
		origin = p if Prefs.stick_free else _home()
		stick_at = p
	elif look < 0:
		look = i


func _up(i: int) -> void:
	for k in knobs:
		if k.finger == i:
			k.finger = -1
			k.held = false
	if i == stick:
		stick = -1
	if i == look:
		look = -1


func _press(k: Knob) -> void:
	if Prefs.vibrate and OS.has_feature("mobile"):
		Input.vibrate_handheld(12, 0.3)
	match k.id:
		"jump", "act", "cam", "ride", "pause", "book", "map", "fly", "fast": g.controls.hit(k.id)
		"run": run = not run


func release() -> void:
	stick = -1
	look = -1
	for k in knobs:
		k.finger = -1
		k.held = false
	g.controls.t_move = Vector2.ZERO


func _home() -> Vector2:
	var s := Ui.safe(root)
	return Vector2(s.position.x + 170 * Prefs.buttons, s.end.y - 160 * Prefs.buttons)


func tick(_dt: float) -> void:
	var c := g.controls
	root.visible = shown()
	if not shown():
		if stick >= 0 or look >= 0:
			release()
		c.t_move = Vector2.ZERO; c.t_gas = 0.0; c.t_brake = 0.0; c.t_steer = 0.0; c.t_hand = false; c.t_sprint = false; c.t_horn = false; c.t_lift = 0.0
		return
	_layout()
	var m := Vector2.ZERO
	if stick >= 0:
		var d := (stick_at - origin) / (REACH * Prefs.buttons)
		if d.length() > 1.0:
			if Prefs.stick_free:
				origin = stick_at - d.normalized() * REACH * Prefs.buttons
			d = d.normalized()
		m = Vector2(d.x, -d.y)
	if g.ride:
		c.t_move = Vector2.ZERO
		c.t_steer = signf(m.x) * pow(absf(m.x), 1.4)
	else:
		c.t_move = m
		c.t_steer = 0.0
		if m == Vector2.ZERO:
			run = false
	c.t_sprint = run and m.length() > 0.5
	c.t_gas = 0.0; c.t_brake = 0.0; c.t_hand = false; c.t_horn = false; c.t_lift = 0.0
	for k in knobs:
		k.on = k.id == "run" and run
		if k.held:
			match k.id:
				"gas": c.t_gas = 1.0
				"brake": c.t_brake = 1.0
				"hand": c.t_hand = true
				"horn": c.t_horn = true
				"up": c.t_lift = 1.0
				"down": c.t_lift = -1.0
	root.queue_redraw()


func _draw() -> void:
	var u := Prefs.buttons
	if g.coach == null:
		_stick(u)
	_knobs()


func _stick(u: float) -> void:
	var c := origin if stick >= 0 else _home()
	var a := 0.85 if stick >= 0 else 0.45
	root.draw_circle(c, REACH * u, Color(Ui.NIGHT, 0.32 * a), true, -1.0, true)
	root.draw_arc(c, REACH * u, 0, TAU, 48, Color(Ui.CREAM, 0.55 * a), 4.0, true)
	var k := c
	if stick >= 0:
		k = c + (stick_at - c).limit_length(REACH * u)
	root.draw_circle(k, 38 * u, Color(Ui.YELLOW, a), true, -1.0, true)
	root.draw_circle(k, 26 * u, Color(Ui.RED, a), true, -1.0, true)
	root.draw_circle(k, 12 * u, Color(Ui.CREAM, a), true, -1.0, true)
	if g.ride and stick < 0:
		g.hud._icon(root, c + Vector2(-70, 14) * u, "chevron_left", int(34 * u), Color(Ui.CREAM, 0.7), 0)
		g.hud._icon(root, c + Vector2(38, 14) * u, "chevron_right", int(34 * u), Color(Ui.CREAM, 0.7), 0)


func _knobs() -> void:
	for q in knobs:
		var col := q.color
		var r := q.r * (0.92 if q.held else 1.0)
		root.draw_circle(q.at, r + 4.0, Color(Ui.CREAM, 0.9 if q.held or q.on else 0.55), true, -1.0, true)
		root.draw_circle(q.at, r, Color(Ui.YELLOW if q.on else col, maxf(col.a * 0.82, 0.6)), true, -1.0, true)
		var s := int(r * 1.05)
		var dark := (Ui.YELLOW if q.on else col).get_luminance() > 0.6
		root.draw_string(Ui.font("icon"), q.at + Vector2(-s * 0.5, s * 0.5), Icons.ch(q.icon), HORIZONTAL_ALIGNMENT_LEFT, -1, s, Ui.INK if dark else Ui.CREAM)
		if q.label != "":
			g.hud._text(root, q.at + Vector2(0, -r - 14), q.label, 22, Ui.CREAM, "label", 700, HORIZONTAL_ALIGNMENT_CENTER, 7)
