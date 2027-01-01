class_name Jobs
extends Node3D
## Gagner sa vie : cafés à livrer, clients du taxi, photos pour Sokhna, petits événements de la rue.

## Lieux à photographier : point visé sur la façade, endroit conseillé, taille (m), rayon où un obstacle fait encore partie du sujet.
const SIGHTS := {
	gare = {name = "Gare de Dakar", at = Vector3(-155, 11, -676), from = Vector3(-137.9, 4, -636), size = 42.0, wide = 25.0},
	monument = {name = "Monument Demba et Dupont", at = Vector3(-120.5, 7.6, -613), from = Vector3(-125.1, 3.7, -628.2), size = 13.0, wide = 3.4},
	mairie = {name = "Hôtel de Ville", at = Vector3(-3.6, 18, -302.5), from = Vector3(-12.5, 11.7, -277.8), size = 30.0, wide = 18.0},
	chambre = {name = "Chambre de Commerce", at = Vector3(-88, 25, -111.6), from = Vector3(-53.7, 17.5, -113.2), size = 34.0, wide = 22.0},
	place = {name = "Place de l'Indépendance", at = Vector3(-28, 21, -14), from = Vector3(-52, 21.4, 32.7), size = 60.0, wide = 40.0},
	kermel = {name = "Marché Kermel", at = Vector3(308.6, 19, -119.8), from = Vector3(315.1, 13.4, -80.1), size = 40.0, wide = 28.0},
	sandaga = {name = "Marché Sandaga", at = Vector3(-641, 32, -70), from = Vector3(-639.4, 27.1, -26.5), size = 42.0, wide = 25.0},
	cathedrale = {name = "Cathédrale", at = Vector3(-624, 41, 410), from = Vector3(-599.9, 29.2, 386.8), size = 40.0, wide = 24.0},
}
const FARES := [
	{name = "la Gare", at = Vector3(-140, 4, -655)}, {name = "la Place de l'Indépendance", at = Vector3(-60, 18, -40)}, {name = "le marché Kermel", at = Vector3(300, 13, -90)},
	{name = "le marché Sandaga", at = Vector3(-604, 25, -90)}, {name = "la Cathédrale", at = Vector3(-616, 29, 386)}, {name = "l'Hôtel de Ville", at = Vector3(-9, 11.8, -276.6)},
	{name = "la préfecture", at = Vector3(63, 17, -112.6)}, {name = "l'Institution Sainte-Jeanne-d'Arc", at = Vector3(-558, 29, 453)}, {name = "la gare maritime", at = Vector3(110, 4, -500)}, {name = "l'Institut français", at = Vector3(-398, 27, 152)},
]
const CLIENTS := ["Une dame pressée", "Un étudiant", "Un commerçant", "Une infirmière", "Un monsieur en costume", "Une vendeuse", "Un touriste", "Un professeur"]
const SMALL := ["Tu écoutes la radio, d'habitude ?", "Tu connais un raccourci ?", "Il fait bon, ce matin.", "Mon frère aussi conduisait un taxi.", "Tu es nouveau dans le quartier ?", "Doucement, je ne suis pas si pressé.", "Le Plateau change tous les six mois.", "Ce taxi, on dirait celui d'Ibou…", "Les embouteillages ? Attends dix-huit heures !"]
var g: Game
var job := {}                        # livraison, course ou service en cours
var duty := false                    # en service au volant du taxi
var jolted := 0.0
var photo := {}                      # lieu visé
var quitting := 0.0
var item: MeshInstance3D             # portefeuille au sol
var _next_fare := 0.0
var _event_t := 150.0
var _mark: MeshInstance3D
var _ask_t := 0.0
var _bark := 0.0
var _last_v := 0.0
var _finder: Control


func _init(game: Game) -> void:
	g = game
	name = "Jobs"


func reset() -> void:
	_clear()
	duty = false
	_event_t = 150.0
	_next_fare = 0.0
	photo = {}


func _clear() -> void:
	if job.has("guest") and is_instance_valid(job.guest):
		if job.guest.get_parent():
			job.guest.get_parent().remove_child(job.guest)
		job.guest.queue_free()
	if job.has("ped"):
		g.world.crowd.release(job.ped)
	if item:
		item.queue_free()
		item = null
	for k in ["gobelets", "portefeuille", "panier"]:
		if g.state.has(k):
			g.state.take(k, int(g.state.bag[k]))
	g.world.crowd.keep = {}
	job = {}


func cancel(why: String) -> void:
	if job.is_empty():
		return
	if why != "":
		g.hud.toast(why + " : " + {"cafe": "livraison annulée", "course": "course annulée"}.get(job.kind, "service annulé"), "close", Ui.RED, 3.0)
	_clear()


func busy_tune() -> String:
	return "conduite" if g.ride and absf(g.ride.fwd_speed) > 1.0 and (job.get("kind", "") == "course" or g.story.q("cles") == 3) else ""


# ---------- chaque image ----------
func tick(dt: float) -> void:
	_bark -= dt
	quitting -= dt
	if g.mode != Game.PLAY:
		return
	_comfort(dt)
	match job.get("kind", ""):
		"cafe": _cafe(dt)
		"course": _fare(dt)
		"":
			if duty and g.ride and g.ride.model == "taxi":
				_next_fare -= dt
				if _next_fare <= 0.0:
					_new_fare()
			elif g.ride == null:
				_events(dt)
	if duty and (g.ride == null or g.ride.model != "taxi") and job.get("kind", "") != "course":
		duty = false
	if item:
		item.rotation.y += dt * 1.2


