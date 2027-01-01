class_name Menus
extends CanvasLayer
## Tous les écrans : accueil, pause, réglages, carte, outils de visite (véhicules, heure et temps, tenues), crédits.
## Chaque bouton agit ; aucun écran n'est décoratif.

const VERSION := "Version 0.2"
const SKIES := [["Ciel clair", 0.12, 0.15, 0.0, "sunny"], ["Quelques nuages", 0.42, 0.28, 0.0, "cloud"], ["Ciel couvert", 0.85, 0.35, 0.0, "cloud"], ["Brume de poussière", 0.25, 0.95, 0.0, "foggy"], ["Pluie d'hivernage", 1.0, 0.4, 0.85, "rainy"]]
const TABS := [["vehicules", "Véhicules", "directions_car"], ["heure", "Heure et temps", "schedule"], ["tenues", "Tenues", "checkroom"]]
var g: Game
var root: Control
var stack: Array = []                # [Control, Callable à la fermeture, nom]
var top_name := ""


func _init(game: Game) -> void:
	g = game
	layer = 5


func _ready() -> void:
	root = Control.new()
	root.theme = Ui.build()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)


func _input(e: InputEvent) -> void:
	if stack.is_empty() or e.is_echo():
		return
	if e.is_action_pressed("pause") or e.is_action_pressed("ui_cancel") or (top_name in ["carte", "outils"] and (e.is_action_pressed("book") or e.is_action_pressed("map"))):
		if top_name != "accueil":
			back()
		get_viewport().set_input_as_handled()


# ---------- pile d'écrans ----------
func _push(nm: String, on_close := Callable()) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	for q: Array in stack:
		(q[0] as Control).visible = false
	root.add_child(c)
	stack.append([c, on_close, nm])
	top_name = nm
	if g.mode == Game.PLAY:
		g.mode = Game.PANEL
		g.controls.clear()
		g.touch.release()
	c.modulate.a = 0.0
	c.create_tween().tween_property(c, "modulate:a", 1.0, 0.14)
	return c


func close_top() -> void:
	if stack.is_empty():
		return
	var q: Array = stack.pop_back()
	(q[0] as Control).queue_free()
	top_name = stack[-1][2] if not stack.is_empty() else ""
	if not stack.is_empty():
		(stack[-1][0] as Control).visible = true
		_focus(stack[-1][0])
	elif g.mode == Game.PANEL:
		g.mode = Game.PLAY
		g.controls.clear()
		g._scan_t = 0.2
	if (q[1] as Callable).is_valid():
		(q[1] as Callable).call()


func close_all() -> void:
	for q: Array in stack:
		(q[0] as Control).queue_free()
	stack.clear()
	top_name = ""
	if g.mode == Game.PANEL:
		g.mode = Game.PLAY


## Touche retour du téléphone, Échap, croix.
func back() -> void:
	if g._busy:
		return
	if top_name == "accueil":
		if not OS.has_feature("web"):
			g.quit()
	elif not stack.is_empty():
		close_top()
	elif g.mode == Game.PLAY:
		pause()


func _focus(c: Control) -> void:
	await get_tree().process_frame
	if not is_instance_valid(c) or g.controls.touch:
		return
	for b in c.find_children("*", "Button", true, false):
		if (b as Button).is_visible_in_tree() and not (b as Button).disabled and not (b as Button).has_meta("croix"):
			(b as Button).grab_focus()
			return


## Panneau centré avec titre, frise et croix ; rend la colonne à remplir.
func _sheet(nm: String, title: String, ico: String, width: float, on_close := Callable(), height := 0.0) -> VBoxContainer:
	var c := _push(nm, on_close)
	var veil := ColorRect.new()
	veil.color = Color(Ui.DEEP, 0.62)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.add_child(veil)
	var m := CenterContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.add_child(m)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(width, height)
	m.add_child(p)
	var v := Ui.col(10)
	p.add_child(v)
	var h := Ui.row(14)
	v.add_child(h)
	h.add_child(Ui.icon(ico, 42, Ui.YELLOW))
	var t := Ui.label(title, 40, Ui.CREAM, "title")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	h.add_child(_cross())
	v.add_child(Ui.Frieze.new(12))
	var o := Ui.col(10)
	o.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(o)
	_focus(c)
	return o


