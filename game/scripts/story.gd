class_name Story
extends Node
## Chapitre 1 : « Le carnet ». Les missions sont des suites d'étapes sauvegardées ; les dialogues ont de vraies conséquences.

const DONE := 99
const QUESTS := {
	train = {title = "Le train du matin", main = true, icon = "train", steps = ["Trouve Tata Coumba, la vendeuse de café, devant la gare", "Porte le thermos au Vieux Sarr avant qu'il ne refroidisse"],
		about = "Tonton Ibou ne répond plus depuis trois jours. Il t'avait dit : « Si tu es perdu, demande Tata Coumba, devant la gare. »", end = "Tata Coumba et le Vieux Sarr croient à l'innocence d'Ibou. Il a confié les clés de son taxi à Pape."},
	cles = {title = "Les clés du taxi", main = true, icon = "key", steps = ["Demande les clés à Pape, à l'arrêt de l'Hôtel de Ville", "Retrouve le taxi d'Ibou, rue Ismaïla Guèye", "Passe prendre Sokhna, au coin de l'Hôtel de Ville", "Conduis Sokhna à la Cathédrale, sans la secouer"],
		about = "Ibou a garé son taxi derrière la Chambre de Commerce, puis il est parti à pied, vers la mer.", end = "Sur la photo de Sokhna, Ibou donne une feuille à une dame qui porte un mètre de couturière autour du cou. C'était au marché Kermel."},
	page = {title = "La page déchirée", main = true, icon = "receipt_long", steps = ["Interroge trois vendeurs autour du marché Kermel", "Va à l'atelier de Maïmouna, face au marché Sandaga", "Lis la page dans ton carnet", "Rapporte la page à Tata Coumba"],
		about = "Une couturière a reçu une feuille des mains d'Ibou. Quelqu'un, au marché Kermel, doit la connaître.", end = "La page prouve qu'Ibou a mis son propre argent dans la tontine. La suite du carnet se trouve à la Médina."},
	photos = {title = "Quarante-deux et huit", main = false, icon = "photo_camera", steps = ["Photographie huit lieux du Plateau pour Sokhna"],
		about = "Sokhna photographie les bâtiments du Plateau avant qu'ils ne changent. Elle en a quarante-deux. Il lui en manque huit.", end = "Sokhna a ses cinquante photos. Ton nom sera écrit au dos de huit d'entre elles."},
	dette = {title = "Trois jours", main = false, icon = "payments", steps = ["Rembourse Maïmouna à son atelier"],
		about = "Tu as donné ta parole à Maïmouna : la dette d'Ibou, dans les trois jours.", end = "La dette d'Ibou est payée. Ta parole vaut quelque chose, à Sandaga."},
}
const COUMBA := Vector3(-143.6, 4.1, -638.1)
const COUMBA_ROT := -1.94
const SARR := Vector3(-20.6, 17.1, -120.0)
const PAPE := Vector3(-41.6, 12.7, -266.0)
const SOKHNA := Vector3(-25.5, 12.8, -256.6)          # sur l'allée, face aux vieux balcons
const CATH := Vector3(-616.0, 29.3, 384.0)
const TAXI := Vector3(-145.16, 20.17, -74.49)       # rue Ismaïla Guèye, contre le trottoir
const TAXI_YAW := 1.613
const KERMEL := Vector3(308.6, 13.0, -119.8)
var g: Game
var heat := 1.0                      # chaleur du thermos
var asked := {}                      # vendeurs déjà interrogés
var _placed := ""
var _speaker := ""
var _seat := {}                      # points de pose des personnages, calculés une fois
var _bark := 0.0
var _lines := 0
var rider: Person


func _init(game: Game) -> void:
	g = game
	name = "Story"


func q(id: String) -> int:
	return int(g.state.quests.get(id, -1))


func step(id: String, n: int) -> void:
	g.state.quests[id] = n
	g.state.tracked = id
	if n == DONE:
		var d: Dictionary = QUESTS[id]
		g.hud.announce("Mission accomplie", d.title, Ui.YELLOW, 4.6)
		g.sound.play("reussite", -3.0)
	g.save(true)
	place()


# ---------- mise en place ----------
func reset() -> void:
	_placed = ""
	asked.clear()
	heat = 1.0
	_lines = 0
	if rider:
		rider.queue_free()
		rider = null
	g.world.crowd.reserve([g.world.crowd.nearest(Crowd.CAFE, COUMBA)])          # la charrette de Coumba n'est qu'à elle


func begin() -> void:
	g.state.quests = {train = 0}
	g.state.tracked = "train"
	place()
	g.hud.announce("Le carnet", "Chapitre 1 · Le Plateau", Ui.YELLOW, 5.0)
	var c := g.controls
	g.hud.tip("Pouce gauche pour marcher, pouce droit pour regarder. Le point rouge indique où aller." if c.touch else "%s %s %s %s pour marcher, la souris pour regarder%s, %s pour courir." % [c.key("up"), c.key("left"), c.key("down"), c.key("right"), " (clique d'abord dans l'image)" if c.web else "", c.key("sprint")], "touch_app" if c.touch else "directions_walk", 9.0)


func restore() -> void:
	if q("cles") == 3:                       # la cliente attend à nouveau au point de départ
		g.state.quests.cles = 2
	if q("cles") in [1, 2] and not g.state.rides.has("taxi"):
		_taxi()
	heat = 0.6
	place()


func _taxi() -> void:
	g.park("taxi", TAXI + Vector3(0, 0.1, 0), TAXI_YAW)


## Les personnages sont à leur poste de 5 h 30 à minuit et demi.
func awake() -> bool:
	var h := g.world.light.hour
	return h >= 5.5 or h < 0.5


func place() -> void:
	if g.room != "":
		return
	var k := "%s %d %d %d %d" % [awake(), q("train"), q("cles"), q("page"), q("photos")]
	if k == _placed:
		return
	_placed = k
	var c := g.cast
	if not awake():
		for id: String in ["coumba", "sarr", "pape", "sokhna"]:
			if c.has(id) and c.at(id).distance_to(g.at()) > 30.0:
				c.drop(id)
		return
	var b := Basis(Vector3.UP, atan2(cos(COUMBA_ROT), -sin(COUMBA_ROT)))
	if not c.has("coumba"):
		c.put("coumba", _floor(COUMBA + b * Vector3(0, 0, -0.62)), b.get_euler().y, "")
	if not c.has("sarr"):
		c.put("sarr", _floor(SARR), PI * 0.94, "")
	if not c.has("pape"):
		c.put("pape", _floor(PAPE), 2.6, "")
	var s := SOKHNA
	var yaw := -1.75                         # elle cadre les balcons d'en face
	if q("cles") >= 3:
		s = CATH
		yaw = 3.3
	if q("cles") != 3 or rider == null:
		if q("cles") in [1, 2, 3, DONE]:
			if not c.has("sokhna") or c.at("sokhna").distance_to(s) > 20.0:
				c.put("sokhna", _floor(s), yaw, "phone")


