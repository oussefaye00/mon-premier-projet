extends "res://tests/bot.gd"
## Essaie pour de vrai chaque activité hors histoire principale.
## godot --headless --fixed-fps 60 -s res://tests/activites.gd -- <partie> [bavard]
## parties : cafe, taxi, evenements, photos, dette, location, commerces, repos, rue, eau, portes, halle, reseau

func run() -> void:
	await g.new_game("Awa")
	g.hero.person.name = "Test"
	var all := ["cafe", "taxi", "evenements", "photos", "dette", "location", "commerces", "repos", "rue", "eau", "portes", "halle", "reseau"]
	for k in OS.get_cmdline_user_args():
		if k in all:
			await call("_" + k)
			print("%s : argent %s, réputation %.1f, statistiques %s" % [k, Ui.francs(g.state.money), g.state.fame, g.state.stats])


## Partie avancée jusqu'à la fin du chapitre 1.
func _later(p: Vector3, hour := 10.5) -> void:
	var s := g.state
	s.flags.merge({poli = true, chambre = true, pape_vu = true, chapitre1 = true}, true)
	s.quests = {train = 99, cles = 99, page = 99, photos = 0}
	s.tracked = "photos"
	s.money = 20000
	s.fame = 20.0
	g.world.light.hour = hour
	g.story._taxi()
	await g.drop_at(p, 0.0)
	g.story._placed = ""
	await frames(30)


func _clear_of(p: Vector3, r := 1.3) -> void:
	g.hero.teleport(g.world.high_ground(p + Vector3(r, 0, 0)), 0.0)
	await frames(2)


# ---------- cafés ----------
func _cafe() -> void:
	await _later(Story.COUMBA + Vector3(4.0, 0, 3.6), 9.0)
	await until(func() -> bool: return g.cast.has("coumba"), 3.0)
	await walk(g.cast.at("coumba"), 1.9, 20.0)
	plan = ["livrer tes cafés"]
	await press("Tata Coumba")
	await talked()
	if not check(g.jobs.job.get("kind", "") == "cafe", "Tata Coumba confie des cafés"):
		return
	check(g.state.has("gobelets") and int(g.state.bag.gobelets) == 3, "trois cafés dans le sac")
	check(g.hud.goal != Vector3.INF, "la livraison s'affiche sur l'itinéraire")
	var money := g.state.money
	var warm := 1.0
	for i in 3:
		var t: Crowd.Place = g.jobs.job.left[0]
		if i > 0:                                        # la première livraison se fait entièrement à pied
			await g.drop_at(t.pos + Vector3(6, 0, 6), 0.0)
		if not check(await until(func() -> bool: return t.live and not t.people.is_empty(), 6.0 if i > 0 else 0.1) or i == 0, "le client %d est à sa place" % (i + 1)):
			return
		check(await walk(Vector3.INF if i == 0 else t.people[0].pos, 1.9, 300.0), "rejoindre le client %d" % (i + 1))
		check(g.jobs.job.heat < warm, "le café refroidit (%.2f)" % g.jobs.job.heat)
		warm = g.jobs.job.heat
		if verbose:
			print("    client type %d, %d personnes, à %.1f m" % [t.kind, t.people.size(), t.people[0].pos.distance_to(g.at())])
		await press("Donner le café")
		await frames(20)
	check(g.jobs.job.is_empty(), "la livraison se termine")
	check(g.state.money >= money + 3 * 180, "les cafés sont payés (%d)" % (g.state.money - money))
	check(not g.state.has("gobelets") and int(g.state.stats.livraisons) == 1, "sac vidé, livraison comptée")
	# abandon : le sac se vide aussi
	g.jobs.start_cafe()
	g.jobs.cancel("Essai")
	check(g.jobs.job.is_empty() and not g.state.has("gobelets"), "une livraison annulée ne laisse rien")
	# la nuit, sous la pluie, avec peu de passants : les clients attendus sont quand même là, même si on les regarde
	await g.drop_at(Story.COUMBA + Vector3(4.0, 0, 3.6), 0.0)
	var hour := g.state.hour
	var level := g.world.level
	g.world.set_level(0)
	g.state.hour = 22.6
	g.world.light.hour = 22.6
	g.world.crowd.hour = 22.6
	g.world.crowd.rain = 0.9
	if check(g.jobs.start_cafe(), "on peut livrer le soir"):
		var there := 0
		for t: Crowd.Place in g.jobs.job.left.duplicate():
			await g.drop_at(t.pos + Vector3(30, 0, 30), 0.0)
			for k in 60:                         # le regard reste posé sur l'endroit
				g.rig.yaw = atan2(g.at().x - t.pos.x, g.at().z - t.pos.z)
				g.world.crowd.rain = 0.9
				await frames(1)
			there += 1 if t.live and not t.people.is_empty() else 0
		check(there == 3, "les trois clients du soir sont là (%d)" % there)
		g.jobs.cancel("Essai")
	g.world.set_level(level)
	g.state.hour = hour


