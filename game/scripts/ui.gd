class_name Ui
extends RefCounted
## L'habillage du jeu : couleurs vives, frises et lettres peintes à la main, dans l'esprit des cars rapides.
## Tous les motifs sont dessinés ici ; aucun véhicule ni logo existant n'est copié.

const NIGHT := Color("10233f")
const DEEP := Color("0a172b")
const BLUE := Color("1d62b3")
const SKY := Color("5cb4e6")
const YELLOW := Color("f7b91c")
const RED := Color("d8392b")
const CREAM := Color("fff3da")
const GREEN := Color("2f9a5f")
const INK := Color("17171d")
const MUTED := Color("a9bcd6")
static var _fonts := {}
static var theme: Theme
static var click: Callable = Callable()          # son des boutons
static var big := 1.0                            # taille des textes


static func font(which := "text", weight := 500) -> Font:
	var k := "%s%d" % [which, weight]
	if not _fonts.has(k):
		var path: String = {title = "LilitaOne", label = "Baloo2", text = "Rubik", hand = "CaveatBrush", icon = "Icones"}[which]
		var f := FontVariation.new()
		f.base_font = load("res://assets/fonts/%s.ttf" % path)
		if which in ["label", "text"]:
			f.variation_opentype = {"weight": weight}
			f.fallbacks = [load("res://assets/fonts/Rubik.ttf")]
		_fonts[k] = f
	return _fonts[k]


static func box(bg: Color, radius := 14, border := 0, edge := YELLOW, pad := Vector4(18, 12, 18, 12)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.corner_detail = 6
	if border:
		s.set_border_width_all(border)
		s.border_color = edge
	s.content_margin_left = pad.x
	s.content_margin_top = pad.y
	s.content_margin_right = pad.z
	s.content_margin_bottom = pad.w
	return s


## Bouton en bois peint : tranche sombre dessous, qui s'enfonce quand on appuie.
static func _wood(bg: Color, down: bool, glow := false) -> StyleBoxFlat:
	var s := box(bg, 16, 0, bg, Vector4(26, 12, 26, 16))
	s.border_color = bg.darkened(0.42)
	s.border_width_bottom = 2 if down else 7
	if down:
		s.expand_margin_top = -5
		s.content_margin_top = 17
		s.content_margin_bottom = 11
	if glow:
		s.border_color = CREAM
		s.set_border_width_all(4)
	return s


static func build() -> Theme:
	if theme:
		return theme
	var t := Theme.new()
	t.default_font = font("text", 450)
	t.default_font_size = 24
	for q: Array in [["Button", YELLOW, INK], ["Blue", BLUE, CREAM], ["Red", RED, CREAM], ["Ghost", Color(1, 1, 1, 0.10), CREAM]]:
		var n: String = q[0]
		if n != "Button":
			t.set_type_variation(n, "Button")
		t.set_stylebox("normal", n, _wood(q[1], false))
		t.set_stylebox("hover", n, _wood((q[1] as Color).lightened(0.12), false))
		t.set_stylebox("pressed", n, _wood((q[1] as Color).darkened(0.08), true))
		t.set_stylebox("disabled", n, _wood(Color(0.35, 0.40, 0.48, 0.55), false))
		var f := box(Color(0, 0, 0, 0), 18, 4, CREAM)
		f.draw_center = false
		f.set_expand_margin_all(4)
		t.set_stylebox("focus", n, f)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(c, n, q[2])
		t.set_color("font_disabled_color", n, Color(1, 1, 1, 0.45))
		t.set_font("font", n, font("label", 700))
		t.set_font_size("font_size", n, 28)
	t.set_color("font_color", "Label", CREAM)
	t.set_stylebox("panel", "PanelContainer", box(Color(NIGHT, 0.94), 20, 4, YELLOW, Vector4(26, 22, 26, 24)))
	t.set_type_variation("Card", "PanelContainer")
	t.set_stylebox("panel", "Card", box(Color(1, 1, 1, 0.07), 14, 0, YELLOW, Vector4(18, 12, 18, 12)))
	t.set_type_variation("Paper", "PanelContainer")
	t.set_stylebox("panel", "Paper", box(Color("f4e6c3"), 6, 0, YELLOW, Vector4(34, 26, 34, 30)))
	var e := box(Color(0, 0, 0, 0.35), 12, 3, SKY, Vector4(18, 10, 18, 10))
	t.set_stylebox("normal", "LineEdit", e)
	t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0.35), 12, 4, YELLOW, Vector4(18, 10, 18, 10)))
	t.set_font_size("font_size", "LineEdit", 32)
	t.set_font("font", "LineEdit", font("label", 600))
	t.set_color("font_color", "LineEdit", CREAM)
	t.set_color("caret_color", "LineEdit", YELLOW)
	var tr := box(Color(1, 1, 1, 0.18), 8, 0, YELLOW, Vector4(0, 7, 0, 7))
	t.set_stylebox("slider", "HSlider", tr)
	t.set_stylebox("grabber_area", "HSlider", box(YELLOW, 8, 0, YELLOW, Vector4(0, 7, 0, 7)))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(YELLOW.lightened(0.2), 8, 0, YELLOW, Vector4(0, 7, 0, 7)))
	var g := _disc(44, CREAM, YELLOW)
	for k in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(k, "HSlider", g)
	var empty := StyleBoxEmpty.new()
	t.set_stylebox("panel", "ScrollContainer", empty)
	t.set_stylebox("scroll", "VScrollBar", box(Color(1, 1, 1, 0.08), 6, 0, YELLOW, Vector4(6, 0, 6, 0)))
	for k in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(k, "VScrollBar", box(Color(YELLOW, 0.8), 6, 0, YELLOW, Vector4(6, 0, 6, 0)))
	theme = t
	return t


