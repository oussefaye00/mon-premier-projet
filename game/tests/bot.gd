extends SceneTree
## Joueur automatique : il lance le vrai jeu, suit l'itinéraire affiché, marche, conduit et répond aux dialogues.
## Les essais (chapitre.gd, activites.gd…) héritent de ce script.

var g: Game
var fails: Array[String] = []
var checks := 0
var plan: Array[String] = []         # réponses voulues, dans l'ordre (fragments de texte)
var clock := 0                       # images de jeu écoulées
var stuck := 0
var hurt := 0
var dives := 0                                 # chutes voulues par l'essai
var verbose := false


func _init() -> void:
	call_deferred("_go")


func _go() -> void:
	# chaque essai a son propre dossier : il part des réglages d'origine et ne touche ni à la partie ni aux réglages du joueur
	State.home = "user://essais/%d/" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(State.home)
	g = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	current_scene = g
	while g.menus == null:
		await process_frame
	g.bot = true
	g.controls.touch = false
	g.talk.auto = _choose
	verbose = "bavard" in OS.get_cmdline_user_args()
	await run()
	if g.falls != dives:
		check(false, "chute hors du sol ou dans l'eau : %d" % (g.falls - dives))
	print("%s : %d vérifications, %d échec%s, %.0f s de jeu, %d blocage%s, %d choc%s" % [get_script().resource_path.get_file(), checks, fails.size(), "s" if fails.size() > 1 else "", clock / 60.0, stuck, "s" if stuck > 1 else "", hurt, "s" if hurt > 1 else ""])
	for f in fails:
		print("  ÉCHEC : ", f)
	_sweep(State.home)
	quit(0 if fails.is_empty() else 1)


func _sweep(d: String) -> void:
	for f in DirAccess.get_files_at(d):
		DirAccess.remove_absolute(d + f)
	for f in DirAccess.get_directories_at(d):
		_sweep(d + f + "/")
	DirAccess.remove_absolute(d)


## À écrire par chaque essai.
func run() -> void:
	pass


func check(ok: bool, what: String) -> bool:
	checks += 1
	if not ok:
		fails.append(what)
		print("  ÉCHEC : ", what)
	elif verbose:
		print("  ok : ", what)
	return ok


func frames(n: int) -> void:
	for i in n:
		await physics_frame
		clock += 1


## Attend qu'une condition soit vraie, au plus « s » secondes de jeu.
func until(cond: Callable, s: float) -> bool:
	var n := int(s * 60.0)
	while n > 0 and not cond.call():
		await physics_frame
		clock += 1
		n -= 1
	return cond.call()


func _choose(options: Array) -> int:
	if not plan.is_empty():
		for i in options.size():
			var t: String = options[i] if options[i] is String else options[i][0]
			if t.contains(plan[0]):
				plan.pop_front()
				if options[i] is Array and options[i].size() > 2 and not options[i][2]:
					fails.append("choix désactivé : " + t)
				return i
	for i in options.size():
		if not (options[i] is Array and options[i].size() > 2 and not options[i][2]):
			return i
	return 0


func said(text: String) -> bool:
	for l: Array in g.talk.log:
		if (l[1] as String).contains(text):
			return true
	return false