func _cross() -> Button:
	var x := Ui.button("", back, "Red", "close", 64)
	x.custom_minimum_size = Vector2(72, 64)
	x.set_meta("croix", true)
	return x


func _scroll(parent: Control, h: float) -> VBoxContainer:
	var s := ScrollContainer.new()
	s.name = "Défilement"
	s.custom_minimum_size = Vector2(0, h)
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.scroll_deadzone = 14
	parent.add_child(s)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_right", 16)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.mouse_filter = Control.MOUSE_FILTER_PASS
	s.add_child(m)
	var v := Ui.col(10)
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	m.add_child(v)
	return v


func _card(parent: Control, pad := true) -> HBoxContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "Card"
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	if not pad:
		p.add_theme_stylebox_override("panel", Ui.box(Color(1, 1, 1, 0.07), 12, 0, Ui.YELLOW, Vector4(8, 8, 8, 8)))
	parent.add_child(p)
	var h := Ui.row(16)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	p.add_child(h)
	return h


func _btn(text: String, fn: Callable, kind := "Button", ico := "", h := 66) -> Button:
	var b := Ui.button(text, fn, kind, ico, h)
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.add_theme_font_size_override("font_size", 25)
	return b


# ---------- accueil ----------
func home() -> void:
	close_all()
	var c := _push("accueil")
	var sh := Shade.new()
	sh.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.add_child(sh)
	var s := Ui.safe(root)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	m.add_theme_constant_override("margin_left", int(s.position.x) + 64)
	m.add_theme_constant_override("margin_top", 34)
	m.add_theme_constant_override("margin_bottom", 26)
	c.add_child(m)
	var v := Ui.col(12)
	v.custom_minimum_size = Vector2(470, 0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	m.add_child(v)
	v.add_child(Title.new())
	v.add_child(Ui.label("Toute la région à visiter, librement", 25, Ui.CREAM, "label", 600))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	v.add_child(gap)
	v.add_child(Ui.button("Reprendre la visite" if State.exists() else "Visiter Dakar", g.enter, "Button", "play_arrow", 82))
	v.add_child(Ui.button("Paramètres", settings, "Blue", "settings", 78))
	v.add_child(Ui.button("Crédits et sources", credits, "Blue", "copyright", 78))
	if not OS.has_feature("web"):
		v.add_child(Ui.button("Quitter", g.quit, "Red", "exit_to_app", 74))
	var l := Ui.label(VERSION + " · Titre de travail", 19, Color(Ui.CREAM, 0.75), "label", 600)
	l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	l.offset_left = -330
	l.offset_top = -44
	l.offset_right = -24
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	c.add_child(l)
	_focus(c)


## Dégradé sombre à gauche pour lire le menu, la ville reste visible à droite.
class Shade extends Control:
	func _draw() -> void:
		var a := Color(Ui.DEEP, 0.93)
		var b := Color(Ui.DEEP, 0.0)
		var w := minf(size.x * 0.68, 900.0)
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w * 0.55, 0), Vector2(w * 0.55, size.y), Vector2(0, size.y)]), PackedColorArray([a, Color(Ui.DEEP, 0.72), Color(Ui.DEEP, 0.72), a]))
		draw_polygon(PackedVector2Array([Vector2(w * 0.55, 0), Vector2(w, 0), Vector2(w, size.y), Vector2(w * 0.55, size.y)]), PackedColorArray([Color(Ui.DEEP, 0.72), b, b, Color(Ui.DEEP, 0.72)]))