func _floor(p: Vector3) -> Vector3:
	if g.world.city.is_near(p):
		var y := g.world.ground_y(p, 1.1, 4.0)          # part de la taille : on ne se pose pas sur un parasol
		if not is_nan(y):
			return Vector3(p.x, y, p.z)
	return p


## Quand le sol autour d'un personnage vient d'être chargé, on l'y pose exactement.
func _settle() -> void:
	for id: String in g.cast.people:
		var n: Cast.Npc = g.cast.people[id]
		if g.room == "" and n.path.is_empty() and n.global_position.distance_to(g.at()) < 60.0 and _seat.get(id, Vector3.INF) != n.position:
			if g.world.city.is_near(n.global_position):
				n.position = _floor(n.position)
				_seat[id] = n.position


# ---------- objectif ----------
func goal() -> Dictionary:
	var t := g.state.tracked
	if t == "" or not QUESTS.has(t) or q(t) == DONE or q(t) < 0:
		return {}
	var s := q(t)
	var d: Dictionary = QUESTS[t]
	var o := {title = d.title, text = d.steps[mini(s, d.steps.size() - 1)], icon = "forum"}
	match t:
		"train":
			o.pos = g.cast.at("coumba") if s == 0 else g.cast.at("sarr")
			if o.pos == Vector3.INF:
				o.pos = COUMBA if s == 0 else SARR
		"cles":
			match s:
				0: o.pos = PAPE
				1:
					o.pos = g.rides.taxi.global_position if g.rides.has("taxi") else TAXI
					o.icon = "local_taxi"
				2:
					if g.ride and g.ride.model == "taxi":
						o.pos = _kerb(SOKHNA)
						o.ring = 2.6
						o.up = 1.2
					else:
						o.pos = g.rides.taxi.global_position if g.rides.has("taxi") else TAXI
						o.icon = "local_taxi"
						o.text = "Remonte dans le taxi"
				3:
					o.pos = _kerb(CATH)
					o.ring = 3.0
					o.up = 1.2
					o.icon = "church"
					if g.ride == null:
						o.pos = g.rides.taxi.global_position
						o.icon = "local_taxi"
						o.text = "Sokhna t'attend dans le taxi"
		"page":
			match s:
				0:
					o.pos = KERMEL
					o.icon = "storefront"
					o.text = d.steps[0] + " (%d/3)" % _clues()
					var h := g.world.light.hour
					if h < 7.6 or h > 20.4:
						o.text = "Les vendeurs de Kermel ouvrent à 7 h 30. Dors un peu, ou promène-toi."
				1:
					o.pos = g.rooms.door_out("atelier") if g.room != "atelier" else g.cast.at("maimouna")
					o.icon = "content_cut"
					o.inside = g.room == "atelier"
				2:
					o.icon = "menu_book"
				3:
					o.pos = g.cast.at("coumba") if g.cast.has("coumba") else COUMBA
		"photos":
			o.text = d.steps[0] + " (%d/8)" % g.state.photos.size()
			var n := g.jobs.next_photo()
			o.icon = "photo_camera"
			if n != "":
				o.pos = Jobs.SIGHTS[n].from
				o.text = "Photographie : %s (%d/8)" % [Jobs.SIGHTS[n].name, g.state.photos.size()]
		"dette":
			o.pos = g.rooms.door_out("atelier") if g.room != "atelier" else g.cast.at("maimouna")
			o.inside = g.room == "atelier"
			o.icon = "payments"
			var left := int(g.state.debt.get("jour", 0)) - g.world.light.day
			o.text = "Rembourse %s à Maïmouna (%s)" % [Ui.francs(int(g.state.debt.get("montant", 0))), "en retard !" if left < 0 else ("dernier jour" if left == 0 else "encore %d jour%s" % [left, "s" if left > 1 else ""])]
	if not awake() and t in ["train", "cles", "page"] and (t != "page" or s == 3) and not (t == "cles" and s in [1, 3]):
		o.text = "Tout le monde dort. Va te reposer chez Tata Coumba."
		o.pos = g.rooms.door_out("chambre")
		o.icon = "bed"
	return o


## Bord de chaussée le plus proche d'une personne : là où l'on s'arrête pour la prendre ou la déposer.
func _kerb(p: Vector3) -> Vector3:
	var k := "k%d" % int(p.x)
	if not _seat.has(k):
		var r := g.world.roads
		var n := r.halt(p)
		if n[0] < 0:
			n = r.nearest_lane(p, 40.0, true)
		var o := p
		if n[0] >= 0:
			var d := r.dir(n[0], n[1])
			o = r.at(n[0], n[1]) + Vector3(-d.z, 0, d.x) * 0.55
		_seat[k] = o
	return _seat[k]


func blips() -> Array:
	var o := []
	for id: String in g.cast.people:
		if g.room == "" and speaks(id):
			o.append([g.cast.at(id), "forum", Ui.BLUE])
	for d: Dictionary in g.rooms.doors:
		if open_door(d.id) and g.room == "":
			o.append([d.pos, d.icon, Ui.GREEN])
	return o


func _clues() -> int:
	var n := 0
	for i in 3:
		if g.state.flag("indice%d" % i):
			n += 1
	return n


# ---------- portes ----------
func open_door(id: String) -> bool:
	var h := g.world.light.hour
	match id:
		"chambre": return g.state.flag("chambre")
		"gargote": return h > 10.5 and h < 22.5
		"boutique": return h > 7.0 and h < 23.0
		"atelier": return h > 8.0 and h < 20.5 or q("page") == 1 and h > 7.0 and h < 22.0
	return true


func door_note(id: String) -> String:
	return {chambre = "Tata Coumba loue cette chambre. Va d'abord la saluer.", gargote = "La gargote ouvre à 10 h 30.", boutique = "La boutique ouvre à 7 h.", atelier = "L'atelier ouvre à 8 h."}.get(id, "Fermé pour le moment.")


func entered(id: String) -> void:
	if id == "atelier":
		g.rooms.staff("maimouna", Vector3(-1.35, 0, -0.62), 0.0, "")
	elif id == "chambre" and not g.state.flag("vu_chambre"):
		g.state.flags["vu_chambre"] = true
		g.hud.tip("Ici, tu peux dormir pour sauvegarder et retrouver ton énergie, ou changer de tenue.", "bed", 8.0)


func exited(_id: String) -> void:
	_placed = ""
	place()


func may_drive(k: String) -> bool:
	if k == "taxi":
		return g.state.has("cles") or q("cles") == DONE
	return int(g.state.flags.get("loc_" + k, 0)) >= g.world.light.day