# ---------- à pied ----------
## Suit l'itinéraire affiché par le jeu (ou un itinéraire calculé vers « to ») jusqu'à « reach » mètres du but.
func walk(to := Vector3.INF, reach := 2.2, seconds := 260.0, sprint := false, line := false) -> bool:
	var own := PackedVector3Array()
	if to != Vector3.INF:
		own = PackedVector3Array([g.at(), to]) if line else g.route.walk(g.at(), to)
	var n := int(seconds * 60.0)
	var still := 0
	var last := g.at()
	var dodge := 0
	var side := 1.0
	var life := g.state.health
	var bold := 0.0                                # après avoir attendu longtemps, il s'engage et les voitures freinent
	while n > 0:
		n -= 1
		var p := g.at()
		var goal := to if to != Vector3.INF else (g.hud.goal - Vector3(0, 2.3, 0) if g.hud.goal != Vector3.INF else Vector3.INF)
		if goal == Vector3.INF or g.mode != Game.PLAY:
			await frames(1)
			continue
		if Vector2(p.x - goal.x, p.z - goal.z).length() < reach:
			g.controls.bot = {}
			return true
		var path := own if to != Vector3.INF else g.hud.path
		var t := goal
		if path.size() > 1:
			var a := Route.along(path, p)
			var i: int = a[0] + 1
			while i < path.size() - 1 and Vector2(path[i].x - p.x, path[i].z - p.z).length() < 1.1:
				i += 1
			t = path[mini(i, path.size() - 1)]
		var d := t - p
		var aim := atan2(d.x, d.z)
		var best := INF
		var turn := 0.0
		for o: float in [0.0, 0.35, -0.35, 0.7, -0.7, 1.1, -1.1, 1.6, -1.6, 2.2, -2.2]:
			var cost := absf(o) + (0.3 if o * side < 0.0 else 0.0) + _hit(p, aim + o, bold) * 3.0
			if cost < best:
				best = cost
				turn = o
		if absf(turn) > 0.3:
			side = signf(turn)
		if dodge > 0:
			dodge -= 1
			turn = side * 1.9
		aim += turn
		g.rig.yaw = atan2(-sin(aim), -cos(aim))
		var m := Vector2(0, 1) if best < 5.0 else Vector2.ZERO          # tout est bouché : il attend
		g.controls.bot = {move = m, sprint = sprint}
		await frames(1)
		if g.state.health < life - 0.02:
			hurt += 1
			if verbose:
				print("    heurté vers ", p.snappedf(0.1))
		life = g.state.health
		still += 1
		if still >= 90:
			trace.append("(%.0f %.0f)" % [g.at().x, g.at().z])
			if g.at().distance_to(last) < 0.5:
				stuck += 1
				side = -side
				dodge = 50
				bold = minf(bold + 0.2, 0.8)
				if verbose:
					print("    bloqué vers ", p.snappedf(0.1), " but ", t.snappedf(0.1))
					_around(g.hero.global_transform.translated_local(Vector3.ZERO), 7.0)
				if stuck > 60:
					break
			else:
				bold = 0.0
			last = g.at()
			still = 0
	g.controls.bot = {}
	return false


## Ce que rencontrerait un pas dans cette direction : 0 rien, 1 obstacle à 1,3 m, 2 tout près.
func _hit(p: Vector3, a: float, bold := 0.0) -> float:
	var f := Vector3(sin(a), 0, cos(a))
	for k: float in [0.55, 1.0, 1.5]:
		var q := p + f * k
		for o in g.world.crowd.peds:
			if not o.dead and absf(o.pos.y - q.y) < 1.5 and Vector2(o.pos.x - q.x, o.pos.z - q.z).length() < 0.56:
				return 2.2 - k
		for id: String in g.cast.people:
			var w := g.cast.at(id)
			if absf(w.y - q.y) < 1.5 and Vector2(w.x - q.x, w.z - q.z).length() < 0.5:
				return 2.2 - k
		if g.room == "":
			for c in g.world.traffic.cars:
				var e: Vector3 = (c.xf as Transform3D).affine_inverse() * q
				if absf(e.x) < c.w * 0.5 + 0.35 and e.z < (c.wb + c.fo + c.ro) * 0.5 + 0.4 + c.v * 1.3 * (1.0 - bold) and e.z > -(c.wb + c.fo + c.ro) * 0.5 - 0.4 and absf(e.y) < 2.0:
					return 2.2 - k
			for id: String in g.rides:
				var w: Ride = g.rides[id]
				var e2 := w.global_transform.affine_inverse() * q
				if w != g.ride and absf(e2.x) < w.width * 0.5 + 0.3 and absf(e2.z) < w.length * 0.5 + 0.35 and absf(e2.y) < 2.0:
					return 2.2 - k
		var s := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.6, q + Vector3.UP * 0.6, 1)
		if not g.get_world_3d().direct_space_state.intersect_ray(s).is_empty():
			return 2.2 - k
	return 0.0