## Le titre, peint à la main : lettres jaunes ombrées de rouge, frise dessus et dessous.
class Title extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(560, 150)

	func _draw() -> void:
		var f := Ui.font("title")
		var x := 0.0
		var t := "DAKAR LIFE"
		for i in t.length():
			var ch := t[i]
			var w := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 104).x
			var y := 116.0 + sin(i * 1.7) * 3.0
			draw_set_transform(Vector2(x, y), sin(i * 2.3) * 0.025)
			draw_string_outline(f, Vector2(5, 6), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 104, 14, Ui.DEEP)
			draw_string(f, Vector2(5, 6), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 104, Ui.RED)
			draw_string_outline(f, Vector2.ZERO, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 104, 5, Ui.DEEP)
			draw_string(f, Vector2.ZERO, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 104, Ui.YELLOW if i < 5 else Ui.CREAM)
			x += w + 1.0
		draw_set_transform(Vector2.ZERO)
		var n := 22
		for i in n:
			var c: Color = [Ui.YELLOW, Ui.RED, Ui.SKY, Ui.CREAM][i % 4]
			var u := x / n
			draw_colored_polygon(PackedVector2Array([Vector2(i * u, 144), Vector2(i * u + u, 144), Vector2(i * u + u * 0.5, 130)]), c)


# ---------- pause ----------
func pause() -> void:
	if not g.playing or g.mode != Game.PLAY:
		return
	var o := _sheet("pause", "Pause", "pause", 560)
	o.add_child(Ui.button("Reprendre", close_top, "Button", "play_arrow"))
	o.add_child(Ui.button("Carte de Dakar", atlas, "Blue", "map"))
	o.add_child(Ui.button("Véhicules, heure, tenues", tools, "Blue", "construction"))
	o.add_child(Ui.button("Masquer l'interface", func() -> void:
		close_all()
		g.hud.hidden = true
		g.controls.took("tap")
		g.hud.tip("Touche l'écran ou Échap pour la remettre.", "photo_camera", 3.0), "Blue", "photo_camera"))
	var s := Ui.button("Enregistrer ma visite", func() -> void: pass, "Blue", "save")
	s.pressed.connect(func() -> void:
		g.mode = Game.PLAY
		var ok := g.save()
		g.mode = Game.PANEL
		s.text = "Visite enregistrée" if ok else "Sauvegarde impossible ici")
	o.add_child(s)
	o.add_child(Ui.button("Paramètres", settings, "Blue", "settings"))
	o.add_child(Ui.button("Menu principal", func() -> void:
		close_all()
		g.to_menu(), "Red", "home"))


# ---------- réglages ----------
func settings() -> void:
	var o := _sheet("reglages", "Paramètres", "settings", 980, func() -> void: Prefs.write())
	var v := _scroll(o, 470)
	_choice(v, "Qualité d'image", ["Auto", "Économie", "Équilibré", "Élevé"], Prefs.quality + 1, func(i: int) -> void:
		Prefs.quality = i - 1
		g.world.set_level(Prefs.quality if Prefs.quality >= 0 else Quality.guess()))
	_choice(v, "Images par seconde", ["30", "60"], 0 if Prefs.fps <= 30 else 1, func(i: int) -> void:
		Prefs.fps = [30, 60][i]
		Engine.max_fps = Prefs.fps)
	for q: Array in [["Musique", "music"], ["Ambiance de la ville", "ambience"], ["Bruitages", "effects"]]:
		_slide(v, q[0], q[1], 0.0, 1.0, func() -> void: g.sound.volumes())
	_slide(v, "Sensibilité de la caméra", "sensitivity", 0.3, 2.5, func() -> void: g.controls.sensitivity = Prefs.sensitivity)
	_flip(v, "Inverser haut et bas", "invert", func() -> void: g.controls.invert = Prefs.invert)
	_flip(v, "La caméra revient derrière moi", "follow", func() -> void: g.rig.auto_follow = Prefs.follow)
	_slide(v, "Taille des boutons tactiles", "buttons", 0.8, 1.3, Callable())
	_flip(v, "Joystick sous le pouce, où qu'il se pose", "stick_free", Callable())
	_flip(v, "Vibrations", "vibrate", Callable())
	_flip(v, "Grands textes", "big_text", func() -> void:
		Ui.big = 1.16 if Prefs.big_text else 1.0
		close_top()                                     # la page se refait aussitôt à la nouvelle taille
		settings()
		await get_tree().process_frame
		await get_tree().process_frame
		if top_name == "reglages":
			((stack[-1][0] as Control).find_child("Défilement", true, false) as ScrollContainer).scroll_vertical = 9999)
	_flip(v, "Afficher les images par seconde", "show_fps", Callable())
	if not g.controls.touch:
		var c := g.controls
		v.add_child(Ui.para("Clavier : %s%s%s%s bouger · %s courir ou accélérer · %s sauter ou monter · %s voler ou se poser · %s descendre · %s vitesse de vol · %s agir · %s véhicule · %s caméra · %s carte · %s outils · %s klaxon. Manette reconnue." % [c.key("up"), c.key("left"), c.key("down"), c.key("right"), c.key("sprint"), c.key("jump"), c.key("fly"), c.key("sink"), c.key("fast"), c.key("act"), c.key("ride"), c.key("cam"), c.key("map"), c.key("book"), c.key("horn")], 20, Ui.MUTED))


