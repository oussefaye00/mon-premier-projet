class_name Traffic
extends Node3D
## Circulation : chaque véhicule suit une voie réelle, garde ses distances, respecte les feux, réserve le carrefour
## avant d'y entrer, laisse passer les piétons et s'arrête devant le joueur.

class Car:
	var model := 0
	var lane := 0
	var s := 0.0              # essieu avant, distance le long de la voie
	var v := 0.0
	var prev := -1
	var plan: Array[int] = []
	var wb := 2.6             # empattement
	var fo := 0.9             # porte-à-faux avant
	var ro := 0.9
	var w := 1.75
	var r := 0.31
	var zmid := 0.0           # milieu des essieux par rapport au centre du modèle
	var paint := Color.WHITE
	var spin := 0.0
	var steer := 0.0
	var xf := Transform3D.IDENTITY
	var wait := 0.0
	var mood := 1.0
	var grants: Array[int] = []      # mouvements de carrefour accordés, devant ou en cours
	var tail: Array = []             # [mouvement quitté, chemin fait depuis] : l'arrière du véhicule y est peut-être encore
	var into := 0                    # rond-point où l'on a le droit d'entrer
	var dwell := 0.0
	var last_stop := -1
	var bits := 0
	var horn := 0.0
	var blink := 0
	var why := ""             # raison de l'arrêt (contrôles)
	var by := -1              # mouvement ou voie en cause
	var body: AnimatableBody3D
	var shift := 0.0          # écart latéral (+ à droite) pour contourner le joueur : essieu avant, essieu arrière, visé
	var shift_b := 0.0
	var aim := 0.0
	var think := 0.0

const ACC := 1.7
const BRAKE := 2.6
const GAP := 1.9
const HEADWAY := 1.05
const CYCLE := [15.0, 3.0, 1.6]          # vert, orange, tout rouge
const SPEC := {berline = 0, compacte = 1, suv = 2, pickup = 3, taxi = 4, van = 5, minibus = 6, car_rapide = 7, bus = 8, moto_pilote = 9}
const MIX_BIG := [["berline", 22], ["compacte", 14], ["suv", 15], ["pickup", 6], ["taxi", 20], ["van", 5], ["minibus", 5], ["car_rapide", 7], ["bus", 4], ["moto_pilote", 7]]
const MIX_SMALL := [["berline", 26], ["compacte", 19], ["suv", 13], ["pickup", 6], ["taxi", 21], ["van", 5], ["moto_pilote", 10]]

signal horn(pos: Vector3, model: int)
signal bus_stopped(pos: Vector3)

var roads: Roads
var fleet: Fleet
var cars: Array[Car] = []
var target := 28
var time := 0.0
var focus := Vector3.ZERO
var eye := Transform3D.IDENTITY
var night := false
var busy := {}                     # passage piéton -> nombre de personnes engagées
var link_hits := {}                # passage piéton -> [[voie, distance], ...]
var stops_on := {}                 # voie -> [[distance, arrêt], ...]
var mine: Array = []               # mouvements de carrefour réservés au joueur
var others: Array = []             # bus du BRT proches, même forme
var _all: Array = []
var obstacles: Array = []          # [position, rayon, vitesse] : joueur à pied, véhicule du joueur
var rng := RandomNumberGenerator.new()
var paused := false
var soil := Callable()               # hauteur du terrain, hors du Plateau seulement
var fits: Callable                 # (position, direction, demi-largeur) -> la chaussée est-elle libre ?
var _sib := {}
var _occ := {}
var _large: Array[Car] = []          # minibus, cars rapides et bus
var _round := {}                    # rond-point -> véhicules qui y tournent ou vont y entrer
var _users := {}
var _req := {}
var _sig := MultiMeshInstance3D.new()
var _bodies: Array[AnimatableBody3D] = []
var _refill := 0.0
var _long := {}                    # mouvement -> dernier instant où une voiture y attendait depuis longtemps
var _whole := {}                    # mouvement demandé -> tout l'enchaînement voulu par celui qui le demande
var _cars_turn := {}               # passage piéton -> instant jusqu'auquel c'est au tour des voitures


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_learn()
	for i in 12:
		var b := AnimatableBody3D.new()
		b.sync_to_physics = false
		b.collision_layer = 4
		b.collision_mask = 0
		b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var c := CollisionShape3D.new()
		c.shape = BoxShape3D.new()
		b.add_child(c)
		b.position = Vector3(0, -500 - i * 10, 0)
		add_child(b)
		_bodies.append(b)
	_signals()


## Passages piétons et arrêts de chaque voie.
func _learn() -> void:
	link_hits.clear()
	stops_on.clear()
	for l in roads.lane_len.size():
		for i in range(roads.cross_first[l], roads.cross_first[l + 1]):
			var c := roads.cross_id[i]
			if not link_hits.has(c):
				link_hits[c] = []
			link_hits[c].append([l, roads.cross_s[i]])
	for i in roads.stop_lane.size():
		var l := roads.stop_lane[i]
		if not stops_on.has(l):
			stops_on[l] = []
		stops_on[l].append([roads.stop_s[i], i])


