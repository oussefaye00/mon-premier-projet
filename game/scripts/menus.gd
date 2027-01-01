class_name Menus
extends CanvasLayer
## Tous les écrans : accueil, pause, réglages, carnet, commerces, bus, sommeil, page du carnet, fin de chapitre.
## Chaque bouton agit ; aucun écran n'est décoratif.

const VERSION := "Prototype 0.1"
const TABS := [["missions", "Missions", "flag"], ["carte", "Carte", "map"], ["sac", "Sac", "shopping_bag"], ["tenues", "Tenues", "checkroom"], ["gens", "Relations", "favorite"], ["moi", "Moi", "person"], ["album", "Photos", "photo_camera"]]
const WHO := {coumba = "Vendeuse de café Touba, devant la gare. Membre de la tontine.", sarr = "Ancien cheminot. Garde les arbres de la Place de l'Indépendance.", pape = "Apprenti de car rapide. Connaît toutes les lignes, et presque tous les prix.",
	sokhna = "Étudiante en architecture. Photographie le Plateau avant qu'il ne change.", maimouna = "Couturière face à Sandaga. Mesure tout, même les promesses.", ibou = "Ton oncle, taximan. Personne ne l'a vu depuis samedi."}
const MEALS := [["Thiéboudienne", "Riz, poisson, légumes. Le plat qui répare tout.", 1000, 0.60, 0.12], ["Yassa poulet", "Oignons, citron, moutarde. On en reprend.", 1000, 0.52, 0.08], ["Mafé", "Sauce arachide, viande et patate douce.", 1000, 0.55, 0.06], ["Bissap frais", "Rouge, sucré, glacé.", 100, 0.09, 0.03], ["Café Touba", "Poivré. Pour repartir.", 100, 0.14, 0.0]]
var g: Game
var root: Control
var stack: Array = []                # [Control, Callable à la fermeture, nom]
var top_name := ""
var _pic: Control
var _haggled := {}                   # vendeur -> remise obtenue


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
	if stack.is_empty() or e.is_echo() or g.mode == Game.TALK:
		return
	if e.is_action_pressed("pause") or e.is_action_pressed("ui_cancel") or (top_name == "carnet" and (e.is_action_pressed("book") or e.is_action_pressed("map"))):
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
	close_picture()
	if g.mode == Game.PANEL:
		g.mode = Game.PLAY


## Touche retour du téléphone, Échap, croix.
func back() -> void:
	if g._busy:
		return
	if g.mode == Game.PHOTO:
		g.jobs.stop_photo()
	elif top_name == "accueil":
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


## Barre de progression simple.
func _bar(v: float, color: Color, w := 220.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, 16)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.draw.connect(func() -> void:
		c.draw_style_box(Ui.box(Color(1, 1, 1, 0.14), 8, 0, color, Vector4.ZERO), Rect2(Vector2.ZERO, c.size))
		if v > 0.01:
			c.draw_style_box(Ui.box(color, 8, 0, color, Vector4.ZERO), Rect2(Vector2.ZERO, Vector2(maxf(c.size.x * clampf(v, 0.0, 1.0), 16.0), c.size.y))))
	return c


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
	v.add_child(Ui.label("Le carnet · Chapitre 1 : le Plateau", 25, Ui.CREAM, "label", 600))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	v.add_child(gap)
	if State.exists():
		var st := State.read()
		if st:
			v.add_child(Ui.button("Continuer   %s, jour %d" % [st.name, st.day], func() -> void: g.resume(), "Button", "play_arrow", 82))
	v.add_child(Ui.button("Nouvelle partie", naming, "Blue" if State.exists() else "Button", "add", 82))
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


func naming() -> void:
	var o := _sheet("prenom", "Comment t'appelles-tu ?", "person", 760)
	if State.exists():
		var w := Ui.para("Une partie existe déjà. Commencer efface cette sauvegarde.", 22, Ui.YELLOW)
		o.add_child(w)
	var e := LineEdit.new()
	e.text = "Modou"
	e.max_length = 14
	e.custom_minimum_size = Vector2(0, 74)
	e.select_all_on_focus = true
	o.add_child(e)
	var r := Ui.row(10)
	o.add_child(r)
	for n in ["Modou", "Cheikh", "Ousmane", "Idrissa", "Malick"]:
		var b := _btn(n, func() -> void: e.text = n, "Ghost", "", 60)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(b)
	o.add_child(Ui.para("Tu arrives à Dakar par le premier train. Ton oncle Ibou, taximan, ne répond plus depuis trois jours.", 22, Ui.MUTED))
	var start := func() -> void: g.new_game(e.text.strip_edges())
	e.text_submitted.connect(func(_t: String) -> void: start.call())
	o.add_child(Ui.button("Commencer", start, "Button", "play_arrow", 84))


