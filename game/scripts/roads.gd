class_name Roads
extends Resource
## Réseau de voies et de trottoirs, en tableaux compacts. Coordonnées du monde.

@export var lane_first: PackedInt32Array
@export var lane_pts: PackedVector3Array
@export var lane_acc: PackedFloat32Array
@export var lane_len: PackedFloat32Array
@export var speed: PackedFloat32Array
@export var kind: PackedInt32Array            # 0 voie, 1 mouvement dans un carrefour
@export var turn: PackedInt32Array            # 0 tout droit, 1 gauche, 2 droite
@export var rank: PackedInt32Array            # 3 grande avenue ... 1 rue
@export var node: PackedInt32Array
@export var phase: PackedInt32Array           # phase du feu en bout de voie, -1 sans feu
@export var open: PackedInt32Array            # 0 : ruelle trop étroite pour la circulation automatique
@export var next_first: PackedInt32Array
@export var next_id: PackedInt32Array
@export var conf_first: PackedInt32Array
@export var conf_id: PackedInt32Array
@export var cross_first: PackedInt32Array     # passages piétons croisés par chaque voie
@export var cross_s: PackedFloat32Array
@export var cross_id: PackedInt32Array
@export var name_id: PackedInt32Array
@export var names: PackedStringArray
@export var stop_lane: PackedInt32Array
@export var stop_s: PackedFloat32Array
@export var stop_pos: PackedVector3Array
@export var stop_names: PackedStringArray
@export var ped_first: PackedInt32Array
@export var ped_pts: PackedVector3Array
@export var ped_acc: PackedFloat32Array
@export var ped_len: PackedFloat32Array
@export var ped_room: PackedFloat32Array     # place libre à gauche puis à droite, par point
@export var ped_block: PackedByteArray       # 1 : passage réellement obstrué, à éviter
@export var ped_a: PackedInt32Array
@export var ped_b: PackedInt32Array
@export var ped_kind: PackedInt32Array        # 0 trottoir, 1 passage piéton, 2 traversée sans marquage, 3 place
@export var ped_pos: PackedVector3Array
@export var adj_first: PackedInt32Array
@export var adj_id: PackedInt32Array
@export var spot_kind: PackedInt32Array       # banc, fruits, tissus, natte, café Touba, kiosque, table, abribus, (groupe), cantine : voir l'énumération de crowd.gd
@export var spot_pos: PackedVector3Array
@export var spot_rot: PackedFloat32Array
@export var sig_pos: PackedVector3Array
@export var sig_rot: PackedFloat32Array
@export var sig_node: PackedInt32Array
@export var sig_phase: PackedInt32Array
@export var node_pos: PackedVector3Array

var _grid := {}
var _pgrid := {}
const CELL := 48.0


## Point d'une voie à la distance s ; « hint » est l'indice de segment gardé par l'appelant.
func at(l: int, s: float) -> Vector3:
	var a := lane_first[l]
	var b := lane_first[l + 1] - 1
	var i := seg(l, s)
	if i >= b:
		return lane_pts[b]
	var s0 := lane_acc[i]
	var d := lane_acc[i + 1] - s0
	return lane_pts[i].lerp(lane_pts[i + 1], clampf((s - s0) / d, 0.0, 1.0) if d > 0.0001 else 0.0)


func seg(l: int, s: float) -> int:
	var lo := lane_first[l]
	var hi := lane_first[l + 1] - 1
	while hi - lo > 1:
		var m := (lo + hi) >> 1
		if lane_acc[m] <= s:
			lo = m
		else:
			hi = m
	return lo


func dir(l: int, s: float) -> Vector3:
	var i := seg(l, s)
	return (lane_pts[mini(i + 1, lane_first[l + 1] - 1)] - lane_pts[i]).normalized()


func ped_at(l: int, s: float) -> Vector3:
	var lo := ped_first[l]
	var hi := ped_first[l + 1] - 1
	while hi - lo > 1:
		var m := (lo + hi) >> 1
		if ped_acc[m] <= s:
			lo = m
		else:
			hi = m
	var d := ped_acc[hi] - ped_acc[lo]
	return ped_pts[lo].lerp(ped_pts[hi], clampf((s - ped_acc[lo]) / d, 0.0, 1.0) if d > 0.0001 else 0.0)


func blocked(l: int) -> bool:
	return l < ped_block.size() and ped_block[l] == 1


func nexts(l: int) -> PackedInt32Array:
	return next_id.slice(next_first[l], next_first[l + 1])


## Liens avec le grand réseau, par voie : bit 1, on peut y arriver ; bit 2, on peut en repartir. 0 : bout de rue isolé, jamais utilisé par le guidage.
var main := PackedByteArray()