# ---------- taxi ----------
func _taxi() -> void:
	await _later(Story.TAXI + Vector3(1.6, 0, 1.0))
	await press("Conduire", "ride")
	await until(func() -> bool: return g.ride != null, 4.0)
	await press("Prendre des clients")
	check(g.jobs.duty, "service commencé")
	if not check(await until(func() -> bool: return g.jobs.job.get("kind", "") == "course", 12.0), "un client fait signe"):
		return
	var j: Dictionary = g.jobs.job
	check(not j.ped.dead and j.ped.pos.distance_to(j.stop) < 9.0, "le client attend près de la chaussée (%.1f m)" % j.ped.pos.distance_to(j.stop))
	if not check(await drive(j.stop, 5.5, 240.0), "conduire jusqu'au client"):
		return
	await press("Prendre le client")
	await talked()
	if not check(g.jobs.job.get("stage", "") == "route", "le client monte"):
		return
	check(g.jobs.job.guest.get_parent() == g.ride, "le client est assis")
	check(g.jobs.gauge().get("label", "") == "Confort du passager", "la jauge de confort s'affiche")
	var money := g.state.money
	check(await drive(g.jobs.job.stop, 6.0, 420.0), "conduire à destination")
	await press("Déposer")
	check(g.jobs.job.is_empty() and g.state.money > money and int(g.state.stats.courses) == 1, "la course est payée (%d F, confort %.2f)" % [g.state.money - money, g.comfort])
	await press("Finir le service")
	check(not g.jobs.duty, "service terminé")
	# descendre avec un client à bord demande confirmation
	g.jobs.job = {kind = "course", stage = "route", stop = g.at() + Vector3(300, 0, 0), who = "Un essai", to = "Essai", price = 1000, long = 500.0, t = 0.0}
	g.controls.hit("ride")
	await frames(20)
	check(g.ride != null, "descendre avec un client demande confirmation")
	g.controls.hit("ride")
	await frames(60)
	check(g.ride == null and g.jobs.job.is_empty(), "deuxième appui : la course est abandonnée")


# ---------- événements ----------
func _evenements() -> void:
	await _later(Vector3(-70, 18, -60))
	var s := g.state
	for k: int in 2:
		if not check(g.jobs.event("portefeuille") and g.jobs.item != null, "un portefeuille est à terre"):
			return
		check(await walk(g.jobs.item.global_position, 1.2, 60.0), "rejoindre le portefeuille")
		plan = ["Chercher" if k == 0 else "Garder"]
		var m := s.money
		var f := s.fame
		await press("Ramasser")
		await talked()
		if k == 0:
			if check(g.jobs.job.get("kind", "") == "portefeuille" and s.has("portefeuille"), "le portefeuille est dans le sac"):
				var goal: Vector3 = g.jobs.job.pos
				check(goal.distance_to(g.at()) > 25.0, "le propriétaire est plus loin (%.0f m)" % goal.distance_to(g.at()))
				await g.drop_at(goal + Vector3(4, 0, 4), 0.0)
				check(await walk(g.jobs.job.ped.pos, 1.9, 40.0), "rejoindre le propriétaire")
				await press("Rendre")
				await talked()
				check(g.jobs.job.is_empty() and s.money == m + 500 and s.fame > f and not s.has("portefeuille"), "rendre : récompense et réputation")
				await g.drop_at(Vector3(-70, 18, -60), 0.0)
		else:
			check(s.money == m + 3500 and s.fame < f, "garder : de l'argent, mais la réputation baisse")
	for good: bool in [true, false]:
		if not check(g.jobs.event("touriste"), "un visiteur est perdu"):
			return
		check(await walk(g.jobs.job.ped.pos, 1.9, 60.0), "rejoindre le visiteur")
		var f := s.fame
		var old := g.talk.auto
		g.talk.auto = func(_o: Array) -> int: return g.jobs.answer if good else (g.jobs.answer + 1) % 3
		await press("Aider")
		await talked()
		g.talk.auto = old
		check(g.jobs.job.is_empty() and ((s.fame > f) if good else (s.fame <= f)), "indiquer %s : réputation %.1f" % ["juste" if good else "faux", s.fame - f])
	if check(g.jobs.event("aide"), "quelqu'un porte un panier trop lourd"):
		check(await walk(g.jobs.job.ped.pos, 1.9, 60.0), "rejoindre la personne")
		var f := s.fame
		await press("Aider")
		await talked()
		if g.jobs.job.get("kind", "") == "panier":
			check(s.has("panier"), "le panier est dans le sac")
			var goal: Vector3 = g.jobs.job.pos
			await g.drop_at(goal + Vector3(5, 0, 5), 0.0)
			var v: Array = [null]
			await until(func() -> bool:
				v[0] = g.world.crowd.vendor(goal, 6.0)
				return v[0] != null, 6.0)
			if check(v[0] != null, "la vendeuse est à sa place"):
				check(await walk(v[0].people[0].pos, 1.9, 40.0), "rejoindre la vendeuse")
				await press("Déposer")
				await frames(30)
				await until(func() -> bool: return g.mode == Game.PLAY, 20.0)
				check(g.jobs.job.is_empty() and s.fame > f and not s.has("panier"), "le panier est livré")
		else:
			check(g.jobs.job.is_empty(), "l'aide se termine proprement")


