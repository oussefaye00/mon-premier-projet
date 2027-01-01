class_name LocalRoads
extends RefCounted
## Fabrique, autour d'un point de la région, le réseau que suivent voitures et passants : voies, carrefours, trottoirs, passages.
## Travail découpé en petits pas : dans un fil à part sur téléphone, entre deux images dans un navigateur.

const SPEED := [22.0, 17.0, 13.5, 11.5, 10.0, 8.5, 7.0, 5.5, 4.0]
const RANK := [3, 3, 3, 2, 2, 1, 1, 1, 1]
const STALLS := [1, 1, 2, 4, 5, 9, 3]          # étals de la région -> lieux de la foule (crowd.gd)

var region: Region
var centre := Vector3.ZERO
var reach := 520.0
var roads := Roads.new()
var lane_key := PackedInt64Array()
var link_key := PackedInt64Array()
var done := false
var _todo: Array[Vector2i] = []
var _st: Array = []                  # rues : [points 3D, abscisses, longueur, classe, drapeaux, demi-largeur, nom, nœud a, nœud b, clé]
var _at := {}                        # nœud -> [[rue, bout], ...]
var _cut: Array = []                 # rue -> [retrait au début, retrait à la fin]
var _lanes: Array = []               # rue -> [[voies aller], [voies retour]]
var _walks: Array = []               # rue -> [[nœud gauche, nœud droit] au début, idem à la fin] ou []
var _nodes: Array = []
var _names := {}
var _phase := 0
var _i := 0
var _brt := {}
var _conf: Array = []
var _next: Array = []
var _cross: Array = []               # voie -> [[s, passage], ...]
var _adj: Array = []
var _spots: Array = []
var _bus: Array = []


func _init(r: Region, c: Vector3) -> void:
	region = r
	centre = c
	var n := ceili(reach / Region.SEC)
	var o := r.sec_of(c)
	for i in range(o.x - n, o.x + n + 1):
		for j in range(o.y - n, o.y + n + 1):
			if i >= 0 and j >= 0 and i < r.nx and j < r.ny and r.sec_dist(Vector2i(i, j), c) < reach:
				_todo.append(Vector2i(i, j))
	roads.lane_first = PackedInt32Array([0])
	roads.ped_first = PackedInt32Array([0])


## Lecture des secteurs : sur le fil principal, un par appel. Rend vrai quand tout est lu.
func gather() -> bool:
	if _todo.is_empty():
		return true
	var id: Vector2i = _todo.pop_back()
	var k := 0
	for s: Array in region.streets(id):
		k += 1
		if s[1] == 12 or s[2] & 8 or (s[0] as PackedVector3Array).size() < 2:
			continue
		_st.append([s[0], null, 0.0, s[1], s[2], s[3] * 0.5, s[4], s[5] & 0xfffff, s[6] & 0xfffff, ((id.y * region.nx + id.x) * 2048 + k) * 16, s[7]])
	var d := region.ints(id)
	if not d.is_empty():
		var ox := region.west + id.x * 256.0
		var oz := -(region.south + id.y * 256.0)
		var o := 10 + d[5] + d[6] + d[2] * 2
		for e in d[3]:
			var q := d[o]
			var w := d[o + 1]
			var up := d[o + 2] * 0.01
			o += 3
			if w & 15 in [Region.STALL, Region.STOP]:
				var x := ox + (q & 0xffff) * 0.02 - 400.0
				var z := oz - (((q >> 16) & 0xffff) * 0.02 - 400.0)
				var g := [STALLS[((w >> 14) & 255) % 7] if w & 15 == Region.STALL else 7, Vector3(x, region.h(x, z) + up, z), ((w >> 4) & 1023) / 1023.0 * TAU]
				_spots.append(g)
	return false


## Tout le reste. budget en microsecondes ; 0 : d'une traite.
func step(budget := 0) -> bool:
	var t := Time.get_ticks_usec()
	while not done:
		match _phase:
			0: _prepare()
			1:
				if _i < _st.size():
					_street(_i)
					_i += 1

				else:
					_nodes = _at.keys()
					_i = 0
					_phase = 2
			2:
				if _i < _nodes.size():
					_junction(_nodes[_i])
					_i += 1
				else:
					_i = 0
					_phase = 3
			3: _finish()
			4:
				roads.build_grid(true)
				done = true
		if budget > 0 and Time.get_ticks_usec() - t > budget:
			return done
	return true