func _line(parent: Control, text: String) -> HBoxContainer:
	var h := _card(parent)
	var l := Ui.label(text, 25, Ui.CREAM, "label", 600)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	return h


func _choice(parent: Control, text: String, names: Array, now: int, fn: Callable) -> void:
	var h := _line(parent, text)
	var all: Array[Button] = []
	for i in names.size():
		var b := _btn(names[i], func() -> void: pass, "Button" if i == now else "Ghost", "", 60)
		all.append(b)
		b.pressed.connect(func() -> void:
			fn.call(i)
			for k in all.size():
				all[k].theme_type_variation = "" if k == i else "Ghost")
		h.add_child(b)


func _slide(parent: Control, text: String, key: String, a: float, b: float, fn: Callable) -> void:
	var h := _line(parent, text)
	var s := HSlider.new()
	s.custom_minimum_size = Vector2(380, 56)
	s.min_value = a
	s.max_value = b
	s.step = 0.05
	s.value = Prefs._me().get(key)
	s.scrollable = false
	var l := Ui.label("%d %%" % int(round(s.value * 100.0)), 24, Ui.YELLOW, "label", 700)
	l.custom_minimum_size = Vector2(84, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.value_changed.connect(func(x: float) -> void:
		Prefs._me().set(key, x)
		l.text = "%d %%" % int(round(x * 100.0))
		if fn.is_valid():
			fn.call())
	s.drag_ended.connect(func(_c: bool) -> void: g.sound.play("clic", -8.0))
	h.add_child(s)
	h.add_child(l)


func _flip(parent: Control, text: String, key: String, fn: Callable) -> void:
	_flip_fn(parent, text, Prefs._me().get(key), func(x: bool) -> void:
		Prefs._me().set(key, x)
		if fn.is_valid():
			fn.call())


func _flip_fn(parent: Control, text: String, on: bool, fn: Callable) -> void:
	var h := _line(parent, text)
	var b := _btn("Oui" if on else "Non", func() -> void: pass, "Button" if on else "Ghost", "", 60)
	b.custom_minimum_size.x = 120
	b.pressed.connect(func() -> void:
		var x := b.text == "Non"
		b.text = "Oui" if x else "Non"
		b.theme_type_variation = "" if x else "Ghost"
		fn.call(x))
	h.add_child(b)


# ---------- crédits ----------
func credits() -> void:
	var o := _sheet("credits", "Crédits et sources", "copyright", 1080)
	var v := _scroll(o, 480)
	for q: Array in [
		["Ce que montre la ville", "Les rues, les bâtiments, la côte, le relief, les lignes du TER et du BRT de toute la région sont posés d'après des données ouvertes. Les façades, les couleurs, les enseignes et les cours sont inventées : aucune photo de rue n'a servi. Les monuments sont des interprétations simplifiées, posées à leur emplacement réel."],
		["Données géographiques", "Overture Maps Foundation (overturemaps.org), qui réunit notamment © les contributeurs d'OpenStreetMap, sous licence ODbL, et des bâtiments relevés par Microsoft et Google.\nHauteurs de bâtiments : Google Open Buildings 2.5D Temporal, CC BY 4.0.\nRelief : Copernicus DEM GLO-30, © DLR e.V. 2010-2014 et © Airbus Defence and Space GmbH 2014-2018, fourni dans le cadre de Copernicus par l'Union européenne et l'ESA ; tous droits réservés.\nSol vu du ciel : contient des données Copernicus Sentinel modifiées 2026."],
		["Personnages", "Corps : MakeHuman et MPFB, sous licence CC0. Animations : bibliothèques CC0 de Quaternius et mesh2motion. Vêtements, tissus et visages : dessinés pour le jeu. Tous les personnages sont inventés."],
		["Matières", "Photos de bitume, de sable, de terre, d'herbe, de pavés, de béton et d'enduit : Poly Haven (polyhaven.com), sous licence CC0. Elles ne viennent pas de Dakar."],
		["Véhicules", "Modèles originaux, sans marque. Le car rapide du jeu s'inspire de l'art de la rue dakaroise ; il ne copie aucun véhicule existant."],
		["Musique et sons", "Entièrement fabriqués par synthèse pour ce jeu. Aucun morceau existant n'est repris."],
		["Lettres et symboles", "Lilita One, Baloo 2, Rubik, Caveat Brush, Bangers, Lobster, Shrikhand, Bungee, Anton, Archivo Black, Barlow : SIL Open Font License. Symboles : Material Symbols, Google, licence Apache 2.0."],
		["Moteur", "Godot Engine, licence MIT. © 2014 à aujourd'hui, les contributeurs de Godot. © 2007-2014 Juan Linietsky, Ariel Manzur. Physique : Jolt Physics, licence MIT."],
		["À vérifier avec toi", "Les noms de lieux, les formules en wolof et les couleurs des taxis et des bus doivent encore être relus par des Dakarois. DAKAR LIFE est un titre de travail."]]:
		var p := PanelContainer.new()
		p.theme_type_variation = "Card"
		p.mouse_filter = Control.MOUSE_FILTER_PASS
		v.add_child(p)
		var c := Ui.col(4)
		c.mouse_filter = Control.MOUSE_FILTER_PASS
		p.add_child(c)
		c.add_child(Ui.label(q[0], 26, Ui.YELLOW, "label", 700))
		c.add_child(Ui.para(q[1], 21))


# ---------- carte ----------
func atlas() -> void:
	if not g.playing or not (g.mode in [Game.PLAY, Game.PANEL]) or g._busy:
		return
	var c := _push("carte")
	var v := _full(c)
	var h := Ui.row(8)
	v.add_child(h)
	h.add_child(Ui.icon("map", 42, Ui.YELLOW))
	var t := Ui.label("Carte de Dakar", 34, Ui.CREAM, "title")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	var map := MapView.new(g)
	h.add_child(Ui.button("", func() -> void: map.scale_at(1.6, map.size * 0.5), "Blue", "add", 60))
	h.add_child(Ui.button("−", func() -> void: map.scale_at(0.62, map.size * 0.5), "Blue", "", 60))
	h.add_child(Ui.button("", func() -> void:
		map.zoom = 0.0
		map._clampit(), "Blue", "explore", 60))
	h.add_child(Ui.button("Moi", func() -> void:
		map.center = Vector2(g.at().x, g.at().z)
		map.zoom = 0.6
		map._clampit(), "Blue", "location_on", 60))
	h.add_child(_cross())
	var body := Ui.row(10)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)
	map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(map)
	var side := Ui.col(8)
	side.custom_minimum_size = Vector2(390, 0)
	body.add_child(side)
	var box := Ui.col(6)
	side.add_child(box)
	var nm := Ui.label("Touche la carte ou un lieu", 25, Ui.YELLOW, "label", 700)
	nm.clip_text = true
	box.add_child(nm)
	var info := Ui.label("pour t'y rendre aussitôt", 20, Ui.MUTED, "label", 600)
	box.add_child(info)
	var go := _btn("M'y poser", func() -> void: g.travel(map.pick, map.pick_name), "Button", "directions_walk", 62)
	var up := _btn("Survoler", func() -> void: g.travel(map.pick, map.pick_name, 90.0), "Blue", "keyboard_double_arrow_up", 62)
	var mark := _btn("Repère", func() -> void:
		g.waypoint = map.pick
		g.way_name = map.pick_name
		close_all()
		g.hud.toast("Repère posé", "flag", Ui.SKY), "Blue", "flag", 62)
	var r := Ui.row(6)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	up.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(go)
	box.add_child(r)
	mark.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(up)
	r.add_child(mark)
	for b: Button in [go, up, mark]:
		b.disabled = true
	map.picked.connect(func(p: Vector3, s: String) -> void:
		nm.text = s if s != "" else "Point choisi"
		info.text = "%s · à %s" % [g.where(p), _far(p)]
		for b: Button in [go, up, mark]:
			b.disabled = false)
	side.add_child(Ui.Frieze.new(10))
	var list := _scroll(side, 60)
	list.add_theme_constant_override("separation", 5)
	_kinds(list, map)