# ---------- photos ----------
func _photos() -> void:
	await _later(Vector3(-70, 18, -60), 9.5)
	var s := g.state
	var n := 0
	for k: String in Jobs.SIGHTS:
		var to: Vector3 = Jobs.SIGHTS[k].at - Jobs.SIGHTS[k].from
		await g.drop_at(Jobs.SIGHTS[k].from, atan2(to.x, to.z))
		await frames(4)
		var m := s.money
		if not check(await _photo_offered(), "photo proposée : %s" % k):
			continue
		await press("Photographier", "act" if (g.hud.prompt.get("label", "") as String).contains("Photographier") else "ride")
		check(g.mode == Game.PHOTO and not g.hero.person.visible, "le viseur s'ouvre : %s" % k)
		await frames(6)
		if verbose:
			print("    ", g.jobs.photo.id, " depuis ", g.at().snappedf(0.1), " note directe ", g.jobs.judge())
		var best: Array = [0.0, "", 0.0, 0.0]
		var see: Vector3 = Jobs.SIGHTS[k].at - g.rig.cam.global_position
		var y0 := atan2(-see.x, -see.z)
		var p0 := atan2(see.y, Vector2(see.x, see.z).length())
		for dy: float in [-0.2, -0.1, 0.0, 0.1, 0.2]:
			for p: float in [-0.2, -0.1, 0.0, 0.1]:
				g.rig.yaw = y0 + dy
				g.rig.pitch = p0 + p
				await frames(3)
				var j := g.jobs.judge()
				if j[0] > best[0]:
					best = [j[0], j[1], y0 + dy, p0 + p]
		g.rig.yaw = best[2]
		g.rig.pitch = best[3]
		await frames(4)
		g.controls.hit("act")
		await frames(6)
		var got := int(s.photos.get(k, 0))
		check(got >= 2, "%s : %d étoiles (note %.2f, %s)" % [k, got, best[0], best[1]])
		check(s.money == m + got * 700 + (5000 if s.photos.size() == 8 and n == 7 else 0), "%s : payée" % k)
		n += 1
		if s.photos.size() < 8:
			g.controls.hit("ride")
			await frames(4)
		check(g.mode == Game.PLAY and g.hero.person.visible, "le viseur se referme")
	check(s.photos.size() == 8 and g.story.q("photos") == Story.DONE, "les huit lieux : service terminé")


func _photo_offered() -> bool:
	if await until(func() -> bool: return (g.hud.prompt.get("label", "") as String).contains("Photographier") or (g.hud.second.get("label", "") as String).contains("Photographier"), 4.0):
		return true
	print("    vu : ", g.hud.prompt.get("label", "rien"), " / ", g.hud.second.get("label", "rien"), " à ", g.at().snappedf(0.1))
	return false


# ---------- dette ----------
func _dette() -> void:
	var s := g.state
	s.quests = {train = 99, cles = 99, page = 1, photos = 0}
	s.flags = {poli = true, chambre = true, indice0 = true, indice1 = true, indice2 = true}
	s.money = 3000
	g.world.light.hour = 10.0
	await g.drop_at(g.rooms.door_out("atelier"), 0.0)
	await press("Entrer")
	await until(func() -> bool: return g.room == "atelier" and not g._busy, 8.0)
	await walk(g.cast.at("maimouna"), 1.9, 20.0)
	plan = ["Bonjour", "trois jours"]
	await press("Maïmouna")
	await talked()
	check(s.has("page1") and int(s.debt.get("montant", 0)) == 25000 and g.story.q("dette") == 0, "la page contre une dette de 25 000 F")
	await until(func() -> bool: return g.menus.top_name == "page", 4.0)
	g.menus.page("page1", 1)
	await frames(3)
	g.menus.close_top()
	await frames(3)
	s.tracked = "dette"
	check(g.story.goal().text.contains("Rembourse"), "l'objectif parle de la dette : %s" % g.story.goal().text)
	# en retard
	g.world.light.day += 4
	g.world.light.new_day.emit(g.world.light.day)
	await frames(3)
	check(s.flag("retard"), "le retard se sait")
	g.menus.outfits_shop()
	check(g.menus.top_name == "", "pas de tenue tant que la dette est en retard")
	s.money = 26000
	plan = ["Voici tes"]
	await press("Maïmouna")
	await talked()
	check(s.debt.is_empty() and s.money == 1000 and g.story.q("dette") == Story.DONE, "la dette est réglée")