# ---------- à chaque image ----------
func tick(dt: float) -> void:
	place()
	_settle()
	if g.mode == Game.PLAY:
		_rentals()
	if q("train") == 1 and g.mode == Game.PLAY:
		heat = maxf(0.0, heat - dt / 330.0)
	if q("cles") == 2 and g.ride and g.ride.model == "taxi" and g.mode == Game.PLAY and absf(g.ride.fwd_speed) < 0.8:
		if g.ride.global_position.distance_to(_kerb(SOKHNA)) < 6.5:
			_board_sokhna()
	if q("cles") == 3 and g.ride and rider and g.mode == Game.PLAY:
		_ride_talk(dt)
		if absf(g.ride.fwd_speed) < 0.8 and g.ride.global_position.distance_to(_kerb(CATH)) < 8.0:
			_arrive_sokhna()


## Au matin, le cousin de Pape récupère ce qui est garé. Si tu roules encore, il attend que tu descendes.
func _rentals() -> void:
	for k: String in ["moto", "compacte"]:
		if not g.rides.has(k) or may_drive(k):
			continue
		var r: Ride = g.rides[k]
		if r == g.ride:
			if not g.state.flag("fin_" + k):
				g.state.flags["fin_" + k] = true
				g.hud.toast("La location est finie : gare-toi, Pape vient la récupérer", "schedule", Ui.YELLOW, 5.0)
			continue
		g.rides.erase(k)
		r.queue_free()
		g.state.flags.erase("fin_" + k)
		g.hud.toast("Pape a récupéré la moto louée" if k == "moto" else "Pape a récupéré la voiture louée", "two_wheeler" if k == "moto" else "directions_car", Ui.MUTED, 4.0)


func boarded(r: Ride) -> void:
	if r.model == "taxi" and q("cles") == 1:
		step("cles", 2)
		var c := g.controls
		g.hud.tip("Pédale verte pour avancer, rouge pour freiner. Le joystick tourne le volant." if c.touch else "%s accélère, %s freine, %s et %s tournent. %s : frein à main, %s : klaxon, %s : caméra." % [c.key("up"), c.key("down"), c.key("left"), c.key("right"), c.key("brake"), c.key("horn"), c.key("cam")], "directions_car", 10.0)
	elif not g.state.flag("vu_" + r.model):
		g.state.flags["vu_" + r.model] = true


func left(_r: Ride) -> void:
	pass


func dawn(n: int) -> void:
	if not g.playing:
		return
	g.menus._haggled.clear()                         # nouveau jour, nouveau marchandage
	var d := g.state.debt
	if not d.is_empty() and n > int(d.jour) and not g.state.flag("retard"):
		g.state.flags["retard"] = true
		g.state.rely("maimouna", -15.0)
		g.state.renown(-6.0)
		g.hud.tip("Le délai est passé. Maïmouna t'attendait hier. À Sandaga, ça se sait déjà.", "payments", 9.0)


# ---------- outils de dialogue ----------
func speaks(id: String) -> bool:
	return g.cast.has(id) and g.cast.people[id].path.is_empty()


func meet(id: String) -> void:
	if g.mode != Game.PLAY or not g.cast.has(id):
		return
	var n: Cast.Npc = g.cast.people[id]
	_open(n.global_position, 1.0 if id in ["coumba", "sokhna"] else -1.0)
	n.busy = true
	g.state.train("tchatche", 3.0)
	await call("_" + id)
	n.busy = false
	n.who.talking = false
	g.cast.pose(id, n.clip)
	_shut()


func _open(p: Vector3, side: float, height := 1.42) -> void:
	g.mode = Game.TALK
	var h := g.hero
	h.frozen = true
	h.speed = 0.0
	var to := p - h.global_position
	h.heading = atan2(to.x, to.z)
	g.rig.talk(h.global_position, p, side, height)
	g.controls.clear()
	g.talk.open()


func _shut() -> void:
	g.talk.shut()
	g.hero.person.talking = false
	g.hero.person.hold("")
	g.hero.frozen = false
	if g.mode == Game.TALK:
		g.mode = Game.PLAY
	g.rig.follow(Rig.CAR if g.ride else Rig.FOOT)
	g.controls.clear()
	g._scan_t = 0.25


## Une réplique : « moi » pour le joueur, sinon l'identifiant du personnage.
func _s(who: String, text: String) -> void:
	text = text.replace("{nom}", g.state.name)
	var me := who == "moi"
	var p: Person = null
	if me:
		p = g.hero.person
	elif who == "sokhna" and rider:
		p = rider
	elif g.cast.has(who):
		p = g.cast.people[who].who
	if g.ride == null:
		if p and not (p.state.begins_with("sit") or p == rider):
			p.hold("talk")
		if not me:
			g.hero.person.hold("listen")
		elif g.cast.has(_speaker):
			g.cast.people[_speaker].who.hold("listen")
	if not me:
		_speaker = who
	g.talk.speaker = p
	await g.talk.say(g.state.name if me else Cast.NAMES[who], text, Ui.SKY if me else Ui.YELLOW)


func _q(options: Array) -> int:
	return await g.talk.ask(options)


# ---------- Tata Coumba ----------
func _coumba() -> void:
	var s := g.state
	if q("train") == 0:
		await _coumba_first()
		return
	if q("train") == 1:
		await _s("coumba", ["Tu es encore là ? Le Vieux Sarr va boire de l'eau chaude au poivre !", "File, {nom}. Tout droit vers le sud, tu ne peux pas rater la place."][randi() % 2])
		return
	if q("page") == 3:
		await _coumba_end()
		return
	var hello := ["Te revoilà, {nom}. Tu as mangé, au moins ?", "Ah, {nom} ! Le café est prêt, il t'attendait.", "Nanga def, {nom} ? Toi, tu marches trop."]
	await _s("coumba", hello[randi() % hello.size()])
	while true:
		var opt := [["Un café Touba (%s)" % Ui.francs(100), "coffee", s.money >= 100]]
		opt.append(["Je peux livrer tes cafés ?", "directions_run", g.jobs.job.is_empty() and g.world.light.hour > 6.5 and g.world.light.hour < 20.0])
		opt.append(["Des nouvelles d'Ibou ?", "forum"])
		opt.append(["À tout à l'heure, Tata", "logout"])
		match await _q(opt):
			0:
				s.pay(100)
				s.feed(0.14)
				g.sound.play("boire", -8.0)
				g.hero.person.gesture("drink")
				await _s("coumba", ["Doucement, il est brûlant.", "Le poivre de Guinée, c'est ça qui réveille.", "Avec ça, tu montes jusqu'à Sandaga sans t'arrêter."][randi() % 3])
			1:
				await _s("coumba", "Trois gobelets, trois clients. Ne cours pas : si ça déborde, ils paient moins. Et si c'est froid, ils ne paient presque pas.")
				g.jobs.start_cafe()
				return
			2:
				await _s("coumba", _news())
			_:
				await _s("coumba", "Va en paix, {nom}. Et regarde des deux côtés avant de traverser.")
				return