## Freinages, virages et chocs usent le confort du passager.
func _comfort(dt: float) -> void:
	if g.ride == null or not (job.get("stage", "") == "route" or g.story.q("cles") == 3):
		return
	var r := g.ride
	var h := maxf(0.0, absf(r.lat_g) - 0.42) * 0.11 + maxf(0.0, absf(r.long_g) - 0.52) * 0.10
	if h > 0.0:
		g.comfort = maxf(0.0, g.comfort - h * dt)
		jolted += h * dt
		if jolted > 0.035:
			jolted = 0.0
			g.story.shaken()
			if job.get("kind", "") == "course" and _bark <= 0.0:
				_guest_says(["Doucement, chauffeur !", "Hé, mes œufs !", "On n'est pas au rallye !", "Le frein, avant le virage !"][randi() % 4])


func jolt(k: float) -> void:
	if job.get("stage", "") == "route" or g.story.q("cles") == 3:
		g.comfort = maxf(0.0, g.comfort - k)
		g.story.shaken()
		if job.get("kind", "") == "course" and _bark < 3.0:
			_guest_says(["Attention !", "Tu as vu ce que tu fais ?", "Je descends la prochaine fois !"][randi() % 3])


func gauge() -> Dictionary:
	if g.story.q("train") == 1:
		return {label = "Chaleur du café", icon = "coffee", value = g.story.heat, color = Ui.RED.lerp(Ui.SKY, 1.0 - g.story.heat)}
	if job.get("kind", "") == "cafe":
		var v: float = job.heat * job.fill
		return {label = "Cafés : chaleur et niveau", icon = "coffee", value = v, color = Ui.RED.lerp(Ui.SKY, 1.0 - job.heat)}
	if job.get("stage", "") == "route" or g.story.q("cles") == 3:
		return {label = "Confort du passager", icon = "favorite", value = g.comfort, color = Ui.GREEN.lerp(Ui.RED, 1.0 - g.comfort)}
	return {}


func goal() -> Dictionary:
	match job.get("kind", ""):
		"cafe":
			var t: Crowd.Place = job.left[0]
			return {title = "Cafés à livrer", text = "Porte un café à %s (%d restant%s)" % [_who(t), job.left.size(), "s" if job.left.size() > 1 else ""], icon = "coffee", pos = t.people[0].pos if not t.people.is_empty() else t.pos}
		"course":
			if job.stage == "attente":
				return {title = "Taxi", text = "%s te fait signe" % job.who, icon = "hail", pos = job.stop, ring = 2.6, up = 1.2}
			return {title = "Taxi", text = "Dépose ton passager : %s" % job.to, icon = "flag", pos = job.stop, ring = 3.0, up = 1.2}
		"portefeuille":
			return {title = "Portefeuille trouvé", text = "Rends-le à son propriétaire, près de %s" % job.near, icon = "wallet", pos = job.pos}
		"panier":
			return {title = "Coup de main", text = "Dépose le panier chez la vendeuse de fruits", icon = "shopping_bag", pos = job.pos}
	return {}


func blips() -> Array:
	var o := []
	if job.get("kind", "") == "cafe":
		for t: Crowd.Place in job.left:
			o.append([t.pos, "coffee", Ui.RED])
	if item:
		o.append([item.global_position, "priority_high", Ui.YELLOW])
	if job.get("kind", "") in ["touriste", "aide"]:
		o.append([job.ped.pos, "priority_high", Ui.YELLOW])
	return o


# ---------- cafés à livrer ----------
func start_cafe() -> bool:
	var c := g.world.crowd
	var list: Array = []
	var from := g.at()
	for p in c.places:
		var d := p.pos.distance_to(from)
		if d > 35.0 and d < 330.0 and not c.reserved.has(p.id) and p.kind in [Crowd.BENCH, Crowd.KIOSK, Crowd.SHELTER, Crowd.MAT, Crowd.FRUIT, Crowd.CLOTH, Crowd.SHACK]:
			list.append(p)
	if list.size() < 3:
		return false
	list.shuffle()
	var chosen: Array = []
	for p: Crowd.Place in list:
		var ok := true
		for q: Crowd.Place in chosen:
			if q.pos.distance_to(p.pos) < 40.0:
				ok = false
		if ok and Route.length(g.route.walk(from, p.pos)) < 520.0:
			chosen.append(p)
		if chosen.size() == 3:
			break
	if chosen.size() < 3:
		return false
	chosen.sort_custom(func(a: Crowd.Place, b: Crowd.Place) -> bool: return a.pos.distance_to(from) < b.pos.distance_to(from))
	job = {kind = "cafe", left = chosen, heat = 1.0, fill = 1.0, gain = 0}
	c.keep = {}
	for p: Crowd.Place in chosen:
		c.keep[p.id] = true
	g.state.give("gobelets", 3)
	g.sound.play("objet", -6.0)
	return true