# ---------- location ----------
func _location() -> void:
	await _later(Story.PAPE + Vector3(0, 0, 4.0))
	var s := g.state
	await until(func() -> bool: return g.cast.has("pape"), 3.0)
	for q: Array in [["moto", "Louer la moto", 1500], ["compacte", "Louer une voiture", 4000]]:
		await g.drop_at(Story.PAPE + Vector3(2.5, 0, 6.0), 0.0)
		await frames(10)
		await walk(g.cast.at("pape"), 1.9, 20.0)
		var m := s.money
		plan = [q[1]]
		await press("Pape")
		await talked()
		check(g.rides.has(q[0]) and s.money < m, "%s louée (%d F)" % [q[0], m - s.money])
		var r: Ride = g.rides[q[0]]
		var up := g.world.fits(r.global_position - Vector3(0, 0.1, 0), r.global_basis.z, r.width * 0.5)
		check(r.global_position.distance_to(Story.PAPE) < 45.0, "%s garée tout près (%.0f m)" % [q[0], r.global_position.distance_to(Story.PAPE)])
		if verbose:
			print("    place libre : ", up, " ", r.global_position.snappedf(0.1))
		check(await walk(r.global_position, 2.0, 60.0), "rejoindre : %s" % q[0])
		await press("Monter" if q[0] == "moto" else "Conduire", "ride")
		if not check(await until(func() -> bool: return g.ride == r, 4.0), "démarrer : %s" % q[0]):
			continue
		var from := r.global_position
		var to := g.world.roads.at(g.world.roads.nexts(g.world.roads.nearest_lane(from, 30.0)[0])[0], 0.5)
		await drive(to, 9.0, 60.0)
		check(r.global_position.distance_to(from) > 12.0, "rouler : %s (%.0f m)" % [q[0], r.global_position.distance_to(from)])
		await until(func() -> bool:
			g.controls.bot = {move = Vector2.ZERO, sprint = false, brake = 1.0 if r.fwd_speed > 0.5 else 0.0, gas = 0.0, steer = 0.0, hand = true}
			return absf(r.fwd_speed) < 0.3, 8.0)
		await press("Descendre", "ride")
		check(await until(func() -> bool: return g.ride == null, 4.0), "descendre : %s" % q[0])
	g.world.light.day += 1
	g.world.light.new_day.emit(g.world.light.day)
	await frames(5)
	check(not g.rides.has("moto") and not g.rides.has("compacte"), "les locations sont reprises au matin")
	check(g.rides.has("taxi"), "le taxi d'Ibou reste")