func _prepare() -> void:
	for l: Dictionary in region.head.lignes:
		if l.nom == "BRT":
			for q: Array in l.p:
				if absf(q[0] - centre.x) < reach + 300.0 and absf(-q[1] - centre.z) < reach + 300.0:
					_brt[Vector2i(floori(q[0] / 8.0), floori(-q[1] / 8.0))] = Vector3(q[0], 0, -q[1])
	for i in _st.size():
		var s: Array = _st[i]
		for e in 2:
			var n: int = s[7 + e]
			if not _at.has(n):
				_at[n] = []
			_at[n].append([i, e])
		var raw: PackedVector3Array = s[0]
		var p := PackedVector3Array()
		var acc := PackedFloat32Array()
		var tot := 0.0
		for k in raw.size():
			if k > 0:
				var l := raw[k].distance_to(raw[k - 1])
				var parts := ceili(l / 9.0)
				for q in range(1, parts):
					p.append(raw[k - 1].lerp(raw[k], float(q) / parts))
					acc.append(tot + l * q / parts)
				tot += l
			p.append(raw[k])
			acc.append(tot)
		var ua: float = (s[10] & 0xffff) * 0.01
		var ub: float = ((s[10] >> 16) & 0xffff) * 0.01
		var ya := region.h(p[0].x, p[0].z) + ua
		var yb := region.h(p[-1].x, p[-1].z) + ub
		for k in p.size():
			var g := region.h(p[k].x, p[k].z)
			if ua + ub > 0.05:
				g = maxf(g, lerpf(ya, yb, acc[k] / maxf(tot, 0.01)))
			p[k].y = g + 0.055
		s[0] = p
		s[1] = acc
		s[2] = tot
	_cut.resize(_st.size())
	_lanes.resize(_st.size())
	_walks.resize(_st.size())
	for i in _st.size():
		_cut[i] = [0.0, 0.0]
		_lanes[i] = [[], []]
		_walks[i] = []
	for n: int in _at:
		var ends := []
		for q: Array in _at[n]:
			if _drives(q[0]):
				ends.append([q[0], q[1], _out(q[0], q[1]), _st[q[0]][5]])
		for a: Array in ends:
			var c := 0.0 if ends.size() == 1 else 0.6
			for b: Array in ends:
				if b == a:
					continue
				var sin_ := absf(a[2].x * b[2].z - a[2].z * b[2].x)
				if ends.size() == 2 and a[2].dot(b[2]) < -0.9:
					continue
				if a[2].dot(b[2]) < -0.93:
					c = maxf(c, 1.0)
					continue
				c = maxf(c, b[3] / maxf(sin_, 0.5) + 1.3)
			_cut[a[0]][a[1]] = minf(c, _st[a[0]][2] * 0.38)
	_phase = 1


func _drives(i: int) -> bool:
	return _st[i][3] <= 8


## Direction horizontale qui s'éloigne du carrefour.
func _out(i: int, end: int) -> Vector3:
	var p: PackedVector3Array = _st[i][0]
	var d := p[1] - p[0] if end == 0 else p[-2] - p[-1]
	d.y = 0.0
	return d.normalized()


## Portion décalée d'une rue : de s0 à s1, à « off » mètres sur la droite du sens aller ; flip : sens retour.
func _offset(i: int, s0: float, s1: float, off: float, flip := false) -> PackedVector3Array:
	var p: PackedVector3Array = _st[i][0]
	var acc: PackedFloat32Array = _st[i][1]
	var o := PackedVector3Array()
	var k := 0
	while k < p.size() - 2 and acc[k + 1] <= s0:
		k += 1
	var put := func(q: Vector3, e: int) -> void:
		var d := p[e + 1] - p[e]
		var t := Vector3(d.x, 0, d.z).normalized()
		if e > 0 and absf(q.x - p[e].x) + absf(q.z - p[e].z) < 0.001:
			var b := p[e] - p[e - 1]
			t = (t + Vector3(b.x, 0, b.z).normalized()).normalized()
		o.append(q + Vector3(-t.z, 0, t.x) * off)
	put.call(p[k].lerp(p[k + 1], clampf((s0 - acc[k]) / maxf(acc[k + 1] - acc[k], 0.001), 0.0, 1.0)), k)
	while k < p.size() - 2 and acc[k + 1] < s1 - 0.05:
		k += 1
		if acc[k] > s0 + 0.05:
			put.call(p[k], k)
	var q := p[k].lerp(p[k + 1], clampf((s1 - acc[k]) / maxf(acc[k + 1] - acc[k], 0.001), 0.0, 1.0))
	var d := p[k + 1] - p[k]
	var t := Vector3(d.x, 0, d.z).normalized()
	o.append(q + Vector3(-t.z, 0, t.x) * off)
	if flip:
		o.reverse()
	return o


