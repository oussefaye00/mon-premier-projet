extends "res://tests/bot.gd"
## Joue le chapitre 1 du début à la fin, sans téléportation : marche, conduite, dialogues, enquête, sauvegarde.
## godot --headless --fixed-fps 60 -s res://tests/chapitre.gd -- [étapes] [bavard]
## étapes : 1 train, 2 clés, 3 course de Sokhna, 4 Kermel, 5 atelier, 6 retour chez Coumba (par défaut : toutes)

func run() -> void:
	var a := OS.get_cmdline_user_args()
	var from := 1
	var to := 6
	for k in a:
		if k.is_valid_int():
			from = int(k)
			to = from
		elif k.contains("-") and k.get_slice("-", 0).is_valid_int():
			from = int(k.get_slice("-", 0))
			to = int(k.get_slice("-", 1))
	await g.new_game("Awa")
	check(g.playing and g.mode == Game.PLAY, "une partie démarre")
	check(g.state.money == 5000, "bourse de départ")
	check(absf(g.world.light.hour - 7.55) < 0.1, "l'histoire commence à 7 h 33 (%.2f h)" % g.world.light.hour)
	if from > 1:
		await _jump(from)
	for n in range(from, to + 1):
		var t := Time.get_ticks_msec()
		var c := clock
		await call("_part%d" % n)
		print("étape %d : %.0f s de jeu, %.0f s de calcul, argent %s, missions %s" % [n, (clock - c) / 60.0, (Time.get_ticks_msec() - t) / 1000.0, Ui.francs(g.state.money), g.state.quests])
		if not fails.is_empty():
			break
	if verbose:
		for l: Array in g.talk.log:
			print("%s : %s" % [l[0], l[1]])


## Se place au début d'une étape, comme après une sauvegarde.
func _jump(n: int) -> void:
	var s := g.state
	s.flags = {poli = true, chambre = true}
	s.trust.sarr = 14.0
	s.quests = {train = 99, cles = 0}
	s.tracked = "cles"
	s.money = 6500
	var p := Story.SARR + Vector3(2, 0, 2)
	if n >= 3:
		s.quests.cles = 1
		s.give("cles")
		g.story._taxi()
		p = Story.PAPE + Vector3(0, 0, 2)
	if n >= 4:
		s.quests = {train = 99, cles = 99, page = 0, photos = 0}
		s.tracked = "page"
		s.take("cles")
		s.money = 9500
		p = Story.KERMEL + Vector3(-30, 0, 24)
	if n >= 5:
		s.quests.page = 1
		s.flags.merge({indice0 = true, indice1 = true, indice2 = true})
		p = Vector3(-602, 25, -90)
	if n >= 6:
		s.quests.page = 3
		s.give("page1")
		s.pages = ["page1"]
		p = Story.COUMBA + Vector3(40, 0, 10)
	g.world.light.hour = 10.5
	await g.drop_at(p, 0.0)
	g.story._placed = ""


func _part1() -> void:
	check(await walk(Vector3.INF, 2.0, 60.0), "rejoindre Tata Coumba à pied")
	await press("Tata Coumba")
	check(await talked(), "dialogue avec Tata Coumba")
	check(g.story.q("train") == 1 and g.state.has("thermos"), "le thermos est dans le sac")
	check(g.state.flag("chambre"), "la chambre est ouverte")
	var h := g.story.heat
	check(await walk(Vector3.INF, 2.0, 300.0), "rejoindre le Vieux Sarr à pied")
	check(g.story.heat < h and g.story.heat > 0.3, "le café refroidit en route (%.2f)" % g.story.heat)
	await press("Vieux Sarr")
	check(await talked(), "dialogue avec le Vieux Sarr")
	check(g.story.q("train") == Story.DONE and g.story.q("cles") == 0 and not g.state.has("thermos"), "mission 1 terminée")
	check(g.state.money >= 6000, "la course est payée")


func _part2() -> void:
	check(await walk(Vector3.INF, 2.0, 200.0), "rejoindre Pape à pied")
	await press("Pape")
	check(await talked(), "dialogue avec Pape")
	check(g.story.q("cles") == 1 and g.state.has("cles") and g.rides.has("taxi"), "les clés et le taxi")
	check(await walk(Vector3.INF, 2.6, 260.0), "rejoindre le taxi à pied")


func _part3() -> void:
	if g.at().distance_to(Story.TAXI) > 4.0:
		check(await walk(Vector3.INF, 2.6, 260.0), "rejoindre le taxi à pied")
	await press("Conduire", "ride")
	check(await until(func() -> bool: return g.ride != null, 4.0), "monter dans le taxi")
	check(g.story.q("cles") == 2, "étape : aller chercher Sokhna")
	check(await drive(g.story._kerb(Story.SOKHNA), 5.5, 240.0) or g.story.q("cles") == 3, "conduire jusqu'à Sokhna")
	check(await until(func() -> bool: return g.story.q("cles") == 3 and g.mode == Game.PLAY, 30.0), "Sokhna monte à bord")
	check(g.story.rider != null and g.story.rider.get_parent() == g.ride, "la passagère est assise")
	check(await drive(g.story._kerb(Story.CATH), 6.0, 420.0) or g.story.q("cles") == Story.DONE, "conduire jusqu'à la Cathédrale")
	check(await until(func() -> bool: return g.story.q("cles") == Story.DONE and g.mode == Game.PLAY, 40.0), "Sokhna est déposée")
	check(g.story.q("page") == 0 and g.story.q("photos") == 0, "missions suivantes ouvertes")
	check(g.ride != null and g.story.rider == null, "le siège est libre")
	print("    confort à l'arrivée %.2f" % g.comfort)
	await press("Descendre", "ride")
	check(await until(func() -> bool: return g.ride == null, 3.0), "descendre du taxi")