func _who(p: Crowd.Place) -> String:
	return {Crowd.BENCH: "la personne assise sur le banc", Crowd.KIOSK: "la personne du kiosque", Crowd.SHELTER: "la personne à l'arrêt de bus", Crowd.MAT: "la personne assise près de sa natte", Crowd.FRUIT: "la vendeuse de fruits", Crowd.CLOTH: "la personne qui vend des tissus", Crowd.SHACK: "la personne qui tient la cantine"}.get(p.kind, "ton client")


func _cafe(dt: float) -> void:
	job.heat = maxf(0.0, job.heat - dt / 300.0)
	var v := g.hero.speed if g.ride == null else 0.0
	if v > 5.0:
		job.fill = maxf(0.15, job.fill - dt * 0.045)
	elif v > 3.0:
		job.fill = maxf(0.15, job.fill - dt * 0.006)
	if g.hero.air > 0.2 and g.ride == null:
		job.fill = maxf(0.15, job.fill - dt * 0.10)
	if job.fill < 0.7 and not job.get("warned", false):
		job.warned = true
		g.hud.tip("Ça déborde ! Trotte au lieu de sprinter.", "coffee", 4.0)


func _hand_cafe(p: Crowd.Place) -> void:
	var q: float = job.heat * job.fill
	var d := p.people[0]
	job.left.erase(p)
	g.world.crowd.keep.erase(p.id)
	g.state.take("gobelets")
	g.hero.person.gesture("interact")
	var n := int(round((180.0 + 320.0 * q) * (1.0 + g.state.level("debrouille") * 0.03) / 50.0)) * 50
	g.world.crowd.answer(d, g.hero.global_position, "Bien chaud ! Merci, garde la monnaie." if q > 0.75 else ("Merci. Il est un peu tiède, mais ça ira." if q > 0.4 else "C'est… du café froid ? Bon. Merci quand même."), 4.0)
	g.state.earn(n)
	job.gain += n
	g.state.train("debrouille", 6.0)
	if job.left.is_empty():
		g.state.stats.livraisons = int(g.state.stats.livraisons) + 1
		g.state.rely("coumba", 2.0 if q > 0.5 else 0.5)
		g.hud.announce("Livraison terminée", "%s gagnés" % Ui.francs(job.gain), Ui.YELLOW, 3.2)
		g.sound.play("reussite", -6.0)
		_clear()
		g.save(true)


# ---------- taxi ----------
func drive_actions(p: Vector3) -> Array:
	var out: Array = []
	if g.ride == null or g.ride.model != "taxi" or g.story.q("cles") != Story.DONE:
		return out
	var slow := absf(g.ride.fwd_speed) < 0.9
	if job.get("kind", "") == "course" and slow and p.distance_to(job.stop) < 7.0:
		if job.stage == "attente":
			out.append({label = "Prendre le client", icon = "hail", d = 0.0, fn = _meet_fare})
		else:
			out.append({label = "Déposer", icon = "flag", d = 0.0, fn = _drop_fare})
	elif job.is_empty():
		out.append({label = "Finir le service" if duty else "Prendre des clients", icon = "hail", d = 1.0, fn = _toggle_duty})
	return out


func _toggle_duty() -> void:
	duty = not duty
	_next_fare = 1.5
	g.hud.toast("En service : un client va te faire signe" if duty else "Service terminé", "local_taxi", Ui.YELLOW, 3.0)


## Un client attend au bord d'une rue proche, là où l'on peut s'arrêter.
func _new_fare() -> void:
	var r := g.world.roads
	var from := g.at()
	var f := g.ride.global_basis.z
	for i in 60:
		var a := randf() * TAU
		var p := from + Vector3(cos(a), 0, sin(a)) * randf_range(70.0, 190.0)
		if p.x < Limits.X0 + 30 or p.x > Limits.X1 - 30 or p.z < Limits.Z0 + 30 or p.z > Limits.Z1 - 30:
			continue
		var n := r.nearest_link(p, 30.0, 0)
		if n[0] < 0 or r.ped_len[n[0]] < 9.0:
			continue
		var stand := r.ped_at(n[0], n[1])
		var l := r.nearest_lane(stand, 12.0, true)
		if l[0] < 0 or l[2] > 7.5 or l[1] < 5.0 or l[1] > r.lane_len[l[0]] - 5.0 or r.open[l[0]] == 0:
			continue
		var at := r.at(l[0], l[1])
		var path := g.route.drive(from, at, f)
		var len := Route.length(path)
		if path.size() < 2 or len > 520.0:
			continue
		var dest := _destination(at)
		if dest.is_empty():
			continue
		var side := stand - at
		side.y = 0.0
		var face := at - stand
		job = {kind = "course", stage = "attente", who = CLIENTS[randi() % CLIENTS.size()], stop = at + side.normalized() * 0.55, stand = stand, to = dest.name, goal = dest.stop, long = dest.len, yaw = atan2(face.x, face.z), t = 0.0}
		job.ped = g.world.crowd.stand(stand, job.yaw, "greet")
		g.sound.play("indice", -8.0)
		return
	_next_fare = 2.0


func _destination(at: Vector3) -> Dictionary:
	var L := FARES.duplicate()
	L.shuffle()
	for d: Dictionary in L:
		if d.at.distance_to(at) < 220.0:
			continue
		var stop := g.story._kerb(d.at)
		var len := Route.length(g.route.drive(at, stop))
		if len > 260.0 and len < 2200.0:
			return {name = d.name, stop = stop, len = len}
	return {}