## Change de réseau sans faire disparaître les voitures : chacune retrouve sa voie dans le nouveau.
func rebase(r: Roads, lanes: PackedInt32Array, links: PackedInt32Array) -> void:
	var stay: Array[Car] = []
	var go := func(l: int) -> int: return lanes[l] if l >= 0 and l < lanes.size() else -1
	for c in cars:
		var l: int = go.call(c.lane)
		if l < 0:
			_remove(c)
			continue
		c.lane = l
		c.prev = go.call(c.prev)
		var plan: Array[int] = []
		for t in c.plan:
			if go.call(t) < 0:
				break
			plan.append(go.call(t))
		c.plan = plan
		var g: Array[int] = []
		for t in c.grants:
			if go.call(t) >= 0:
				g.append(go.call(t))
		c.grants = g
		c.tail = c.tail.filter(func(q: Array) -> bool: return go.call(q[0]) >= 0).map(func(q: Array) -> Array: return [go.call(q[0]), q[1]])
		c.into = 0
		c.last_stop = -1
		stay.append(c)
	cars = stay
	var b := {}
	for x: int in busy:
		if x < links.size() and links[x] >= 0:
			b[links[x]] = busy[x]
	busy = b
	mine.clear()
	for d: Dictionary in [_sib, _occ, _round, _users, _req, _long, _whole, _cars_turn]:
		d.clear()
	roads = r
	for c in cars:
		for t in c.grants:
			_users[t] = int(_users.get(t, 0)) + 1
		for q: Array in c.tail:
			_users[q[0]] = int(_users.get(q[0], 0)) + 1
	_learn()
	_sig.multimesh.instance_count = r.sig_pos.size()
	_place_signals()
	for c in cars:
		_extend(c)


# ---------- feux tricolores ----------
func signal_state(node: int, ph: int) -> int:
	var one: float = CYCLE[0] + CYCLE[1] + CYCLE[2]
	var t := fmod(time + node * 7.3, one * 2.0)
	if int(t / one) != ph:
		return 0
	t = fmod(t, one)
	return 2 if t < CYCLE[0] else (1 if t < CYCLE[0] + CYCLE[1] else 0)


func _signals() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA8_UNORM)
	var add := func(prim: PrimitiveMesh, at: Vector3, rot: Vector3, id: int) -> void:
		var a := prim.get_mesh_arrays()
		var x := Transform3D(Basis.from_euler(rot), at)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for i: int in a[Mesh.ARRAY_INDEX]:
			st.set_custom(0, Color(id / 255.0, 0, 0, 0))
			st.set_normal(x.basis * ns[i])
			st.add_vertex(x * vs[i])
	var pole := CylinderMesh.new()
	pole.top_radius = 0.055; pole.bottom_radius = 0.07; pole.height = 3.1; pole.radial_segments = 8; pole.rings = 1
	add.call(pole, Vector3(0, 1.55, 0), Vector3.ZERO, 0)
	var box := BoxMesh.new()
	box.size = Vector3(0.32, 0.98, 0.22)
	add.call(box, Vector3(0, 2.95, 0.08), Vector3.ZERO, 1)
	for i in 3:
		var lamp := CylinderMesh.new()
		lamp.top_radius = 0.105; lamp.bottom_radius = 0.105; lamp.height = 0.03; lamp.radial_segments = 14; lamp.rings = 1
		add.call(lamp, Vector3(0, 3.25 - i * 0.30, 0.205), Vector3(PI / 2, 0, 0), 2 + i)
		var hood := BoxMesh.new()
		hood.size = Vector3(0.26, 0.02, 0.17)
		add.call(hood, Vector3(0, 3.375 - i * 0.30, 0.27), Vector3.ZERO, 1)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = st.commit()
	mm.instance_count = roads.sig_pos.size()
	_sig.multimesh = mm
	_place_signals()
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/signal.gdshader")
	_sig.material_override = m
	_sig.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sig)


func _place_signals() -> void:
	for i in roads.sig_pos.size():
		var a := roads.sig_rot[i]
		_sig.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, atan2(cos(a), -sin(a))), roads.sig_pos[i]))


# ---------- naissance et disparition ----------
func _kind(rank: int) -> String:
	var mix: Array = MIX_BIG if rank >= 2 else MIX_SMALL
	var n := 0
	for m: Array in mix:
		n += m[1]
	var k := rng.randi() % n
	for m: Array in mix:
		k -= m[1]
		if k < 0:
			return m[0]
	return "berline"


func make(nm: String, lane: int, s: float) -> Car:
	var c := Car.new()
	var d: Dictionary = fleet.data.dims[nm]
	c.model = SPEC[nm]
	c.lane = lane
	c.s = s
	c.wb = d.zf - d.zr
	c.fo = d.L * 0.5 - d.zf
	c.ro = d.L * 0.5 + d.zr
	c.w = d.W
	c.r = d.R
	c.zmid = (d.zf + d.zr) * 0.5
	c.paint = Fleet.tint(c.model, rng.randi() % 9973)
	c.mood = rng.randf_range(0.82, 1.06)
	c.v = roads.speed[lane] * 0.6
	_extend(c)
	_place(c)
	return c


func _free_spot(lane: int, s: float, room: float) -> bool:
	for o: Car in _occ.get(lane, []):
		if absf(o.s - s) < room + o.wb + o.ro + 3.0:
			return false
	return true


