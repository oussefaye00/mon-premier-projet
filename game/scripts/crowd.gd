class_name Crowd
extends Node3D
## La foule du quartier : passants, groupes, vendeurs, gens assis. Les pas suivent la distance parcourue : personne ne glisse.

class Ped:
	var kind := 0
	var pos := Vector3.ZERO
	var yaw := 0.0
	var v := 0.0
	var want := 1.2
	var clip := ""
	var row := 0
	var n := 1
	var dur := 1.0
	var stride := 0.0
	var phase := 0.0
	var old_row := 0
	var fade := 1.0
	var tint := Color.WHITE
	var flags := 0
	var size := 1.0
	var mode := WALK
	var link := -1
	var s := 0.0
	var dir := 1
	var side := 0.0
	var nxt := -1
	var ndir := 1
	var dodge := 0.0
	var wait := 0.0
	var y := 0.0
	var home := Transform3D.IDENTITY
	var rest := "idle"
	var place: Place
	var flee := Vector3.ZERO
	var timer := 0.0
	var gait := "walk"
	var on_cross := -1
	var greeted := false
	var face := Vector3.INF         # regarde ce point (salutation)
	var walked := 0.0
	var dead := false

class Place:
	var kind := 0
	var pos := Vector3.ZERO
	var basis := Basis.IDENTITY
	var id := 0
	var people: Array[Ped] = []
	var talk := -1
	var line := 0
	var timer := 0.0
	var live := false

enum { WALK, WAIT, STAY, FLEE, HOME }
enum { BENCH, FRUIT, CLOTH, MAT, CAFE, KIOSK, TABLE, SHELTER, GROUP, SHACK }
const VENDORS := {FRUIT: "fruits", CLOTH: "tissus", MAT: "natte", CAFE: "cafe", KIOSK: "kiosque", SHACK: "cantine"}
const CAPS: Array[int] = [16, 36, 60]

var roads: Roads
var _over_ring := {}                # passages qui coupent l'anneau d'un rond-point -> envie de les prendre : on en fait plutôt le tour
var traffic: Traffic
var data: CrowdData
var peds: Array[Ped] = []
var places: Array[Place] = []
var target := 48
var soil := Callable()               # hauteur du terrain : loin du Plateau, un trottoir droit peut passer sous une bosse
var focus := Vector3.ZERO
var eye := Transform3D.IDENTITY
var hour := 9.0
var hero := Vector3.INF               # joueur à pied
var car := {}                         # véhicule du joueur : {pos, dir, v, half_l, half_w}
var rain := 0.0
var rng := RandomNumberGenerator.new()
var bubbles: Array = []               # [Ped, texte, temps restant]
var shadows_on := true
var near_d := 9.0
var mid_d := 30.0
var far_d := 95.0
var ground: Callable                  # (Vector3) -> hauteur ou NAN
var reserved := {}                    # places tenues par un personnage de l'histoire : jamais de vendeur anonyme
var keep := {}                        # places gardées occupées (livraisons)
signal startled(p: Ped)
signal bumped(p: Ped)
var _mm: Array[MultiMesh] = []
var _node: Array[MultiMeshInstance3D] = []
var _count := PackedInt32Array()
var _blob: MultiMeshInstance3D
var _stool: MultiMeshInstance3D
var _grid := {}
var _pgrid := {}
var _local := false
var _tick := 0
var _refill := 0.0


func _ready() -> void:
	_learn()
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	data = load("res://assets/chars/crowd.res")
	var full := ShaderMaterial.new()
	full.shader = load("res://shaders/crowd.gdshader")
	var far := ShaderMaterial.new()
	far.shader = load("res://shaders/crowd_far.gdshader")
	for m: ShaderMaterial in [full, far]:
		m.set_shader_parameter("bones", data.bones)
		m.set_shader_parameter("palette", load("res://assets/tex/palette.png"))
		m.set_shader_parameter("cloth", load("res://assets/tex/cloth.png"))
		m.set_shader_parameter("face", load("res://assets/tex/face.png"))
		m.set_shader_parameter("zone_light", load("res://assets/tex/zone_light.png"))
	for k in data.names.size():
		for l in 3:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.use_custom_data = true
			mm.mesh = [data.lod0, data.lod1, data.lod2][l][k]
			mm.instance_count = CAPS[l]
			mm.visible_instance_count = 0
			mm.custom_aabb = AABB(Vector3(-40000, -60, -40000), Vector3(80000, 600, 80000))
			var n := MultiMeshInstance3D.new()
			n.multimesh = mm
			n.material_override = full if l < 2 else far
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if l < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.visible = false
			add_child(n)
			_mm.append(mm)
			_node.append(n)
	_count.resize(_mm.size())
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE
	var bm := ShaderMaterial.new()
	bm.shader = load("res://shaders/blob.gdshader")
	_blob = _simple(pm, bm, 130)
	var bx := BoxMesh.new()
	bx.size = Vector3(0.34, 0.47, 0.34)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color("4a6fa0")
	sm.roughness = 0.8
	_stool = _simple(bx, sm, 40)
	_make_places()


func _learn() -> void:
	_over_ring.clear()
	for l in roads.ring.size():
		if roads.ring[l] > 0:
			for i in range(roads.cross_first[l], roads.cross_first[l + 1]):
				var x := roads.cross_id[i]
				_over_ring[x] = 0.12 if _walkway(roads.ped_a[x]) and _walkway(roads.ped_b[x]) else 0.01