func _lane(p: PackedVector3Array, kind: int, speed: float, rank: int, turn: int, name_: int, key: int) -> int:
	var r := roads
	var id := r.lane_len.size()
	var s := 0.0
	for k in p.size():
		if k > 0:
			s += p[k].distance_to(p[k - 1])
		r.lane_pts.append(p[k])
		r.lane_acc.append(s)
	r.lane_first.append(r.lane_pts.size())
	r.lane_len.append(s)
	r.speed.append(speed)
	r.kind.append(kind)
	r.turn.append(turn)
	r.rank.append(rank)
	r.node.append(0)
	r.phase.append(-1)
	r.open.append(1)
	r.name_id.append(name_)
	lane_key.append(key)
	_next.append(PackedInt32Array())
	_conf.append({})
	_cross.append([])
	return id


func _walk(p: PackedVector3Array, a: int, b: int, kind: int, room: float, key: int) -> int:
	var r := roads
	var id := r.ped_len.size()
	var s := 0.0
	for k in p.size():
		if k > 0:
			s += p[k].distance_to(p[k - 1])
		r.ped_pts.append(p[k])
		r.ped_acc.append(s)
		r.ped_room.append(room)
		r.ped_room.append(room)
	r.ped_first.append(r.ped_pts.size())
	r.ped_len.append(s)
	r.ped_a.append(a)
	r.ped_b.append(b)
	r.ped_kind.append(kind)
	r.ped_block.append(0)
	link_key.append(key)
	_adj[a].append(id)
	_adj[b].append(id)
	return id


func _stop(p: Vector3) -> int:
	roads.ped_pos.append(p)
	_adj.append([])
	return roads.ped_pos.size() - 1


func _street(i: int) -> void:
	var s: Array = _st[i]
	var cls: int = s[3]
	var fl: int = s[4]
	var half: float = s[5]
	var len_: float = s[2]
	var key: int = s[9]
	var c: Array = _cut[i]
	var paved := fl & 4 > 0
	if not _names.has(s[6]):
		_names[s[6]] = _names.size()
		roads.names.append(s[6])
	# voies
	var one := fl & 1 > 0
	var run: bool = cls <= 7 and (half >= (1.6 if one else 2.4)) and len_ - c[0] - c[1] > 2.0
	if run and not _brt.is_empty() and cls <= 6:                  # la chaussée du BRT n'est qu'aux bus du BRT
		var p: PackedVector3Array = s[0]
		var m := p[p.size() / 2]
		var d := p[p.size() / 2] - p[p.size() / 2 - 1]
		var f := Vector2i(floori(m.x / 8.0), floori(m.z / 8.0))
		for a in range(-1, 2):
			for b in range(-1, 2):
				var q: Variant = _brt.get(f + Vector2i(a, b))
				if q != null and Vector2(q.x - m.x, q.z - m.z).length() < 5.5:
					run = false
	if run:
		var sp: float = SPEED[cls] * (1.0 if paved else 0.72) * (0.7 if fl & 16 else 1.0)
		if one:
			var n := clampi(int(half * 2.0 / 3.2), 1, 3)
			for k in n:
				var w := half * 2.0 / n
				_lanes[i][0].append(_lane(_offset(i, c[0], len_ - c[1], half - (k + 0.5) * w), 0, sp, RANK[cls], 0, _names[s[6]], key + k))
		else:
			var n := clampi(int(half / 3.0), 1, 2)
			for k in n:
				var w := half / n
				_lanes[i][0].append(_lane(_offset(i, c[0], len_ - c[1], half - (k + 0.5) * w), 0, sp, RANK[cls], 0, _names[s[6]], key + k))
				_lanes[i][1].append(_lane(_offset(i, c[0], len_ - c[1], -(half - (k + 0.5) * w), true), 0, sp, RANK[cls], 0, _names[s[6]], key + 4 + k))
	# trottoirs, bas-côtés et sentiers
	if cls == 0 or fl & 16 or s[10] != 0 and cls <= 2:
		return
	if cls >= 8:
		var a := _stop(s[0][0])
		var b := _stop(s[0][-1])
		_walks[i] = [[a, a], [b, b]]
		_walk(s[0], a, b, 0, clampf(half - 0.3, 0.25, 2.0), key)
		return
	var side := half + (1.15 if cls < 5 else 0.8) if paved and cls >= 1 and cls <= 5 else maxf(half - 0.5, 0.5)
	var room := 0.85 if paved and cls < 5 and cls > 0 else 0.45
	var e0 := minf(c[0] + 1.9, len_ * 0.45)
	var e1 := maxf(len_ - c[1] - 1.9, len_ * 0.55)
	var R := _offset(i, e0, e1, side)
	var L := _offset(i, e0, e1, -side)
	if paved and cls <= 5:
		for q in R.size():
			R[q].y -= 0.03
		for q in L.size():
			L[q].y -= 0.03
	var ra := _stop(R[0])
	var rb := _stop(R[-1])
	var la := _stop(L[0])
	var lb := _stop(L[-1])
	_walks[i] = [[ra, la], [lb, rb]]                                # vu du carrefour, en s'éloignant : [droite, gauche]
	_walk(R, ra, rb, 0, room, key + 8)
	_walk(L, la, lb, 0, room, key + 9)
	if len_ > 16.0:                                                 # traversées aux deux bouts
		for e in 2:
			var ends: Array = _at[s[7 + e]]
			if ends.size() < 3:
				continue
			var a: int = [la, rb][e]
			var b: int = [ra, lb][e]
			var A := roads.ped_pos[a]
			var B := roads.ped_pos[b]
			var w := _walk(PackedVector3Array([A, (A + B) * 0.5, B]), a, b, 1 if paved and cls <= 4 else 2, 0.5, key + 10 + e)
			for l: int in _lanes[i][0]:
				_cross[l].append([1.9 if e == 0 else maxf(roads.lane_len[l] - 1.9, 0.0), w])
			for l: int in _lanes[i][1]:
				_cross[l].append([maxf(roads.lane_len[l] - 1.9, 0.0) if e == 0 else 1.9, w])