func _fare(dt: float) -> void:
	job.t += dt
	if g.ride == null:
		return
	if job.stage == "attente":
		if job.t > 150.0:
			g.hud.toast("Le client a pris un autre taxi", "close", Ui.MUTED, 3.0)
			_clear()
			_next_fare = 4.0
	elif _bark <= 0.0 and job.t > 6.0:
		_bark = randf_range(16.0, 26.0)
		_guest_says(SMALL[randi() % SMALL.size()], false)


func _guest_says(text: String, hard := true) -> void:
	var r := g.ride
	if r == null:
		return
	if hard:
		_bark = 6.0
	g.bubbles.clear()
	g.bubbles.append([func() -> Vector3: return r.global_position + Vector3(0, r.height + 0.35, 0) if is_instance_valid(r) else Vector3.ZERO, text, 3.6])
	g.sound.voice(job.get("who", "client"))


## Au Plateau, le prix se discute avant de monter.
func _meet_fare() -> void:
	if job.get("stage", "") != "attente":
		return
	var s := g.state
	var who: String = job.who
	g.mode = Game.TALK
	g.ride.controls = null
	g.controls.clear()
	g.talk.speaker = null
	g.talk.open()
	var fair := int(round((500.0 + job.long * 2.2) / 100.0)) * 100
	await g.talk.say(who, ["Bonjour, chauffeur. Pour %s, c'est combien ?", "Bonjour ! %s, tu connais ? Tu me fais combien ?"][randi() % 2] % job.to, Ui.YELLOW)
	var p := [int(round(fair * 0.8 / 100.0)) * 100, fair, int(round(fair * 1.5 / 100.0)) * 100]
	var i: int = await g.talk.ask([["Bonjour ! %s, prix d'ami." % Ui.francs(p[0]), "handshake"], ["Bonjour ! %s, c'est le prix." % Ui.francs(p[1]), "payments"], ["%s. Il y a du monde sur la route." % Ui.francs(p[2]), "trending_up"]])
	var ok := i == 0 or (i == 1 and randf() < 0.80 + s.flair()) or (i == 2 and randf() < 0.22 + s.flair() * 1.4)
	s.train("tchatche", 5.0)
	var price: int = p[i]
	if not ok:
		var last: int = p[0] if i == 1 else p[1]
		await g.talk.say(who, "C'est trop cher, chauffeur. %s, et je monte tout de suite." % Ui.francs(last))
		if await g.talk.ask([["D'accord, monte.", "handshake"], ["Non, désolé.", "close"]]) == 0:
			ok = true
			price = last
		else:
			await g.talk.say(who, "Tant pis. Bonne journée quand même.")
	elif i != 2:
		await g.talk.say(who, ["Voilà quelqu'un de raisonnable. Allons-y.", "Ça marche. Doucement, hein ?"][randi() % 2])
	else:
		await g.talk.say(who, "Tu es dur en affaires. Allez, je suis en retard.")
	g.talk.shut()
	g.ride.controls = g.controls
	g.mode = Game.PLAY
	g._scan_t = 0.3
	if not ok:
		_clear()
		_next_fare = 6.0
		return
	g.world.crowd.vanish(job.ped)
	job.erase("ped")
	g.sound.play("portiere", -6.0)
	var id: String = ["pape", "sokhna", "maimouna", "sarr"][randi() % 4]
	var look: Dictionary = Wardrobe.CAST[id].duplicate()
	look.top1 = Color.from_hsv(randf(), 0.55, 0.6)
	look.top2 = Color.from_hsv(randf(), 0.4, 0.8)
	look.head1 = look.top1
	var q := Person.make(id, look, 0)
	g.ride.seat(q, Vector3(-g.ride.eye.x, g.ride.eye.y, g.ride.eye.z - 0.86), "sit")
	job.guest = q
	job.stage = "route"
	job.price = price
	job.stop = job.goal
	job.t = 0.0
	g.comfort = 1.0
	_bark = 8.0


func _drop_fare() -> void:
	if job.get("stage", "") != "route":
		return
	var s := g.state
	var slow: float = job.t / maxf(job.long / 7.0, 20.0)
	var tip := 0
	if g.comfort > 0.75:
		tip = int(round(job.price * (0.10 + s.level("volant") * 0.02) * g.comfort / 50.0)) * 50
	s.earn(int(job.price) + tip)
	s.stats.courses = int(s.stats.courses) + 1
	s.train("volant", 14.0 * g.comfort)
	s.renown(1.2 if g.comfort > 0.6 else (0.3 if g.comfort > 0.3 else -1.0))
	g.sound.play("portiere", -6.0)
	var say := "Merci, chauffeur. Tiens, pour toi." if tip > 0 else ("Merci. Bonne route." if g.comfort > 0.4 else "On est arrivés, c'est déjà ça.")
	if slow > 2.6:
		say = "J'aurais pu y aller à pied, mais bon. Merci."
	g.hud.toast("« %s »" % say, "hail", Ui.YELLOW, 4.0)
	g.ride.unseat(job.guest)
	_clear()
	_next_fare = randf_range(4.0, 9.0)
	g.save(true)