## Change de réseau sous les pas des passants : chacun retrouve son trottoir, chaque groupe sa place.
func rebase(r: Roads, links: PackedInt32Array) -> void:
	for d in peds:
		if d.place != null or d.dead or d.link < 0:
			continue
		var l := links[d.link] if d.link < links.size() else -1
		var n := links[d.nxt] if d.nxt >= 0 and d.nxt < links.size() else -1
		if l < 0:
			_drop(d)
			continue
		d.link = l
		d.nxt = n
		if d.on_cross >= 0:
			d.on_cross = links[d.on_cross] if d.on_cross < links.size() else -1
	var old := {}
	for p in places:
		if p.live:
			old[Vector3i(p.pos * 2.0)] = p
	roads = r
	_learn()
	places.clear()
	_pgrid.clear()
	_make_places(true)
	for i in places.size():
		var k := Vector3i(places[i].pos * 2.0)
		if old.has(k):
			var p: Place = old[k]
			p.id = places[i].id
			var c := Vector2i(int(floor(p.pos.x / 32.0)), int(floor(p.pos.z / 32.0)))
			_pgrid[c][(_pgrid[c] as Array).find(places[i])] = p
			places[i] = p
			old.erase(k)
	for k: Vector3i in old:
		_empty(old[k])
	for d in peds:
		if d.place == null and not d.dead and d.nxt < 0:
			_choose(d)


func _simple(mesh: Mesh, m: Material, cap: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = cap
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-40000, -60, -40000), Vector3(80000, 600, 80000))
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	return n


# ---------- lieux de vie ----------
func _make_places(local := false) -> void:
	_local = local
	for i in roads.spot_kind.size():
		var a := roads.spot_rot[i]
		_place(roads.spot_kind[i], roads.spot_pos[i], Basis(Vector3.UP, atan2(cos(a), -sin(a))))
	var r := RandomNumberGenerator.new()
	r.seed = 4417
	for l in roads.ped_len.size():             # groupes qui discutent, là où le trottoir est large
		if local:                              # le même groupe au même endroit, quel que soit le morceau de ville chargé
			r.seed = hash(Vector3i(roads.ped_pts[roads.ped_first[l]] * 2.0))
		if roads.ped_kind[l] in [1, 2] or roads.ped_len[l] < 7.0 or r.randf() > (0.2 if local else 0.34) or roads.blocked(l):
			continue
		var s := roads.ped_len[l] * r.randf_range(0.35, 0.65)
		var q := _room(l, s)
		if maxf(q.x, q.y) < (0.4 if local else 1.2):
			continue
		var t := (roads.ped_at(l, s + 0.5) - roads.ped_at(l, s - 0.5)).normalized()
		var right := t.cross(Vector3.UP).normalized()
		var p := roads.ped_at(l, s) + right * (q.y - 0.45 if q.y > q.x else -(q.x - 0.45))
		_place(GROUP, p, Basis(Vector3.UP, r.randf() * TAU))


func _place(k: int, pos: Vector3, b: Basis) -> void:
	var p := Place.new()
	p.kind = k
	p.pos = pos
	p.basis = b
	p.id = places.size() if roads.main.is_empty() or not _local else hash(Vector3i(pos * 2.0)) & 0xffffff
	places.append(p)
	var c := Vector2i(int(floor(pos.x / 32.0)), int(floor(pos.z / 32.0)))
	if not _pgrid.has(c):
		_pgrid[c] = []
	_pgrid[c].append(p)


func _open(p: Place) -> bool:
	if reserved.has(p.id):
		return false
	if keep.has(p.id):
		return true
	var h := fmod(float(p.id) * 0.6180339, 1.0)
	match p.kind:
		BENCH: return h < (0.55 if hour > 7.0 and hour < 22.5 else 0.05) and rain < 0.4
		CAFE: return h < 0.95 and hour > 5.8 and hour < 22.0
		FRUIT, CLOTH, MAT, KIOSK, SHACK: return h < 0.92 and hour > 7.5 and hour < 20.5
		SHELTER: return h < 0.9 and hour > 5.5 and hour < 22.0
		TABLE: return hour > 9.0 and hour < 23.0 and rain < 0.4
		GROUP: return h < (0.75 if hour > 8.0 and hour < 22.0 else 0.12) and rain < 0.5
	return false


