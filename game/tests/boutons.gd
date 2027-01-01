extends "res://tests/bot.gd"
## Appuie, avec de vrais clics au bon endroit de l'écran, sur chaque bouton de chaque page, et vérifie que quelque chose change.
## Vérifie aussi la taille, la position et le recouvrement des boutons, puis toutes les commandes tactiles.

var tried := 0
var dead: Array[String] = []         # boutons sans effet
var hidden: Array[String] = []       # boutons hors de l'écran, trop petits ou couverts
const PARTS := ["accueil", "partie", "carnet", "commerces", "reglages", "carte", "tactile"]


func run() -> void:
	root.notify_mouse_entered()
	for p: String in PARTS:
		var asked := false
		for a in OS.get_cmdline_user_args():
			asked = asked or a in PARTS
		if not asked or p in OS.get_cmdline_user_args():
			await call("_" + p)
	print("boutons essayés : %d" % tried)
	check(dead.is_empty(), "boutons sans effet : %s" % [dead])
	check(hidden.is_empty(), "boutons mal placés : %s" % [hidden])


# ---------- outils ----------
func _click(at: Vector2) -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(e, true)
		await process_frame


func _buttons() -> Array[Button]:
	var o: Array[Button] = []
	for b: Button in g.menus.root.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and not b.is_queued_for_deletion():
			o.append(b)
	return o


func _named(b: Button) -> String:
	if b.text != "":
		return b.text
	for l in b.get_children():
		if l is Label:
			return "[%s]" % _icon(l.text)
	return "?"


func _icon(ch: String) -> String:
	for k: String in Icons.TABLE:
		if Icons.ch(k) == ch:
			return k
	return ch


## Tout ce que le joueur pourrait remarquer après un appui.
func _state() -> String:
	var s := g.state
	var t: Array = [g.mode, g.menus.top_name, g.menus.stack.size(), g.playing, g._busy, g.waypoint, s.money, s.bag, s.outfit, s.outfits, s.tracked, snappedf(s.energy, 0.01), snappedf(s.health, 0.01), g.world.light.day, Engine.max_fps, g.world.level, Ui.big, State.exists()]
	for k: String in Prefs.KEYS:
		t.append(Prefs._me().get(k))
	for c: Control in g.menus.root.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and not c.is_queued_for_deletion():
			if c is Button or c is Label or c is LineEdit:
				t.append(c.text)
			if c is Button:
				t.append([c.theme_type_variation, c.disabled])
			if c is MapView:
				t.append([c.center, c.zoom])
			if c is ScrollContainer:
				t.append(c.scroll_vertical)
	return str(t)


## Le bouton est-il à l'écran, assez grand, et non couvert ?
func _place(b: Button, page: String) -> Vector2:
	var p: Node = b.get_parent()
	while p:
		if p is ScrollContainer:
			(p as ScrollContainer).ensure_control_visible(b)
			await process_frame
			await process_frame
			break
		p = p.get_parent()
	var r := b.get_global_rect()
	var at := r.get_center()
	var screen := g.menus.root.get_global_rect()
	var nm := "%s / %s" % [page, _named(b)]
	if not screen.grow(1.0).encloses(r):
		hidden.append("%s hors de l'écran %s" % [nm, r])
	elif r.size.x < 58.0 or r.size.y < 58.0:
		hidden.append("%s trop petit %s" % [nm, r.size])
	else:
		var top := _under(at)
		if top == null or (top != b and not b.is_ancestor_of(top)):
			hidden.append("%s couvert par %s" % [nm, top])
	return at


func _under(at: Vector2) -> Control:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	root.push_input(e, true)
	return root.gui_get_hovered_control()


## Rouvre la page avant chaque appui, puis essaie chaque bouton actif.
func _page(nm: String, open: Callable, skip: Array = []) -> void:
	await open.call()
	await frames(4)
	var n := _buttons().size()
	if not check(n > 0, "la page « %s » a des boutons (%d)" % [nm, n]):
		return
	var off := 0
	for i in n:
		await open.call()
		await frames(4)
		var L := _buttons()
		if i >= L.size():
			break
		var b := L[i]
		var what := _named(b)
		var at := await _place(b, nm)
		if b.disabled:
			off += 1
			continue
		if skip.any(func(t: String) -> bool: return what.contains(t)):
			continue
		tried += 1
		var a := _state()
		await _click(at)
		await frames(3)
		await until(func() -> bool: return not g._busy, 20.0)
		await frames(2)
		if _state() == a:
			dead.append("%s / %s" % [nm, what])
		elif verbose:
			print("    ", nm, " / ", what, " → ", g.menus.top_name if g.menus.top_name != "" else ["menu", "jeu", "dialogue", "panneau", "photo", "fondu"][g.mode])
	print("  %s : %d boutons, dont %d grisés" % [nm, n, off])