func _news() -> String:
	if q("cles") >= 0 and q("cles") < 3:
		return "Demande à Pape. Ce petit crie toute la journée, mais il sait se taire quand il faut."
	if q("cles") == 3:
		return "Une étudiante cherche Ibou aussi ? Alors conduis-la, et ouvre tes oreilles."
	if q("page") >= 0 and q("page") < DONE:
		return "Une couturière… À Kermel, les vendeurs connaissent toutes les couturières. Salue-les d'abord."
	return "Rien de nouveau. Mais la page a changé les regards. Hier, une dame du marché m'a demandé pardon pour ce qu'elle avait dit de lui."


func _coumba_first() -> void:
	var s := g.state
	await _s("coumba", "Café Touba, bien chaud ! … Toi, tu descends du train. Ça se voit à ton sac.")
	match await _q([["Bonjour, Tata. Vous allez bien ? Et la famille ?", "waving_hand"], ["Je cherche Ibou, le taximan. C'est urgent.", "chat"], ["Un café, s'il vous plaît.", "coffee"]]):
		0:
			s.flags["poli"] = true
			await _s("coumba", "Ah ! Quelqu'un qui salue. On rend grâce, tout le monde va bien. Et toi, le voyage ?")
			s.rely("coumba", 8.0)
		1:
			await _s("coumba", "On dit bonjour, d'abord. Même pressé, même en colère, on salue. … Bonjour.")
			await _s("moi", "Pardon, Tata. Bonjour. Vous allez bien ?")
			await _s("coumba", "Voilà. Maintenant, je t'écoute.")
			s.rely("coumba", 2.0)
		2:
			await _s("coumba", "Et le bonjour, il est resté dans le train ? … Allez, tiens. Le premier est offert.")
			s.feed(0.14)
			g.hero.person.gesture("drink")
			s.rely("coumba", 3.0)
	await _s("moi", "Je m'appelle {nom}. Je suis le neveu d'Ibou. Il ne répond plus au téléphone.")
	await _s("coumba", "Le neveu d'Ibou… Alors écoute bien, parce qu'ici, les gens parlent trop vite.")
	await _s("coumba", "Nous, les femmes du marché, on tient une tontine. Un natt. Chacune verse un peu, et chaque mois, l'une de nous reçoit tout.")
	await _s("coumba", "Samedi, la trésorière est montée dans le taxi de ton oncle, avec l'argent et le carnet. Depuis, plus d'argent, plus de carnet. Et plus d'Ibou.")
	match await _q([["Mon oncle n'est pas un voleur.", "favorite"], ["Et vous, vous en pensez quoi ?", "forum"], ["Combien il manque ?", "payments"]]):
		0:
			await _s("coumba", "Je le sais. Il a couru derrière un client jusqu'au port pour lui rendre cent francs. Mais il faut le prouver.")
			s.rely("coumba", 3.0)
		1:
			await _s("coumba", "Moi, je lui verse son café depuis vingt ans. Un homme qui paie toujours son café ne vole pas les femmes du marché.")
			s.rely("coumba", 2.0)
		2:
			await _s("coumba", "Quatre cent mille francs. Le toit d'une maison, la rentrée de six enfants. Ce n'est pas un chiffre, c'est des gens.")
	await _s("coumba", "Il y a quelqu'un qui voit tout ici : le Vieux Sarr. Il garde la Place de l'Indépendance. Mais sans son café, il ne dit pas un mot.")
	await _s("coumba", "Porte-lui ce thermos. Vite : il déteste le café tiède. Et salue-le comme il faut !")
	s.give("thermos")
	g.sound.play("objet", -6.0)
	await _s("coumba", "Et si tu n'as pas où dormir, j'ai une petite chambre rue Joris. La porte bleue. Tu paieras quand tu pourras.")
	s.flags["chambre"] = true
	heat = 1.0
	step("train", 1)
	g.hud.tip("Sprinter va plus vite, mais fatigue. Garde du souffle pour arriver avec un café chaud.", "directions_run", 7.0)


func _coumba_end() -> void:
	var s := g.state
	await _s("moi", "Tata. J'ai retrouvé une page du carnet.")
	await _s("coumba", "Montre. … C'est l'écriture d'Awa, notre trésorière. Les noms, les sommes, tout est là.")
	await _s("coumba", "Attends. Regarde la dernière ligne. « Ibou, soixante-dix mille, pour Fatou, qui ne pouvait pas. »")
	match await _q([["Il n'a rien pris. Il a donné.", "favorite"], ["Qui est Fatou ?", "forum"]]):
		0: await _s("coumba", "Il a donné. Et nous, on l'a appelé voleur. … Assieds-toi, {nom}. Laisse-moi une minute.")
		1: await _s("coumba", "Une vendeuse de poisson. Son mari est tombé malade cet hiver. Elle avait honte de nous le dire. Ibou, lui, l'avait vu.")
	s.take("page1")
	s.rely("coumba", 20.0)
	await _s("coumba", "Au dos, il y a une adresse. Près du marché Tilène, à la Médina. C'est là que se trouve la page suivante.")
	await _s("coumba", "Tiens. Ce n'est pas un paiement. C'est la première part de la nouvelle tontine. Tu es des nôtres, maintenant.")
	s.earn(5000)
	step("page", DONE)
	s.tracked = "photos" if q("photos") in [0] else ("dette" if q("dette") == 0 else "")
	s.flags["chapitre1"] = true
	_late.call_deferred()


func _late() -> void:
	await get_tree().create_timer(0.1 if g.bot else 5.0).timeout
	if g.playing and g.mode == Game.PLAY:
		g.menus.ending()