func _fill(p: Place) -> void:
	p.live = true
	var r := RandomNumberGenerator.new()
	r.seed = p.id * 7919 + 13
	var seats: Array = []                       # [x, z, cap, pose]
	match p.kind:
		BENCH:
			seats = [[-0.42, 0.30, 0.0, "sit"], [0.42, 0.30, 0.0, "sit"]]
			if r.randf() < 0.5:
				seats.pop_back()
		FRUIT: seats = [[0.42, -0.66, 0.0, "idle"]]
		CLOTH: seats = [[1.72, 0.15, 0.1, "idle2"]]
		MAT: seats = [[1.38, -0.15, 0.0, "sit"]]
		CAFE: seats = [[0.0, -0.62, 0.0, "idle"]]
		KIOSK: seats = [[1.42, 0.45, 0.2, "idle2"]]
		SHACK: seats = [[r.randf_range(-0.8, 0.8), 0.02, 0.0, "idle2" if r.randf() < 0.5 else "idle"]]
		TABLE:
			for a: float in [0.0, 2.1, 4.2]:
				seats.append([cos(a) * 0.50, sin(a) * 0.50, atan2(-cos(a), -sin(a)), "sit"])
			if r.randf() < 0.5:
				seats.pop_back()
		SHELTER:
			seats = [[-0.75, 0.0, 0.0, "sit"], [0.35, 0.25, -0.5, "phone"], [1.05, 0.35, 0.4, "idle"]]
			for i in r.randi() % 3:
				seats.remove_at(r.randi() % seats.size())
		GROUP:
			var n := 2 if r.randf() < 0.55 else 3
			for i in n:
				var a := TAU * i / n + r.randf_range(-0.2, 0.2)
				seats.append([cos(a) * 0.52, sin(a) * 0.52, atan2(-cos(a), -sin(a)), "idle"])
	for q: Array in seats:
		var d := Ped.new()
		var women := 0.5
		if p.kind == FRUIT: women = 0.9
		elif p.kind == CAFE or p.kind == KIOSK: women = 0.2
		_look(d, r, women, p.kind)
		d.home = Transform3D(p.basis * Basis(Vector3.UP, q[2]), p.pos + p.basis * Vector3(q[0], 0, q[1]))
		d.pos = d.home.origin
		d.y = d.pos.y
		d.yaw = d.home.basis.get_euler().y
		d.rest = q[3]
		d.mode = STAY
		d.place = p
		_play(d, q[3], true)
		d.phase = r.randf()
		peds.append(d)
		p.people.append(d)
	p.talk = r.randi() % Chatter.TALKS.size()
	p.line = -1
	p.timer = r.randf_range(0.5, 12.0 if VENDORS.has(p.kind) else 4.0)


## Réserve des places aux personnages de l'histoire ; l'anonyme déjà installé s'en va.
func reserve(ids: Array) -> void:
	reserved.clear()
	for i: int in ids:
		reserved[i] = true
		if places[i].live:
			_empty(places[i])


func nearest(kind: int, pos: Vector3) -> int:
	var best := -1
	var far := INF
	for p in places:
		if p.kind == kind and p.pos.distance_squared_to(pos) < far:
			far = p.pos.distance_squared_to(pos)
			best = p.id
	return best


func _empty(p: Place) -> void:
	p.live = false
	for d in p.people:
		d.dead = true
	p.people.clear()


# ---------- apparence ----------
## Tissu, couleurs et teint tirés dans des gammes cohérentes avec la tenue.
func _look(d: Ped, r: RandomNumberGenerator, women := 0.47, where := -1) -> void:
	var bright := [2, 3, 4, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 28]
	var robe := [0, 1, 2, 3, 4, 5, 6, 7, 8, 11, 15, 16, 20, 23, 24, 29, 30, 31]
	var plain := [0, 1, 2, 3, 4, 5, 8, 14, 15, 21, 22, 25, 26, 27, 30]
	var pat := 0
	var c1 := 0
	var trouser := 4 + r.randi() % 4
	var emb := 0
	if r.randf() < women:
		d.kind = [6, 7, 8, 9][_pick(r, [3.0, 3.0, 3.0, 1.6] if where != FRUIT else [6.0, 0.2, 1.0, 1.0])]
	else:
		d.kind = [0, 1, 2, 3, 4, 5][_pick(r, [1.2, 1.6, 2.4, 2.2, 0.8, 3.0])]
	match d.kind:
		0: pat = [2, 4, 5, 6][r.randi() % 4]; c1 = robe[r.randi() % robe.size()]
		1, 4: pat = 5; c1 = robe[r.randi() % robe.size()]; emb = 1
		2: pat = [0, 0, 6, 7][r.randi() % 4]; c1 = plain[r.randi() % plain.size()]
		3: pat = [0, 2, 3, 4][r.randi() % 4]; c1 = bright[r.randi() % bright.size()]
		5: pat = [0, 0, 0, 6][r.randi() % 4]; c1 = plain[r.randi() % plain.size()]; trouser = r.randi() % 4
		6, 8: pat = [2, 3, 2, 3, 4, 9][r.randi() % 6]; c1 = bright[r.randi() % bright.size()]
		7: pat = [0, 0, 3, 6][r.randi() % 4]; c1 = bright[r.randi() % bright.size()]; trouser = r.randi() % 6
		9: pat = [0, 5, 5][r.randi() % 3]; c1 = robe[r.randi() % robe.size()]
	var c2 := c1 if r.randf() < 0.6 else r.randi() % 32
	var skin := clampi(int(r.randfn(4.2, 1.5)), 0, 7)
	d.tint = Color(c1, c2, skin + 8 * trouser, pat + 16 * emb + (32 if r.randf() < 0.5 else 0))
	var hair: int = [0, 1, 2, 3, 6, 7][r.randi() % 6]
	if r.randf() < 0.12:
		hair = 4 + r.randi() % 2
	d.flags = ((r.randi() % 3) << 1 if d.kind < 6 else 0) | hair << 3 | (r.randi() % 4) << 6
	d.size = r.randf_range(0.95, 1.05)
	d.want = r.randf_range(0.95, 1.45) * (0.88 if d.kind in [0, 4, 6, 9] else 1.0)
	d.gait = ["walk", "walk", "walk_m"][r.randi() % 3] if d.kind < 6 else ["walk_d", "walk_d", "walk"][r.randi() % 3]
	if r.randf() < 0.07:
		d.gait = "walk_txt"
		d.flags |= 1
		d.want *= 0.85