func populate(near := 25.0, far := 210.0, out_of_sight := false) -> void:
	if roads == null:
		return
	var L := roads.lanes_near(focus, far)
	if L.is_empty():
		return
	_index()
	for tries in 40:
		if cars.size() >= target:
			return
		var l := L[rng.randi() % L.size()]
		if roads.open[l] == 0 or roads.lane_len[l] < 14.0 or rng.randf() > 0.25 + 0.25 * roads.rank[l]:
			continue
		var s := rng.randf_range(7.0, roads.lane_len[l] - 3.0)
		var p := roads.at(l, s)
		var d := p.distance_to(focus)
		if d < near or d > far:
			continue
		if out_of_sight and d < 150.0 and _seen(p):
			continue
		var nm := _kind(roads.rank[l])
		var dm: Dictionary = fleet.data.dims[nm]
		if s < dm.zf - dm.zr + 1.0 or not _free_spot(l, s, dm.L) or _on_player(p, dm.L):
			continue
		var c := make(nm, l, s)
		cars.append(c)
		if not _occ.has(l):
			_occ[l] = []
		_occ[l].append(c)


func _on_player(p: Vector3, room: float) -> bool:
	for o: Array in _all:
		if (o[0] as Vector3).distance_to(p) < room + 6.0:
			return true
	return false


func _seen(p: Vector3) -> bool:
	var q := eye.affine_inverse() * p
	return q.z < 0.0 and absf(q.x) < -q.z * 1.25 + 6.0


func _remove(c: Car) -> void:
	for t in c.grants:
		_users[t] = maxi(0, int(_users.get(t, 0)) - 1)
	c.grants.clear()
	for q: Array in c.tail:
		_users[q[0]] = maxi(0, int(_users.get(q[0], 0)) - 1)
	c.tail.clear()
	if c.body:
		c.body.position = Vector3(0, -500 - _bodies.find(c.body) * 10, 0)
		c.body = null


func clear() -> void:
	for c in cars:
		_remove(c)
	cars.clear()
	_users.clear()
	_cars_turn.clear()
	_long.clear()


# ---------- itinéraire ----------
func _extend(c: Car) -> void:
	var l := c.lane if c.plan.is_empty() else c.plan[-1]
	while c.plan.size() < 4 or c.plan.size() < 14 and _blind(c):
		var n := roads.nexts(l)
		if n.is_empty():
			return
		var pick := -1
		var tot := 0.0
		var big := c.model in [6, 7, 8]
		for t in n:                          # tout droit plus souvent ; demi-tour seulement si rien d'autre
			var w := 1.0
			if roads.kind[t] == 1:
				w = [3.0, 1.0, 1.3][roads.turn[t]]
				if roads.speed[t] < 3.2 and n.size() > 1:
					w = 0.02
				var e := roads.nexts(t)
				if big and not e.is_empty() and roads.rank[e[0]] < 2:
					w *= 0.05
				if not e.is_empty() and roads.nexts(e[0]).is_empty():      # sortie de la zone jouable
					w *= 0.3 if roads.at(e[0], 1e9).distance_to(focus) > 140.0 else 0.0005
			tot += w
			if rng.randf() * tot < w:
				pick = t
		c.plan.append(pick)
		l = pick


## Arrêté sur ces mouvements, gênerait-on celui qui demande le passage « o », sur tout son trajet à travers le carrefour ?
func _in_way(under: Array[int], o: int) -> bool:
	if under.is_empty():
		return false
	var wanted: Array = _whole.get(o, [o])
	for q in under:
		for j in range(roads.conf_first[q], roads.conf_first[q + 1]):
			if roads.conf_id[j] in wanted:
				return true
	return false


## Une voiture attend-elle depuis longtemps de croiser ce mouvement ?
func _wanted(t: int) -> bool:
	for j in range(roads.conf_first[t], roads.conf_first[t + 1]):
		if time - float(_long.get(roads.conf_id[j], -9.0)) < 0.3:
			return true
	return false


func _crossed(t: int) -> bool:
	return roads.conf_first[t + 1] > roads.conf_first[t]


## Le trajet prévu s'arrête-t-il trop tôt pour savoir si l'on pourra dégager le dernier croisement ?
func _blind(c: Car) -> bool:
	var need := c.wb + c.fo + c.ro + 2.0
	for i in range(c.plan.size() - 1, -1, -1):
		var r := roads.ring[c.plan[i]]
		if _crossed(c.plan[i]) and (r == 0 or roads.ring[c.plan[i - 1] if i > 0 else c.lane] != r):
			return true
		need -= roads.lane_len[c.plan[i]]
		if need <= 0.0:
			return false
	return false


func _index() -> void:
	_occ.clear()
	_round.clear()
	_large.clear()
	for c in cars:
		if c.model in [6, 7, 8]:
			_large.append(c)
		if not _occ.has(c.lane):
			_occ[c.lane] = []
		_occ[c.lane].append(c)
		var g := roads.ring[c.lane]
		if g > 0 or c.grants.is_empty():
			c.into = 0
		else:
			g = c.into                       # il vient d'obtenir le droit d'entrer
		if g > 0:
			_round[g] = int(_round.get(g, 0)) + (2 if c.model == 8 else 1)