# ---------- Vieux Sarr ----------
func _sarr() -> void:
	var s := g.state
	if q("train") == 1:
		await _sarr_first()
		return
	if q("train") < 1:
		await _s("sarr", "Hmm. … Le matin, je ne parle pas avant mon café. Demande à Coumba, devant la gare.")
		return
	await _s("sarr", ["{nom}. Le banc est libre, la conversation aussi.", "Ah, le neveu. Les pigeons m'ont dit que tu arrivais.", "Assieds-toi. Une place, c'est fait pour ça."][randi() % 3])
	while true:
		match await _q([["Parle-moi de la gare.", "train"], ["Tu as revu Ibou ?", "forum"], ["Un conseil ?", "chat"], ["Bonne garde, Vieux Sarr", "logout"]]):
			0: await _s("sarr", ["Trente-deux ans aux chemins de fer. La nuit, j'entendais le Dakar-Bamako respirer avant de partir.", "Avant, on venait à la gare pour partir loin. Maintenant, on y passe pour arriver à l'heure. C'est bien aussi."][randi() % 2])
			1: await _s("sarr", "Pas depuis samedi. Il marchait vers la mer, les mains vides. Un homme qui vole ne marche pas, {nom}. Il court." if q("page") != DONE else "Non. Mais depuis que la page circule, on prononce son nom autrement. C'est déjà un retour.")
			2: await _s("sarr", ["Au volant, freine avant le virage, pas dedans. Dans la vie aussi.", "Le matin, la lumière est bonne sur la Place. Le soir, elle est meilleure sur la Cathédrale. Dis-le à ta photographe.", "Quand on te propose un prix, souris d'abord. Réponds ensuite."][randi() % 3])
			_: return


func _sarr_first() -> void:
	var s := g.state
	var hot := heat > 0.45
	await _s("sarr", "Hmm.")
	match await _q([["Bonjour, Vieux. Vous avez passé la nuit en paix ?", "waving_hand"], ["C'est Tata Coumba qui m'envoie, avec le café.", "coffee"], ["Vous avez vu Ibou ?", "chat"]]):
		0:
			await _s("sarr", "La paix seulement, mon fils. Toi, quelqu'un t'a élevé.")
			s.rely("sarr", 6.0)
		1:
			await _s("sarr", "Le café parle avant toi. … Bonjour quand même.")
			s.rely("sarr", 2.0)
		2:
			await _s("sarr", "Le café d'abord. Le bonjour ensuite. Les questions après.")
	s.take("thermos")
	g.sound.play("boire", -8.0)
	if hot:
		await _s("sarr", "Il fume encore ! Tu as des jambes, toi. Coumba choisit bien ses coursiers.")
		s.rely("sarr", 8.0)
	else:
		await _s("sarr", "Tiède. … Mais tu es venu, et tu ne l'as pas renversé. C'est déjà une qualité.")
		s.rely("sarr", 2.0)
	await _s("moi", "Je suis le neveu d'Ibou. Tata Coumba dit que vous voyez tout.")
	await _s("sarr", "Trente-deux ans aux chemins de fer, et maintenant je garde les arbres. Ils sont plus ponctuels que les trains.")
	await _s("sarr", "Ton oncle, je l'ai vu samedi, vers midi. Il a rangé son taxi derrière la Chambre de Commerce, rue Ismaïla Guèye. Il avait la tête d'un homme qui vient de prendre une décision.")
	await _s("sarr", "Il a donné ses clés à Pape, l'apprenti du car rapide. Puis il est parti à pied, vers la mer. Un voleur ne part pas à pied.")
	s.earn(1500 if hot else 1000)
	s.quests["cles"] = 0
	s.quests["train"] = DONE
	step("train", DONE)
	s.tracked = "cles"
	await _s("sarr", "Tiens, pour la course. Pape est à l'arrêt de l'Hôtel de Ville. Tu l'entendras avant de le voir.")
	g.save(true)


# ---------- Pape ----------
func _pape() -> void:
	var s := g.state
	if q("cles") < 0:
		await _s("pape", "Deux places ! Deux places, on part tout de suite ! … Tu montes, grand ? Non ? Alors laisse passer !")
		return
	if q("cles") == 0:
		await _pape_first()
		return
	await _s("pape", ["Le neveu d'Ibou ! Le taxi roule encore ?", "Grand ! Tu as vu ? Aujourd'hui, on a rempli le car trois fois.", "{nom} ! Deux places, et pour toi, je garde la fenêtre."][randi() % 3])
	while true:
		var cost := [s.price(1500), s.price(4000)]
		var ok := s.rank() >= 1
		var opt := [["Louer la moto de ton cousin (%s la journée)" % Ui.francs(cost[0]) if ok else "Louer une moto (il faut être un visage connu)", "two_wheeler", ok and s.money >= cost[0] and not may_drive("moto")],
			["Louer une voiture (%s la journée)" % Ui.francs(cost[1]) if ok else "Louer une voiture (il faut être un visage connu)", "directions_car", ok and s.money >= cost[1] and not may_drive("compacte")],
			["C'est comment, la vie d'apprenti ?", "forum"], ["Bonne route, Pape", "logout"]]
		var i := await _q(opt)
		match i:
			0, 1:
				var m: String = ["moto", "compacte"][i]
				s.pay(cost[i])
				s.flags["loc_" + m] = g.world.light.day
				var spot := _rent_spot(m)
				g.park(m, spot[0], spot[1])
				g.sound.play("clef", -6.0)
				await _s("pape", "Elle est là, au bord du trottoir. Tu la rends ce soir, hein ! Demain matin, mon cousin la récupère, où qu'elle soit." if i == 0 else "La petite, juste là. Attention au rétroviseur, il tient avec de l'espoir. Demain matin, on la récupère.")
				g.save(true)
				return
			2: await _s("pape", ["Tu tapes deux fois, on s'arrête. Tu tapes une fois, on repart. Le reste, c'est de la voix et des mollets.", "Le chef conduit, moi je fais tout le reste. Un jour, j'aurai mon car. Il sera bleu et jaune, avec le nom de ma mère devant.", "Chaque car a ses yeux peints. Le nôtre regarde un peu de travers. Mais il connaît la route."][randi() % 3])
			_: return


func _rent_spot(m: String) -> Array:
	var r := g.world.roads
	var n := r.nearest_lane(PAPE, 40.0, true)
	var best := []
	for k in 12:
		var at: float = clampf(n[1] + (k - 5) * 3.2, 3.0, r.lane_len[n[0]] - 3.0)
		var q := g.world.curbside(n[0], at, 0.45 if m == "moto" else 0.85)
		var p: Vector3 = q[0]
		var free := true
		for id: String in g.rides:
			if g.rides[id].global_position.distance_to(p) < 5.0:
				free = false
		for c in g.world.traffic.cars:
			if c.xf.origin.distance_to(p) < 4.5:
				free = false
		for c: Array in g.world.fleet._cars:
			if (c[1] as Transform3D).origin.distance_to(p) < 5.0:
				free = false
		if free and (best.is_empty() or p.distance_to(g.at()) < (best[0] as Vector3).distance_to(g.at())):
			best = [p + Vector3(0, 0.1, 0), q[1]]
	return best if not best.is_empty() else [r.at(n[0], n[1]) + Vector3(0, 0.1, 0), 0.0]