func _junction(n: int) -> void:
	var ends: Array = _at[n]
	# trottoirs : d'une rue à la suivante, en tournant autour du carrefour
	var ring := []
	for q: Array in ends:
		var o := _out(q[0], q[1])
		ring.append([atan2(o.z, o.x), q[0], q[1]])
	ring.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	if ring.size() > 1:
		for k in ring.size():
			var a: Array = ring[k]
			var b: Array = ring[(k + 1) % ring.size()]
			if _walks[a[1]].is_empty() or _walks[b[1]].is_empty() or ring.size() == 2 and k == 1 and _walks[a[1]][a[2]][0] == _walks[a[1]][a[2]][1] and _walks[b[1]][b[2]][0] == _walks[b[1]][b[2]][1]:
				continue
			var u: int = _walks[a[1]][a[2]][0]                       # l'angle croît vers la droite : côté droit de a, côté gauche de b
			var w: int = _walks[b[1]][b[2]][1]
			if u == w:
				continue
			var A := roads.ped_pos[u]
			var B := roads.ped_pos[w]
			_walk(PackedVector3Array([A, (A + B) * 0.5, B]), u, w, 0, 0.3, (int(_st[a[1]][9]) + 12 + a[2]) << 2)
	elif not _walks[ring[0][1]].is_empty():
		var q: Array = _walks[ring[0][1]][ring[0][2]]
		if q[0] != q[1]:
			_walk(PackedVector3Array([roads.ped_pos[q[0]], roads.ped_pos[q[1]]]), q[0], q[1], 0, 0.3, (int(_st[ring[0][1]][9]) + 14 + ring[0][2]) << 2)
	# mouvements des voitures
	var made := PackedInt32Array()
	var from := PackedInt32Array()
	for a: Array in ends:
		var ins: Array = _lanes[a[0]][0 if a[1] == 1 else 1]
		if ins.is_empty():
			continue
		var da := -_out(a[0], a[1])
		for b: Array in ends:
			var outs: Array = _lanes[b[0]][0 if b[1] == 0 else 1]
			if outs.is_empty():
				continue
			var same: bool = a[0] == b[0]
			if same and ends.any(func(q: Array) -> bool: return q[0] != a[0] and not (_lanes[q[0]][0 if q[1] == 0 else 1] as Array).is_empty()):
				continue
			var db := _out(b[0], b[1])
			var ang := atan2(da.x * db.z - da.z * db.x, da.dot(db))            # positif : vers la droite
			if not same and absf(ang) > 2.75:
				continue
			var turn := 0 if absf(ang) < 0.6 else (2 if ang > 0.0 else 1)
			for x in ins.size():                                                # voie 0 : la plus à droite
				if ins.size() > 1 and (turn == 2 and x > 0 or turn == 1 and x < ins.size() - 1):
					continue
				var y := mini(x, outs.size() - 1)
				if turn == 1:
					y = outs.size() - 1
				var p := _curve(ins[x], outs[y], same)
				var long := 0.0
				for k in range(1, p.size()):
					long += p[k].distance_to(p[k - 1])
				if long < 0.05:
					p[-1] += da * 0.1
				var rad := long / maxf(absf(ang), 0.1)
				var sp := minf(minf(roads.speed[ins[x]], roads.speed[outs[y]]), clampf(sqrt(rad * 2.4), 2.6, 22.0)) if not same else 2.4
				var l := _lane(p, 1, sp, mini(roads.rank[ins[x]], 3), turn, -1, (lane_key[ins[x]] << 31) | (lane_key[outs[y]] & 0x7fffffff))
				_next[ins[x]].append(l)
				_next[l].append(outs[y])
				made.append(l)
				from.append(ins[x])
	if made.size() > 1 and made.size() < 90:
		var boxes := []
		for l in made:
			var a := roads.lane_first[l]
			var bb := AABB(roads.lane_pts[a], Vector3.ZERO)
			for k in range(a, roads.lane_first[l + 1]):
				bb = bb.expand(roads.lane_pts[k])
			boxes.append(bb.grow(1.1))
		for i in made.size():
			for j in range(i + 1, made.size()):
				if from[i] == from[j] or not (boxes[i] as AABB).intersects(boxes[j]):
					continue
				if _next[made[i]][0] == _next[made[j]][0] or _meet(made[i], made[j]):
					_conf[made[i]][made[j]] = true
					_conf[made[j]][made[i]] = true