func _find_main() -> void:
	var n := lane_len.size()
	var into: Array[PackedInt32Array] = []
	into.resize(n)
	for l in n:
		into[l] = PackedInt32Array()
	for l in n:
		for k in range(next_first[l], next_first[l + 1]):
			into[next_id[k]].append(l)
	var best := 0
	var seen := PackedByteArray()
	seen.resize(n)
	for seed_ in n:
		if seen[seed_] or kind[seed_] != 0:
			continue
		var go := PackedByteArray()
		var back := PackedByteArray()
		go.resize(n)
		back.resize(n)
		var st := PackedInt32Array([seed_])
		go[seed_] = 1
		while not st.is_empty():
			var l := st[st.size() - 1]
			st.resize(st.size() - 1)
			for k in range(next_first[l], next_first[l + 1]):
				if not go[next_id[k]]:
					go[next_id[k]] = 1
					st.append(next_id[k])
		st = PackedInt32Array([seed_])
		back[seed_] = 1
		while not st.is_empty():
			var l := st[st.size() - 1]
			st.resize(st.size() - 1)
			for k in into[l]:
				if not back[k]:
					back[k] = 1
					st.append(k)
		var c := 0
		for l in n:
			if go[l] and back[l]:
				c += 1
				seen[l] = 1
			go[l] = go[l] | (back[l] << 1)
		if c > best:
			best = c
			main = go
		if best * 3 > n:
			break


func build_grid() -> void:
	_find_main()
	for l in lane_len.size():
		if kind[l] == 0:
			var s := 0.0
			while s < lane_len[l]:
				var k := _cell(at(l, s))
				if not _grid.has(k):
					_grid[k] = PackedInt32Array()
				if not (l in _grid[k]):
					_grid[k].append(l)
				s += CELL * 0.4
	for l in ped_len.size():
		var s := 0.0
		while s <= ped_len[l]:
			var k := _cell(ped_at(l, s))
			if not _pgrid.has(k):
				_pgrid[k] = PackedInt32Array()
			if not (l in _pgrid[k]):
				_pgrid[k].append(l)
			s += maxf(minf(CELL * 0.4, ped_len[l] * 0.5), 0.5)


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(int(floor(p.x / CELL)), int(floor(p.z / CELL)))


func _around(g: Dictionary, p: Vector3, r: float) -> PackedInt32Array:
	var o := {}
	var a := _cell(p - Vector3(r, 0, r))
	var b := _cell(p + Vector3(r, 0, r))
	for i in range(a.x, b.x + 1):
		for j in range(a.y, b.y + 1):
			for l: int in g.get(Vector2i(i, j), PackedInt32Array()):
				o[l] = true
	return PackedInt32Array(o.keys())


func lanes_near(p: Vector3, r: float) -> PackedInt32Array:
	return _around(_grid, p, r)


func links_near(p: Vector3, r: float) -> PackedInt32Array:
	return _around(_pgrid, p, r)


## Voie la plus proche : [voie, distance le long, écart].
func nearest_lane(p: Vector3, r := 40.0, connected := false) -> Array:
	var best := [-1, 0.0, 1e9]
	for l in lanes_near(p, r):
		if connected and not main[l] & 1:
			continue
		var q := _near(lane_pts, lane_acc, lane_first[l], lane_first[l + 1], p)
		if q.y < best[2]:
			best = [l, q.x, q.y]
	return best


## Où s'arrêter près d'un lieu : dans une vraie rue, jamais dans un carrefour, sur un passage piéton ni en bout de voie.
func halt(p: Vector3, r := 60.0) -> Array:
	var best := [-1, 0.0, 1e9]
	for l in lanes_near(p, r):
		if kind[l] != 0 or open[l] == 0 or not main[l] & 1 or lane_len[l] < 18.0:
			continue
		var s := 8.0
		while s < lane_len[l] - 9.0:
			var q := at(l, s)
			var t := dir(l, s)
			var d := q.distance_to(p)
			if d < r and _free_of_crossings(l, s, 5.5):
				if (p.x - q.x) * -t.z + (p.z - q.z) * t.x < 0.0:          # de l'autre côté de la rue : il faudrait traverser
					d += 4.0
				if d < best[2]:
					best = [l, s, d]
			s += 1.0
	return best


func _free_of_crossings(l: int, s: float, room: float) -> bool:
	for i in range(cross_first[l], cross_first[l + 1]):
		if absf(cross_s[i] - s) < room:
			return false
	return true


func nearest_link(p: Vector3, r := 40.0, only := -1) -> Array:
	var best := [-1, 0.0, 1e9]
	for l in links_near(p, r):
		if only >= 0 and ped_kind[l] != only:
			continue
		var q := _near(ped_pts, ped_acc, ped_first[l], ped_first[l + 1], p)
		if q.y < best[2]:
			best = [l, q.x, q.y]
	return best


func _near(pts: PackedVector3Array, acc: PackedFloat32Array, a: int, b: int, p: Vector3) -> Vector2:
	var bs := 0.0
	var bd := 1e18
	for i in range(a, b - 1):
		var u := pts[i]
		var ex := pts[i + 1].x - u.x
		var ez := pts[i + 1].z - u.z
		var m := ex * ex + ez * ez
		var t := clampf(((p.x - u.x) * ex + (p.z - u.z) * ez) / m, 0.0, 1.0) if m > 1e-6 else 0.0
		var dx := p.x - u.x - ex * t
		var dz := p.z - u.z - ez * t
		var d := dx * dx + dz * dz
		if d < bd:
			bd = d
			bs = acc[i] + (acc[i + 1] - acc[i]) * t
	return Vector2(bs, sqrt(bd))


func street(p: Vector3) -> String:
	var q := nearest_lane(p, 30.0)
	return names[name_id[q[0]]] if q[0] >= 0 and q[2] < 22.0 and name_id[q[0]] >= 0 else ""