# ---------- conduite ----------
func step(dt: float) -> void:
	_all = obstacles + others
	if not paused:
		dt = minf(dt, 0.08)
		time += dt
		_index()
		_refill -= dt
		if _refill <= 0.0:
			_refill = 0.35
			_recycle()
		for c in cars:
			_drive(c, dt)


## Affichage : à appeler une fois la caméra placée.
func draw() -> void:
	fleet.begin(eye)
	for c in cars:
		fleet.put(c.model, c.xf, c.paint, c.spin, c.steer, c.bits | (2 if night else 0))
	var mm := _sig.multimesh
	for i in roads.sig_pos.size():
		mm.set_instance_custom_data(i, Color(float(signal_state(roads.sig_node[i], roads.sig_phase[i])), 0, 0, 0))


func _recycle() -> void:
	for i in range(cars.size() - 1, -1, -1):
		var c := cars[i]
		var d := c.xf.origin.distance_to(focus)
		if d > 260.0 or (d > 130.0 and not _seen(c.xf.origin)) or (c.wait > 30.0 and (d > 60.0 or not _seen(c.xf.origin))) or cars.size() > target + 6 and d > 90.0 and not _seen(c.xf.origin):
			_remove(c)
			cars.remove_at(i)
	if cars.size() < target:
		populate(70.0, 230.0, true)


## Autres mouvements partant de la même voie : [mouvement, distance jusqu'à laquelle les deux tracés se touchent].
func _siblings(l: int, from: int) -> Array:
	if _sib.has(l):
		return _sib[l]
	var o: Array = []
	for m in roads.nexts(from):
		if m != l and roads.kind[m] == 1:
			var s := 0.0
			while s < minf(roads.lane_len[l], roads.lane_len[m]) and roads.at(l, s).distance_to(roads.at(m, s)) < 2.25:
				s += 0.5
			o.append([m, s])
	_sib[l] = o
	return o