# ---------- pause ----------
func pause() -> void:
	if not g.playing or g.mode != Game.PLAY:
		return
	var o := _sheet("pause", "Pause", "pause", 560)
	o.add_child(Ui.button("Reprendre", close_top, "Button", "play_arrow"))
	o.add_child(Ui.button("Carnet et carte", func() -> void: book("missions"), "Blue", "menu_book"))
	var s := Ui.button("Sauvegarder", func() -> void: pass, "Blue", "save")
	s.pressed.connect(func() -> void:
		g.mode = Game.PLAY
		var ok := g.save()
		g.mode = Game.PANEL
		s.text = "Partie sauvegardée" if ok else "Sauvegarde impossible ici")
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
		v.add_child(Ui.para("Clavier : %s%s%s%s bouger · %s courir · %s sauter · %s agir · %s véhicule · %s caméra · %s carte · %s carnet · %s klaxon. Manette reconnue." % [c.key("up"), c.key("left"), c.key("down"), c.key("right"), c.key("sprint"), c.key("jump"), c.key("act"), c.key("ride"), c.key("cam"), c.key("map"), c.key("book"), c.key("horn")], 20, Ui.MUTED))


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
	var h := _line(parent, text)
	var on: bool = Prefs._me().get(key)
	var b := _btn("Oui" if on else "Non", func() -> void: pass, "Button" if on else "Ghost", "", 60)
	b.custom_minimum_size.x = 120
	b.pressed.connect(func() -> void:
		var x: bool = not Prefs._me().get(key)
		Prefs._me().set(key, x)
		b.text = "Oui" if x else "Non"
		b.theme_type_variation = "" if x else "Ghost"
		if fn.is_valid():
			fn.call())
	h.add_child(b)


# ---------- crédits ----------
func credits() -> void:
	var o := _sheet("credits", "Crédits et sources", "copyright", 1080)
	var v := _scroll(o, 480)
	for q: Array in [
		["Ce que montre la ville", "Le tracé des rues, des bâtiments, des places et de la côte du Plateau vient de données ouvertes. Les façades, les couleurs, les enseignes, les commerces, les cours et l'intérieur des bâtiments sont inventés. Les bâtiments repères sont des interprétations libres posées sur leur emplacement réel : ce ne sont pas des copies exactes."],
		["Données géographiques", "Overture Maps Foundation (overturemaps.org), qui réunit notamment © les contributeurs d'OpenStreetMap, sous licence ODbL.\nHauteurs de bâtiments : Google Open Buildings 2.5D Temporal, CC BY 4.0.\nRelief : Copernicus DEM GLO-30, © DLR e.V. 2010-2014 et © Airbus Defence and Space GmbH 2014-2018, fourni dans le cadre de Copernicus par l'Union européenne et l'ESA ; tous droits réservés."],
		["Personnages", "Corps : MakeHuman et MPFB, sous licence CC0. Animations : bibliothèques CC0 de Quaternius et mesh2motion. Vêtements, tissus et visages : dessinés pour le jeu. Tous les personnages sont inventés."],
		["Véhicules", "Modèles originaux, sans marque. Le car rapide du jeu s'inspire de l'art de la rue dakaroise ; il ne copie aucun véhicule existant."],
		["Musique et sons", "Entièrement fabriqués par synthèse pour ce jeu. Aucun morceau existant n'est repris."],
		["Lettres et symboles", "Lilita One, Baloo 2, Rubik, Caveat Brush, Bangers, Lobster, Shrikhand, Bungee, Anton, Archivo Black, Barlow : SIL Open Font License. Symboles : Material Symbols, Google, licence Apache 2.0."],
		["Moteur", "Godot Engine, licence MIT. © 2014 à aujourd'hui, les contributeurs de Godot. © 2007-2014 Juan Linietsky, Ariel Manzur. Physique : Jolt Physics, licence MIT."],
		["À vérifier avec toi", "Les prix, les formules en wolof et la répartition des couleurs des taxis doivent encore être relus par des Dakarois. DAKAR LIFE est un titre de travail."]]:
		var p := PanelContainer.new()
		p.theme_type_variation = "Card"
		p.mouse_filter = Control.MOUSE_FILTER_PASS
		v.add_child(p)
		var c := Ui.col(4)
		c.mouse_filter = Control.MOUSE_FILTER_PASS
		p.add_child(c)
		c.add_child(Ui.label(q[0], 26, Ui.YELLOW, "label", 700))
		c.add_child(Ui.para(q[1], 21))


# ---------- carnet ----------
func book(tab := "missions") -> void:
	if not g.playing or not (g.mode in [Game.PLAY, Game.PANEL]):
		return
	if top_name == "carnet":
		var last: Array = stack.pop_back()
		(last[0] as Control).queue_free()
	var c := _push("carnet")
	c.modulate.a = 1.0
	var bg := ColorRect.new()
	bg.color = Color(Ui.NIGHT, 0.97)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.add_child(bg)
	var s := Ui.safe(root)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", int(s.position.x) + 22)
	m.add_theme_constant_override("margin_right", int(root.size.x - s.end.x) + 22)
	m.add_theme_constant_override("margin_top", 14)
	m.add_theme_constant_override("margin_bottom", 14)
	c.add_child(m)
	var v := Ui.col(8)
	m.add_child(v)
	var h := Ui.row(8)
	v.add_child(h)
	for t: Array in TABS:
		if t[0] == "album" and g.story.q("photos") < 0:
			continue
		var b := Ui.button(t[1], book.bind(t[0]), "Button" if t[0] == tab else "Ghost", t[2], 64)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 21)
		for k in ["normal", "hover", "pressed"]:
			var sb: StyleBoxFlat = b.get_theme_stylebox(k).duplicate()
			sb.content_margin_left = 58
			sb.content_margin_right = 8
			b.add_theme_stylebox_override(k, sb)
		h.add_child(b)
	h.add_child(_cross())
	v.add_child(Ui.Frieze.new(12))
	call("_tab_" + tab, v)
	if tab == "missions" or tab == "sac":
		_focus(c)