## Une partie avancée, avec de quoi acheter et utiliser.
func _ready_game() -> void:
	if not g.playing:
		await g.new_game("Awa")
		var s := g.state
		for q: String in ["train", "cles", "page"]:
			s.quests[q] = 99
		s.quests.photos = 0
		s.quests.dette = 0
		s.fame = 30.0
		s.pages.append("page1")
		for k: String in ["chambre", "pape_vu", "vu_chambre"]:
			s.flags[k] = true
	await _calm()


func _calm() -> void:
	await until(func() -> bool: return not g._busy, 20.0)
	g.menus.close_all()
	g.menus._haggled.clear()
	if g.mode != Game.MENU:
		g.mode = Game.PLAY
	var s := g.state
	s.money = 30000
	s.energy = 0.4
	s.health = 0.5
	s.bag = {page1 = 1, eau = 2, mangue = 1, pansement = 1}
	s.outfits = ["jean", "sport"] if Wardrobe.OUTFITS.has("sport") else [Wardrobe.OUTFITS.keys()[0], Wardrobe.OUTFITS.keys()[1]]
	s.outfit = s.outfits[0]
	s.tracked = "photos"
	g.waypoint = Vector3.INF
	await frames(1)


# ---------- pages ----------
func _accueil() -> void:
	await _ready_game()
	g.save(true)
	var home := func() -> void:
		await _calm()
		if g.playing:
			await g.to_menu()
		elif g.menus.top_name != "accueil":
			g.menus.home()
	await _page("accueil", home, ["Quitter"])
	await home.call()
	var quit: Button = null
	for b in _buttons():
		if b.text == "Quitter":
			quit = b
	check(quit != null and quit.pressed.get_connections().size() > 0, "Quitter est relié")
	await _page("prénom", func() -> void:
		await home.call()
		g.menus.naming(), ["Modou"])
	await _page("crédits", func() -> void:
		await home.call()
		g.menus.credits())
	check(State.exists(), "la sauvegarde existe toujours")


func _partie() -> void:
	await _page("pause", func() -> void:
		await _ready_game()
		g.menus.pause())
	await _page("dormir", func() -> void:
		await _ready_game()
		g.menus.sleep())
	await _page("bus", func() -> void:
		await _ready_game()
		g.world.light.hour = 12.0
		g.menus.bus(14))
	await _page("page du carnet", func() -> void:
		await _ready_game()
		g.menus.page("page1"))
	await _page("dos de la page", func() -> void:
		await _ready_game()
		g.menus.page("page1", 1))
	await _page("fin", func() -> void:
		await _ready_game()
		g.menus.ending())


func _carnet() -> void:
	for t: Array in Menus.TABS:
		if t[0] == "carte":
			continue
		await _page("carnet, " + t[1], func() -> void:
			await _ready_game()
			g.menus.book(t[0]), [t[1]])


func _commerces() -> void:
	for k: String in ["fruits", "cafe", "natte"]:
		await _page("étal " + k, func() -> void:
			await _ready_game()
			var d := g.world.crowd.peds[0]
			g.menus.shop(k, d))
	await _page("gargote", func() -> void:
		await _ready_game()
		g.menus.canteen())
	await _page("tenues", func() -> void:
		await _ready_game()
		g.menus.outfits_shop())
	await _page("boutique", func() -> void:
		await _ready_game()
		g.room = "boutique"
		g.menus.shop("kiosque")
		g.room = "")


func _reglages() -> void:
	var open := func() -> void:
		await _ready_game()
		for q: Array in [["quality", 0], ["fps", 60], ["big_text", false], ["invert", false]]:
			Prefs._me().set(q[0], q[1])
		Ui.big = 1.0
		g.menus.settings()
	await _page("réglages", open, ["Économie", "60"])
	# chaque curseur change vraiment ce qu'il annonce
	await open.call()
	await frames(4)
	for s: HSlider in g.menus.root.find_children("*", "HSlider", true, false):
		var before := _knobs()
		var p: Node = s.get_parent()
		while not p is ScrollContainer:
			p = p.get_parent()
		(p as ScrollContainer).ensure_control_visible(s)
		await frames(2)
		var r := s.get_global_rect()
		var x := (s.value - s.min_value) / (s.max_value - s.min_value)
		await _click(Vector2(r.position.x + r.size.x * (0.2 if x > 0.5 else 0.8), r.get_center().y))
		await frames(2)
		tried += 1
		var label := ((s.get_parent() as Control).get_child(0) as Label).text
		check(_knobs() != before, "curseur « %s » : %s" % [label, _knobs()])
	g.menus.close_all()
	Prefs.sensitivity = 1.0
	Prefs.buttons = 1.0