func _pick(r: RandomNumberGenerator, w: Array) -> int:
	var t := 0.0
	for x: float in w: t += x
	t *= r.randf()
	for i in w.size():
		t -= w[i]
		if t <= 0.0: return i
	return 0


func _play(d: Ped, nm: String, cut := false) -> void:
	if d.clip == nm:
		return
	if d.clip != "":
		d.old_row = d.row + int(d.phase * d.n)
	d.clip = nm
	var c: Array = data.clips[nm]
	d.row = c[0]
	d.n = c[1]
	d.dur = c[2]
	d.stride = data.stride[nm][d.kind] * d.size
	d.fade = 1.0 if cut else 0.0
	d.phase = 0.0 if d.stride > 0.0 else rng.randf()
	if nm == "phone":
		d.flags |= 1
	elif nm != "walk_txt":
		d.flags &= ~1


# ---------- cheminement ----------
func _room(l: int, s: float) -> Vector2:
	var lo := roads.ped_first[l]
	var hi := roads.ped_first[l + 1] - 1
	while hi - lo > 1:
		var m := (lo + hi) >> 1
		if roads.ped_acc[m] <= s:
			lo = m
		else:
			hi = m
	var d := roads.ped_acc[hi] - roads.ped_acc[lo]
	var t := clampf((s - roads.ped_acc[lo]) / d, 0.0, 1.0) if d > 0.001 else 0.0
	return Vector2(roads.ped_room[lo * 2], roads.ped_room[lo * 2 + 1]).lerp(Vector2(roads.ped_room[hi * 2], roads.ped_room[hi * 2 + 1]), t)


## Point du trajet à la distance s dans le sens de marche, décalé selon la place libre.
func _along(l: int, dir: int, s: float, side: float) -> Vector3:
	var len := roads.ped_len[l]
	var a := s if dir > 0 else len - s
	var p := roads.ped_at(l, a)
	var t := roads.ped_at(l, minf(a + 0.4, len)) - roads.ped_at(l, maxf(a - 0.4, 0.0))
	t.y = 0.0
	if t.length_squared() < 0.0001:
		return p
	t = t.normalized() * dir
	var q := _room(l, a)
	var r := q.y if dir > 0 else q.x
	var lf := q.x if dir > 0 else q.y
	var o := (side * maxf(r - 0.1, 0.0)) if side > 0.0 else (side * maxf(lf - 0.1, 0.0))
	return p + Vector3(-t.z, 0, t.x) * o


func _walkway(node: int) -> bool:
	for i in range(roads.adj_first[node], roads.adj_first[node + 1]):
		if roads.ped_kind[roads.adj_id[i]] in [0, 3]:
			return true
	return false


func _choose(d: Ped, no_cross := false) -> void:
	var node := roads.ped_b[d.link] if d.dir > 0 else roads.ped_a[d.link]
	var tot := 0.0
	var again := 0.3 if roads.ped_kind[d.link] in [1, 2] else 1.0      # on vient de traverser : on continue plutôt sur le trottoir
	d.nxt = -1
	for i in range(roads.adj_first[node], roads.adj_first[node + 1]):
		var l := roads.adj_id[i]
		if l == d.link:
			continue
		var k := roads.ped_kind[l]
		if no_cross and k in [1, 2] or roads.blocked(l) and not roads.blocked(d.link):
			continue
		var w: float = [1.0, 0.45, 0.25, 0.8][k] * (0.002 if roads.blocked(l) else 1.0) * _over_ring.get(l, 1.0) * (again if k in [1, 2] else 1.0)
		tot += w
		if rng.randf() * tot < w:
			d.nxt = l
			d.ndir = 1 if roads.ped_a[l] == node else -1
	if d.nxt < 0:                            # cul-de-sac : demi-tour
		d.nxt = d.link
		d.ndir = -d.dir


func _spawn(near: float, far: float, hidden: bool) -> bool:
	var L := roads.links_near(focus, far)
	if L.is_empty():
		return false
	for t in 30:                             # un long trottoir reçoit plus de monde qu'un petit raccord de coin
		var l := L[rng.randi() % L.size()]
		if roads.ped_kind[l] in [1, 2] or roads.ped_len[l] < 2.0 or rng.randf() * 22.0 > roads.ped_len[l] or roads.blocked(l):
			continue
		var s := rng.randf() * roads.ped_len[l]
		var p := roads.ped_at(l, s)
		var g := p.distance_to(focus)
		if g < near or g > far or (hidden and g < 60.0 and _seen(p)) or _packed(p):
			continue
		var d := Ped.new()
		_look(d, rng)
		d.link = l
		d.dir = 1 if rng.randf() < 0.5 else -1
		d.s = s if d.dir > 0 else roads.ped_len[l] - s
		d.side = rng.randf_range(-0.9, 1.0)
		d.pos = _along(l, d.dir, d.s, d.side)
		d.y = d.pos.y
		var h := _along(l, d.dir, d.s + 0.6, d.side) - d.pos
		d.yaw = atan2(h.x, h.z)
		d.v = d.want
		_choose(d)
		_play(d, d.gait, true)
		d.phase = rng.randf()
		peds.append(d)
		return true
	return false


## Déjà deux passants tout près ? Personne de plus n'apparaît ici.
func _packed(p: Vector3) -> bool:
	var n := 0
	for d in peds:
		if not d.dead and d.place == null and d.pos.distance_squared_to(p) < 36.0:
			n += 1
			if n > 1:
				return true
	return false