func _tab_missions(o: VBoxContainer) -> void:
	var v := _scroll(o, 100)
	var s := g.state
	var ids := []
	for id: String in Story.QUESTS:
		if g.story.q(id) >= 0:
			ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool: return g.story.q(a) < Story.DONE and g.story.q(b) == Story.DONE)
	for id: String in ids:
		var d: Dictionary = Story.QUESTS[id]
		var n := g.story.q(id)
		var done := n == Story.DONE
		var h := _card(v)
		h.add_child(Ui.icon("check" if done else d.icon, 46, Ui.GREEN.lightened(0.3) if done else Ui.YELLOW))
		var c := Ui.col(3)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.mouse_filter = Control.MOUSE_FILTER_PASS
		h.add_child(c)
		c.add_child(Ui.label(d.title + ("" if d.main else "   (service)"), 29, Ui.CREAM if not done else Ui.MUTED, "label", 700))
		c.add_child(Ui.para(d.end if done else d.about, 21, Ui.MUTED))
		if not done:
			c.add_child(Ui.para("› " + d.steps[mini(n, d.steps.size() - 1)], 23, Ui.YELLOW))
			var on: bool = s.tracked == id
			var b := _btn("Suivie" if on else "Suivre", func() -> void:
				s.tracked = id
				g._route_to = Vector3.INF
				book("missions"), "Button" if on else "Blue", "my_location", 66)
			b.custom_minimum_size.x = 170
			b.disabled = on
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(b)
	if not g.state.pages.is_empty():
		var h := _card(v)
		h.add_child(Ui.icon("receipt_long", 46, Ui.YELLOW))
		var l := Ui.para("Pages retrouvées : %d. La suite est à la Médina." % s.pages.size(), 23)
		h.add_child(l)
		h.add_child(_btn("Lire la page", page.bind("page1"), "Blue", "menu_book"))
	v.add_child(Ui.label("Gagner sa vie", 27, Ui.YELLOW, "title"))
	for q: Array in [["coffee", "Livrer des cafés", "Parle à Tata Coumba, devant la gare, entre 6 h 30 et 20 h.", g.story.q("train") == Story.DONE], ["local_taxi", "Conduire le taxi d'Ibou", "Au volant du taxi, choisis « Prendre des clients ». Le prix se discute avant de monter.", g.story.q("cles") == Story.DONE], ["photo_camera", "Photos pour Sokhna", "Près des huit lieux marqués, sors l'appareil. 700 F par étoile.", g.story.q("photos") >= 0], ["two_wheeler", "Louer une moto ou une voiture", "Demande à Pape, à l'arrêt de l'Hôtel de Ville. Il faut être un « visage connu ».", g.story.q("cles") == Story.DONE]]:
		var h := _card(v)
		h.add_child(Ui.icon(q[0] if q[3] else "lock", 38, Ui.SKY if q[3] else Ui.MUTED))
		var c := Ui.col(0)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(c)
		c.add_child(Ui.label(q[1], 25, Ui.CREAM if q[3] else Ui.MUTED, "label", 700))
		c.add_child(Ui.para(q[2] if q[3] else "Avance dans l'histoire pour débloquer cette activité.", 20, Ui.MUTED))