func _pape_first() -> void:
	var s := g.state
	var second := s.flag("pape_vu")
	if not second:
		await _s("pape", "Deux places ! Deux places, on part tout de suite ! … Tu montes, grand ?")
		match await _q([["Bonjour, Pape. Ça va, le travail ?", "waving_hand"], ["Donne-moi les clés du taxi d'Ibou.", "key"]]):
			0:
				await _s("pape", "Ça va, ça court ! Tu connais mon nom, toi ?")
				s.rely("pape", 6.0)
			1:
				await _s("pape", "Hé, doucement ! Bonjour, déjà. Et quelles clés ? Je ne connais pas de clés, moi.")
				s.rely("pape", -2.0)
		await _s("moi", "Je suis {nom}, le neveu d'Ibou. On m'a dit qu'il t'avait confié les clés de son taxi.")
		await _s("pape", "Il m'a dit : « Tu les donnes à quelqu'un de confiance. » Toi, je ne t'ai jamais vu. Prouve-le.")
		s.flags["pape_vu"] = true
	else:
		await _s("pape", "Encore toi ! Alors, tu as trouvé comment me convaincre ?")
	while true:
		var opt := [["C'est le Vieux Sarr qui m'envoie.", "forum"], ["Pose-moi une question sur ta ligne. Si j'ai bon, tu me les donnes.", "directions_bus"], ["Je t'offre le petit déjeuner. (%s)" % Ui.francs(500), "payments", s.money >= 500], ["Je reviens plus tard.", "logout"]]
		match await _q(opt):
			0:
				if float(s.trust.sarr) >= 7.0:
					await _s("pape", "Le Vieux Sarr ? Il m'a fait un signe tout à l'heure, de là-bas. Ça voulait dire « donne-lui ». Avec lui, on ne discute pas.")
					s.rely("pape", 5.0)
					break
				await _s("pape", "Le Vieux Sarr ? Il m'a dit que tu lui avais parlé sans finir ton bonjour. Trouve autre chose, grand.")
			1:
				if await _quiz():
					s.rely("pape", 8.0)
					s.train("tchatche", 12.0)
					break
			2:
				s.pay(500)
				await _s("pape", "Pain, omelette et café ! Tu sais parler, toi. … Mais je l'aurais fait pour le Vieux Sarr sans payer, je te le dis.")
				s.rely("pape", 1.0)
				break
			_:
				await _s("pape", "C'est ça, réfléchis. Deux places ! Deux places !")
				return
	s.give("cles")
	g.sound.play("clef", -5.0)
	await _s("pape", "Voilà les clés. Le taxi est rue Ismaïla Guèye, collé au trottoir. Doucement avec lui, il est plus vieux que moi.")
	await _s("pape", "Et une étudiante le cherche aussi, ton oncle. Sokhna. Elle est juste en face, de l'autre côté de l'allée, avec un appareil photo. Elle dit qu'elle a une photo de lui.")
	_taxi()
	step("cles", 1)


## Pape récite des arrêts réels du quartier ; il faut retenir l'ordre.
func _quiz() -> bool:
	var L := ["la Gare", "l'Hôtel de Ville", "la Place de l'Indépendance", "Sandaga", "la Cathédrale", "Kermel"]
	L.shuffle()
	var a := L.slice(0, 4)
	await _s("pape", "Écoute bien, je le dis une fois : %s, %s, %s, %s ! Respire." % [a[0], a[1], a[2], a[3]])
	var k := 1 + randi() % 2
	await _s("pape", "Alors ? Quel est le %s arrêt ?" % ["premier", "deuxième", "troisième", "dernier"][k])
	var o := [a[k], a[(k + 1) % 4], a[(k + 2) % 4]]
	o.shuffle()
	quiz_answer = o.find(a[k])
	var i := await _q([[_cap(o[0]), "location_on"], [_cap(o[1]), "location_on"], [_cap(o[2]), "location_on"]])
	if o[i] == a[k]:
		await _s("pape", "Hé ! Tu veux ma place, ou quoi ? D'accord, d'accord.")
		return true
	await _s("pape", "Raté ! Tu viens de déposer une grand-mère au mauvais endroit. On recommence quand tu veux.")
	return false


var quiz_answer := 0


func _cap(t: String) -> String:
	return t.substr(0, 1).to_upper() + t.substr(1)


# ---------- Sokhna ----------
func _sokhna() -> void:
	var s := g.state
	if q("cles") == 1:
		await _s("sokhna", "Tu es le neveu du taximan ? Pape m'a prévenue. Ramène le taxi ici, et on parle en roulant.")
		return
	if q("cles") == 2:
		await _s("sokhna", "Tu es venu à pied ? J'ai un trépied, deux objectifs et des chaussures neuves. Va chercher le taxi, je t'attends.")
		return
	if q("photos") < 0:
		s.quests["photos"] = 0
	await _s("sokhna", ["La lumière tourne, {nom}. Dans dix minutes, cette façade sera plate.", "Regarde ce balcon. Personne ne le regarde jamais.", "Tu tombes bien, j'allais changer d'objectif."][randi() % 3])
	while true:
		var n := s.photos.size()
		match await _q([["Où en sont les photos ? (%d/8)" % n, "photo_camera"], ["Un conseil pour bien photographier ?", "chat"], ["Montre-moi encore la photo d'Ibou.", "forum"], ["Je file, Sokhna", "logout"]]):
			0:
				if n >= 8:
					await _s("sokhna", "Cinquante, pile. Je les expose en novembre. Ton nom est au dos de huit d'entre elles.")
				else:
					await _s("sokhna", "Il en manque %d. Approche-toi d'un des lieux marqués, sors l'appareil, et prends ton temps. Je paie à la qualité." % (8 - n))
					s.tracked = "photos"
			1: await _s("sokhna", ["Le bâtiment entier dans le cadre, mais pas perdu au milieu du ciel. Ni trop loin, ni trop près.", "Le matin et la fin d'après-midi : la lumière rase dessine les façades. À midi, tout est plat.", "Fais un pas de côté. Il y a toujours un poteau. Toujours."][randi() % 3])
			2:
				g.menus.picture("photo_ibou", "Marché Kermel, samedi, 12 h 41")
				await _s("sokhna", "La dame au mètre de couturière. On voit bien qu'il lui donne une feuille, pas de l'argent.")
				g.menus.close_picture()
			_: return