func _seen(p: Vector3) -> bool:
	var q := eye.affine_inverse() * p
	return q.z < 0.0 and absf(q.x) < -q.z * 1.2 + 3.0


func _drop(d: Ped) -> void:
	d.on_cross = -1
	d.dead = true


func clear() -> void:
	for p in places:
		if p.live:
			_empty(p)
	for d in peds:
		_drop(d)
	peds.clear()
	bubbles.clear()


## Nombre visé selon l'heure et la pluie.
func wanted() -> int:
	var h := clampf(smoothstep(5.0, 8.5, hour) * (1.0 - smoothstep(20.0, 23.5, hour)), 0.0, 1.0)
	return int(target * lerpf(0.22, 1.0, h) * (1.0 - 0.45 * rain))


func populate(first := false) -> void:
	# lieux de vie proches
	var c := Vector2i(int(floor(focus.x / 32.0)), int(floor(focus.z / 32.0)))
	var near: Array = []
	for i in range(c.x - 3, c.x + 4):
		for j in range(c.y - 3, c.y + 4):
			for p: Place in _pgrid.get(Vector2i(i, j), []):
				var g := p.pos.distance_to(focus)
				if g < 78.0 and not p.live and keep.has(p.id) and not reserved.has(p.id):
					_fill(p)                         # quelqu'un que le joueur doit retrouver est toujours là : ni quota ni regard
				elif g < 70.0 and not p.live and _open(p) and (first or g > 48.0 or not _seen(p.pos)):
					near.append([g, p])
				elif p.live and (g > 88.0 or not _open(p) and not _seen(p.pos)):
					_empty(p)
	for p in places:
		if p.live and p.pos.distance_to(focus) > 88.0:
			_empty(p)
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var still := 0
	for d in peds:
		if d.place and not d.dead:
			still += 1
	var w := wanted()
	for q: Array in near:
		if still >= w * 0.55:
			break
		_fill(q[1])
		still += (q[1] as Place).people.size()
	# passants
	var alive := 0
	for d in peds:
		if not d.dead:
			alive += 1
	var tries := 0
	while alive < w and tries < (200 if first else 6):
		tries += 1
		if _spawn(4.0 if first else 14.0, 72.0 if tries % 2 == 0 else 42.0, not first):
			alive += 1


# ---------- chaque image ----------
func step(dt: float) -> void:
	_tick += 1
	_refill -= dt
	if _refill <= 0.0:
		_refill = 0.4
		for d in peds:
			if d.place == null:
				var g := d.pos.distance_to(focus)
				if g > 96.0 or (g > 52.0 and not _seen(d.pos)):
					_drop(d)
		populate()
		peds = peds.filter(func(d: Ped) -> bool: return not d.dead)
	_grid.clear()
	traffic.busy.clear()                      # passages occupés, recomptés à chaque fois : aucun oubli possible
	for d in peds:
		if d.on_cross >= 0 and not d.dead:
			traffic.busy[d.on_cross] = int(traffic.busy.get(d.on_cross, 0)) + 1
		var c := Vector2i(int(floor(d.pos.x * 0.5)), int(floor(d.pos.z * 0.5)))
		if not _grid.has(c):
			_grid[c] = []
		_grid[c].append(d)
	for i in peds.size():
		var d := peds[i]
		if d.dead:
			continue
		_danger(d)
		match d.mode:
			WALK, WAIT: _walk(d, dt)
			STAY: _stay(d, dt)
			FLEE: _flee(d, dt)
			HOME: _home(d, dt)
		if ground.is_valid() and (i + _tick) % 5 == 0 and d.pos.distance_squared_to(eye.origin) < 320.0 and not d.clip.begins_with("sit"):
			var h: float = ground.call(d.pos)
			if not is_nan(h) and absf(h - d.pos.y) < 0.8:
				d.y = h
		if _local and soil.is_valid():
			d.y = maxf(d.y, soil.call(d.pos.x, d.pos.z) + 0.03)
		d.pos.y = lerpf(d.pos.y, d.y, 1.0 - exp(-dt * 12.0))
		if d.stride > 0.0:
			d.phase = fposmod(d.phase + d.v * dt / d.stride, 1.0)
		else:
			d.phase = fposmod(d.phase + dt / d.dur, 1.0)
		d.fade = minf(1.0, d.fade + dt * 4.0)
	_talk(dt)
	for i in range(bubbles.size() - 1, -1, -1):
		bubbles[i][2] -= dt
		if bubbles[i][2] <= 0.0 or bubbles[i][0].dead:
			bubbles.remove_at(i)


func _turn(d: Ped, yaw: float, rate: float, dt: float) -> void:
	d.yaw += clampf(wrapf(yaw - d.yaw, -PI, PI), -rate * dt, rate * dt)


func _advance(d: Ped, want: float, dt: float) -> void:
	d.v = move_toward(d.v, want, dt * (2.2 if want > d.v else 3.5))
	var m := Vector3(sin(d.yaw), 0, cos(d.yaw)) * d.v * dt
	d.pos += m
	d.walked += d.v * dt
	if d.v > 0.12:
		if d.v > 2.3:
			_play(d, "jog" if d.kind < 6 else "jog_f")
		elif d.clip in ["jog", "jog_f"] and d.v > 1.9:
			pass
		else:
			_play(d, d.gait)
	elif d.stride > 0.0:
		_play(d, "idle")