## Descendre avec un passager à bord : il faut le confirmer.
func may_leave() -> bool:
	var on: bool = job.get("stage", "") == "route" and g.ride.model == "taxi"
	if not on:
		return true
	if quitting > 0.0:
		g.state.renown(-2.5)
		cancel("Le client est descendu, fâché")
		return true
	quitting = 3.0
	g.hud.toast("Ton client est encore à bord. Appuie encore pour abandonner la course.", "priority_high", Ui.RED, 3.0)
	return false


# ---------- photos ----------
func next_photo() -> String:
	var best := ""
	var bd := 1e9
	for k: String in SIGHTS:
		if not g.state.photos.has(k):
			var d: float = SIGHTS[k].from.distance_to(g.at())
			if d < bd:
				bd = d
				best = k
	return best


## Lieu visé : celui qui est le plus au centre du regard, à une distance où il tient dans le cadre.
func _sight(p: Vector3, now := "") -> String:
	var best := ""
	var bd := 1e9
	var f := Vector2(-sin(g.rig.yaw), -cos(g.rig.yaw))
	var wanted := next_photo()
	for k: String in SIGHTS:
		var v := Vector2(SIGHTS[k].at.x - p.x, SIGHTS[k].at.z - p.z)
		var d := v.length()
		if d > float(SIGHTS[k].size) * 1.5 + 22.0:
			continue
		var c := absf(f.angle_to(v)) + 0.12 * d / float(SIGHTS[k].size) - (0.35 if k == wanted else 0.0) - (0.12 if k == now else 0.0)
		if c < bd:
			bd = c
			best = k
	return best


func start_photo(k: String) -> void:
	if g.mode != Game.PLAY:
		return
	photo = {id = k}
	g.mode = Game.PHOTO
	g.hero.creep = true
	g.rig.zoom = false
	g.rig.mode = Rig.EYE
	g.rig.cut()
	_finder = Finder.new(g)
	g.menus.add_child(_finder)
	g.controls.clear()
	g.sound.play("appareil", -8.0)


## Note de cadrage : [note 0 à 1, conseil].
func judge() -> Array:
	var q: Dictionary = SIGHTS[photo.id]
	var cam := g.rig.cam
	var at: Vector3 = q.at
	if cam.is_position_behind(at):
		return [0.0, "Tourne-toi vers le bâtiment"]
	var vp := get_viewport().get_visible_rect().size
	var c := (cam.unproject_position(at) - vp * 0.5) / vp.y
	var off := c.length()
	var d := cam.global_position.distance_to(at)
	var fill := float(q.size) / (2.0 * d * tan(deg_to_rad(cam.fov * 0.5)))
	var sp := g.world.get_world_3d().direct_space_state
	var seen := 0
	for o: Vector3 in [Vector3.ZERO, Vector3(0, 0.8, 0), Vector3(1, 0.2, 0), Vector3(-1, 0.2, 0), Vector3(0, 0.2, 1), Vector3(0, 0.2, -1)]:
		var to := at + o * minf(5.0, float(q.size) * 0.16)
		var h := sp.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, to, 1))
		if h.is_empty() or Vector2(h.position.x - at.x, h.position.z - at.z).length() < float(q.wide):
			seen += 1
	var note := 1.0
	var tip := "Beau cadre !"
	var a := clampf(1.0 - (off - 0.10) / 0.42, 0.0, 1.0)
	var b := clampf(1.0 - absf(log(fill / 0.92)) / 1.25, 0.0, 1.0)
	var e := seen / 6.0
	var sun := Daylight.sun_at(g.world.light.hour)
	var l := 1.0 if sun.y > 0.05 and sun.y < 0.62 else (0.82 if sun.y >= 0.62 else 0.5)
	l *= 1.0 - g.world.light.rain * 0.3
	note = a * (0.35 + 0.65 * b) * (0.25 + 0.75 * e) * l
	if a < 0.55:
		tip = "Recentre le bâtiment"
	elif e < 0.6:
		tip = "Quelque chose cache le bâtiment : fais un pas de côté"
	elif b < 0.6:
		tip = "Trop près : recule un peu" if fill > 0.92 else "Trop loin : approche-toi"
	elif l < 0.6:
		tip = "Il fait trop sombre"
	elif l < 0.9:
		tip = "Lumière dure en milieu de journée : le matin ou le soir, ce sera plus beau"
	return [note, tip]


func shoot() -> void:
	var j := judge()
	var note: float = j[0]
	var stars := 3 if note > 0.72 else (2 if note > 0.48 else (1 if note > 0.25 else 0))
	g.sound.play("declic", -4.0)
	_finder.visible = false
	g.hud.root.visible = false
	g.touch.root.visible = false
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		if im and stars > 0:
			im.resize(480, int(480.0 * im.get_height() / im.get_width()), Image.INTERPOLATE_LANCZOS)
			DirAccess.make_dir_recursive_absolute(State.home + "photos")
			im.save_jpg(State.home + "photos/%s.jpg" % photo.id, 0.86)
	if _finder:
		_finder.visible = true
		_finder.flash = 1.0
	var k: String = photo.id
	var old := int(g.state.photos.get(k, 0))
	if stars == 0:
		g.hud.toast("Photo ratée. " + j[1], "photo_camera", Ui.RED, 3.0)
		return
	if stars > old:
		g.state.photos[k] = stars
		g.state.earn((stars - old) * 700)
		g.state.rely("sokhna", 1.5 * (stars - old))
		g.state.train("debrouille", 6.0)
	g.hud.toast("%s : %d étoile%s sur 3" % [SIGHTS[k].name, stars, "s" if stars > 1 else ""], "photo_camera", Ui.YELLOW, 4.0)
	if g.state.photos.size() >= 8 and g.story.q("photos") == 0:
		stop_photo()
		g.state.earn(5000)
		g.state.renown(6.0)
		g.story.step("photos", Story.DONE)
		g.state.tracked = "page" if g.story.q("page") < Story.DONE else ("dette" if g.story.q("dette") == 0 else "")
	else:
		g.save(true)