func _knobs() -> String:
	var o := [g.controls.sensitivity, Prefs.buttons]
	for b in AudioServer.bus_count:
		o.append(snappedf(AudioServer.get_bus_volume_db(b), 0.1))
	return str(o)


func _carte() -> void:
	await _page("carte", func() -> void:
		await _ready_game()
		g.waypoint = Vector3(-300, 0, 60)
		g.menus.book("carte")
		var mv: MapView = g.menus.root.find_children("*", "MapView", true, false)[-1]
		mv.center = Vector2(200, 200), ["Carte"])
	# toucher la carte pose un repère, un pincement agrandit
	await _ready_game()
	g.menus.book("carte")
	await frames(4)
	var mv: MapView = g.menus.root.find_children("*", "MapView", true, false)[-1]
	await _click(mv.get_global_rect().get_center() + Vector2(120, 60))
	await frames(2)
	check(g.waypoint != Vector3.INF and g.hud.path.size() > 1, "toucher la carte pose un repère et trace l'itinéraire (%s, %d points)" % [g.waypoint, g.hud.path.size()])
	var z := mv.zoom
	var c := mv.get_global_rect().get_center()
	_touch(0, c - Vector2(60, 0), true)
	_touch(1, c + Vector2(60, 0), true)
	for i in 8:
		_slide(0, c - Vector2(60 + i * 12, 0), Vector2(-12, 0))
		_slide(1, c + Vector2(60 + i * 12, 0), Vector2(12, 0))
		await process_frame
	_touch(0, c, false)
	_touch(1, c, false)
	check(mv.zoom > z * 1.5, "pincer agrandit la carte (%.2f → %.2f)" % [z, mv.zoom])
	g.menus.close_all()