## Attend que l'action attendue soit proposée, puis appuie.
func press(label: String, key := "act") -> bool:
	var other := "ride" if key == "act" else "act"      # la même action peut être proposée sur l'autre bouton
	if not await until(func() -> bool: return offered(label, key) or offered(label, other), 4.0):
		check(false, "action « %s » non proposée (vu : %s / %s)" % [label, g.hud.prompt.get("label", "rien"), g.act2.get("label", "rien")])
		return false
	g.controls.hit(key if offered(label, key) else other)
	await frames(2)
	return true


func offered(label: String, key: String) -> bool:
	return ((g.hud.prompt if key == "act" else g.act2).get("label", "") as String).contains(label)


func talked(seconds := 40.0) -> bool:
	await until(func() -> bool: return g.mode == Game.TALK, 1.5)
	return await until(func() -> bool: return g.mode == Game.PLAY, seconds)


# ---------- au volant ----------
## Conduit jusqu'à « reach » mètres du but en suivant la route, sans rentrer dans les autres.
func drive(to: Vector3, reach := 5.0, seconds := 420.0, top := 10.5) -> bool:
	var r := g.ride
	if r == null:
		return false
	var still := 0
	var back := 0
	var path := g.route.drive(g.at(), to, r.global_basis.z)
	var n := int(maxf(seconds, Route.length(path) / 3.2 + 60.0) * 60.0)          # moins de 12 km/h de moyenne : il est coincé
	if verbose:
		print("    trajet en voiture : départ ", g.at().snappedf(0.1), " cap ", snappedf(rad_to_deg(atan2(r.global_basis.z.x, r.global_basis.z.z)), 1), ", but ", to.snappedf(0.1), ", ", path.size(), " points, ", snappedf(Route.length(path), 1), " m, par ", Array(path.slice(1, 5)).map(func(v: Vector3) -> Vector3: return v.snappedf(0.1)))
	var where := g.at()
	var wait := 0
	var tries := 0                                 # échecs de suite au même endroit
	var last := Vector3.INF
	var dodge := 0                                 # images restantes pendant lesquelles on contourne
	var side := 1.0
	while n > 0 and g.ride == r:
		if g._late:                                # le quartier se charge : le jeu retient la voiture, le conducteur patiente
			await frames(1)
			continue
		n -= 1
		var p := r.global_position
		var left := Vector2(p.x - to.x, p.z - to.z).length()
		var v := r.fwd_speed
		if left < reach and absf(v) < 0.6:
			g.controls.bot = {}
			return true
		var a := Route.along(path, p)
		if a[1] > 14.0:
			path = g.route.drive(p, to, r.global_basis.z)
			a = Route.along(path, p)
		var i: int = a[0]
		var ahead := 4.0 + maxf(v, 0.0) * 0.55
		var q := Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), Vector2(path[i].x, path[i].z), Vector2(path[mini(i + 1, path.size() - 1)].x, path[mini(i + 1, path.size() - 1)].z))
		var t := Vector3(q.x, p.y, q.y)
		var bend := 0.0
		var j := i + 1
		var room := ahead
		var d0 := Vector2.ZERO
		while j < path.size():                     # avance de « ahead » mètres le long du trajet
			var e := Vector2(path[j].x - t.x, path[j].z - t.z)
			if d0 == Vector2.ZERO and e.length() > 0.1:
				d0 = e.normalized()
			if e.length() >= room:
				t += Vector3(e.x, 0, e.y).normalized() * room
				break
			room -= e.length()
			t = path[j]
			j += 1
		var far := t
		if j < path.size() - 1:
			far = path[j + 1]
		var f := r.global_basis.z
		if dodge > 0 and back <= 0:                # comme un conducteur : on passe à côté de l'obstacle
			dodge -= 1
			var u := Vector3(t.x - p.x, 0, t.z - p.z).normalized()
			t += Vector3(-u.z, 0, u.x) * side * 3.0
			far = t
		var l := r.global_transform.affine_inverse() * t
		var ang := atan2(l.x, l.z)
		var l2 := r.global_transform.affine_inverse() * far
		bend = maxf(absf(ang), absf(atan2(l2.x, maxf(l2.z, 0.01))) * 0.7)
		var want := clampf(top - bend * 9.0, 2.4, top)
		want = minf(want, sqrt(maxf(0.0, 2.0 * 2.2 * (maxf(a[2], left) - 1.0))))
		if left < reach * 0.7:
			want = 0.0
		var gap := _front(r)
		want = minf(want, maxf(0.0, (gap - 3.2) * 0.9))
		var c := {steer = clampf(-ang * 2.1, -1.0, 1.0), gas = 0.0, brake = 0.0, hand = false}
		if back > 0:
			back -= 1
			c.steer = -c.steer
			c.brake = 0.7
		elif v < want - 0.3:
			c.gas = clampf((want - v) * 0.5, 0.15, 0.85)
		elif v > want + 0.4:
			c.brake = clampf((v - want) * 0.35, 0.05, 1.0)
		if want <= 0.05 and v < 0.3 and back <= 0:
			c.brake = 0.0
			c.hand = true
		g.controls.bot = c
		await frames(1)
		still += 1
		if still >= 240:
			if r.global_position.distance_to(where) < 0.8:
				if gap < 4.5 and wait < 4:         # derrière une voiture arrêtée : on patiente
					wait += 1
				else:
					stuck += 1
					tries = tries + 1 if p.distance_to(last) < 6.0 else 1
					last = p
					back = mini(90 + 70 * (tries - 1), 300)
					if tries > 1:
						dodge = 260
						side = 1.0 if tries % 2 == 0 else -1.0
					wait = 0
					if verbose:
						print("    voiture bloquée vers ", p.snappedf(0.1), " cap ", snappedf(rad_to_deg(atan2(f.x, f.z)), 1), " écart au trajet ", snappedf(a[1], 0.1), " devant ", snappedf(gap, 0.1), " visé ", t.snappedf(0.1), " vitesse voulue ", snappedf(want, 0.1), " commandes ", c, " roues au sol ", r.on_ground, " inclinaison ", snappedf(rad_to_deg(r.global_basis.y.angle_to(Vector3.UP)), 1))
						for o in r.get_colliding_bodies():
							print("       touche ", o.name, " ", o.collision_layer, " ", o.global_position.snappedf(0.1))
						_around(r.global_transform, 14.0)
						_queue(r.global_transform)
			else:
				wait = 0
			where = r.global_position
			still = 0
	g.controls.bot = {}
	return false