# ---------- commerces ----------
func _commerces() -> void:
	await _later(Vector3(308, 13, -112), 11.0)
	var s := g.state
	s.energy = 0.4
	var seen := {}
	for kind: int in Crowd.VENDORS:
		var best: Crowd.Place = null
		for p in g.world.crowd.places:
			if p.kind == kind and g.world.crowd._open(p) and (best == null or p.pos.distance_to(g.at()) < best.pos.distance_to(g.at())):
				best = p
		if best == null:
			continue
		await g.drop_at(best.pos + Vector3(3, 0, 3), 0.0)
		if not check(await until(func() -> bool: return best.live and not best.people.is_empty(), 6.0), "un vendeur au poste (type %d)" % kind):
			continue
		check(await walk(best.people[0].pos, 1.9, 40.0), "approcher le vendeur (type %d)" % kind)
		var want := "Acheter" if not (Goods.STOCK[Crowd.VENDORS[kind]] as Array).is_empty() else "Saluer"
		await until(func() -> bool: return g.hud.prompt.get("label", "") == want or g.act2.get("label", "") == want, 2.0)
		seen[kind] = [g.hud.prompt.get("label", "rien"), g.act2.get("label", "rien")]
		if not check(want in seen[kind], "le vendeur propose « %s » (type %d, vu : %s)" % [want, kind, seen[kind]]):
			continue
		g.controls.hit("act" if seen[kind][0] == want else "ride")
		await frames(4)
		if g.menus.top_name == "commerce":
			var m := s.money
			_click("Prendre")
			await frames(3)
			check(s.money < m, "acheter et consommer (type %d)" % kind)
			m = s.money
			var bag := s.load_count()
			_click("Garder")
			await frames(3)
			check(s.money < m and s.load_count() == bag + 1, "acheter et garder (type %d)" % kind)
			_click("Marchander")
			await frames(3)
			check(g.menus.top_name == "commerce", "marchander (type %d)" % kind)
		g.menus.close_all()
		await frames(3)
	print("    actions des vendeurs : ", seen)
	check(s.energy > 0.4, "manger rend de l'énergie (%.2f)" % s.energy)
	# gargote, boutique
	for q: Array in [["gargote", "Commander", 12.5], ["boutique", "Acheter", 12.5]]:
		g.world.light.hour = q[2]
		await g.drop_at(g.rooms.door_out(q[0]), 0.0)
		await press("Entrer")
		if not check(await until(func() -> bool: return g.room == q[0] and not g._busy, 8.0), "entrer : %s" % q[0]):
			continue
		var at := _spot(q[1])
		if check(at != Vector3.INF, "un point pour « %s »" % q[1]):
			await walk(at, 0.16, 20.0)
			await press(q[1])
			await frames(3)
			var m := s.money
			var e := s.energy
			_click("Commander" if q[0] == "gargote" else "Prendre")
			await frames(10)
			await until(func() -> bool: return not g._busy, 6.0)
			check(s.money < m and (s.energy > e or e > 0.99), "%s : payer et se nourrir (%d F)" % [q[0], m - s.money])
		g.menus.close_all()
		await frames(5)
		await walk(g.rooms.exit_point(), 0.3, 20.0)
		await press("Sortir")
		check(await until(func() -> bool: return g.room == "" and not g._busy, 8.0), "sortir : %s" % q[0])
	# tenues
	await g.drop_at(g.rooms.door_out("atelier"), 0.0)
	await press("Entrer")
	check(await until(func() -> bool: return g.room == "atelier" and not g._busy, 8.0), "entrer : atelier")
	if verbose:
		print("    dans l'atelier : ", g.at().snappedf(0.01), " ", g.room, " mode ", g.mode, " ", g.rooms.actions(Vector3(-2.2, Rooms.HIGH, 0.6), Vector3.FORWARD))
	var at := _spot("Voir les tenues")
	if check(at != Vector3.INF, "un point pour les tenues"):
		s.money = 30000
		await walk(at, 0.16, 20.0)
		await press("Voir les tenues")
		await frames(3)
		var worn := s.outfit
		var had := s.outfits.size()
		_click("Acheter")
		await frames(5)
		check(s.outfits.size() == had + 1 and s.outfit != worn and s.money < 30000, "acheter une tenue la met aussitôt (%s)" % s.outfit)
	g.menus.close_all()


## Cherche dans la pièce un endroit où l'action est proposée.
func _spot(label: String) -> Vector3:
	var z: Vector3 = Rooms.INFO[g.room].size
	var best := Vector3.INF
	for i in range(-12, 13):
		for j in range(-12, 13):
			var p := Vector3(z.x * i / 26.0, Rooms.HIGH, z.z * j / 26.0)
			for a: Dictionary in g.rooms.actions(p, Vector3.FORWARD):
				if (a.label as String).contains(label):
					var free := true
					for h: float in [0.3, 1.0]:
						var q := PhysicsShapeQueryParameters3D.new()
						var c := SphereShape3D.new()
						c.radius = 0.29
						q.shape = c
						q.collision_mask = 1 | 4
						q.transform.origin = p + Vector3(0, h, 0)
						if not g.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
							free = false
					if free and p.distance_to(g.at()) < best.distance_to(g.at()):
						best = p
	return best


func _click(text: String) -> bool:
	for b: Button in g.menus.root.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and not b.disabled and b.text.contains(text):
			b.pressed.emit()
			return true
	check(false, "bouton « %s » introuvable" % text)
	return false