func _far(p: Vector3) -> String:
	var d := Vector2(p.x - g.at().x, p.z - g.at().z).length()
	return "%d m" % int(d) if d < 1000.0 else ("%.1f km" % (d / 1000.0)).replace(".", ",")


func _kinds(list: VBoxContainer, map: MapView) -> void:
	_empty(list)
	map.only = ""
	map._clampit()
	for k: String in Places.ORDER:
		var n := Places.of(k).size()
		if n > 0:
			list.add_child(_btn("%s (%d)" % [Places.KINDS[k][0], n], _kind.bind(k, list, map), "Ghost", Places.KINDS[k][1], 58))


func _kind(k: String, list: VBoxContainer, map: MapView) -> void:
	_empty(list)
	map.only = k
	map._clampit()
	list.add_child(_btn("Toutes les catégories", _kinds.bind(list, map), "Blue", "arrow_back", 56))
	for d: Dictionary in Places.of(k):
		var b := _btn(d.n, map.show_place.bind(d.pos, d.n), "Ghost", Places.KINDS[k][1], 56)
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 21)
		list.add_child(b)
	(list.get_parent().get_parent() as ScrollContainer).scroll_vertical = 0


func _empty(list: Control) -> void:
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()


## Page pleine, marges du téléphone respectées.
func _full(c: Control) -> VBoxContainer:
	var bg := ColorRect.new()
	bg.color = Color(Ui.NIGHT, 0.97)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.add_child(bg)
	var s := Ui.safe(root)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", int(s.position.x) + 18)
	m.add_theme_constant_override("margin_right", int(root.size.x - s.end.x) + 18)
	m.add_theme_constant_override("margin_top", 12)
	m.add_theme_constant_override("margin_bottom", 12)
	c.add_child(m)
	var v := Ui.col(8)
	m.add_child(v)
	return v