var trace := PackedStringArray()               # derniers endroits traversés à pied, montrés en cas de blocage


func _around(x: Transform3D, far: float) -> void:
	print("       vient de : ", " ".join(trace.slice(-12)))
	for o in g.world.crowd.peds:
		if not o.dead and o.pos.distance_to(x.origin) < 2.2:
			var u: Vector3 = x.affine_inverse() * o.pos
			print("       passant à %.1f / %.1f, mode %d, lieu %d, v %.1f, attend %.1f" % [u.x, u.z, o.mode, o.place.kind if o.place != null else -1, o.v, o.wait])
	for id: String in g.rides:
		var w: Ride = g.rides[id]
		if w.global_position.distance_to(x.origin) < far:
			print("       véhicule du joueur « %s » en %s, couche %d" % [id, w.global_position.snappedf(0.1), w.collision_layer])
	if g.ride == null:
		var sp := g.get_world_3d().direct_space_state
		for k in 8:
			var h := sp.intersect_ray(PhysicsRayQueryParameters3D.create(x.origin + Vector3.UP * 0.6, x.origin + Vector3.UP * 0.6 + Vector3(sin(k * PI / 4.0), 0, cos(k * PI / 4.0)) * 1.5, 1))
			if not h.is_empty():
				print("       obstacle fixe vers %d° : %s en %s" % [k * 45, h.collider.name, (h.position as Vector3).snappedf(0.1)])
		var hits := ""
		for k in 8:
			hits += " %.1f" % _hit(x.origin, k * PI / 4.0, 0.8)
		print("       gêne autour (S, SE, E, NE, N, NO, O, SO) :", hits, " appui ", g.controls.bot, " vitesse ", g.hero.velocity.snappedf(0.01), " tire ", g.rig.yaw)
	for o in g.world.traffic.cars:
		var u: Vector3 = x.affine_inverse() * (o.xf as Transform3D).origin
		if u.length() < far:
			print("       voiture %s à %.1f / %.1f, voie %d (%d) s %.1f / %.1f, v %.1f, attend %.1f, %s" % [Fleet.MODELS[o.model], u.x, u.z, o.lane, g.world.roads.kind[o.lane], o.s, g.world.roads.lane_len[o.lane], o.v, o.wait, o.why])