static func _disc(d: int, inner: Color, edge: Color) -> Texture2D:
	var im := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var c := (d - 1) * 0.5
	for y in d:
		for x in d:
			var r := Vector2(x - c, y - c).length()
			var col := inner if r < c - 6.0 else edge
			col.a = clampf(c - r + 0.5, 0.0, 1.0)
			im.set_pixel(x, y, col)
	return ImageTexture.create_from_image(im)


static func label(text: String, size := 24, color := CREAM, which := "text", weight := 450) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(which, weight))
	l.add_theme_font_size_override("font_size", int(size * (big if which == "text" else 1.0)))
	l.add_theme_color_override("font_color", color)
	return l


static func para(text: String, size := 24, color := CREAM, which := "text") -> Label:
	var l := label(text, size, color, which)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func icon(name: String, size := 34, color := CREAM) -> Label:
	var l := label(Icons.ch(name), size, color, "icon")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


## Bouton de menu ; « kind » : Button (jaune), Blue, Red, Ghost.
static func button(text: String, fn: Callable, kind := "Button", ico := "", height := 78) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, height)
	if kind != "Button":
		b.theme_type_variation = kind
	b.text = text
	if ico != "":
		var i := icon(ico, 34, INK if kind == "Button" else CREAM)
		i.mouse_filter = Control.MOUSE_FILTER_IGNORE
		i.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
		i.offset_left = 18
		i.offset_right = 60
		i.offset_bottom = -5
		b.add_child(i)
		if text != "":
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			for s in ["normal", "hover", "pressed", "disabled"]:
				var sb: StyleBoxFlat = build().get_stylebox(s, kind).duplicate()
				sb.content_margin_left = 74
				b.add_theme_stylebox_override(s, sb)
		else:
			i.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			i.offset_bottom = -5
	b.pressed.connect(func() -> void:
		if click.is_valid():
			click.call()
		fn.call())
	return b


static func row(sep := 14) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func col(sep := 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func margin(all: int) -> MarginContainer:
	var m := MarginContainer.new()
	for s in ["left", "top", "right", "bottom"]:
		m.add_theme_constant_override("margin_" + s, all)
	return m


## Zone à l'abri de l'encoche et des coins arrondis du téléphone, en coordonnées d'interface.
static func safe(c: CanvasItem) -> Rect2:
	var vp := c.get_viewport().get_visible_rect().size
	var win := Vector2(DisplayServer.window_get_size())
	if not (OS.has_feature("mobile")) or win.x < 1.0:
		return Rect2(Vector2.ZERO, vp)
	var s := Rect2(DisplayServer.get_display_safe_area())
	var k := vp / win
	var r := Rect2(s.position * k, s.size * k).intersection(Rect2(Vector2.ZERO, vp))
	return r if r.size.x > vp.x * 0.6 else Rect2(Vector2.ZERO, vp)


static func francs(n: int) -> String:
	var s := str(absi(n))
	var o := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			o += "\u202f"
		o += s[i]
	return ("−" if n < 0 else "") + o + " F"


## Frise peinte : triangles, losanges et points alternés.
class Frieze extends Control:
	var unit := 22.0
	var flip := false

	func _init(h := 18.0) -> void:
		custom_minimum_size = Vector2(0, h)
		unit = h * 1.3
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var h := size.y
		draw_rect(Rect2(Vector2.ZERO, size), Ui.BLUE)
		var n := int(size.x / unit) + 1
		for i in n:
			var x := i * unit
			var a := Vector2(x, h) if not flip else Vector2(x, 0)
			var b := Vector2(x + unit, h) if not flip else Vector2(x + unit, 0)
			var c := Vector2(x + unit * 0.5, 0) if not flip else Vector2(x + unit * 0.5, h)
			if a.x >= size.x:
				break
			b.x = minf(b.x, size.x)
			c.x = minf(c.x, size.x)
			if b.x - a.x < 2.0 or c.x - a.x < 1.0:
				break
			draw_colored_polygon(PackedVector2Array([a, c, b]), [Ui.YELLOW, Ui.RED, Ui.CREAM, Ui.RED][i % 4])
			draw_circle(Vector2(x, h * (0.28 if not flip else 0.72)), h * 0.11, Ui.CREAM)