func _part4() -> void:
	if g.at().distance_to(Story.KERMEL) > 120.0:      # reprend le taxi garé
		check(await walk(g.rides.taxi.global_position, 2.6, 60.0), "retrouver le taxi")
		await press("Conduire", "ride")
		await until(func() -> bool: return g.ride != null, 4.0)
		check(await drive(g.story._kerb(Vector3(300, 13, -86)), 7.0, 600.0), "conduire jusqu'au marché Kermel")
		await press("Descendre", "ride")
	for i in 3:
		var best: Crowd.Place = null
		for p in g.world.crowd.places:
			if g.story.inquiry(p) and not g.story.asked.has(p.id) and p.kind in Crowd.VENDORS and not p.people.is_empty():
				if best == null or p.pos.distance_to(g.at()) < best.pos.distance_to(g.at()):
					best = p
		if not check(best != null, "un vendeur à interroger (%d)" % (i + 1)):
			return
		check(await walk(best.people[0].pos, 1.9, 120.0), "rejoindre le vendeur %d" % (i + 1))
		await press("Demander")
		check(await talked(), "interroger le vendeur %d" % (i + 1))
		check(g.story._clues() == i + 1, "indice %d obtenu" % (i + 1))
	check(g.story.q("page") == 1, "l'atelier est localisé")


func _part5() -> void:
	if g.at().distance_to(g.rooms.door_out("atelier")) > 300.0:
		if g.rides.has("taxi") and g.rides.taxi.global_position.distance_to(g.at()) < 200.0:
			check(await walk(g.rides.taxi.global_position, 2.6, 120.0), "retrouver le taxi")
			await press("Conduire", "ride")
			await until(func() -> bool: return g.ride != null, 4.0)
			check(await drive(g.story._kerb(g.rooms.door_out("atelier")), 8.0, 600.0), "conduire jusqu'à Sandaga")
			await press("Descendre", "ride")
	check(await walk(Vector3.INF, 1.3, 400.0), "rejoindre l'atelier à pied")
	await press("Entrer")
	check(await until(func() -> bool: return g.room == "atelier" and not g._busy, 8.0), "entrer dans l'atelier")
	check(await walk(g.cast.at("maimouna"), 1.9, 20.0), "s'approcher de Maïmouna")
	await press("Maïmouna")
	check(await talked(), "dialogue avec Maïmouna")
	check(g.state.has("page1") and g.story.q("page") >= 2, "la page est dans le sac")
	check(await until(func() -> bool: return g.menus.top_name == "page", 4.0), "la page s'ouvre")
	g.menus.page("page1", 1)
	await frames(3)
	g.menus.close_top()
	await frames(3)
	check(g.story.q("page") == 3, "la page est lue")
	check(await walk(g.rooms.exit_point(), 0.5, 20.0), "revenir à la porte")
	await press("Sortir")
	check(await until(func() -> bool: return g.room == "" and not g._busy, 8.0), "sortir de l'atelier")


func _part6() -> void:
	if g.at().distance_to(Story.COUMBA) > 200.0:
		if g.rides.has("taxi") and g.rides.taxi.global_position.distance_to(g.at()) < 250.0:
			check(await walk(g.rides.taxi.global_position, 2.6, 120.0), "retrouver le taxi")
			await press("Conduire", "ride")
			await until(func() -> bool: return g.ride != null, 4.0)
			check(await drive(g.story._kerb(Story.COUMBA), 8.0, 600.0), "conduire jusqu'à la gare")
			await press("Descendre", "ride")
	check(await walk(Vector3.INF, 2.0, 500.0), "retrouver Tata Coumba")
	await press("Tata Coumba")
	check(await talked(), "dernier dialogue")
	check(g.story.q("page") == Story.DONE and g.state.flag("chapitre1"), "chapitre 1 terminé")
	check(await until(func() -> bool: return g.menus.top_name == "fin", 6.0), "écran de fin de chapitre")
	g.menus.close_top()
	await frames(4)
	check(g.mode == Game.PLAY, "on continue à explorer")
	var l := g.world.light
	l.hour = 17.25
	l.cloud = 0.7
	l.cloud_target = 0.7
	check(g.save(true), "sauvegarde")
	var money := g.state.money
	await g.to_menu()
	check(g.mode != Game.PLAY and not g.playing and g.menus.top_name == "accueil", "retour au menu")
	check(await g.resume(), "reprendre la partie")
	await frames(3)
	check(absf(l.hour - 17.25) < 0.1 and absf(l.cloud - 0.7) < 0.05 and not l.paused, "l'heure et le temps qu'il fait sont retrouvés (%.2f h, nuages %.2f)" % [l.hour, l.cloud])
	check(g.state.money == money and g.story.q("page") == Story.DONE and g.mode == Game.PLAY, "la partie est retrouvée intacte")