func _walk(d: Ped, dt: float) -> void:
	if d.link < 0:
		return
	var len := roads.ped_len[d.link]
	var speed := maxf(d.want, 1.5) if d.on_cross >= 0 else d.want
	if rain > 0.4:
		speed *= 1.25
	if d.face != Vector3.INF:                 # répond à une salutation
		d.timer -= dt
		var f := d.face - d.pos
		_turn(d, atan2(f.x, f.z), 5.0, dt)
		_advance(d, 0.0, dt)
		if d.v < 0.1 and d.clip != "talk":
			_play(d, "talk")
		if d.timer <= 0.0:
			d.face = Vector3.INF
		return
	var left := len - d.s
	var hold := false
	if left < 0.75 and roads.ped_kind[d.nxt] in [1, 2] and d.nxt != d.link:
		if d.on_cross != d.nxt:                # au bord : attend un vrai créneau
			hold = true
			d.on_cross = -1                    # déjà sur le trottoir d'en face : libère le passage qu'il quitte
			if left < 0.35 or d.v < 0.2:
				d.wait += dt
				if d.wait > 0.35 and _tick % 4 == 0 and traffic.clear_to_cross(d.nxt, d.wait):
					d.on_cross = d.nxt
					traffic.busy[d.nxt] = int(traffic.busy.get(d.nxt, 0)) + 1
					hold = false
					d.wait = 0.0
				elif d.wait > 22.0:
					_choose(d, true)
					d.wait = 0.0
	if d.s >= len - 0.05 and not hold:
		if d.on_cross == d.link and d.nxt != d.link:
			d.on_cross = -1
		d.s = maxf(d.s - len, 0.0)
		d.link = d.nxt
		d.dir = d.ndir
		_choose(d)
		len = roads.ped_len[d.link]
	var ahead := d.s + 0.9
	var goal: Vector3
	if ahead > len and not hold:
		goal = _along(d.nxt, d.ndir, minf(ahead - len, roads.ped_len[d.nxt]), d.side)
	else:
		goal = _along(d.link, d.dir, minf(ahead, len), d.side)
	# évitement : chacun s'écarte un peu à droite
	var fwd := Vector3(sin(d.yaw), 0, cos(d.yaw))
	var right := Vector3(-fwd.z, 0, fwd.x)
	var push := 0.0
	var slow := 1.0
	var c := Vector2i(int(floor(d.pos.x * 0.5)), int(floor(d.pos.z * 0.5)))
	for i in range(c.x - 1, c.x + 2):
		for j in range(c.y - 1, c.y + 2):
			for o: Ped in _grid.get(Vector2i(i, j), []):
				if o == d or absf(o.pos.y - d.pos.y) > 2.0:
					continue
				var e := o.pos - d.pos
				var f := e.dot(fwd)
				var l := e.dot(right)
				if f > -0.15 and f < 1.7 and absf(l) < 0.62:
					push += (-1.0 if l > 0.12 else 1.0) * (0.62 - absf(l)) * (1.2 - f * 0.4)
					if f < 0.75 and o.v < d.v and absf(l) < 0.4:
						slow = minf(slow, 0.45)
	if hero != Vector3.INF:
		var e := hero - d.pos
		var f := e.dot(fwd)
		var l := e.dot(right)
		if f > -0.2 and f < 2.0 and absf(l) < 0.75 and absf(e.y) < 2.0:
			push += (-1.0 if l > 0.0 else 1.0) * (0.8 - absf(l)) * 1.4
			if f < 0.75 and absf(l) < 0.42:
				slow = 0.0 if f < 0.55 else 0.35
	d.dodge = lerpf(d.dodge, clampf(push, -0.9, 0.9), 1.0 - exp(-dt * 5.0))
	goal += right * d.dodge
	var to := goal - d.pos
	to.y = 0.0
	if hold and left < 0.35:
		speed = 0.0
		var e := _along(d.nxt, d.ndir, 1.5, d.side) - d.pos
		to = e if e.length_squared() > 0.04 else to
	elif hold:
		speed = minf(speed, 0.4 + left)
	if to.length_squared() > 0.01:
		var a := atan2(to.x, to.z)
		_turn(d, a, 4.2, dt)
		if absf(wrapf(a - d.yaw, -PI, PI)) > 1.2:
			speed *= 0.25
	_advance(d, speed * slow, dt)
	# avancement mesuré sur le trajet lui-même
	var here := _along(d.link, d.dir, d.s, d.side)
	var tan := _along(d.link, d.dir, minf(d.s + 0.5, len), d.side) - here
	tan.y = 0.0
	if tan.length_squared() > 0.0004:
		var got := clampf((d.pos - here).dot(tan.normalized()), -0.1, 0.4)
		if left < 1.1 and not hold:            # il coupe le virage : le trajet avance quand même, sinon il tournerait sur place
			got = maxf(got, d.v * dt * 0.6)
		d.s += got
	else:
		d.s += d.v * dt
	d.y = roads.ped_at(d.link, clampf(d.s if d.dir > 0 else len - d.s, 0.0, len)).y if not (ground.is_valid() and d.pos.distance_squared_to(eye.origin) < 300.0) else d.y