func stop_photo() -> void:
	if g.mode != Game.PHOTO:
		return
	g.mode = Game.PLAY
	g.hero.creep = false
	g.rig.mode = Rig.FOOT
	photo = {}
	if _finder:
		_finder.queue_free()
		_finder = null
	g.rig.cut()
	g.controls.clear()


## Viseur : cadre, conseil et note en direct.
class Finder extends Control:
	var g: Game
	var flash := 0.0
	var note := [0.0, ""]
	var _t := 0.0

	func _init(game: Game) -> void:
		g = game
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(dt: float) -> void:
		flash = maxf(0.0, flash - dt * 3.0)
		_t -= dt
		if _t <= 0.0 and g.jobs.photo.has("id"):
			_t = 0.15
			var k: String = g.jobs._sight(g.hero.global_position, g.jobs.photo.id)
			if k != "":
				g.jobs.photo.id = k
			note = g.jobs.judge()
		queue_redraw()

	func _draw() -> void:
		var v := size
		var m := v.y * 0.11
		var r := Rect2(v.x * 0.5 - v.y * 0.58, m, v.y * 1.16, v.y - m * 2.0)
		var veil := Color(0, 0, 0, 0.55)
		draw_rect(Rect2(0, 0, v.x, r.position.y), veil)
		draw_rect(Rect2(0, r.end.y, v.x, v.y - r.end.y), veil)
		draw_rect(Rect2(0, r.position.y, r.position.x, r.size.y), veil)
		draw_rect(Rect2(r.end.x, r.position.y, v.x - r.end.x, r.size.y), veil)
		draw_rect(r, Ui.CREAM, false, 3.0)
		for i in [1, 2]:
			draw_line(Vector2(r.position.x + r.size.x * i / 3.0, r.position.y), Vector2(r.position.x + r.size.x * i / 3.0, r.end.y), Color(1, 1, 1, 0.22), 1.0)
			draw_line(Vector2(r.position.x, r.position.y + r.size.y * i / 3.0), Vector2(r.end.x, r.position.y + r.size.y * i / 3.0), Color(1, 1, 1, 0.22), 1.0)
		if g.jobs.photo.has("id"):
			g.hud._text(self, Vector2(v.x * 0.5, m * 0.68), Jobs.SIGHTS[g.jobs.photo.id].name, 32, Ui.YELLOW, "title", 500, HORIZONTAL_ALIGNMENT_CENTER, 0)
		var n: float = note[0]
		for i in 3:
			var on: bool = n > [0.25, 0.48, 0.72][i]
			g.hud._icon(self, Vector2(v.x * 0.5 - 62 + i * 42, v.y - m * 0.16), "star", 40, Ui.YELLOW if on else Color(1, 1, 1, 0.25), 0)
		g.hud._text(self, Vector2(v.x * 0.5, v.y - m * 1.22), note[1], 23, Ui.CREAM, "label", 600, HORIZONTAL_ALIGNMENT_CENTER, 6)
		if not g.controls.touch:
			g.hud._text(self, Vector2(r.end.x, v.y - m * 0.30), "%s : photo    %s : zoom    %s : ranger" % [g.controls.key("act"), g.controls.key("cam"), g.controls.key("ride")], 21, Ui.CREAM, "label", 600, HORIZONTAL_ALIGNMENT_RIGHT, 0)
		if flash > 0.0:
			draw_rect(Rect2(Vector2.ZERO, v), Color(1, 1, 1, flash * 0.8))


# ---------- petits événements ----------
func _events(dt: float) -> void:
	if g.room != "" or g.story.q("train") != Story.DONE or g.story.q("cles") == 3 or not job.is_empty():
		return
	if item:
		if item.global_position.distance_to(g.at()) > 130.0:
			item.queue_free()
			item = null
			_event_t = 60.0
		return
	var h := g.world.light.hour
	_event_t -= dt * (1.0 if h > 7.5 and h < 20.5 else 0.0)
	if _event_t > 0.0:
		return
	_event_t = randf_range(170.0, 300.0)
	event(["portefeuille", "touriste", "aide"][randi() % 3])