# ---------- tactile ----------
func _touch(i: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = at
	e.pressed = down
	root.push_input(e, true)


func _slide(i: int, at: Vector2, by: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = at
	e.relative = by
	root.push_input(e, true)


func _knob(id: String) -> TouchPad.Knob:
	for k in g.touch.knobs:
		if k.id == id:
			return k
	return null


func _tap(id: String, seconds := 0.1) -> bool:
	var k := _knob(id)
	if not check(k != null, "bouton tactile « %s » présent" % id):
		return false
	_touch(5, k.at, true)
	await frames(maxi(2, int(seconds * 60.0)))
	_touch(5, k.at, false)
	await frames(2)
	return true


func _tactile() -> void:
	await _ready_game()
	await g.drop_at(Vector3(-52, 21.4, 32.7), 0.0)
	_touch(9, Vector2(640, 200), true)
	_touch(9, Vector2(640, 200), false)
	await frames(6)
	check(g.controls.touch and g.touch.root.visible, "les commandes tactiles s'affichent")
	# aucun bouton ne chevauche un autre ni ne sort de l'écran
	_apart("à pied")
	# joystick : marcher, courir, lâcher
	var from := g.at()
	_touch(1, Vector2(170, 540), true)
	_slide(1, Vector2(170, 470), Vector2(0, -70))
	await frames(90)
	var walked := g.at().distance_to(from)
	check(walked > 1.5, "le joystick fait marcher (%.1f m en 1,5 s)" % walked)
	await _tap("run")
	from = g.at()
	await frames(90)
	check(g.at().distance_to(from) > walked * 1.25, "le bouton courir accélère (%.1f m)" % g.at().distance_to(from))
	# regarder en même temps qu'on court
	var yaw := g.rig.yaw
	_touch(2, Vector2(900, 300), true)
	for i in 20:
		_slide(2, Vector2(900 + i * 8, 300), Vector2(8, 0))
		await frames(1)
	_touch(2, Vector2(1060, 300), false)
	check(absf(angle_difference(yaw, g.rig.yaw)) > 0.2, "glisser à droite tourne la vue (%.2f rad)" % absf(angle_difference(yaw, g.rig.yaw)))
	_touch(1, Vector2(170, 470), false)
	await frames(40)
	from = g.at()
	await frames(20)
	check(g.at().distance_to(from) < 0.05, "lâcher le joystick arrête le personnage")
	# sauter, changer de vue
	var k := _knob("jump")
	_touch(5, k.at, true)
	await frames(10)
	check(g.hero.air > 0.0 or not g.hero.is_on_floor(), "le bouton sauter")
	_touch(5, k.at, false)
	await frames(60)
	var view := g.rig.foot_view
	await _tap("cam")
	check(g.rig.foot_view != view, "le bouton caméra change la vue")
	# mini-carte, carnet, pause
	_touch(5, g.hud.map_rect.position + g.hud.map_rect.size * 0.5, true)
	await frames(2)
	_touch(5, g.hud.map_rect.position + g.hud.map_rect.size * 0.5, false)
	await frames(3)
	check(g.menus.top_name == "carnet", "toucher la mini-carte ouvre la carte")
	g.menus.close_all()
	await frames(3)
	await _tap("book")
	await frames(3)
	check(g.menus.top_name == "carnet", "le bouton carnet")
	g.menus.close_all()
	await frames(3)
	await _tap("pause")
	await frames(3)
	check(g.menus.top_name == "pause", "le bouton pause")
	g.menus.close_all()
	await frames(3)
	# au volant
	g.story._taxi()
	var r: Ride = g.rides.taxi
	await g.drop_at(r.global_position + r.global_basis.x * 2.2, 0.0)
	await frames(20)
	check(g.hud.second.get("label", "") == "Conduire", "monter est proposé")
	await _tap("ride")
	if not check(await until(func() -> bool: return g.ride == r and not g._busy, 6.0), "le bouton véhicule fait monter"):
		return
	await frames(6)
	_apart("au volant")
	await _tap("gas", 1.6)
	check(r.fwd_speed > 1.5, "la pédale verte avance (%.1f km/h)" % (r.fwd_speed * 3.6))
	_touch(1, Vector2(170, 540), true)
	_slide(1, Vector2(230, 540), Vector2(60, 0))
	await frames(30)
	check(absf(r.steer) > 0.05, "le joystick braque (%.2f)" % r.steer)
	_touch(1, Vector2(230, 540), false)
	await frames(20)
	Prefs.stick_free = false                       # joystick fixe : on braque depuis son centre affiché
	var home := g.touch._home()
	_touch(1, home, true)
	_slide(1, home + Vector2(-60, 0), Vector2(-60, 0))
	await frames(30)
	check(r.steer > 0.05, "le joystick fixe braque aussi, de l'autre côté (%.2f)" % r.steer)
	Prefs.stick_free = true
	_touch(1, Vector2(230, 540), false)
	await _tap("brake", 1.5)
	check(r.fwd_speed < 1.0, "la pédale rouge freine (%.1f km/h)" % (r.fwd_speed * 3.6))
	view = g.rig.car_view
	await _tap("cam")
	check(g.rig.car_view != view, "la caméra change au volant")
	k = _knob("horn")
	_touch(5, k.at, true)
	await frames(4)
	check(g.controls.horn, "le klaxon")
	_touch(5, k.at, false)
	k = _knob("hand")
	_touch(5, k.at, true)
	await frames(4)
	check(g.controls.hand, "le frein à main")
	_touch(5, k.at, false)
	await until(func() -> bool:
		g.controls.bot = {hand = true}
		return absf(r.fwd_speed) < 0.2, 6.0)
	g.controls.bot = {}
	await _tap("ride")
	check(await until(func() -> bool: return g.ride == null, 4.0), "descendre")


## Écart entre les boutons tactiles, et distance au bord de l'écran.
func _apart(when: String) -> void:
	var s := Ui.safe(g.touch.root)
	var bad := []
	for a in g.touch.knobs:
		if a.at.x - a.r < s.position.x or a.at.y - a.r < s.position.y or a.at.x + a.r > s.end.x or a.at.y + a.r > s.end.y:
			bad.append("%s sort de l'écran" % a.id)
		if a.r < 30.0:
			bad.append("%s trop petit" % a.id)
		for b in g.touch.knobs:
			if a.id < b.id and a.at.distance_to(b.at) < a.r + b.r:
				bad.append("%s et %s se touchent" % [a.id, b.id])
	check(bad.is_empty(), "boutons tactiles bien séparés, %s : %s" % [when, bad if not bad.is_empty() else "%d boutons" % g.touch.knobs.size()])