func _drive(c: Car, dt: float) -> void:
	var lim := roads.speed[c.lane] * c.mood
	var front := c.s + c.fo
	var room := 1e6                       # distance libre devant le pare-chocs
	var lead := 0.0                       # vitesse de ce qui précède
	var look := c.v * c.v / (2.0 * BRAKE) + c.v * 1.4 + 9.0
	var off := 0.0
	var l := c.lane
	var from := c.s
	c.why = ""
	c.blink = 0
	for k in range(-1, c.plan.size()):
		if k >= 0:
			off += roads.lane_len[l]
			l = c.plan[k]
			from = -1e6
			if off - front > look:
				break
			var vmax := roads.speed[l] * c.mood        # ralentir avant le virage
			var need := sqrt(vmax * vmax + 2.0 * BRAKE * 0.8 * maxf(off - c.s, 0.0))
			lim = minf(lim, need)
			if roads.kind[l] == 1:
				if roads.turn[l] == 1:
					c.blink = 4
				elif roads.turn[l] == 2:
					c.blink = 8
				if not (l in c.grants):
					var stop_at := off - 0.6 - front
					if stop_at < c.v * c.v / (2.0 * BRAKE) + 5.0 + c.v * 0.4 and not _ask(c, k, off - c.s):
						if stop_at > -1.5 and stop_at < room:
							room = stop_at
							lead = 0.0
						break
		# véhicules devant, sur cette voie
		for o: Car in _occ.get(l, []):
			if o == c or o.s <= from:
				continue
			var g := off + o.s - o.wb - o.ro - front
			if g < room:
				room = g
				lead = o.v
				c.why = "file"
		# un véhicule parti de la même voie vers une autre sortie occupe encore l'espace commun
		if roads.kind[l] == 1 and (k >= 0 or c.prev >= 0):
			for q: Array in _siblings(l, c.prev if k < 0 else (c.lane if k == 0 else c.plan[k - 1])):
				for o: Car in _occ.get(q[0], []):
					if o != c and o.s - o.wb - o.ro < q[1] and (k >= 0 or o.s > c.s):
						var g := off + o.s - o.wb - o.ro - front
						if g > -o.wb and g < room:
							room = g
							lead = o.v
							c.why = "file"
				var out := roads.next_id[roads.next_first[q[0]]] if roads.next_first[q[0] + 1] > roads.next_first[q[0]] else -1
				for o: Car in _occ.get(out, []):        # déjà sur la voie de sortie, mais l'arrière dépasse encore
					var tail := roads.lane_len[q[0]] + o.s - o.wb - o.ro
					if o != c and o.prev == q[0] and tail < q[1]:
						var g := off + tail - front
						if g > -o.wb and g < room:
							room = g
							lead = o.v
							c.why = "file"
		# passages piétons occupés
		for i in range(roads.cross_first[l], roads.cross_first[l + 1]):
			var x := roads.cross_id[i]
			if busy.get(x, 0) > 0:
				var g := off + roads.cross_s[i] - 2.4 - front
				if g > -1.4 and g < room and g < look:
					room = g
					lead = 0.0
					c.why = "pieton"
					_impatient(c, x)
		# arrêts de bus
		if c.model in [6, 7, 8] and stops_on.has(l):
			for q: Array in stops_on[l]:
				var g: float = off + q[0] - front
				if q[1] != c.last_stop and g > -1.0 and g < room and g < look:
					if g < 2.6 and c.v < 0.5:
						c.dwell += dt
						if c.dwell > 6.5:
							c.last_stop = q[1]
							c.dwell = 0.0
							bus_stopped.emit(roads.stop_pos[q[1]])
							continue
					room = maxf(g, 0.05)
					lead = 0.0
					c.why = "arret"
		if room < off + roads.lane_len[l] - front:
			break
	# dans un rond-point à deux files, un bus déborde en tournant : on ne se glisse pas à côté de lui
	if roads.ring[c.lane] > 0:
		for o: Car in (cars if c.model == 8 else _large):
			if o != c and o.lane != c.lane and roads.ring[o.lane] == roads.ring[c.lane] and o.xf.origin.distance_squared_to(c.xf.origin) < 400.0:
				for q in 6:
					var g := _hits(c, o.xf * Vector3(0, 0, o.zmid + (o.wb + o.fo + o.ro) * (q / 5.0 - 0.5)), o.w * 0.5 - 0.1, look)
					if g < room:
						room = g
						lead = o.v
						c.why = "file"
	# le joueur, à pied ou au volant : contrôle le long de la trajectoire
	for o: Array in _all:
		var p: Vector3 = o[0]
		var rad: float = o[1]
		if p.distance_squared_to(c.xf.origin) < 1600.0:
			var g := _hits(c, p, rad, look)
			if g < room:
				room = g
				lead = o[2]
				c.why = "joueur"
	if c.why == "joueur" and c.v < 0.4 and c.wait > 5.0 and time > c.think and not _red(c):
		c.think = time + 0.8
		_go_round(c)
	elif c.aim != 0.0 and time > c.think and c.why != "joueur":
		c.think = time + 0.4
		if _open_way(c, 0.0):
			c.aim = 0.0
	if c.aim != 0.0 or absf(c.shift) > 0.2:
		lim = minf(lim, 3.6)
	# modèle de poursuite (IDM)
	var a := ACC * (1.0 - pow(c.v / maxf(lim, 0.1), 4.0))
	if room < 200.0:
		var want := GAP + maxf(0.0, c.v * HEADWAY + c.v * (c.v - lead) / (2.0 * sqrt(ACC * BRAKE)))
		a -= ACC * (want / maxf(room, 0.25)) * (want / maxf(room, 0.25))
	a = clampf(a, -7.5, ACC)
	c.v = maxf(0.0, c.v + a * dt)
	if room < 0.35:
		c.v = 0.0
	if c.v < 0.25:
		c.wait += dt
		c.horn -= dt
		if c.why == "joueur" and c.wait > 2.5 and c.horn <= 0.0:
			c.horn = rng.randf_range(3.5, 7.0)
			horn.emit(c.xf.origin, c.model)
	else:
		c.wait = 0.0
		c.horn = minf(c.horn, 0.5)
	c.bits = (1 if a < -0.6 or c.v < 0.2 else 0) | (c.blink if fmod(time, 0.8) < 0.42 else 0)
	var ds := c.v * dt
	c.s += ds
	c.spin = fmod(c.spin + ds / c.r, TAU)
	c.shift = move_toward(c.shift, c.aim, ds * 0.42)
	c.shift_b += (c.shift - c.shift_b) * clampf(ds / c.wb, 0.0, 1.0)
	while c.s > roads.lane_len[c.lane]:
		if c.plan.is_empty():
			c.s = roads.lane_len[c.lane]
			c.v = 0.0
			c.wait = 99.0                    # fin de la zone : sera retiré dès qu'il est hors de vue
			break
		c.s -= roads.lane_len[c.lane]
		if c.lane in c.grants:
			c.grants.erase(c.lane)
			c.tail.append([c.lane, c.s - ds])
		c.prev = c.lane
		c.lane = c.plan.pop_front()
		_extend(c)
	# rend les mouvements de carrefour une fois l'arrière sorti, ou si une voiture sans droit de passage s'est glissée devant
	var stuck := c.v < 0.25 and c.wait > 1.0 and roads.kind[c.lane] == 0 and not c.plan.is_empty() and c.plan[0] in c.grants and _behind(c, c.lane)
	if stuck:
		for t in c.grants:
			_users[t] = maxi(0, int(_users.get(t, 0)) - 1)
		c.grants.clear()
	for i in range(c.tail.size() - 1, -1, -1):
		c.tail[i][1] += ds
		if c.tail[i][1] > c.wb + c.ro:
			var t: int = c.tail[i][0]
			_users[t] = maxi(0, int(_users.get(t, 0)) - 1)
			c.tail.remove_at(i)
	_place(c)


## Quelqu'un roule-t-il devant, sur la même voie, sans avoir encore le droit de passer le carrefour ? Alors c'est à lui d'abord :
## un droit donné à une voiture coincée derrière une autre bloquerait tout le carrefour.
func _behind(c: Car, ap: int) -> bool:
	for o: Car in _occ.get(ap, []):
		if o != c and (ap != c.lane or o.s > c.s) and not o.plan.is_empty() and roads.kind[o.plan[0]] == 1 and not (o.plan[0] in o.grants):
			return true
	return false