## Remonte une file d'attente jusqu'à la voiture de tête, et dit ce que chacune attend.
func _queue(x: Transform3D) -> void:
	var R := g.world.roads
	var cars := g.world.traffic.cars
	var c: Traffic.Car = null
	var near := 16.0
	for o in cars:
		var u: Vector3 = x.affine_inverse() * o.xf.origin
		if absf(u.x) < 2.2 and u.z > 0.0 and u.z < near:
			near = u.z
			c = o
	var done: Array = []
	while c and not c in done and done.size() < 14:
		done.append(c)
		print("       file : %s voie %d s %.1f/%.1f v %.1f attend %.0f, %s %d, droits %s, suite %s, en %s" % [Fleet.MODELS[c.model], c.lane, c.s, R.lane_len[c.lane], c.v, c.wait, c.why, c.by, c.grants, c.plan, c.xf.origin.snappedf(0.1)])
		var n: Traffic.Car = null
		var d := 1e9
		for o in cars:
			if o == c:
				continue
			if c.why == "file":
				var e := 1e9
				if o.lane == c.lane and o.s > c.s:
					e = o.s - c.s
				elif o.lane in c.plan:
					e = R.lane_len[c.lane] - c.s + o.s + 30.0 * c.plan.find(o.lane)
				elif o.xf.origin.distance_to(c.xf.origin) < 12.0 and (c.xf.affine_inverse() * o.xf.origin).z > 0.0:
					e = 500.0 + o.xf.origin.distance_to(c.xf.origin)
				if e < d:
					d = e
					n = o
			elif c.why == "sortie pleine" and o.lane == c.by and o.s < d:
				d = o.s
				n = o
			elif c.why == "priorite" and (o.lane == c.by or c.by in o.grants):
				n = o
		if c.why == "pieton":
			for o in g.world.crowd.peds:
				if o.on_cross >= 0 and o.pos.distance_to(c.xf.origin) < 16.0:
					print("       file : piéton passage %d s %.1f/%.1f v %.2f mode %d attend %.1f en %s" % [o.on_cross, o.s, R.ped_len[o.link], o.v, o.mode, o.wait, o.pos.snappedf(0.1)])
		c = n


## Distance libre devant le véhicule (autres voitures et passants).
func _front(r: Ride) -> float:
	var m := r.global_transform.affine_inverse()
	var best := 99.0
	for c in g.world.traffic.cars:
		var q: Vector3 = m * (c.xf as Transform3D).origin
		if q.z < -2.0 or q.z > 30.0 or absf(q.x) > 8.0 or absf(q.y) > 3.0:
			continue
		var hl: float = (c.wb + c.fo + c.ro) * 0.5
		for i in 9:                                    # contour de l'autre voiture
			for sx: float in [-0.5, 0.5]:
				var e: Vector3 = m * ((c.xf as Transform3D) * Vector3(c.w * sx, 0, hl * (i / 4.0 - 1.0)))
				if e.z > r.length * 0.5 - 0.4 and absf(e.x) < r.width * 0.5 + 0.25:
					best = minf(best, e.z - r.length * 0.5)
	for d in g.world.crowd.peds:
		var q := m * d.pos
		if q.z > 0.0 and q.z < 16.0 and absf(q.x) < 1.3 and absf(q.y) < 2.0:
			best = minf(best, q.z - r.length * 0.5 - 0.4)
	return best