# ---------- outils de visite ----------
func tools(tab := "vehicules") -> void:
	if not g.playing or not (g.mode in [Game.PLAY, Game.PANEL]) or g._busy:
		return
	if top_name == "outils":
		var last: Array = stack.pop_back()
		(last[0] as Control).queue_free()
	var c := _push("outils")
	var v := _full(c)
	var h := Ui.row(8)
	v.add_child(h)
	for t: Array in TABS:
		var b := Ui.button(t[1], tools.bind(t[0]), "Button" if t[0] == tab else "Ghost", t[2], 64)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(b)
	h.add_child(_cross())
	v.add_child(Ui.Frieze.new(12))
	call("_tab_" + tab, v)
	_focus(c)


func _tab_vehicules(o: VBoxContainer) -> void:
	o.add_child(Ui.para("Choisis un véhicule : il arrive dans la rue la plus proche et tu es au volant. Pour le TER et le BRT, va à une station : le bouton pour monter apparaît quand les portes s'ouvrent.", 22, Ui.MUTED))
	var v := _scroll(o, 100)
	for d: Array in [["taxi", "Taxi jaune et noir", "Berline, 4 portes", "local_taxi"], ["compacte", "Petite voiture", "Légère et nerveuse", "directions_car"], ["moto", "Moto", "La plus rapide dans les ruelles", "two_wheeler"]]:
		var h := _card(v)
		h.add_child(Ui.icon(d[3], 54, Ui.YELLOW))
		var c := Ui.col(0)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(c)
		c.add_child(Ui.label(d[1], 27, Ui.CREAM, "label", 700))
		c.add_child(Ui.label(d[2], 21, Ui.MUTED, "label", 600))
		h.add_child(_btn("Conduire", g.summon.bind(d[0]), "Button", "play_arrow"))


