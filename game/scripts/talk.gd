class_name Talk
extends CanvasLayer
## Dialogues : texte qui s'écrit, choix en grands boutons, clavier, manette ou doigt.

var g: Game
var root: Control
var panel: PanelContainer
var tag: Label
var words: Label
var more: Label
var box: VBoxContainer
var active := false
var auto := Callable()               # tests : reçoit la liste des choix, rend l'indice
var log: Array = []                  # tout ce qui a été dit (contrôles)
var speaker: Person                  # sa bouche bouge pendant que le texte s'écrit
var _full := ""
var _shown := 0.0
var _waiting := false
var _choices: Array[Button] = []
signal go
signal chosen(i: int)


func _init(game: Game) -> void:
	g = game
	layer = 3


func _ready() -> void:
	root = Control.new()
	root.theme = Ui.build()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	add_child(root)
	root.gui_input.connect(func(e: InputEvent) -> void:
		if (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT):
			_next())
	var v := Ui.col(0)
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_END
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(v)
	var hb := Ui.row(0)
	hb.alignment = BoxContainer.ALIGNMENT_END
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(hb)
	box = Ui.col(10)
	box.custom_minimum_size = Vector2(560, 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mb := Ui.margin(24)
	mb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mb.add_child(box)
	hb.add_child(mb)
	v.add_child(Ui.Frieze.new(14))
	panel = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", Ui.box(Color(Ui.NIGHT, 0.93), 0, 0, Ui.YELLOW, Vector4(90, 14, 90, 20)))
	panel.custom_minimum_size = Vector2(0, 150)
	v.add_child(panel)
	var q := Ui.col(2)
	q.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(q)
	tag = Ui.label("", 28, Ui.YELLOW, "title")
	q.add_child(tag)
	words = Ui.para("", 27)
	words.size_flags_vertical = Control.SIZE_EXPAND_FILL
	q.add_child(words)
	more = Ui.icon("arrow_downward", 30, Ui.YELLOW)
	more.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	more.offset_left = -70
	more.offset_top = -56
	root.add_child(more)


func open() -> void:
	active = true
	root.visible = true
	_clear()


func shut() -> void:
	active = false
	root.visible = false
	_clear()


func _clear() -> void:
	for b in _choices:
		b.queue_free()
	_choices.clear()


func say(who: String, text: String, color := Ui.YELLOW) -> void:
	log.append([who, text])
	tag.text = who
	tag.add_theme_color_override("font_color", color)
	words.text = text
	_full = text
	_shown = 0.0
	words.visible_characters = 0
	more.visible = false
	_waiting = true
	if auto.is_valid():
		await get_tree().process_frame
		_waiting = false
		return
	await go
	_waiting = false
	if speaker and is_instance_valid(speaker):
		speaker.talking = false


## options : textes, ou [texte, icône], ou [texte, icône, actif]
func ask(options: Array) -> int:
	_clear()
	if auto.is_valid():
		await get_tree().process_frame
		var i: int = auto.call(options)
		log.append(["choix", options[i] if options[i] is String else options[i][0]])
		return i
	for i in options.size():
		var o: Variant = options[i]
		var txt: String = o if o is String else o[0]
		var ico: String = "chat" if o is String else o[1]
		var b := Ui.button(txt, func() -> void: chosen.emit(i), "Button" if i == 0 else "Blue", ico, 70)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", 25)
		if o is Array and o.size() > 2:
			b.disabled = not o[2]
		box.add_child(b)
		_choices.append(b)
	await get_tree().process_frame
	for b in _choices:
		if not b.disabled:
			b.grab_focus()
			break
	var i: int = await chosen
	log.append(["choix", options[i] if options[i] is String else options[i][0]])
	_clear()
	return i


func _next() -> void:
	if not active or not _waiting:
		return
	if _shown < _full.length():
		_shown = _full.length()
		words.visible_characters = -1
		more.visible = true
	else:
		go.emit()


func _input(e: InputEvent) -> void:
	if not active or e.is_echo():
		return
	if _waiting and (e.is_action_pressed("act") or e.is_action_pressed("jump") or e.is_action_pressed("ui_accept")):
		_next()
		get_viewport().set_input_as_handled()
	elif not _choices.is_empty() and e is InputEventKey and e.pressed:
		var n: int = e.physical_keycode - KEY_1
		if n >= 0 and n < _choices.size() and not _choices[n].disabled:
			chosen.emit(n)
			get_viewport().set_input_as_handled()


func _process(dt: float) -> void:
	if not active or not _waiting:
		return
	if _shown < _full.length():
		var a := int(_shown)
		_shown = minf(_shown + dt * 46.0, _full.length())
		if speaker and is_instance_valid(speaker):
			speaker.talking = _shown < _full.length()
		words.visible_characters = int(_shown)
		if int(_shown) / 3 != a / 3 and g.sound:
			g.sound.voice(tag.text)
		if _shown >= _full.length():
			more.visible = true
	else:
		more.position.y = root.size.y - 58 + sin(Time.get_ticks_msec() * 0.008) * 4.0