# ---------- repos, bus, malaise ----------
func _repos() -> void:
	await _later(g.rooms.door_out("chambre"), 20.0)
	var s := g.state
	await press("Entrer")
	await until(func() -> bool: return g.room == "chambre" and not g._busy, 8.0)
	var at := _spot("Dormir")
	check(at != Vector3.INF, "un point pour dormir")
	await walk(at, 0.16, 20.0)
	s.energy = 0.3
	var day := g.world.light.day
	await press("Dormir")
	await frames(3)
	_click("Dormir jusqu")
	await frames(10)
	await until(func() -> bool: return not g._busy, 8.0)
	check(g.world.light.day == day + 1 and absf(g.world.light.hour - 7.0) < 0.2 and s.energy > 0.95, "dormir : jour %d, %s" % [g.world.light.day, g.world.light.clock()])
	check(State.exists() and State.read().day == g.world.light.day, "dormir sauvegarde")
	await press("Dormir")
	await frames(3)
	var h := g.world.light.hour
	_click("sieste")
	await frames(10)
	await until(func() -> bool: return not g._busy, 8.0)
	check(absf(g.world.light.hour - h - 2.0) < 0.2, "une sieste passe deux heures")
	at = _spot("Se changer")
	if check(at != Vector3.INF, "un point pour se changer"):
		await walk(at, 0.16, 20.0)
		await press("Se changer")
		await frames(3)
		check(g.menus.top_name == "carnet", "la penderie s'ouvre")
		g.menus.close_all()
		await frames(3)
	await walk(g.rooms.exit_point(), 0.3, 20.0)
	await press("Sortir")
	await until(func() -> bool: return g.room == "" and not g._busy, 8.0)
	# bus : chaque arrêt desservi
	var r := g.world.roads
	var from := -1
	for i in r.stop_pos.size():
		var p := r.stop_pos[i]
		if p.distance_to(Vector3(-40, 12, -266)) < 60.0:
			from = i
	if check(from >= 0, "un arrêt près de l'Hôtel de Ville"):
		await g.drop_at(r.stop_pos[from] + Vector3(0.5, 0, 0.5), 0.0)
		await frames(20)
		var m := s.money
		var p := g.at()
		await press("bus")
		await frames(3)
		check(g.menus.top_name == "bus", "les destinations s'affichent")
		var n := 0
		for b: Button in g.menus.root.find_children("*", "Button", true, false):
			if b.text.contains(" m") and not b.disabled:
				n += 1
		check(n >= 6, "%d destinations" % n)
		for b: Button in g.menus.root.find_children("*", "Button", true, false):
			if b.text.contains(" m") and not b.disabled:
				b.pressed.emit()
				break
		await frames(10)
		await until(func() -> bool: return not g._busy and g.mode == Game.PLAY, 12.0)
		check(s.money == m - 250 and g.at().distance_to(p) > 100.0, "le bus emmène à %.0f m" % g.at().distance_to(p))
	# malaise : on se réveille au poste de santé, sans rien perdre de l'histoire
	s.health = 0.02
	s.hurt(0.5)
	await frames(10)
	await until(func() -> bool: return s.health > 0.3 and not g._busy and g.mode == Game.PLAY, 60.0)
	var post := g.rooms.door_out("sante")
	check(s.health > 0.3 and g.at().distance_to(post) < 3.0, "un malaise ramène au poste de santé (santé %.2f, %.1f m)" % [s.health, g.at().distance_to(post)])
	s.money = 5000
	if await press("Se faire soigner"):
		await frames(10)
		await until(func() -> bool: return not g._busy, 8.0)
		check(s.health > 0.99 and s.money == 5000 - Rooms.CARE, "se faire soigner (santé %.2f, %d F)" % [s.health, s.money])
	check(g.story.q("cles") == 99, "l'histoire est intacte")