func _meet(a: int, b: int) -> bool:
	var r := roads
	for i in range(r.lane_first[a], r.lane_first[a + 1]):
		var p := r.lane_pts[i]
		for j in range(r.lane_first[b], r.lane_first[b + 1]):
			var q := r.lane_pts[j]
			if (p.x - q.x) * (p.x - q.x) + (p.z - q.z) * (p.z - q.z) < 4.4:
				return true
	return false


func _curve(a: int, b: int, back: bool) -> PackedVector3Array:
	var r := roads
	var ia := r.lane_first[a + 1] - 1
	var ib := r.lane_first[b]
	var p := r.lane_pts[ia]
	var q := r.lane_pts[ib]
	var da := (p - r.lane_pts[ia - 1]).normalized()
	var db := (r.lane_pts[ib + 1] - q).normalized()
	var d := p.distance_to(q)
	var n := clampi(int(d / 2.0) + 2, 2, 9)
	var k := d * (0.39 if not back else 1.1)
	var o := PackedVector3Array()
	for i in n:
		var t := float(i) / (n - 1)
		o.append(p.bezier_interpolate(p + da * k, q - db * k, q, t))
	return o


func _finish() -> void:
	var r := roads
	r.next_first = PackedInt32Array([0])
	r.conf_first = PackedInt32Array([0])
	r.cross_first = PackedInt32Array([0])
	for l in r.lane_len.size():
		r.next_id.append_array(_next[l])
		r.next_first.append(r.next_id.size())
		r.conf_id.append_array(PackedInt32Array(_conf[l].keys()))
		r.conf_first.append(r.conf_id.size())
		for q: Array in _cross[l]:
			r.cross_s.append(q[0])
			r.cross_id.append(q[1])
		r.cross_first.append(r.cross_id.size())
	r.adj_first = PackedInt32Array([0])
	for a: Array in _adj:
		r.adj_id.append_array(PackedInt32Array(a))
		r.adj_first.append(r.adj_id.size())
	r.ring.resize(r.lane_len.size())
	r.ring_len = PackedFloat32Array([0.0])
	for s: Array in _spots:
		r.spot_kind.append(s[0])
		r.spot_pos.append(s[1])
		r.spot_rot.append(s[2])
	_phase = 4