## Déclenche un événement près du joueur (aussi utilisé par les tests).
func event(kind: String) -> bool:
	var r := g.world.roads
	for i in 40:
		var a := randf() * TAU
		var p := g.at() + Vector3(cos(a), 0, sin(a)) * randf_range(16.0, 42.0)
		var n := r.nearest_link(p, 14.0, 0)
		if n[0] < 0 or r.ped_len[n[0]] < 8.0:
			continue
		var q := r.ped_at(n[0], clampf(n[1], 2.0, r.ped_len[n[0]] - 2.0))
		if q.distance_to(g.at()) < 12.0 or absf(q.y - g.at().y) > 6.0 or Route.length(g.route.walk(g.at(), q)) > 75.0:
			continue                             # « tout près » veut dire à pied, pas à vol d'oiseau
		var t := (r.ped_at(n[0], n[1] + 0.5) - r.ped_at(n[0], n[1] - 0.5)).normalized()
		q += t.cross(Vector3.UP) * 0.5
		var y := g.world.ground_y(q)
		if is_nan(y):
			continue
		q.y = y
		if kind == "portefeuille":
			item = MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = Vector3(0.13, 0.03, 0.10)
			item.mesh = b
			var m := StandardMaterial3D.new()
			m.albedo_color = Color("6b3a22")
			m.emission_enabled = true
			m.emission = Color("8a5a2a")
			m.emission_energy_multiplier = 0.5
			item.material_override = m
			item.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			add_child(item)
			item.global_position = q + Vector3(0, 0.05, 0)
		else:
			var d := g.world.crowd.stand(q, atan2(g.at().x - q.x, g.at().z - q.z), "greet" if kind == "aide" else "phone")
			job = {kind = kind, ped = d, pos = q}
			g.hud.toast("Quelqu'un a besoin d'aide, tout près" if kind == "aide" else "Quelqu'un semble perdu, tout près", "priority_high", Ui.YELLOW, 4.0)
		return true
	return false


func greeted(_d: Crowd.Ped) -> void:
	pass


func vendor(v: Crowd.Place) -> bool:
	if g.story.inquiry(v) and not g.story.asked.has(v.id):
		g.story.inquire(v)
		return true
	return false


func actions(p: Vector3, f: Vector3) -> Array:
	var out: Array = []
	if g.room != "":
		return out
	var v := g.world.crowd.vendor(p)
	if v and g.story.inquiry(v) and not g.story.asked.has(v.id):
		out.append({label = "Demander", icon = "forum", d = -0.5, fn = g.story.inquire.bind(v)})
	match job.get("kind", ""):
		"cafe":
			for t: Crowd.Place in job.left:
				if not t.people.is_empty() and Vector2(t.people[0].pos.x - p.x, t.people[0].pos.z - p.z).length() < 2.6 or t.pos.distance_to(p) < 2.0 and not t.people.is_empty():
					out.append({label = "Donner le café", icon = "coffee", d = -1.0, fn = _hand_cafe.bind(t)})
		"touriste":
			if job.ped.pos.distance_to(p) < 2.6:
				out.append({label = "Aider", icon = "forum", d = -1.0, fn = _tourist})
		"aide":
			if job.ped.pos.distance_to(p) < 2.6:
				out.append({label = "Aider", icon = "forum", d = -1.0, fn = _basket})
		"portefeuille":
			if job.has("ped") and job.ped.pos.distance_to(p) < 2.6:
				out.append({label = "Rendre le portefeuille", icon = "wallet", d = -1.0, fn = _give_back})
		"panier":
			if v and v.kind == Crowd.FRUIT and v.pos.distance_to(job.pos) < 6.0:
				out.append({label = "Déposer le panier", icon = "shopping_bag", d = -1.0, fn = _give_basket.bind(v)})
	if item and item.global_position.distance_to(p) < 1.7:
		out.append({label = "Ramasser", icon = "wallet", d = -1.0, fn = _wallet})
	if g.story.q("photos") >= 0 and job.is_empty():
		var k := _sight(p)
		if k != "":
			out.append({label = "Photographier" if not g.state.photos.has(k) else "Refaire la photo", icon = "photo_camera", d = 2.4 if not g.state.photos.has(k) else 3.0, photo = true, fn = start_photo.bind(k)})
	return out


func _open_ped(d: Crowd.Ped) -> void:
	g.story._open(d.pos, 1.0)
	d.face = g.hero.global_position
	d.timer = 999.0
	g.hero.person.hold("listen")
	g.talk.speaker = null


func _close_ped(d: Crowd.Ped) -> void:
	d.timer = 0.0
	g.story._shut()


func _wallet() -> void:
	g.hero.person.gesture("pickup")
	var at := item.global_position
	item.queue_free()
	item = null
	g.story._open(at, 1.0, 0.5)
	await g.talk.say("Portefeuille", "Un vieux portefeuille en cuir. Dedans : 3 500 F, une carte d'étudiant et une photo de famille.", Ui.CREAM)
	var near := _some_place(at)
	var i: int = await g.talk.ask([["Chercher son propriétaire", "favorite"], ["Garder l'argent (3 500 F)", "payments"]])
	g.story._shut()
	if i == 1:
		g.state.earn(3500)
		g.state.renown(-5.0)
		g.hud.toast("Personne n'a rien vu. Enfin… presque personne.", "visibility", Ui.RED, 4.0)
		return
	g.state.give("portefeuille")
	var spot: Vector3 = near[1]
	job = {kind = "portefeuille", near = near[0], pos = spot}
	job.ped = g.world.crowd.stand(spot, randf() * TAU, "phone")
	g.state.renown(0.5)


