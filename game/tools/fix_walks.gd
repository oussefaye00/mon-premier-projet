extends SceneTree
## Fait contourner aux trottoirs tout ce qui les encombre (poteaux, arbres, abribus, étals), à partir des vraies collisions,
## puis mesure la place libre de chaque côté. À relancer après toute reconstruction des dalles ou du réseau.
##   godot --headless -s res://tools/fix_walks.gd -- calcule <part> <parts> <dossier>
##   godot --headless -s res://tools/fix_walks.gd -- assemble <parts> <dossier>
const STEP := 0.4
const SIDE := 0.2
const N := 22                         # décalages de -4,4 à +4,4 m
var w: World
var r: Roads
var sp: PhysicsDirectSpaceState3D
var shapes := {}
var nodes := {}


func _init() -> void:
	call_deferred("_go")


func _go() -> void:
	var a := OS.get_cmdline_user_args()
	if a[0] == "assemble":
		_merge(int(a[1]), a[2])
	else:
		await _part(int(a[1]), int(a[2]), a[3])
	quit()


func _near(p: Vector3) -> void:
	if w.city.is_near(p + Vector3(3, 0, 3)) and w.city.is_near(p - Vector3(3, 0, 3)):
		return
	while w.city.settle(p, 60000) < 1.0:
		pass
	await physics_frame
	await physics_frame


func _ground(p: Vector3) -> float:
	return w.ground_y(p, 0.9, 2.5)


func _free(p: Vector3, y: float, rad: float) -> bool:
	if not shapes.has(rad):
		var c := CapsuleShape3D.new()
		c.radius = rad
		c.height = 1.3
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = c
		q.collision_mask = 1
		shapes[rad] = q
	var q: PhysicsShapeQueryParameters3D = shapes[rad]
	q.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, y + 1.05, p.z))
	return sp.intersect_shape(q, 1).is_empty()


## Vrai si aucun mur ne sépare deux points : les bâtiments sont creux, on pourrait sinon passer « à l'intérieur ».
func _open(a: Vector3, b: Vector3) -> bool:
	if Vector2(a.x - b.x, a.z - b.z).length() < 0.02:
		return true
	for h: float in [0.55, 1.25]:
		var q := PhysicsRayQueryParameters3D.create(a + Vector3.UP * h, b + Vector3.UP * h, 1)
		q.hit_back_faces = true
		if not sp.intersect_ray(q).is_empty():
			return false
	return true


## Un carrefour de trottoirs planté sur un poteau est poussé au point libre le plus proche.
func _node(i: int) -> Vector3:
	if nodes.has(i):
		return nodes[i]
	var p := r.ped_pos[i]
	await _near(p)
	var y := _ground(p)
	var out := p
	if not is_nan(y) and not _free(p, y, 0.36):
		var best := 1e9
		for k in range(1, 12):
			for j in 16:
				var q := p + Vector3(cos(j * TAU / 16.0), 0, sin(j * TAU / 16.0)) * k * 0.2
				var h := _ground(q)
				if not is_nan(h) and absf(h - y) < 0.09 and _free(q, h, 0.36) and k * 0.2 < best and _open(Vector3(p.x, y, p.z), Vector3(q.x, h, q.z)):
					best = k * 0.2
					out = Vector3(q.x, h, q.z)
			if best < 1e8:
				break
	nodes[i] = out
	return out


func _part(part: int, parts: int, dir: String) -> void:
	r = load("res://assets/data/roads.res")
	w = World.new()
	w.level = 2
	root.add_child(w)
	w.running = false
	w.set_process(false)
	await physics_frame
	sp = w.get_world_3d().direct_space_state
	var L := []
	for l in r.ped_len.size():
		var m := r.ped_at(l, r.ped_len[l] * 0.5)
		var t := City.tile_of(m)
		L.append([t.x * 100 + t.y, l])
	L.sort()
	var out := {}
	var moved := 0
	var fail := []
	for q: Array in L.slice(L.size() * part / parts, L.size() * (part + 1) / parts):
		var l: int = q[1]
		var m := r.ped_at(l, r.ped_len[l] * 0.5)
		if m.x < -790 or m.x > 660 or m.z < -790 or m.z > 660:
			continue
		var res: Array = await _link(l)
		out[l] = res[0]
		if res[1] == 1:
			moved += 1
		elif res[1] == 2:
			fail.append(l)
	var f := FileAccess.open("%s/walk_%d.var" % [dir, part], FileAccess.WRITE)
	f.store_var({links = out, nodes = nodes})
	f.close()
	print("part %d : %d trottoirs, %d contournements, %d sans solution %s" % [part, out.size(), moved, fail.size(), fail.slice(0, 40)])