func _stay(d: Ped, dt: float) -> void:
	d.v = 0.0
	if d.face != Vector3.INF:
		d.timer -= dt
		if not d.rest.begins_with("sit"):
			var f := d.face - d.pos
			_turn(d, atan2(f.x, f.z), 4.0, dt)
		_play(d, "sit_talk" if d.rest.begins_with("sit") else "talk")
		if d.timer <= 0.0:
			d.face = Vector3.INF
			_play(d, d.rest)
	else:
		_turn(d, d.home.basis.get_euler().y, 3.0, dt)


## Un véhicule du joueur arrive droit dessus : on s'écarte d'un bond, personne n'est blessé.
func _danger(d: Ped) -> void:
	if car.is_empty() or d.mode == FLEE:
		return
	var e: Vector3 = d.pos - car.pos
	if e.length_squared() > 400.0 or absf(e.y) > 2.5:
		return
	var f: Vector3 = car.dir * signf(car.v)
	var r := Vector3(-f.z, 0, f.x)
	var a: float = e.dot(f) - car.half_l
	var l := e.dot(r)
	if absf(car.v) > 1.6 and a > -car.half_l * 2.0 and a < absf(car.v) * 0.95 + 0.9 and absf(l) < car.half_w + 0.65:
		d.flee = r * (1.0 if l >= 0.0 else -1.0) + f * 0.25
		d.timer = 0.55 + (car.half_w + 0.7 - absf(l)) / 3.4
		d.mode = FLEE
		_play(d, "jog" if d.kind < 6 else "jog_f")
		say(d, Chatter.STARTLED[rng.randi() % Chatter.STARTLED.size()], 2.4)
		startled.emit(d)


func _flee(d: Ped, dt: float) -> void:
	d.timer -= dt
	_turn(d, atan2(d.flee.x, d.flee.z), 16.0, dt)
	d.v = move_toward(d.v, 3.8, dt * 16.0)
	d.pos += d.flee.normalized() * d.v * dt
	if not car.is_empty():                    # jamais sous les roues
		var e: Vector3 = d.pos - car.pos
		var r := Vector3(-car.dir.z, 0, car.dir.x)
		var a: float = e.dot(car.dir)
		var l := e.dot(r)
		var w: float = car.half_w + 0.32
		if absf(a) < car.half_l + 0.3 and absf(l) < w:
			d.pos += r * (w - absf(l)) * (1.0 if l >= 0.0 else -1.0)
	if d.timer <= 0.0:
		d.mode = HOME if d.place else WALK
		if d.place == null:
			_play(d, d.gait)


func _home(d: Ped, dt: float) -> void:
	var to := d.home.origin - d.pos
	to.y = 0.0
	if to.length() < 0.12:
		d.mode = STAY
		d.pos = d.home.origin
		_play(d, d.rest)
		return
	_turn(d, atan2(to.x, to.z), 5.0, dt)
	_advance(d, minf(1.2, to.length() * 2.0 + 0.25), dt)


# ---------- paroles ----------
func say(d: Ped, text: String, time := 3.2) -> void:
	for b: Array in bubbles:
		if b[0] == d:
			b[1] = text
			b[2] = time
			return
	bubbles.append([d, text, time])


## Personne n'est en train de dire cette phrase.
func _unsaid(text: String) -> bool:
	for b: Array in bubbles:
		if b[1] == text:
			return false
	return true


func _talk(dt: float) -> void:
	for p in places:
		if not p.live or p.people.is_empty():
			continue
		var g := p.pos.distance_to(focus)
		p.timer -= dt
		if p.timer > 0.0:
			continue
		if VENDORS.has(p.kind):
			p.timer = rng.randf_range(7.0, 15.0)
			var d := p.people[0]
			if d.mode != STAY or d.face != Vector3.INF:
				continue
			var free := Chatter.VENDOR[VENDORS[p.kind]].filter(_unsaid) as Array
			if p.line > 0 or g > 14.0 or free.is_empty():      # sa phrase est finie : il reprend sa pose et se tait un moment
				p.line = 0
				_play(d, d.rest)
				continue
			p.line = 1
			say(d, free[rng.randi() % free.size()])
			_play(d, "sit_talk" if d.rest.begins_with("sit") else "talk")
			d.timer = 0.0
			p.timer = 3.4
			continue
		if p.people.size() < 2:
			p.timer = 6.0
			continue
		var t: Array = Chatter.TALKS[p.talk]
		if p.line < 0 and g < 12.0 and not _unsaid(t[0]):      # deux groupes voisins n'ont pas la même conversation
			p.talk = (p.talk + 1) % Chatter.TALKS.size()
			t = Chatter.TALKS[p.talk]
		p.line += 1
		if p.line >= t.size():
			p.line = -1
			p.talk = (p.talk + 1 + rng.randi() % 5) % Chatter.TALKS.size()
			p.timer = rng.randf_range(3.0, 7.0)
			for d in p.people:
				if d.mode == STAY and d.face == Vector3.INF:
					_play(d, d.rest)
			continue
		var who := p.line % p.people.size()
		p.timer = 1.6 + t[p.line].length() * 0.055
		for i in p.people.size():
			var d := p.people[i]
			if d.mode != STAY or d.face != Vector3.INF:
				continue
			var sit := d.rest.begins_with("sit")
			if i == who:
				_play(d, "sit_talk" if sit else "talk")
				if g < 12.0:
					say(d, t[p.line], p.timer)
			else:
				_play(d, "sit" if sit else "listen")