func _tab_heure(o: VBoxContainer) -> void:
	var v := _scroll(o, 100)
	var l := g.world.light
	var h := _line(v, "Heure")
	var s := HSlider.new()
	s.custom_minimum_size = Vector2(620, 56)
	s.min_value = 0.0
	s.max_value = 23.75
	s.step = 0.25
	s.value = l.hour
	s.scrollable = false
	var t := Ui.label(l.clock(), 28, Ui.YELLOW, "label", 700)
	t.custom_minimum_size = Vector2(90, 0)
	s.value_changed.connect(func(x: float) -> void:
		l.hour = x
		l.apply(true)
		t.text = l.clock())
	h.add_child(s)
	h.add_child(t)
	var r := Ui.row(8)
	v.add_child(r)
	for q: Array in [["Lever du soleil", 6.9], ["Midi", 12.5], ["Fin d'après-midi", 17.2], ["Coucher", 18.7], ["Nuit", 21.5]]:
		var b := _btn(q[0], func() -> void: s.value = q[1], "Ghost", "", 60)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(b)
	_flip_fn(v, "Le temps s'écoule", l.flow, func(x: bool) -> void: l.flow = x)
	for q: Array in SKIES:
		var c := _line(v, q[0])
		c.add_child(_btn("Choisir", func() -> void:
			l.cloud = q[1]; l.cloud_target = q[1]
			l.haze = q[2]; l.haze_target = q[2]
			l.rain = q[3]; l.rain_target = q[3]
			l.keep_weather(1800.0)
			l.apply(true)
			close_all(), "Blue", q[4], 60))


func _tab_tenues(o: VBoxContainer) -> void:
	var v := _scroll(o, 100)
	for id: String in Wardrobe.OUTFITS:
		var d: Dictionary = Wardrobe.OUTFITS[id]
		var h := _card(v)
		h.add_child(Swatch.new(d.look))
		var n := Ui.label(d.name, 27, Ui.CREAM, "label", 700)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(n)
		var on := g.state.outfit == id
		var b := _btn("Portée" if on else "Porter", func() -> void:
			wear(id)
			tools("tenues"), "Button", "checkroom")
		b.disabled = on
		h.add_child(b)


## Échantillon des deux tissus d'une tenue.
class Swatch extends Control:
	var a := Color.WHITE
	var b := Color.WHITE
	var c := Color.WHITE

	func _init(look: Dictionary) -> void:
		a = look.top1; b = look.top2; c = look.bot1
		custom_minimum_size = Vector2(84, 84)

	func _draw() -> void:
		draw_style_box(Ui.box(a, 12, 3, Ui.CREAM, Vector4.ZERO), Rect2(2, 2, 80, 80))
		for i in 4:
			for j in 2:
				draw_circle(Vector2(18 + i * 16, 18 + j * 18 + (i % 2) * 8), 5, b, true, -1, true)
		draw_rect(Rect2(5, 56, 74, 23), c)


func wear(id: String) -> void:
	g.state.outfit = id
	g.hero.dress(id)
	if g.ride and g.ride.driver:
		g.ride.driver.wear(load("res://assets/chars/%s.res" % Wardrobe.OUTFITS[id].body), Wardrobe.hero_look(id))
	g.sound.play("tissu", -6.0)