func _link(l: int) -> Array:
	var len := r.ped_len[l]
	var n := maxi(1, int(ceil(len / STEP)))
	var pa: Vector3 = await _node(r.ped_a[l])
	var pb: Vector3 = await _node(r.ped_b[l])
	var da := pa - r.ped_at(l, 0.0)
	var db := pb - r.ped_at(l, len)
	if r.ped_at(l, 0.0).distance_to(r.ped_pos[r.ped_a[l]]) > 0.6:          # lien décrit dans l'autre sens
		da = pb - r.ped_at(l, 0.0)
		db = pa - r.ped_at(l, len)
	var base := PackedVector3Array()
	var ys := PackedFloat32Array()
	for i in n + 1:
		var s := len * i / n
		var p := r.ped_at(l, s)
		p += da * clampf(1.0 - s / minf(2.5, maxf(len * 0.5, 0.4)), 0.0, 1.0) + db * clampf(1.0 - (len - s) / minf(2.5, maxf(len * 0.5, 0.4)), 0.0, 1.0)
		await _near(p)
		var y := _ground(p)
		base.append(p)
		ys.append(p.y if is_nan(y) else y)
	var side := PackedVector3Array()
	for i in n + 1:
		var t := base[mini(i + 1, n)] - base[maxi(i - 1, 0)]
		t.y = 0.0
		t = t.normalized() if t.length_squared() > 1e-6 else Vector3.RIGHT
		side.append(Vector3(-t.z, 0, t.x))                                 # vers la droite
	var clear := true
	for i in n + 1:
		if not _free(base[i], ys[i], 0.34) or (i > 0 and not _open(Vector3(base[i - 1].x, ys[i - 1], base[i - 1].z), Vector3(base[i].x, ys[i], base[i].z))):
			clear = false
			break
	var off := PackedFloat32Array()
	off.resize(n + 1)
	var state := 0
	if not clear:
		state = 2
		for mode in 3:
			var o := _bypass(base, side, ys, n, [0.34, 0.27, 0.27][mode], [2, 2, 4][mode], [0.09, 0.09, 0.32][mode], r.ped_kind[l])
			if not o.is_empty():
				off = o
				state = 1
				break
	var pts := PackedVector3Array()
	for i in n + 1:
		var p := base[i] + side[i] * off[i]
		var y := _ground(Vector3(p.x, ys[i], p.z))
		p.y = ys[i] if is_nan(y) else y
		pts.append(p)
	# place libre à gauche et à droite du nouveau tracé
	var lf := PackedFloat32Array()
	var rt := PackedFloat32Array()
	for i in n + 1:
		var room := _old_room(l, len * i / n)
		for sg: float in [-1.0, 1.0]:
			var cap: float = clampf((room.x + off[i]) if sg < 0 else (room.y - off[i]), 0.0, 1.65)
			var d := 0.0
			while d < cap:
				var e := minf(d + 0.15, cap)
				var p := pts[i] + side[i] * sg * e
				var y := _ground(p)
				if is_nan(y) or absf(y - pts[i].y) > 0.09 or not _free(p, y, 0.25):
					break
				d = e
				if d >= cap - 0.001:
					break
			(lf if sg < 0 else rt).append(d)
	# points gardés : tous les 2 m, et partout où le tracé tourne
	var keep := PackedInt32Array([0])
	var k := 0
	for i in range(1, n):
		var far := i - k >= 5
		if not far:
			for j in range(k + 1, i + 1):
				if pts[j].distance_to(pts[k].lerp(pts[i + 1], float(j - k) / (i + 1 - k))) > 0.03:
					far = true
					break
		if far:
			keep.append(i)
			k = i
	keep.append(n)
	# encore gêné ? deux points de suite touchés avec un gabarit mince
	var block := 0
	var run := 0
	for i in range(0, n * 2 + 1):
		var p := pts[i >> 1] if i % 2 == 0 else (pts[i >> 1] + pts[(i >> 1) + 1]) * 0.5
		run = 0 if _free(p, p.y, 0.22) else run + 1
		if run >= 3 or (i % 2 == 0 and i > 0 and not _open(pts[(i >> 1) - 1], pts[i >> 1])):
			block = 1
			break
	var P := PackedVector3Array()
	var R := PackedFloat32Array()
	for i in keep:
		var a := 9.0
		var b := 9.0
		for j in range(maxi(0, i - 3), mini(n, i + 3) + 1):
			a = minf(a, lf[j])
			b = minf(b, rt[j])
		P.append(pts[i])
		R.append(a)
		R.append(b)
	return [[P, R, block], state]