func _board_sokhna() -> void:
	var r := g.ride
	g.mode = Game.TALK
	r.controls = null
	g.controls.clear()
	g.talk.open()
	await _s("sokhna", "Ce taxi, je le connais. Mais toi, tu n'es pas Ibou.")
	match await _q([["Bonjour ! Je suis {nom}, son neveu.".replace("{nom}", g.state.name), "waving_hand"], ["Monte, on n'a pas toute la journée.", "local_taxi"]]):
		0:
			g.state.rely("sokhna", 6.0)
			await _s("sokhna", "Bonjour, neveu d'Ibou. Moi, c'est Sokhna. Je photographie les bâtiments que tout le monde a cessé de regarder.")
		1:
			g.state.rely("sokhna", -2.0)
			await _s("sokhna", "Charmant. Ton oncle, lui, me tenait la portière.")
	await _s("sokhna", "Emmène-moi à la Cathédrale. Je te raconte en route. Mais doucement : mon objectif coûte plus cher que ce taxi.")
	var c := g.cast
	if c.has("sokhna") and not g.bot:
		var n: Cast.Npc = c.people["sokhna"]
		n.body.collision_layer = 0
		g.talk.root.visible = false
		var door := r.global_transform * Vector3(-r.width * 0.5 - 0.45, 0, -0.7)
		var pts: Array[Vector3] = [door]
		c.walk("sokhna", pts, 1.7)
		var t := 0.0
		while not n.path.is_empty() and t < 5.0:
			t += get_process_delta_time()
			await get_tree().process_frame
	c.drop("sokhna")
	g.sound.play("portiere", -6.0)
	_seat_sokhna(r)
	g.talk.shut()
	r.controls = g.controls
	g.mode = Game.PLAY
	g.comfort = 1.0
	_lines = 0
	_bark = 2.0
	step("cles", 3)


func _seat_sokhna(r: Ride) -> void:
	rider = Person.make("sokhna", Wardrobe.CAST.sokhna, 0)
	r.seat(rider, Vector3(-r.eye.x, r.eye.y, r.eye.z - 0.86), "sit")


func _ride_talk(dt: float) -> void:
	_bark -= dt
	var all := g.at().distance_to(_kerb(CATH))
	var far := _kerb(SOKHNA).distance_to(_kerb(CATH))
	var k := 1.0 - clampf(all / far, 0.0, 1.0)
	var L := [[0.0, "La Cathédrale, sur l'avenue de la République. Tu connais ?"], [0.10, "J'ai quarante-deux bâtiments. J'en veux cinquante avant la fin de l'année."], [0.26, "Certains, on les restaure. D'autres, un matin, il n'y a plus que la barrière."], [0.42, "Samedi, j'étais au marché Kermel, pour la halle. C'est là que j'ai vu ton oncle."], [0.58, "Il donnait une feuille à une dame. Pliée en quatre."], [0.72, "Elle avait un mètre autour du cou. Un mètre de couturière."], [0.86, "On arrive. Regarde les tours, avec cette lumière…"]]
	if _bark <= 0.0 and _lines < L.size() and k >= L[_lines][0]:
		_say_rider(L[_lines][1], 5.0)
		_lines += 1
		_bark = 6.5


func _say_rider(text: String, time := 4.0) -> void:
	var r := g.ride
	if r == null:
		return
	g.bubbles.clear()
	g.bubbles.append([func() -> Vector3: return r.global_position + Vector3(0, r.height + 0.35, 0) if is_instance_valid(r) else Vector3.ZERO, text, time])
	g.sound.voice("Sokhna")


## Secousse ressentie par la passagère.
func shaken() -> void:
	if q("cles") == 3 and rider and _bark < 5.0:
		_say_rider(["Aïe ! Doucement, mon objectif !", "Tu as eu ton permis ce matin ?", "Le taxi est vieux, moi je suis fragile !", "Je voulais des photos, pas des bosses !"][randi() % 4], 3.0)
		_bark = 6.0


func _arrive_sokhna() -> void:
	var r := g.ride
	var s := g.state
	g.mode = Game.TALK
	r.controls = null
	g.controls.clear()
	r.unseat(rider)
	rider.queue_free()
	rider = null
	g.sound.play("portiere", -6.0)
	s.quests["cles"] = DONE
	g.cast.put("sokhna", _floor(CATH), 3.3, "phone")
	g.talk.open()
	g.rig.talk(r.global_position + (CATH - r.global_position).normalized() * 1.0, _floor(CATH), 1.0)
	var c := g.comfort
	if c > 0.75:
		await _s("sokhna", "Pas une secousse. Tu conduis mieux que ton oncle, mais ne lui dis pas.")
		s.rely("sokhna", 12.0)
	elif c > 0.4:
		await _s("sokhna", "On est entiers, moi et l'objectif. C'est l'essentiel.")
		s.rely("sokhna", 6.0)
	else:
		await _s("sokhna", "Je crois que mon trépied a une nouvelle articulation. … Mais on est arrivés.")
	var pay := int(round((1500.0 + 1500.0 * c) / 100.0)) * 100
	s.earn(pay)
	s.stats.courses = int(s.stats.courses) + 1
	g.menus.picture("photo_ibou", "Marché Kermel, samedi, 12 h 41")
	await _s("sokhna", "Regarde. Samedi, midi quarante et une, au marché Kermel. Lui, c'est ton oncle. Et elle…")
	await _s("moi", "Une couturière. Il lui donne une feuille. Pas de l'argent : une feuille.")
	await _s("sokhna", "Quelqu'un à Kermel la connaît forcément. Interroge les vendeurs. Et bonjour d'abord, hein.")
	g.menus.close_picture()
	await _s("sokhna", "Dis, tu as l'œil ? Il me manque huit bâtiments. Si tu les photographies pour moi, je te paie. Garde ce petit appareil.")
	s.quests["page"] = 0
	s.quests["photos"] = 0
	s.take("cles")
	g.talk.shut()
	r.controls = g.controls
	g.mode = Game.PLAY
	g.rig.follow(Rig.CAR)
	step("cles", DONE)
	s.tracked = "page"
	g.save(true)
	g.hud.tip("Nouveau : au volant du taxi, tu peux prendre des clients. Et près des grands bâtiments, tu peux sortir l'appareil photo.", "local_taxi", 11.0)


# ---------- enquête à Kermel ----------
## Une étape de l'enquête est possible avec ce vendeur ?
func inquiry(v: Crowd.Place) -> bool:
	return q("page") == 0 and v != null and v.pos.distance_to(KERMEL) < 85.0