# ---------- gestes de la rue ----------
func _rue() -> void:
	await _later(Vector3(-40, 18, -20))
	var s := g.state
	var hi := int(s.stats.saluts)
	var near: Crowd.Ped = null
	var tried := {}
	for k in 30:
		near = null
		for d in g.world.crowd.peds:
			if not d.dead and not tried.has(d) and (near == null or d.pos.distance_to(g.at()) < near.pos.distance_to(g.at())):
				near = d
		if near and near.pos.distance_to(g.at()) > 2.0:
			await walk(near.pos, 1.7, 3.0)
		if (g.hud.prompt.get("label", "") as String).contains("Saluer"):
			break
		if near and near.pos.distance_to(g.at()) < 2.2:
			tried[near] = true               # devant une boutique, c'est « Acheter » qui s'affiche : on salue quelqu'un d'autre
	await press("Saluer")
	await frames(5)
	check(int(s.stats.saluts) == hi + 1, "saluer un passant")
	# s'asseoir sur un banc
	var bench: Crowd.Place = null
	for p in g.world.crowd.places:
		if p.kind == Crowd.BENCH and not p.live and (bench == null or p.pos.distance_to(g.at()) < bench.pos.distance_to(g.at())):
			bench = p
	await g.drop_at(bench.pos + Vector3(1.4, 0, 1.4), 0.0)
	await frames(20)
	await walk(bench.pos, 1.3, 6.0)
	s.energy = 0.5
	if await press("asseoir"):
		await frames(240)
		check(s.energy > 0.5, "s'asseoir repose (%.3f)" % s.energy)
		g.controls.bot = {move = Vector2(0, 1), sprint = false}
		await frames(60)
		g.controls.bot = {}
		check(g.mode == Game.PLAY and not g.hero.frozen, "se relever")
	# sauter, sprinter fatigue
	var e := s.energy
	g.controls.bot = {move = Vector2(0, 1), sprint = true}
	await frames(300)
	g.controls.bot = {}
	check(s.energy < e, "sprinter fatigue (%.3f)" % (e - s.energy))
	g.controls.hit("jump")
	await frames(12)
	check(g.hero.air > 0.0, "sauter")
	await frames(60)
	# pluie, nuit
	g.world.light.rain = 1.0
	await frames(10)
	g.world.light.rain = 0.0
	# personne ne traverse les murs : la limite de la zone tient bon
	await g.drop_at(Vector3(Limits.X1 - 6.0, 10, -300), PI * 0.5)
	g.rig.yaw = -PI * 0.5
	g.controls.bot = {move = Vector2(0, 1), sprint = true}
	await frames(240)
	g.controls.bot = {}
	check(g.at().x <= Limits.X1 + 0.6, "la limite de la carte tient (x %.1f)" % g.at().x)


# ---------- chutes ----------
## Tomber à l'eau à pied, puis en voiture : on revient au dernier endroit sûr, toujours au volant si on conduisait.
func _eau() -> void:
	await _later(Vector3(-20, 3, -540))
	var r := g.world.roads
	var l: Array = r.nearest_lane(g.at(), 60.0)
	var p := r.at(l[0], l[1])
	await g.drop_at(p + Vector3(2, 0, 0), 0.0)
	await frames(20)
	var at := g.at()
	var e := g.state.energy
	dives += 1
	g.hero.teleport(at + Vector3(0, -8, 0), 0.0)
	check(await until(func() -> bool: return g.falls == 1 and not g._busy, 8.0), "la chute à pied est vue")
	await frames(10)
	check(g.at().distance_to(at) < 4.0 and g.hero.is_on_floor(), "de retour au bord (%.1f m)" % g.at().distance_to(at))
	check(g.state.energy < e or at.y > 6.0, "la baignade fatigue")
	var d := r.dir(l[0], l[1])
	g.park("taxi", p + Vector3.UP * 0.4, atan2(d.x, d.z))
	await frames(20)
	g.board(g.rides.taxi)
	await until(func() -> bool: return g.ride != null, 4.0)
	g.controls.bot = {steer = 0.0, gas = 0.0, brake = 0.0, hand = true}
	await frames(110)
	var q := g.ride.global_position
	dives += 1
	g.ride.global_position += Vector3(0, -9, 0)
	check(await until(func() -> bool: return g.falls == 2 and not g._busy, 8.0), "la chute en voiture est vue")
	await frames(60)
	check(g.ride != null and g.ride.global_position.distance_to(q) < 5.0 and g.ride.on_ground == 4, "toujours au volant, sur ses quatre roues (%.1f m)" % g.at().distance_to(q))
	g.controls.bot = {}


## Entrer dans chaque lieu, en sortir, puis s'éloigner : la ville doit continuer à se charger autour du joueur.
## La halle de Kermel : on entre et on sort à pied par les quatre portes, et l'on achète à l'intérieur.
func _halle() -> void:
	var c := Story.KERMEL
	await _later(c + Vector3(0, 0.6, 12), 10.5)
	for k: Array in [["sud", Vector3(0, 0, 1)], ["est", Vector3(1, 0, 0)], ["nord", Vector3(0, 0, -1)], ["ouest", Vector3(-1, 0, 0)]]:
		var d: Vector3 = k[1]
		await g.drop_at(c + d * 15.4 + Vector3.UP * 0.6, 0.0)
		await frames(20)
		var floor_ := g.at().y
		var ok := await walk(c + d * 31.5, 1.2, 30.0, false, true)
		check(ok and g.hero.is_on_floor(), "sortir par la porte %s (sol %.2f puis %.2f)" % [k[0], floor_, g.at().y])
		check(await walk(c + d * 15.4, 1.2, 30.0, false, true) and absf(g.at().y - floor_) < 0.1, "rentrer par la porte %s" % k[0])
	check(await walk(c + Vector3(7.1, 0, 0), 1.3, 40.0), "gagner l'allée du milieu par les cheminements")
	var best: Crowd.Place = null
	for p in g.world.crowd.places:
		if p.kind in Crowd.VENDORS and not p.people.is_empty() and p.pos.distance_to(c) < 20.0 and (best == null or p.pos.distance_to(g.at()) < best.pos.distance_to(g.at())):
			best = p
	if not check(best != null, "un vendeur dans la halle"):
		return
	check(await walk(best.people[0].pos, 1.9, 40.0), "rejoindre un étal de la halle")
	await press("Acheter")
	check(await until(func() -> bool: return g.mode == Game.PANEL, 3.0), "l'étal est ouvert")