func _tab_carte(o: VBoxContainer) -> void:
	var b := Control.new()
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.clip_contents = true
	o.add_child(b)
	var mv := MapView.new(g)
	mv.set_anchors_preset(Control.PRESET_FULL_RECT)
	b.add_child(mv)
	var info := Ui.label("Touche la carte pour poser un repère : l'itinéraire s'affiche.", 21, Ui.CREAM, "label", 600)
	var tag := StyleBoxFlat.new()                  # lisible par-dessus les noms de rues
	tag.bg_color = Color(Ui.DEEP, 0.9)
	tag.set_corner_radius_all(12)
	tag.content_margin_left = 14
	tag.content_margin_right = 14
	tag.content_margin_top = 5
	tag.content_margin_bottom = 7
	info.add_theme_stylebox_override("normal", tag)
	info.position = Vector2(12, 12)
	b.add_child(info)
	var side := Ui.col(10)
	side.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	side.offset_left = -92
	side.offset_right = -14
	side.offset_top = -170
	b.add_child(side)
	for q: Array in [["zoom_in", func() -> void: mv.scale_at(1.35, mv.size * 0.5), "Blue"], ["zoom_out", func() -> void: mv.scale_at(0.74, mv.size * 0.5), "Blue"], ["my_location", func() -> void:
		mv.center = Vector2(g.at().x, g.at().z)
		mv.queue_redraw(), "Blue"], ["delete", func() -> void:
		g.waypoint = Vector3.INF
		g._route_to = Vector3.INF
		info.text = "Repère effacé."
		mv.queue_redraw(), "Red"]]:
		var x := Ui.button("", q[1], q[2], q[0], 74)
		x.custom_minimum_size = Vector2(78, 74)
		side.add_child(x)
	mv.picked.connect(func(p: Vector3) -> void:
		if p.x < Limits.X0 or p.x > Limits.X1 or p.z < Limits.Z0 or p.z > Limits.Z1:
			info.text = "Cet endroit n'est pas encore construit."
			return
		g.waypoint = Vector3(p.x, 0, p.z)
		g._route_to = Vector3.INF
		g._guide(0.0, g.at())
		g.sound.play("clic", -8.0)
		var st := g.world.roads.street(p)
		info.text = "Repère posé%s : %s" % [" près de " + st if st != "" else "", Hud._far(maxf(g.hud.goal_dist, 0.0))])
	mv.grab_focus.call_deferred()


func _tab_sac(o: VBoxContainer) -> void:
	var s := g.state
	o.add_child(Ui.label("%d objet%s sur %d · %s" % [s.load_count(), "s" if s.load_count() > 1 else "", s.capacity(), Ui.francs(s.money)], 24, Ui.MUTED, "label", 600))
	var v := _scroll(o, 100)
	if s.bag.is_empty():
		v.add_child(Ui.para("Ton sac est vide. Les kiosques, les vendeuses de fruits et la boutique Sunu Kër vendent de quoi tenir la journée.", 24))
	for id: String in s.bag:
		var d: Dictionary = Goods.LIST[id]
		var h := _card(v)
		h.add_child(Ui.icon(d.icon, 42, Ui.YELLOW))
		var c := Ui.col(0)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(c)
		c.add_child(Ui.label("%s%s" % [d.name, " × %d" % int(s.bag[id]) if int(s.bag[id]) > 1 else ""], 27, Ui.CREAM, "label", 700))
		c.add_child(Ui.para(d.text + _effect(d), 21, Ui.MUTED))
		if id == "page1":
			h.add_child(_btn("Lire", page.bind("page1"), "Button", "menu_book"))
		elif not d.get("mission", false):
			h.add_child(_btn("Utiliser", func() -> void:
				if s.take(id):
					_consume(id)
					book("sac"), "Button", "check"))


func _effect(d: Dictionary) -> String:
	var t := ""
	if d.get("energy", 0.0) > 0.0:
		t += "  +%d %% d'énergie" % int(round(d.energy * 100.0))
	if d.get("health", 0.0) > 0.0:
		t += "  +%d %% de santé" % int(round(d.health * 100.0))
	return t


func _consume(id: String) -> void:
	var d: Dictionary = Goods.LIST[id]
	g.state.feed(d.energy, d.health)
	g.sound.play("boire" if id in ["cafe", "bissap", "eau"] else "croque", -8.0)
	if g.ride == null and g.hero.active:
		g.hero.person.gesture("drink")


func _tab_tenues(o: VBoxContainer) -> void:
	var s := g.state
	o.add_child(Ui.para("La tenue change la première impression : les prix, les courses et certains regards. On en trouve d'autres à l'atelier de Maïmouna, face à Sandaga.", 21, Ui.MUTED))
	var v := _scroll(o, 100)
	for id: String in Wardrobe.OUTFITS:
		if id in s.outfits:
			_outfit(v, id, "Portée" if s.outfit == id else "Porter", s.outfit == id, func() -> void:
				wear(id)
				book("tenues"))


func _outfit(v: Control, id: String, text: String, on: bool, fn: Callable, price := 0) -> void:
	var d: Dictionary = Wardrobe.OUTFITS[id]
	var h := _card(v)
	var sw := Swatch.new(d.look)
	h.add_child(sw)
	var c := Ui.col(0)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(c)
	c.add_child(Ui.label(d.name, 27, Ui.CREAM, "label", 700))
	c.add_child(Ui.para("Première impression : %s" % ["simple", "soignée", "élégante", "remarquable"][int(d.flair)], 21, Ui.MUTED))
	if price > 0:
		c.add_child(Ui.label(Ui.francs(price), 24, Ui.YELLOW, "label", 700))
	var b := _btn(text, fn, "Button", "checkroom")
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