func inquire(v: Crowd.Place) -> void:
	if g.mode != Game.PLAY or v.people.is_empty():
		return
	var d := v.people[0]
	var s := g.state
	var who := {Crowd.FRUIT: "Vendeuse de fruits", Crowd.CLOTH: "Marchand de tissus", Crowd.MAT: "Vendeur sur natte", Crowd.CAFE: "Vendeur de café", Crowd.KIOSK: "Gérant du kiosque", Crowd.SHACK: "Cantine du marché"}[v.kind] as String
	_open(d.pos, 1.0, 1.0 if d.rest.begins_with("sit") else 1.42)
	d.face = g.hero.global_position
	d.timer = 999.0
	g.hero.person.hold("talk")
	g.talk.speaker = null
	if asked.has(v.id):
		await g.talk.say(who, ["Je t'ai dit tout ce que je savais, grand. Demande aux autres.", "Encore toi ! La couturière, toujours la couturière…"][randi() % 2])
	else:
		await g.talk.say(who, ["Oui ? Qu'est-ce qu'il te faut ?", "Approche, approche.", "Tu cherches quelque chose ?"][randi() % 3])
		var i := await _q([["Bonjour ! La journée se passe bien ?", "waving_hand"], ["Vous connaissez une couturière ? C'est pressé.", "chat"]])
		if i == 1:
			await g.talk.say(who, ["On dit bonjour, d'abord. Regarde comme je suis occupé.", "Les gens pressés, je ne les vois pas."][randi() % 2])
			s.renown(-0.5)
		else:
			g.hero.person.gesture("greet")
			await g.talk.say(who, "La paix seulement. Et toi, la famille ?")
			await g.talk.say(s.name, "Tout le monde va bien. Je cherche une dame. Elle porte un mètre de couturière autour du cou. Elle était ici samedi.", Ui.SKY)
			asked[v.id] = true
			s.renown(0.6)
			s.train("tchatche", 6.0)
			var n := _clues()
			var L := ["Une couturière, oui. Elle vient le samedi pour les boutons et le fil. Très droite, toujours un tissu bordeaux sur la tête.", "Maïmouna ! Tout le monde connaît Maïmouna. Elle a cousu le boubou de mariage de ma sœur. Il a survécu à trois enfants.", "Son atelier est face à Sandaga, avenue Lamine Guèye. Une enseigne bordeaux. Dis-lui que je lui garde son fil doré."]
			await g.talk.say(who, L[mini(n, 2)])
			s.flags["indice%d" % n] = true
			g.sound.play("indice", -5.0)
			if n >= 2:
				step("page", 1)
	d.timer = 0.0
	_shut()


# ---------- Maïmouna ----------
func _maimouna() -> void:
	var s := g.state
	if q("page") < 1:
		await _s("maimouna", "Bienvenue à l'atelier. Regarde, touche. Les tenues prêtes sont à gauche, près du miroir.")
		return
	if q("page") == 1:
		await _maimouna_first()
		return
	if not s.debt.is_empty():
		var n := int(s.debt.montant)
		await _s("maimouna", "Le neveu d'Ibou. Tu viens pour la dette, ou pour me raconter une histoire ?" if not s.flag("retard") else "Trois jours, tu avais dit. Je compte bien, tu sais. C'est mon métier de mesurer.")
		match await _q([["Voici tes %s." % Ui.francs(n), "payments", s.money >= n], ["Pas encore. Mais je n'oublie pas.", "schedule"]]):
			0:
				s.pay(n)
				s.debt = {}
				s.rely("maimouna", 6.0 if s.flag("retard") else 18.0)
				s.quests["dette"] = DONE
				await _s("maimouna", "Compte juste. Dans ce métier, c'est rare." if not s.flag("retard") else "En retard, mais complet. On va dire que ta parole marche lentement.")
				step("dette", DONE)
				s.tracked = "page" if q("page") < DONE else "photos"
			_: await _s("maimouna", "Le fil aussi a une fin, {nom}.")
		return
	await _s("maimouna", ["Tu te tiens mieux, depuis quelque temps. C'est la tenue ou la réputation ?", "Entre, {nom}. J'ai un bazin qui ferait taire la rue.", "Ibou m'a commandé un boubou bleu nuit. Il l'attend. Moi aussi, je l'attends."][randi() % 3])


func _maimouna_first() -> void:
	var s := g.state
	await _s("maimouna", "Oui ? Si c'est pour un ourlet, il faut revenir lundi.")
	match await _q([["Bonjour, Tata Maïmouna. Que la paix soit sur l'atelier.", "waving_hand"], ["Vous avez une feuille de mon oncle Ibou.", "receipt_long"]]):
		0:
			await _s("maimouna", "Et sur toi. … Tu as la voix d'Ibou quand il était jeune.")
			s.rely("maimouna", 6.0)
		1:
			await _s("maimouna", "J'ai beaucoup de feuilles. Des patrons, surtout. Et pas beaucoup de patience.")
			await _s("moi", "Pardon. Bonjour. Je suis {nom}, son neveu.")
			s.rely("maimouna", 1.0)
	await _s("maimouna", "Il est venu samedi à Kermel. Il m'avait commandé un grand boubou, pour un baptême. Vingt-cinq mille francs. Il ne les avait pas.")
	await _s("maimouna", "Alors il a sorti une page pliée. Il m'a dit : « Garde-la. Elle vaut plus que l'argent. Quelqu'un viendra la chercher. »")
	await _s("maimouna", "Je ne sais pas ce qu'elle raconte. Mais une dette est une dette, {nom}. Même la sienne.")
	var done := false
	while not done:
		var deal := s.level("tchatche") >= 2 or s.rank() >= 1
		var opt := [["Voici les %s." % Ui.francs(25000), "payments", s.money >= 25000], ["Donne-moi trois jours. Tu as ma parole.", "schedule"], ["Vingt mille, et je parle de ton atelier à tous mes clients." if deal else "Vingt mille ? (il faut plus de tchatche)", "handshake", deal and s.money >= 20000], ["Je reviendrai.", "logout"]]
		match await _q(opt):
			0:
				s.pay(25000)
				await _s("maimouna", "Sans discuter. Ibou a de la chance d'avoir une famille comme ça.")
				s.rely("maimouna", 16.0)
				done = true
			1:
				await _s("maimouna", "Trois jours. Je ne note rien : si tu as une parole, je m'en souviendrai. Et si tu n'en as pas, je m'en souviendrai aussi.")
				s.debt = {montant = 25000, jour = g.world.light.day + 3}
				s.quests["dette"] = 0
				s.rely("maimouna", 4.0)
				done = true
			2:
				s.pay(20000)
				await _s("maimouna", "Ha ! Tu marchandes avec une couturière de Sandaga. … Vingt mille. Mais tu en parles vraiment, hein ?")
				s.rely("maimouna", 9.0)
				s.train("tchatche", 15.0)
				done = true
			_:
				await _s("maimouna", "La porte est ouverte jusqu'au coucher du soleil.")
				return
	s.give("page1")
	if not "page1" in s.pages:
		s.pages.append("page1")
	g.sound.play("papier", -4.0)
	await _s("maimouna", "Tiens. Lis-la au calme. Et quand tu retrouveras Ibou, dis-lui que son boubou est prêt.")
	step("page", 2)
	_read.call_deferred()


func _read() -> void:
	await get_tree().create_timer(0.1 if g.bot else 0.9).timeout
	if g.playing and g.mode == Game.PLAY:
		g.menus.page("page1")


## Appelé quand la page a été lue jusqu'au bout.
func page_read(id: String) -> void:
	if id == "page1" and q("page") == 2:
		step("page", 3)