## Demande le droit de s'engager : feu vert, mouvements concurrents libres, place à la sortie.
func _ask(c: Car, k: int, dist: float) -> bool:
	var ap := c.lane if k == 0 else c.plan[k - 1]
	if _behind(c, ap):
		c.why = "file"
		return false
	if roads.phase[ap] >= 0:
		var st := signal_state(roads.node[ap], roads.phase[ap])
		if st == 0 or (st == 1 and dist > c.v * c.v / (2.0 * 4.5)):
			c.why = "feu"
			return false
	var chain: Array[int] = []               # mouvements à franchir d'une traite : on ne s'arrête jamais en travers d'un croisement
	var last := -1
	var need := c.wb + c.fo + c.ro + 1.5
	var i := k
	var d := 0.0
	var inside := roads.ring[ap]
	if inside > 0 and roads.ring[c.plan[k]] == inside:
		chain.append(c.plan[k])              # déjà dans le rond-point : on avance derrière la voiture de devant, ceux qui entrent attendent
		i = c.plan.size()
		if _wanted(c.plan[k]):               # sauf si quelqu'un veut couper l'anneau ici : on ne s'arrête pas devant lui
			last = k
	while i < c.plan.size():
		var t := c.plan[i]
		if i > k and roads.ring[t] > 0 and roads.ring[c.plan[i - 1]] == roads.ring[t]:
			if last < 0:
				break
			d += roads.lane_len[t]           # une fois dans l'anneau, on avance de proche en proche
			if d >= need:
				break
			i += 1
			continue
		if roads.kind[t] == 1:
			chain.append(t)
		if _crossed(t):
			last = i
			d = 0.0
		elif last >= 0:
			d += roads.lane_len[t]
			if d >= need:
				break
		elif roads.kind[t] == 0:
			break                            # rien à gêner jusqu'ici : on suit simplement la voiture de devant
		i += 1
	var into := 0                            # rond-point où l'on entre
	for j in range(k, mini(last + 2, c.plan.size())):
		if roads.ring[c.plan[j]] > 0 and roads.ring[c.plan[j]] != inside:
			into = roads.ring[c.plan[j]]
			break
	if into > 0 and _round.get(into, 0) >= maxi(4, int(roads.ring_len[into] / 13.0)) - 2 + mini(4, int(c.wait / 8.0)):
		c.why = "anneau plein"               # à moitié rempli, l'anneau coule ; plein, il se bloquerait pour de bon. Celui qui attend depuis longtemps passe avant les autres
		return false
	if c.wait > (16.0 if into > 0 else 9.0) and dist < 5.0:      # patiente depuis longtemps : les autres le laissent passer
		for t in chain:
			_long[t] = time
			_whole[t] = chain
	if last >= 0:                            # y aura-t-il la place de dégager entièrement le dernier croisement ?
		for j in range(k - 1, last + 1):     # ceux qui s'y engagent déjà prendront leur part
			for o: Car in _occ.get(c.lane if j < 0 else c.plan[j], []):
				if o != c and (j >= 0 or o.s > c.s) and last + 1 < c.plan.size() and c.plan[last + 1] in o.plan:
					need += o.wb + o.fo + o.ro + 1.9
		d = 0.0
		for j in range(last + 1, c.plan.size()):
			var t := c.plan[j]
			for o: Car in _occ.get(t, []):
				if o != c and d + o.s - o.wb - o.ro + (o.v * 1.5 if roads.lane_len[t] - o.s > 12.0 or not o.plan.is_empty() and o.plan[0] in o.grants else 0.0) < need:
					c.why = "sortie pleine"
					c.by = t
					return false
			for x in range(roads.cross_first[t], roads.cross_first[t + 1]):
				if d + roads.cross_s[x] < c.wb + c.fo + c.ro + 1.0 and busy.get(roads.cross_id[x], 0) > 0:
					c.why = "pieton"
					_impatient(c, roads.cross_id[x])
					return false
			d += roads.lane_len[t]
			if d > need + 9.0:
				break
	for t in chain:                          # ne s'engage pas si un passage du carrefour est occupé : il bloquerait tout le monde
		for j in range(roads.cross_first[t], roads.cross_first[t + 1]):
			var x := roads.cross_id[j]
			if busy.get(x, 0) > 0:
				c.why = "pieton"
				_impatient(c, x)
				return false
	# arrêté ici, l'arrière resterait en travers d'un croisement : il dégage d'abord, sans politesse, sinon il bloque celui qu'il laisse passer
	var under: Array[int] = []
	var back := c.wb + c.fo + c.ro + 0.6
	for j in range(k - 1, -3, -1):
		var q := c.plan[j] if j >= 0 else (c.lane if j == -1 else c.prev)
		if q < 0 or back <= 0.0:
			break
		if _crossed(q):
			under.append(q)
		back -= roads.lane_len[q]
	for t in chain:
		if t in c.grants:
			continue
		for j in range(roads.conf_first[t], roads.conf_first[t + 1]):
			var o := roads.conf_id[j]
			if o in mine and c.wait < 14.0:
				c.why = "priorite"
				c.by = o
				return false
			if c.wait < 9.0 and time - float(_long.get(o, -9.0)) < 0.3 and not _in_way(under, o):
				c.why = "priorite"
				c.by = o
				return false
			var n: int = _users.get(o, 0)
			if o in c.grants:
				n -= 1
			for q: Array in c.tail:
				if q[0] == o:
					n -= 1
			if n > 0:
				c.why = "priorite"
				c.by = o
				return false
			if (roads.rank[o] > roads.rank[t] and c.wait < 7.0 and inside == 0 or into > 0 and roads.ring[o] == into and c.wait < 16.0) and time - float(_req.get(o, -9.0)) < 0.12 and not _in_way(under, o):
				c.why = "priorite"
				c.by = o
				return false
	if dist < 2.5 + c.v * 2.2:
		for t in chain:
			_req[t] = time
			_whole[t] = chain
	for t in chain:
		if not (t in c.grants):
			c.grants.append(t)
			_users[t] = int(_users.get(t, 0)) + 1
	if into > 0:
		c.into = into
		_round[into] = int(_round.get(into, 0)) + 1
	return true