func _tab_gens(o: VBoxContainer) -> void:
	var v := _scroll(o, 100)
	var s := g.state
	var met := {coumba = g.story.q("train") >= 1, sarr = g.story.q("train") == Story.DONE, pape = s.flag("pape_vu"), sokhna = g.story.q("cles") >= 3, maimouna = g.story.q("page") >= 1, ibou = true}
	var faces: Texture2D = load("res://assets/tex/portraits.png") if ResourceLoader.exists("res://assets/tex/portraits.png") else null
	for id: String in ["coumba", "sarr", "pape", "sokhna", "maimouna", "ibou"]:
		if not met[id]:
			continue
		var h := _card(v)
		if faces:
			var t := TextureRect.new()
			var a := AtlasTexture.new()
			a.atlas = faces
			var w := faces.get_width() / 6.0
			a.region = Rect2(["coumba", "sarr", "pape", "sokhna", "maimouna", "ibou"].find(id) * w, 0, w, w)
			t.texture = a
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.custom_minimum_size = Vector2(104, 104)
			h.add_child(t)
		else:
			h.add_child(Ui.icon("person", 60, Ui.YELLOW))
		var c := Ui.col(3)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(c)
		c.add_child(Ui.label(Cast.NAMES[id], 28, Ui.CREAM, "label", 700))
		c.add_child(Ui.para(WHO[id], 21, Ui.MUTED))
		if id != "ibou":
			var r := Ui.row(12)
			c.add_child(r)
			r.add_child(Ui.label("Confiance", 20, Ui.CREAM, "label", 600))
			r.add_child(_bar(float(s.trust[id]) / 60.0, Ui.RED.lightened(0.15), 320))