## Un endroit connu à distance de marche : [nom, point sur un trottoir].
func _some_place(from: Vector3) -> Array:
	var best := ["la Place", g.world.roads.ped_pos[0]]
	var bd := 1e9
	for l in g.landmarks():
		var d: float = l.pos.distance_to(from)
		if d < 60.0 or l.name in ["Ton taxi", "Moto", "Voiture louée"]:
			continue
		var n := g.world.roads.nearest_link(l.pos, 60.0, 0)
		if n[0] < 0:
			continue
		var p := g.world.roads.ped_at(n[0], n[1])
		var len := Route.length(g.route.walk(from, p))
		if len > 40.0 and len < bd:
			bd = len
			best = [{"Gare de Dakar": "la Gare", "Marché Kermel": "Kermel", "Marché Sandaga": "Sandaga", "Cathédrale": "la Cathédrale", "Hôtel de Ville": "l'Hôtel de Ville", "Place de l'Indépendance": "la Place de l'Indépendance"}.get(l.name, l.name), p]
	return best


func _give_back() -> void:
	var d: Crowd.Ped = job.ped
	_open_ped(d)
	await g.talk.say("Étudiant", "Mon portefeuille ! J'ai refait le chemin trois fois. Tout est là, même la photo de ma mère…")
	await g.talk.say("Étudiant", "Tiens, c'est pas grand-chose. Et merci. Il y a encore des gens bien.")
	_close_ped(d)
	g.state.earn(500)
	g.state.renown(5.0)
	g.state.train("debrouille", 14.0)
	g.state.stats.services = int(g.state.stats.services) + 1
	g.sound.play("reussite", -7.0)
	_clear()
	g.save(true)


## La bonne réponse dépend de la vraie position du joueur et du lieu demandé.
func _tourist() -> void:
	var d: Crowd.Ped = job.ped
	var L := g.landmarks().filter(func(l: Dictionary) -> bool: return not l.get("small", false) and l.pos.distance_to(g.at()) > 140.0)
	var t: Dictionary = L[randi() % L.size()]
	var to: Vector3 = t.pos - g.at()
	var a := fposmod(atan2(to.x, -to.z), TAU)
	var names := ["au nord", "au nord-est", "à l'est", "au sud-est", "au sud", "au sud-ouest", "à l'ouest", "au nord-ouest"]
	var k := int(round(a / (TAU / 8.0))) % 8
	var m := int(round(to.length() / 50.0)) * 50
	var opts := [k, (k + 3) % 8, (k + 5) % 8]
	opts.shuffle()
	answer = opts.find(k)
	_open_ped(d)
	await g.talk.say("Visiteur", "Bonjour ! Excusez-moi, mon téléphone n'a plus de batterie. %s, s'il vous plaît, c'est de quel côté ?" % t.name)
	var i: int = await g.talk.ask([["C'est %s, à %d mètres environ." % [names[opts[0]], m], "navigation"], ["C'est %s, à %d mètres environ." % [names[opts[1]], m], "navigation"], ["C'est %s, à %d mètres environ." % [names[opts[2]], m], "navigation"], ["Désolé, je ne sais pas.", "close"]])
	if i == answer:
		await g.talk.say("Visiteur", "Merci beaucoup ! Vous êtes la première personne qui me répond sans me vendre un collier.")
		g.state.renown(3.0)
		g.state.train("tchatche", 14.0)
		g.state.stats.services = int(g.state.stats.services) + 1
	elif i == 3:
		await g.talk.say("Visiteur", "Pas de souci, merci de me l'avoir dit. Je demande plus loin.")
		g.state.renown(0.5)
	else:
		await g.talk.say("Visiteur", "Ah ? J'étais sûr du contraire… Bon, je vous fais confiance.")
		g.state.renown(-1.5)
		g.hud.toast("Ce n'était pas la bonne direction", "navigation", Ui.RED, 3.0)
	_close_ped(d)
	_clear()


var answer := 0


func _basket() -> void:
	var d: Crowd.Ped = job.ped
	var best: Crowd.Place = null
	for p in g.world.crowd.places:
		if p.kind == Crowd.FRUIT and p.pos.distance_to(g.at()) > 30.0 and (best == null or p.pos.distance_to(g.at()) < best.pos.distance_to(g.at())):
			best = p
	_open_ped(d)
	await g.talk.say("Dame au panier", "Mon fils, tu as deux minutes ? Ce panier est pour ma sœur, la vendeuse de fruits. Mes genoux ne veulent plus.")
	var i: int = await g.talk.ask([["Donnez, Tata, je m'en occupe.", "shopping_bag"], ["Désolé, je suis pressé.", "close"]])
	if i == 0:
		await g.talk.say("Dame au panier", "Que Dieu te garde. Dis-lui que les oignons sont en dessous.")
	else:
		await g.talk.say("Dame au panier", "Va, va. Les pressés arrivent toujours en retard.")
		g.state.renown(-0.5)
	_close_ped(d)
	_clear()
	if i == 0 and best:
		job = {kind = "panier", pos = best.pos, place = best.id}
		g.world.crowd.keep = {best.id: true}
		g.state.give("panier")


func _give_basket(v: Crowd.Place) -> void:
	g.hero.person.gesture("interact")
	g.world.crowd.answer(v.people[0], g.hero.global_position, "De ma sœur ? Elle m'envoie toujours les plus lourds ! Tiens, prends une mangue pour la route.", 5.0)
	g.state.give("mangue")
	g.state.earn(500)
	g.state.renown(3.0)
	g.state.train("debrouille", 12.0)
	g.state.stats.services = int(g.state.stats.services) + 1
	g.sound.play("reussite", -7.0)
	_clear()
	g.save(true)