## Distance libre avant de toucher un disque (joueur), en suivant la trajectoire prévue.
## Quelqu'un collé au flanc ou à l'arrière ne bloque pas la voiture : seul compte ce qui est devant le pare-chocs.
func _hits(c: Car, p: Vector3, rad: float, look: float) -> float:
	var q0 := c.xf.affine_inverse() * p
	if q0.z < c.wb * 0.5 + c.fo - 0.1:
		return 1e6
	var l := c.lane
	var s := c.s
	var i := 0
	var d := 0.0
	var side := c.w * 0.5 + rad + (0.25 if rad < 0.6 else 0.07)
	while d < look + c.fo:
		var q := roads.at(l, minf(s, roads.lane_len[l]))
		if c.aim != 0.0 or c.shift != 0.0:
			var t := roads.dir(l, minf(s, roads.lane_len[l]))
			q += Vector3(-t.z, 0, t.x) * move_toward(c.shift, c.aim, d * 0.42)
		if Vector2(q.x - p.x, q.z - p.z).length_squared() < side * side and absf(q.y - p.y) < 3.0:
			return maxf(d - c.fo - side * 0.6, 0.0)
		d += 1.2
		s += 1.2
		while s > roads.lane_len[l]:
			if i >= c.plan.size():
				return 1e6
			s -= roads.lane_len[l]
			l = c.plan[i]
			i += 1
	return 1e6


func _red(c: Car) -> bool:
	return roads.phase[c.lane] >= 0 and roads.lane_len[c.lane] - c.s < 35.0 and signal_state(roads.node[c.lane], roads.phase[c.lane]) != 2


## Le joueur bouche la voie depuis un moment : on le double prudemment, à droite de préférence, sinon à gauche.
func _go_round(c: Car) -> void:
	for sh: float in [0.7, 1.3, -0.8, -1.6, -2.4, -3.1]:
		if _open_way(c, sh):
			c.aim = sh
			return


## La trajectoire décalée de « sh » mètres est-elle libre sur une quinzaine de mètres ?
func _open_way(c: Car, sh: float) -> bool:
	var l := c.lane
	var s := c.s
	var i := 0
	var inv := c.xf.affine_inverse()
	if sh < -0.5:                            # sur la voie d'en face : personne ne doit arriver
		for o in cars:
			var e: Vector3 = inv * o.xf.origin
			if e.z > 0.0 and e.z < 14.0 + o.v * 4.0 and absf(e.x + sh) < 2.3 and o.xf.basis.z.dot(c.xf.basis.z) < -0.3:
				return false
	for d in range(0, 15):
		var q := roads.at(l, minf(s, roads.lane_len[l]))
		var t := roads.dir(l, minf(s, roads.lane_len[l]))
		var k := move_toward(c.shift, sh, d * 0.42)
		q += Vector3(-t.z, 0, t.x) * k
		for o: Array in _all:
			var p: Vector3 = o[0]
			var side: float = c.w * 0.5 + o[1] + 0.1
			if absf(p.y - q.y) < 3.0 and Vector2(q.x - p.x, q.z - p.z).length_squared() < side * side and (inv * p).z > c.wb * 0.5 + c.fo - 0.1:
				return false
		for o in cars:
			if o != c and o.xf.origin.distance_squared_to(q) < 60.0:
				var e: Vector3 = o.xf.affine_inverse() * q
				if absf(e.x) < (o.w + c.w) * 0.5 + 0.15 and absf(e.z) < (o.wb + o.fo + o.ro) * 0.5 + 0.7 and absf(e.y) < 2.0 and (inv * o.xf.origin).z > 0.0:
					return false
		if absf(k) > 0.25 and fits.is_valid() and not fits.call(q, t, c.w * 0.5):
			return false
		s += 1.0
		while s > roads.lane_len[l]:
			if i >= c.plan.size():
				return true
			s -= roads.lane_len[l]
			l = c.plan[i]
			i += 1
	return true