func _tab_moi(o: VBoxContainer) -> void:
	var v := _scroll(o, 100)
	var s := g.state
	var h := _card(v)
	h.add_child(Ui.icon("person", 60, Ui.YELLOW))
	var c := Ui.col(4)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(c)
	c.add_child(Ui.label(s.name, 34, Ui.CREAM, "title"))
	var r := s.rank()
	c.add_child(Ui.label("Réputation : %s" % State.RANKS[r], 24, Ui.YELLOW, "label", 700))
	var a: float = State.RANK_AT[r]
	var b: float = State.RANK_AT[r + 1] if r < 3 else 100.0
	c.add_child(_bar((s.fame - a) / (b - a), Ui.YELLOW, 420))
	c.add_child(Ui.para(["On ne te connaît pas encore. Salue, rends service, tiens parole.", "On te reconnaît dans la rue. Pape accepte de te louer un véhicule.", "On te fait confiance. Les prix baissent avant même que tu parles.", "Le quartier t'appelle par ton prénom."][r], 21, Ui.MUTED))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	for k: String in State.SKILLS:
		var q := _card(grid)
		(q.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		q.add_child(Ui.icon({marche = "directions_walk", volant = "directions_car", tchatche = "forum", debrouille = "work"}[k], 38, Ui.SKY))
		var d := Ui.col(2)
		d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		q.add_child(d)
		d.add_child(Ui.label("%s   niveau %d" % [State.SKILLS[k], s.level(k)], 24, Ui.CREAM, "label", 700))
		d.add_child(_bar(s.progress(k), Ui.SKY, 240))
		d.add_child(Ui.para({marche = "Tu te fatigues moins vite.", volant = "Le véhicule accroche mieux, les pourboires montent.", tchatche = "Tu marchandes mieux.", debrouille = "Tu portes plus d'objets et gagnes plus en livraison."}[k], 19, Ui.MUTED))
	var t: Dictionary = s.stats
	v.add_child(Ui.para("%s km à pied · %d courses de taxi · %d tournées de café · %d saluts · %d services rendus · %d nuits · %s gagnés en tout" % [("%.1f" % (float(t.metres) / 1000.0)).replace(".", ","), int(t.courses), int(t.livraisons), int(t.saluts), int(t.services), int(t.nuits), Ui.francs(int(t.gagne))], 22, Ui.MUTED))


func _tab_album(o: VBoxContainer) -> void:
	var v := _scroll(o, 100)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	v.add_child(grid)
	for k: String in Jobs.SIGHTS:
		var q := _card(grid, false)
		(q.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var c := Ui.col(4)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		q.add_child(c)
		var n := int(g.state.photos.get(k, 0))
		var f := State.home + "photos/%s.jpg" % k
		if n > 0 and FileAccess.file_exists(f):
			var im := Image.load_from_file(f)
			var t := TextureRect.new()
			t.texture = ImageTexture.create_from_image(im)
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			t.custom_minimum_size = Vector2(0, 128)
			c.add_child(t)
		else:
			var i := Ui.icon("photo_camera", 48, Color(Ui.CREAM, 0.3))
			i.custom_minimum_size = Vector2(0, 128)
			c.add_child(i)
		c.add_child(Ui.para(Jobs.SIGHTS[k].name, 20))
		var r := Ui.row(4)
		c.add_child(r)
		for i in 3:
			r.add_child(Ui.icon("star", 26, Ui.YELLOW if i < n else Color(1, 1, 1, 0.2)))


# ---------- commerces ----------
func shop(kind: String, who: Crowd.Ped = null) -> void:
	if not (g.mode in [Game.PLAY, Game.PANEL]):
		return
	if top_name == "commerce":
		var last: Array = stack.pop_back()
		(last[0] as Control).queue_free()
	elif g.world.crowd and who == null and g.room == "":
		return
	var key := "%s%d" % [kind, who.get_instance_id() if who else 0]
	var cut: float = _haggled.get(key, 0.0)
	var o := _sheet("commerce", {fruits = "Fruits et arachides", cafe = "Café Touba", kiosque = "Boissons et petites choses", natte = "Vendeur sur natte", cantine = "Cantine du marché"}.get(kind, "Étal"), "shopping_bag", 900)
	var s := g.state
	o.add_child(Ui.label("Tu as %s · Sac : %d sur %d" % [Ui.francs(s.money), s.load_count(), s.capacity()], 23, Ui.MUTED, "label", 600))
	for id: String in Goods.STOCK[kind]:
		var d: Dictionary = Goods.LIST[id]
		var p := s.price(int(d.price), cut)
		var h := _card(o)
		h.add_child(Ui.icon(d.icon, 42, Ui.YELLOW))
		var c := Ui.col(0)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(c)
		c.add_child(Ui.label("%s · %s" % [d.name, Ui.francs(p)], 26, Ui.CREAM, "label", 700))
		c.add_child(Ui.para(d.text + _effect(d), 20, Ui.MUTED))
		var a := _btn("Prendre", func() -> void:
			if s.pay(p):
				_consume(id)
				shop(kind, who), "Button", "check")
		a.disabled = s.money < p
		h.add_child(a)
		var b := _btn("Garder", func() -> void:
			if s.load_count() < s.capacity() and s.pay(p):
				s.give(id)
				g.sound.play("objet", -8.0)
				shop(kind, who), "Blue", "shopping_bag")
		b.disabled = s.money < p or s.load_count() >= s.capacity()
		h.add_child(b)
	if not _haggled.has(key):
		o.add_child(_btn("Marchander avec le sourire", func() -> void:
			_haggled[key] = _haggle()
			if who and not who.dead:
				g.world.crowd.answer(who, g.hero.global_position, "Pour toi, d'accord." if _haggled[key] > 0.0 else "À ce prix-là, c'est moi qui te paie !", 3.0)
			shop(kind, who), "Blue", "handshake", 70))
	elif cut > 0.0:
		o.add_child(Ui.para("Prix marchandé : %d %% de moins." % int(round(cut * 100.0)), 22, Ui.GREEN.lightened(0.4)))
	else:
		o.add_child(Ui.para("Le vendeur a ri, mais le prix n'a pas bougé.", 22, Ui.MUTED))


## Remise obtenue : dépend du bagout, de la tenue et de la réputation, avec une part de chance.
func _haggle() -> float:
	var s := g.state
	s.train("tchatche", 6.0)
	if randf() < 0.45 + s.flair():
		g.sound.play("indice", -8.0)
		return 0.12 + s.level("tchatche") * 0.015
	return 0.0


func canteen() -> void:
	if g.mode != Game.PLAY:
		return
	var o := _sheet("gargote", "Gargote du Rail", "restaurant", 860)
	var s := g.state
	o.add_child(Ui.label("Tu as %s · Énergie %d %%" % [Ui.francs(s.money), int(round(s.energy * 100.0))], 23, Ui.MUTED, "label", 600))
	for m: Array in MEALS:
		var h := _card(o)
		var c := Ui.col(0)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(c)
		c.add_child(Ui.label("%s · %s" % [m[0], Ui.francs(m[2])], 26, Ui.CREAM, "label", 700))
		c.add_child(Ui.para("%s  +%d %% d'énergie" % [m[1], int(round(m[3] * 100.0))], 20, Ui.MUTED))
		var b := _btn("Commander", _eat.bind(m), "Button", "restaurant")
		b.disabled = s.money < int(m[2])
		h.add_child(b)


func _eat(m: Array) -> void:
	if not g.state.pay(int(m[2])):
		return
	close_all()
	if float(m[3]) > 0.3:
		g._busy = true
		g.hero.frozen = true
		await g.fade_out("Bon appétit…", 0.35)
		g.world.light.pass_time(0.4)
		if not g.bot:
			await get_tree().create_timer(0.7).timeout
		g.state.feed(m[3], m[4])
		g.hero.frozen = false
		g._busy = false
		await g.fade_in()
		g.hud.toast("%s : tu te sens mieux" % m[0], "restaurant", Ui.YELLOW, 3.0)
	else:
		g.state.feed(m[3], m[4])
		g.hero.person.gesture("drink")
		g.sound.play("boire", -8.0)


func outfits_shop() -> void:
	if not (g.mode in [Game.PLAY, Game.PANEL]):
		return
	if g.state.flag("retard") and not g.state.debt.is_empty():
		g.hud.toast("Maïmouna ne te vend rien tant que la dette court", "payments", Ui.RED, 3.5)
		return
	if top_name == "tenues":
		var last: Array = stack.pop_back()
		(last[0] as Control).queue_free()
	var cut: float = _haggled.get("tenues", 0.0)
	var o := _sheet("tenues", "Atelier de Maïmouna", "checkroom", 920)
	var s := g.state
	o.add_child(Ui.label("Tu as %s" % Ui.francs(s.money), 23, Ui.MUTED, "label", 600))
	var v := _scroll(o, 380)
	for id: String in Wardrobe.OUTFITS:
		var own: bool = id in s.outfits
		var p := s.price(int(Wardrobe.OUTFITS[id].price), cut)
		_outfit(v, id, ("Portée" if s.outfit == id else "Porter") if own else ("Acheter" if s.money >= p else "Trop cher"), s.outfit == id or (not own and s.money < p), func() -> void:
			if not id in s.outfits:
				if not s.pay(p):
					return
				s.outfits.append(id)
				s.rely("maimouna", 2.0)
				s.renown(1.0)
			wear(id)
			outfits_shop(), 0 if own else p)
	if not _haggled.has("tenues"):
		o.add_child(_btn("Marchander", func() -> void:
			_haggled["tenues"] = _haggle()
			outfits_shop(), "Blue", "handshake", 70))
	else:
		o.add_child(Ui.para("« Pour toi, %d %% de moins. Et tu ne le dis à personne. »" % int(round(cut * 100.0)) if cut > 0.0 else "« Mon prix est cousu, il ne bouge pas. »", 22, Ui.GREEN.lightened(0.4) if cut > 0.0 else Ui.MUTED))


# ---------- bus ----------
func stop_name(i: int) -> String:
	var r := g.world.roads
	var n: String = r.stop_names[i]
	var st := r.street(r.stop_pos[i])
	return {13: "Hôtel de Ville", 14: "Hôtel de Ville", 20: "Place de l'Indépendance", 21: "Gare Leclerc", 0: "Port de Dakar", 2: "Port, boulevard Abdoulaye Wade", 1: "Avenue Ballay, port", 10: "Avenue Peytavin", 11: "Sandaga, avenue Lamine Gueye", 6: "Cathédrale", 7: "Cathédrale", 12: "Avenue Ballay"}.get(i, st if st != "" else n)


func bus(from: int) -> void:
	if g.mode != Game.PLAY:
		return
	var h := g.world.light.hour
	var o := _sheet("bus", "Où vas-tu ?", "directions_bus", 860)
	if h < 5.5 or h > 22.5:
		o.add_child(Ui.para("Plus de bus à cette heure. Le premier passe à 5 h 30.", 25))
		return
	if not g.jobs.job.is_empty():
		o.add_child(Ui.para("Attention : prendre le bus annule le service en cours.", 22, Ui.YELLOW))
	var r := g.world.roads
	var seen := {stop_name(from): true}
	var list := []
	for i in r.stop_pos.size():
		var n := stop_name(i)
		var d := r.stop_pos[i].distance_to(r.stop_pos[from])
		var p := r.stop_pos[i]
		if seen.has(n) or d < 140.0 or p.x < Limits.X0 + 12 or p.z < Limits.Z0 + 12 or p.x > Limits.X1 - 12 or p.z > Limits.Z1 - 12:
			continue
		seen[n] = true
		list.append([d, i, n])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	o.add_child(Ui.label("%s le trajet. Tu as %s." % [Ui.francs(250), Ui.francs(g.state.money)], 23, Ui.MUTED, "label", 600))
	var v := _scroll(o, 400)
	for q: Array in list:
		var b := _btn("%s   %s" % [q[2], Hud._far(q[0])], _ride_bus.bind(q[1], q[0]), "Blue", "directions_bus", 70)
		b.disabled = g.state.money < 250
		v.add_child(b)


func _ride_bus(i: int, d: float) -> void:
	if g._busy or not g.state.pay(250):
		return
	close_all()
	g._busy = true
	g.jobs.cancel("Tu as pris le bus" if not g.jobs.job.is_empty() else "")
	g.sound.play("bus_porte", -4.0)
	await g.fade_out("En route…", 0.4)
	g.world.light.pass_time(0.12 + d / 14000.0)
	var r := g.world.roads
	var n := r.nearest_link(r.stop_pos[i], 25.0, 0)
	var p := r.ped_at(n[0], n[1]) if n[0] >= 0 else r.stop_pos[i]
	await g.drop_at(p, 0.0)
	g._busy = false
	g.sound.play("bus_porte", -4.0)
	g.hud.announce(stop_name(i), r.street(p), Ui.SKY, 3.0)
	await g.fade_in()
	g.save(true)


# ---------- dormir ----------
func sleep() -> void:
	if g.mode != Game.PLAY:
		return
	var o := _sheet("dormir", "Se reposer", "bed", 700)
	o.add_child(Ui.para("Il est %s. Dormir rend l'énergie et sauvegarde la partie." % g.world.light.clock(), 24))
	o.add_child(Ui.button("Dormir jusqu'à 7 h", _rest.bind(true), "Button", "nightlight"))
	o.add_child(Ui.button("Une sieste de deux heures", _rest.bind(false), "Blue", "chair"))
	o.add_child(Ui.button("Juste sauvegarder", func() -> void:
		close_top()
		g.save(), "Blue", "save"))


func _rest(night: bool) -> void:
	close_all()
	g._busy = true
	g.jobs.cancel("Tu t'es endormi" if not g.jobs.job.is_empty() else "")
	g.hero.frozen = true
	await g.fade_out("Bonne nuit…" if night else "Quelques minutes…", 0.7)
	if not g.bot:
		await get_tree().create_timer(1.0).timeout
	var l := g.world.light
	if night:
		if l.hour >= 7.0:
			l.day += 1
			l.new_day.emit(l.day)
		l.hour = 7.0
		g.state.energy = 1.0
		g.state.health = minf(1.0, g.state.health + 0.5)
		g.state.stats.nuits = int(g.state.stats.nuits) + 1
		l.change_weather()
		l.rain = 0.0
		_haggled.clear()
	else:
		l.pass_time(2.0)
		g.state.energy = minf(1.0, g.state.energy + 0.4)
	l.apply()
	g.hero.frozen = false
	g._busy = false
	g.save(true)
	await g.fade_in(1.0)
	g.hud.toast("Jour %d, %s. Partie sauvegardée." % [l.day, l.clock()], "save", Ui.SKY, 4.0)


# ---------- page du carnet, photo, fin ----------
const PAGES := {
	page1 = ["Tontine des femmes du marché, page 1", "Coumba, café . . . . . . . . 20 000\nNdèye, légumes . . . . . . 25 000\nAïda, tissus . . . . . . . . . 30 000\nFatou, poisson . . . . . . .  — ne peut pas ce mois-ci\n\nIbou, taxi : 70 000, pour Fatou.\n(Il ne veut pas qu'on le dise.)", "Au dos, une autre écriture, pressée :\n\n« Si quelque chose arrive au carnet, chaque page va chez une personne de confiance. La deuxième est à la Médina, près du marché Tilène.\n\nIbou, il ne faut pas que le carnet reste entier. »\n\nAwa"],
}

func page(id: String, side := 0) -> void:
	if not (g.mode in [Game.PLAY, Game.PANEL]):
		return
	if top_name == "page":
		var last: Array = stack.pop_back()
		(last[0] as Control).queue_free()
	var c := _push("page", (func() -> void: g.story.page_read(id)) if side == 1 else Callable())
	var veil := ColorRect.new()
	veil.color = Color(Ui.DEEP, 0.75)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.add_child(veil)
	var m := CenterContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.add_child(m)
	var v := Ui.col(16)
	m.add_child(v)
	var p := PanelContainer.new()
	p.theme_type_variation = "Paper"
	p.custom_minimum_size = Vector2(760, 470)
	p.rotation = -0.012
	v.add_child(p)
	var q := Ui.col(10)
	p.add_child(q)
	var ink := Color("2a2f55")
	q.add_child(Ui.label(PAGES[id][0] if side == 0 else "Au dos de la page", 34, Color("8a2a22"), "hand"))
	q.add_child(Ui.para(PAGES[id][1 + side], 32, ink, "hand"))
	g.sound.play("papier", -5.0)
	v.add_child(Ui.button("Retourner la page" if side == 0 else "Refermer", (func() -> void: page(id, 1)) if side == 0 else close_top, "Button", "replay" if side == 0 else "check", 78))
	_focus(c)


func picture(tex: String, caption: String) -> void:
	close_picture()
	var path := "res://assets/tex/%s.jpg" % tex
	_pic = Control.new()
	_pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_pic)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Ui.box(Color("f7f3ea"), 4, 0, Ui.YELLOW, Vector4(14, 14, 14, 10)))
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	p.offset_left = -590
	p.offset_right = -40
	p.offset_top = 30
	p.rotation = 0.02
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pic.add_child(p)
	var v := Ui.col(8)
	p.add_child(v)
	if ResourceLoader.exists(path):
		var t := TextureRect.new()
		t.texture = load(path)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.custom_minimum_size = Vector2(522, 340)
		v.add_child(t)
	v.add_child(Ui.label(caption, 28, Color("2a2f55"), "hand"))
	g.sound.play("papier", -8.0)


