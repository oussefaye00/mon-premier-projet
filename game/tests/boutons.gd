extends "res://tests/partie.gd"
## Clique pour de vrai chaque bouton de chaque page et vérifie que quelque chose change.

const PAGES := {accueil = "home", pause = "pause", reglages = "settings", credits = "credits", carte = "atlas", vehicules = "tools:vehicules", heure = "tools:heure", tenues = "tools:tenues"}


func _open(p: String) -> void:
	while g._busy:
		await process_frame
	g.menus.close_all()
	g.hud.hidden = false
	if g.ride:
		g.leave_ride() if g.has_method("leave_ride") else null
	var c: PackedStringArray = PAGES[p].split(":")
	if c.size() > 1:
		g.menus.call(c[0], c[1])
	else:
		g.menus.call(c[0])
	await wait(0.35)


func _list() -> Array:
	return g.menus.root.find_children("*", "BaseButton", true, false).filter(func(b: BaseButton) -> bool: return b.is_visible_in_tree() and not b.disabled and not b.is_queued_for_deletion())


func _name(b: BaseButton) -> String:
	return (b as Button).text if b is Button and (b as Button).text != "" else str(b.name)


## Empreinte de tout ce qu'un bouton peut changer.
func _sum() -> String:
	var t := ""
	for c: Control in g.menus.root.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and not c.is_queued_for_deletion():
			t += c.get_class() + str(c.get("text")) + str(c.theme_type_variation) + str(c.get("value"))
			if c is MapView:
				t += str(c.get("scale_")) + str(c.get("zoom")) + str(c.get("centre")) + str(c.get("center")) + str(c.get("pick")) + str(c.get("mark"))
	return str([t.hash(), g.menus.stack.size(), g.mode, g._busy, g.hud.hidden, g.hero.outfit, g.hero.flying, snappedf(g.world.light.hour, 0.05), g.world.light.rain > 0.5, g.at().round(), FileAccess.get_file_as_string(State.home + "reglages.json").hash(), g.ride != null])


func run() -> void:
	var tried := 0
	for p: String in PAGES:
		if p != "accueil" and g.mode == Game.MENU:
			await g.enter()
			await wait(1.0)
		await _open(p)
		var n := _list().size()
		for i in n:
			await _open(p)
			var l := _list()
			if i >= l.size():
				break
			var b: BaseButton = l[i]
			var nm := _name(b)
			if nm.to_lower().contains("quitter") and not nm.to_lower().contains("visite"):
				continue
			var s: Node = b.get_parent()
			while s and not s is ScrollContainer:
				s = s.get_parent()
			if s:
				(s as ScrollContainer).ensure_control_visible(b)
				await wait(0.1)
			var r := b.get_global_rect()
			check_quiet(r.size.y >= 40.0, "%s : « %s » trop petit (%s)" % [p, nm, r.size])
			check_quiet(root.get_visible_rect().grow(2.0).has_point(r.get_center()), "%s : « %s » hors écran" % [p, nm])
			var chosen: bool = p in ["reglages", "vehicules", "heure", "tenues"] and str(b.theme_type_variation) in ["", "Button"] and (p == "reglages" or nm in ["Véhicules", "Heure et temps", "Tenues"])           # réglage ou onglet déjà choisi
			var was := _sum()
			await click(r.get_center())
			await wait(0.4)
			tried += 1
			check_quiet(_sum() != was or chosen, "%s : « %s » sans effet" % [p, nm])
		print("  page ", p, " : ", n, " boutons")
	check(tried > 40, "%d boutons essayés" % tried)


func check_quiet(ok: bool, what: String) -> void:
	if not ok:
		check(false, what)