## Essieu avant et essieu arrière posés sur la trajectoire : le véhicule tourne comme un vrai.
func _place(c: Car) -> void:
	var f := roads.at(c.lane, c.s)
	var bs := c.s - c.wb
	var b: Vector3
	if bs >= 0.0:
		b = roads.at(c.lane, bs)
	elif c.prev >= 0:
		b = roads.at(c.prev, maxf(roads.lane_len[c.prev] + bs, 0.0))
	else:
		b = f - roads.dir(c.lane, 0.0) * c.wb
	if absf(c.shift) > 0.001 or absf(c.shift_b) > 0.001:
		var t := roads.dir(c.lane, c.s)
		var u := (f - b).normalized()
		f += Vector3(-t.z, 0, t.x) * c.shift
		b += Vector3(-u.z, 0, u.x) * c.shift_b
	var roll := 0.0
	if soil.is_valid():                      # hors du Plateau, la chaussée suit le terrain, en long comme en travers
		f.y = maxf(f.y, soil.call(f.x, f.z) + 0.055)
		b.y = maxf(b.y, soil.call(b.x, b.z) + 0.055)
		var m := (f + b) * 0.5
		var o := Vector3(b.z - f.z, 0, f.x - b.x).normalized() * 0.8
		var g: float = soil.call(m.x, m.z)
		if m.y - g < 0.4:
			roll = clampf((soil.call(m.x + o.x, m.z + o.z) - soil.call(m.x - o.x, m.z - o.z)) / 1.6, -0.35, 0.35)
	var d := f - b
	if d.length_squared() < 0.01:
		d = roads.dir(c.lane, c.s)
	d = d.normalized()
	var right := (d.cross(Vector3.UP).normalized() + Vector3(0, roll, 0)).normalized()
	var up := right.cross(d).normalized()
	right = d.cross(up)
	var ahead := roads.dir(c.lane, c.s)
	c.steer = clampf(atan2(-ahead.dot(right), ahead.dot(d)), -0.6, 0.6)
	if c.model == 9:                         # une moto s'incline dans le virage
		up = up.rotated(d, clampf(-c.steer * c.v * 0.12, -0.45, 0.45)).normalized()
		right = d.cross(up).normalized()
	c.xf = Transform3D(Basis(-right, up, d), (f + b) * 0.5 - d * c.zmid)


## Chacun son tour : quand une voiture attend depuis un moment, les piétons suivants patientent au bord.
func _impatient(c: Car, x: int) -> void:
	if c.wait > 2.5 and time > float(_cars_turn.get(x, -9.0)) + 4.0:
		_cars_turn[x] = time + roads.ped_len[x] / 1.4 + 9.0


## Un piéton peut-il s'engager ? Il attend d'abord un vrai créneau ; après « patience » secondes, il s'avance
## dès que les voitures ont le temps de freiner sans brusquerie.
func clear_to_cross(link: int, waited := 99.0) -> bool:
	if time < float(_cars_turn.get(link, -9.0)):
		return false
	var need := roads.ped_len[link] / 1.45 + 0.8
	for h: Array in link_hits.get(link, []):
		for c in cars:
			var d := 1e9
			if c.lane == h[0]:
				d = h[1] - c.s - c.fo
				if d < -(c.wb + c.fo + c.ro + 0.6):
					continue
			else:
				var o := roads.lane_len[c.lane] - c.s - c.fo
				for t in c.plan:
					if t == h[0]:
						d = o + h[1]
						break
					o += roads.lane_len[t]
					if o > 60.0:
						break
			if d > 200.0:
				continue
			if d < 1.2 and c.v > 0.15 or d < c.v * c.v / (2.0 * 2.0) + 2.4 and c.v > 0.5:
				return false
			if d > -9.0 and d < 0.8:
				return false
			if waited < 9.0:
				if c.v > 0.5 and d < c.v * need:                 # elle arrive avant qu'il ait fini
					return false
				if c.v <= 0.5 and d < 14.0 and c.why != "feu":   # elle repart d'un instant à l'autre
					return false
	return true


## Les véhicules proches du joueur ont un vrai volume physique.
func _physics_process(_dt: float) -> void:
	if roads == null:
		return
	var near: Array = []
	for c in cars:
		var d := c.xf.origin.distance_squared_to(focus)
		if d < 1300.0:
			near.append([d, c])
		elif c.body:
			c.body.position = Vector3(0, -500 - _bodies.find(c.body) * 10, 0)
			c.body = null
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in range(near.size() - 1, -1, -1):
		var c: Car = near[i][1]
		if i >= _bodies.size() and c.body:
			c.body.position = Vector3(0, -500 - _bodies.find(c.body) * 10, 0)
			c.body = null
	for i in mini(near.size(), _bodies.size()):
		var c: Car = near[i][1]
		if c.body == null:
			for b in _bodies:
				if b.position.y < -400.0:
					var h: float = fleet.data.dims[Fleet.MODELS[c.model]].H
					(b.get_child(0) as CollisionShape3D).shape.size = Vector3(c.w, h - 0.25, c.wb + c.fo + c.ro)
					(b.get_child(0) as CollisionShape3D).position = Vector3(0, h * 0.5 + 0.12, 0)
					c.body = b
					b.set_meta("car", c)
					break
		if c.body:
			c.body.global_transform = c.xf