func close_picture() -> void:
	if _pic and is_instance_valid(_pic):
		_pic.queue_free()
	_pic = null


func ending() -> void:
	if g.mode != Game.PLAY:
		return
	var o := _sheet("fin", "Fin du chapitre 1", "menu_book", 940)
	var s := g.state
	var t: Dictionary = s.stats
	o.add_child(Ui.para("La première page est rentrée à la maison. Au marché, on ne dit plus « le voleur ». On dit « Ibou ».", 26))
	o.add_child(Ui.para("Jour %d · %s gagnés · %s km à pied · %d courses · %d services rendus · Réputation : %s" % [g.world.light.day, Ui.francs(int(t.gagne)), ("%.1f" % (float(t.metres) / 1000.0)).replace(".", ","), int(t.courses), int(t.services), State.RANKS[s.rank()]], 23, Ui.YELLOW))
	o.add_child(Ui.para("La deuxième page est à la Médina. Ce quartier n'est pas encore construit : l'histoire s'arrête ici dans cette version. Le Plateau, lui, reste ouvert : le taxi, les cafés, les photos et les rencontres continuent.", 23, Ui.MUTED))
	o.add_child(Ui.button("Continuer à explorer", close_top, "Button", "explore", 80))
	g.sound.play("reussite", -3.0)