func _reseau() -> void:
	await _later(Story.TAXI + Vector3(1.6, 0, 1.0))
	await press("Conduire", "ride")
	await until(func() -> bool: return g.ride != null, 4.0)
	# comme dans un navigateur à la connexion lente : les dalles arrivent une par une, dans l'ordre où le jeu les réclame
	var city := g.world.city
	var got := {}
	var asked: Array[String] = []
	for id: Vector2i in city.slots:
		got[city.file_of(1, id)] = true
		if city.slots[id].state == 2:
			got[city.file_of(2, id)] = true
	city.there = func(f: String) -> bool:
		if not got.has(f) and not f in asked:
			asked.append(f)
		return got.has(f)
	var m := {n = 0, every = 330, late = 0, holds = 0, low = 0.0, was = false, v = 0.0, back = 1.0}
	var feed := func() -> void:
		m.n += 1
		if m.n % int(m.every) == 0 and not asked.is_empty():
			got[asked.pop_front()] = true
		if g.ride:
			m.low = minf(m.low, g.ride.global_position.y - Story.TAXI.y)
			if g._late and not m.was:
				m.holds += 1
				m.v = (g.ride._kept[0] as Vector3).length() if g.ride._kept.size() else 0.0
			elif m.was and not g._late and m.v > 3.0:
				m.back = minf(m.back, g.ride.linear_velocity.length() / m.v)
		m.late += 1 if g._late else 0
		m.was = g._late
	physics_frame.connect(feed)
	var life := g.state.health
	check(await drive(g.story._kerb(Story.CATH), 7.0, 900.0), "traverser le Plateau en taxi malgré une connexion très lente")
	check(m.holds > 0, "le jeu a dû attendre un quartier (%d fois, %.0f s en tout)" % [m.holds, m.late / 60.0])
	check(m.back > 0.8, "le taxi repart avec son élan (%.0f %%)" % (m.back * 100.0))
	check(absf(g.state.health - life) < 0.05, "l'attente ne compte pas comme un choc (santé %.2f → %.2f)" % [life, g.state.health])
	# à pied, droit vers une dalle absente : il attend au bord, et peut repartir dans l'autre sens
	await until(func() -> bool:
		g.controls.bot = {move = Vector2.ZERO, sprint = false, brake = 1.0 if g.ride.fwd_speed > 0.5 else 0.0, gas = 0.0, steer = 0.0, hand = true}
		return absf(g.ride.fwd_speed) < 0.3, 8.0)
	await press("Descendre", "ride")
	if not check(await until(func() -> bool: return g.ride == null, 4.0), "descendre du taxi"):
		return
	# puis en voyage instantané vers un quartier jamais vu
	m.every = 12
	await g.drop_at(Vector3(300, 0, -60), 0.0)
	await frames(20)
	check(city.is_near(g.hero.global_position) and g.hero.is_on_floor(), "voyager vers un quartier pas encore arrivé pose le joueur sur le sol")
	physics_frame.disconnect(feed)
	city.there = Callable()


func _portes() -> void:
	await _later(Vector3(-160, 5, -640))
	for d: Dictionary in g.rooms.doors.duplicate():
		if not Rooms.INFO[d.id].has("size"):              # le poste de santé soigne sur le pas de la porte
			continue
		await g.drop_at(d.pos, 0.0)
		await frames(20)
		await g.rooms.enter(d.id)
		if not check(await until(func() -> bool: return g.room == d.id and not g._busy, 8.0), "entrer : %s" % d.name):
			continue
		await frames(30)
		await g.rooms.leave()
		check(await until(func() -> bool: return g.room == "" and not g._busy, 8.0), "sortir : %s" % d.name)
		check(g._hold == Vector3.INF, "la ville se recharge autour du joueur")
		var n: Array = g.world.roads.nearest_link(d.pos + Vector3(90, 0, 60), 80.0)
		if n[0] >= 0:
			await walk(g.world.roads.ped_at(n[0], n[1]), 3.0, 4.0)
			await frames(5)
			check(g.world.focus.distance_to(g.at()) < 12.0, "le chargement suit le joueur (%.0f m)" % g.world.focus.distance_to(g.at()))