## Personne à saluer devant le joueur (à portée de voix), ou null.
func facing(pos: Vector3, fwd: Vector3, reach := 2.3) -> Ped:
	var best: Ped = null
	var bd := reach
	for d in peds:
		var e := d.pos - pos
		var g := Vector2(e.x, e.z).length()
		if g < bd and absf(e.y) < 1.5 and (g < 0.7 or e.normalized().dot(fwd) > 0.45) and d.mode in [WALK, WAIT, STAY] and d.on_cross < 0:
			bd = g
			best = d
	return best


## Fait apparaître quelqu'un à un endroit précis (client de taxi, visiteur perdu) ; il reste tant qu'on ne le libère pas.
func stand(pos: Vector3, yaw: float, clip: String) -> Ped:
	var d := Ped.new()
	_look(d, rng)
	d.pos = pos
	d.y = pos.y
	d.yaw = yaw
	d.home = Transform3D(Basis(Vector3.UP, yaw), pos)
	d.rest = clip if data.clips.has(clip) else "idle"
	d.mode = STAY
	d.place = Place.new()            # rattaché à un lieu fictif : jamais recyclé par la circulation des passants
	_play(d, d.rest, true)
	peds.append(d)
	return d


## Il reprend sa route comme n'importe quel passant.
func release(d: Ped) -> void:
	if d == null or d.dead:
		return
	var n := roads.nearest_link(d.pos, 25.0, 0)
	d.place = null
	d.face = Vector3.INF
	if n[0] < 0:
		d.dead = true
		return
	d.link = n[0]
	d.s = n[1]
	d.dir = 1
	d.mode = WALK
	d.gait = "walk"
	_choose(d)


func vanish(d: Ped) -> void:
	if d:
		_drop(d)


func answer(d: Ped, at: Vector3, text: String, time := 3.2) -> void:
	d.face = at
	d.timer = time
	say(d, text, time)


## Place de vente la plus proche encore ouverte.
func vendor(pos: Vector3, reach := 2.6) -> Place:
	var best: Place = null
	var bd := reach
	for p in places:
		if p.live and VENDORS.has(p.kind) and not p.people.is_empty():
			var g := minf(p.pos.distance_to(pos), p.people[0].pos.distance_to(pos) + 0.3)
			if g < bd:
				bd = g
				best = p
	return best


## Écarte le joueur des passants (rayons réels), et rend le nombre de contacts.
func push_out(pos: Vector3, radius := 0.32) -> Vector3:
	var o := Vector3.ZERO
	var c := Vector2i(int(floor(pos.x * 0.5)), int(floor(pos.z * 0.5)))
	for i in range(c.x - 1, c.x + 2):
		for j in range(c.y - 1, c.y + 2):
			for d: Ped in _grid.get(Vector2i(i, j), []):
				var e := pos - d.pos
				if absf(e.y) > 1.6:
					continue
				e.y = 0.0
				var g := e.length()
				var m := radius + 0.24
				if g < m and g > 0.001:
					o += e / g * (m - g)
					if d.mode == WALK and d.wait <= 0.0:
						d.wait = 0.0
						if rng.randf() < 0.02:
							bumped.emit(d)
	return o


# ---------- affichage ----------
func draw() -> void:
	_count.fill(0)
	var o := eye.origin
	var fw := -eye.basis.z
	var shade := 0
	var stools := 0
	for d in peds:
		if d.dead:
			continue
		var e := d.pos - o
		var g := e.length()
		if g > far_d or (g > 5.0 and e.dot(fw) < g * 0.12):
			continue
		if g < 2.2 and e.x * e.x + e.z * e.z < 0.72 and e.y < 0.2 and e.y > -2.0 * d.size:      # il frôle la caméra : son visage remplirait l'écran
			continue
		var l := 0 if g < near_d else (1 if g < mid_d else 2)
		var k := d.kind * 3 + l
		while l < 2 and _count[k] >= CAPS[l]:
			l += 1
			k += 1
		var i := _count[k]
		if i >= CAPS[l]:
			continue
		_count[k] = i + 1
		var mm := _mm[k]
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, d.yaw) * Basis.from_scale(Vector3.ONE * d.size), d.pos))
		mm.set_instance_color(i, d.tint)
		var f := d.phase * d.n
		if d.fade < 1.0:
			mm.set_instance_custom_data(i, Color(d.old_row, d.row + int(f), smoothstep(0.0, 1.0, d.fade), d.flags))
		else:
			mm.set_instance_custom_data(i, Color(d.row + int(f), d.row + int(f) + 1, fposmod(f, 1.0), d.flags))
		if g < 45.0 and shade < 130:
			_blob.multimesh.set_instance_transform(shade, Transform3D(Basis.from_scale(Vector3(0.95, 1, 0.95)), d.pos + Vector3(0, 0.014, 0)))
			_blob.multimesh.set_instance_color(shade, Color(0, 0, 0, (0.35 if shadows_on else 0.55) * smoothstep(45.0, 30.0, g)))
			shade += 1
		if d.place and d.place.kind == MAT and stools < 40:
			_stool.multimesh.set_instance_transform(stools, Transform3D(d.home.basis, d.home.origin + d.home.basis * Vector3(0, 0.235, -0.30)))
			stools += 1
	for k in _mm.size():
		_node[k].visible = _count[k] > 0
		if _mm[k].visible_instance_count != _count[k]:
			_mm[k].visible_instance_count = _count[k]
	_blob.multimesh.visible_instance_count = shade
	_stool.multimesh.visible_instance_count = stools