func _old_room(l: int, s: float) -> Vector2:
	var lo := r.ped_first[l]
	var hi := r.ped_first[l + 1] - 1
	while hi - lo > 1:
		var m := (lo + hi) >> 1
		if r.ped_acc[m] <= s:
			lo = m
		else:
			hi = m
	var d := r.ped_acc[hi] - r.ped_acc[lo]
	var t := clampf((s - r.ped_acc[lo]) / d, 0.0, 1.0) if d > 0.001 else 0.0
	return Vector2(r.ped_room[lo * 2], r.ped_room[lo * 2 + 1]).lerp(Vector2(r.ped_room[hi * 2], r.ped_room[hi * 2 + 1]), t)


## Chemin le moins détourné entre les deux bouts : programmation dynamique sur les décalages latéraux.
func _bypass(base: PackedVector3Array, side: PackedVector3Array, ys: PackedFloat32Array, n: int, rad: float, jump: int, tol: float, kind: int) -> PackedFloat32Array:
	var W := N * 2 + 1
	var cost := PackedFloat32Array()
	var from := []
	cost.resize(W)
	cost.fill(1e9)
	cost[N] = 0.0
	for i in range(1, n + 1):
		var nx := PackedFloat32Array()
		nx.resize(W)
		nx.fill(1e9)
		var fr := PackedInt32Array()
		fr.resize(W)
		fr.fill(-1)
		for j in W:
			if i == n and j != N:
				continue
			var from_ := []
			for k in range(maxi(0, j - jump), mini(W - 1, j + jump) + 1):
				if cost[k] < 1e8:
					from_.append([cost[k] + absf(j - k) * SIDE * 1.2 + absf(j - N) * SIDE * 0.15, k])
			if from_.is_empty():
				continue
			var p := base[i] + side[i] * (j - N) * SIDE
			p.y = ys[i]
			var more := 0.0
			if i < n:
				var y := _ground(p)
				if is_nan(y) or absf(y - ys[i]) > (tol if kind in [0, 3] else 0.32) or not _free(p, y, rad):
					continue
				if absf(y - ys[i]) > 0.09:
					more = 0.5
				p.y = y
			from_.sort()
			var best := 1e9
			var bk := -1
			for c: Array in from_:
				var o: Vector3 = base[i - 1] + side[i - 1] * (c[1] - N) * SIDE
				o.y = ys[i - 1]
				if _open(o, p):
					best = c[0] + more
					bk = c[1]
					break
			if bk < 0:
				continue
			nx[j] = best
			fr[j] = bk
		cost = nx
		from.append(fr)
	if cost[N] >= 1e8:
		return PackedFloat32Array()
	var o := PackedFloat32Array()
	o.resize(n + 1)
	var j := N
	for i in range(n, 0, -1):
		o[i] = (j - N) * SIDE
		j = from[i - 1][j]
	return o


func _merge(parts: int, dir: String) -> void:
	r = load("res://assets/data/roads.res")
	var L := {}
	var pos := r.ped_pos
	for i in parts:
		var f := FileAccess.open("%s/walk_%d.var" % [dir, i], FileAccess.READ)
		var d: Dictionary = f.get_var()
		L.merge(d.links)
		for k: int in d.nodes:
			pos[k] = d.nodes[k]
	r.ped_pos = pos
	var first := PackedInt32Array([0])
	var pts := PackedVector3Array()
	var acc := PackedFloat32Array()
	var ln := PackedFloat32Array()
	var room := PackedFloat32Array()
	var block := PackedByteArray()
	for l in r.ped_len.size():
		block.append(L[l][2] if L.has(l) else 1)
		var P: PackedVector3Array = L[l][0] if L.has(l) else r.ped_pts.slice(r.ped_first[l], r.ped_first[l + 1])
		var R: PackedFloat32Array = L[l][1] if L.has(l) else r.ped_room.slice(r.ped_first[l] * 2, r.ped_first[l + 1] * 2)
		var a := 0.0
		for i in P.size():
			if i > 0:
				a += P[i].distance_to(P[i - 1])
			pts.append(P[i])
			acc.append(a)
		room.append_array(R)
		ln.append(a)
		first.append(pts.size())
	r.ped_first = first
	r.ped_pts = pts
	r.ped_acc = acc
	r.ped_len = ln
	r.ped_room = room
	r.ped_block = block
	print("trottoirs impraticables : ", block.count(1), ", passages sans issue : ", r.prune_walks())
	ResourceSaver.save(r, "res://assets/data/roads.res", ResourceSaver.FLAG_COMPRESS)
	print("trottoirs corrigés : %d liens, %d points" % [L.size(), pts.size()])
