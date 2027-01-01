class_name Route
extends RefCounted
## Itinéraires : à pied par les trottoirs et passages, en voiture par les voies et leurs sens uniques.

var roads: Roads
var _foot := AStar3D.new()
var _road := AStar3D.new()
var clear := Callable()             # clear(a, b) -> bool : peut-on aller tout droit de a à b sans rencontrer de mur ?


func _init(r: Roads) -> void:
	roads = r
	for i in r.ped_pos.size():
		_foot.add_point(i, r.ped_pos[i])
	var root := PackedInt32Array(range(r.ped_pos.size()))
	var top := func(i: int) -> int:
		while root[i] != i:
			i = root[i]
		return i
	for pass_ in 2:                         # un passage obstrué ne sert que s'il n'y a aucun autre chemin
		for l in r.ped_len.size():
			var a := r.ped_a[l]
			var b := r.ped_b[l]
			if a == b or a < 0 or b < 0 or r.blocked(l) != (pass_ == 1):
				continue
			var x: int = top.call(a)
			var y: int = top.call(b)
			if pass_ == 1 and x == y:
				continue
			root[x] = y
			_foot.connect_points(a, b)
	for l in r.lane_len.size():
		var tight := maxf(0.0, _bend(l) - 1.25) if r.kind[l] == 1 else 0.0          # un virage en équerre se prend mal : on préfère un détour
		_road.add_point(l, r.at(l, r.lane_len[l] * 0.5), (1.0 + tight * 14.0) if r.open[l] else 6.0)
	for l in r.lane_len.size():
		for n in r.nexts(l):
			if n != l:
				_road.connect_points(l, n, false)


## Plus fort changement de cap d'une voie sur cinq mètres, en radians.
func _bend(l: int) -> float:
	var m := 0.0
	var s := 0.0
	while s < roads.lane_len[l] - 1.0:
		var a := roads.dir(l, s)
		var b := roads.dir(l, minf(s + 5.0, roads.lane_len[l] - 0.05))
		m = maxf(m, absf(Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z))))
		s += 1.0
	return m


func _link_between(a: int, b: int) -> int:
	var best := -1
	for i in range(roads.adj_first[a], roads.adj_first[a + 1]):
		var l := roads.adj_id[i]
		if (roads.ped_a[l] == a and roads.ped_b[l] == b) or (roads.ped_a[l] == b and roads.ped_b[l] == a):
			if best < 0 or roads.ped_len[l] < roads.ped_len[best]:
				best = l
	return best


## Points à suivre à pied, du départ à l'arrivée.
func walk(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array([from])
	if from.distance_to(to) < 14.0:
		out.append(to)
		return out
	var a := _way_out(from)
	var b := roads.nearest_link(to, 60.0)
	if a[0] < 0 or b[0] < 0:
		out.append(to)
		return out
	if a[0] == b[0]:
		_part(out, a[0], a[1], b[1])
		out.append(to)
		return out
	# essaie les deux bouts de chaque lien et garde le trajet le plus court
	var best := INF
	var ids: PackedInt64Array
	for x: int in [roads.ped_a[a[0]], roads.ped_b[a[0]]]:
		for y: int in [roads.ped_a[b[0]], roads.ped_b[b[0]]]:
			var p := _foot.get_id_path(x, y)
			if p.is_empty():
				continue
			var d: float = (a[1] if x == roads.ped_a[a[0]] else roads.ped_len[a[0]] - a[1]) + (b[1] if y == roads.ped_a[b[0]] else roads.ped_len[b[0]] - b[1])
			for i in p.size() - 1:
				d += roads.ped_pos[p[i]].distance_to(roads.ped_pos[p[i + 1]])
			if d < best:
				best = d
				ids = p
	if ids.is_empty():
		out.append(to)
		return out
	_part(out, a[0], a[1], 0.0 if ids[0] == roads.ped_a[a[0]] else roads.ped_len[a[0]])
	for i in ids.size() - 1:
		var l := _link_between(ids[i], ids[i + 1])
		if l < 0:
			out.append(roads.ped_pos[ids[i + 1]])
		elif roads.ped_a[l] == ids[i]:
			_part(out, l, 0.0, roads.ped_len[l])
		else:
			_part(out, l, roads.ped_len[l], 0.0)
	_part(out, b[0], 0.0 if ids[-1] == roads.ped_a[b[0]] else roads.ped_len[b[0]], b[1])
	out.append(to)
	return out


## Trottoir de départ : le plus proche, sauf si un mur l'en sépare (cour fermée) ; alors le plus proche en vue.
func _way_out(p: Vector3) -> Array:
	var a := roads.nearest_link(p, 60.0)
	if a[0] < 0 or a[2] < 1.5 or not clear.is_valid() or clear.call(p, roads.ped_at(a[0], a[1])):
		return a
	var L := []
	for l in roads.links_near(p, 45.0):
		if roads.blocked(l):
			continue
		var s := 0.0
		while s <= roads.ped_len[l]:
			var d := p.distance_to(roads.ped_at(l, s))
			if d < 60.0:
				L.append([d, l, s])
			s += 3.0
	L.sort()
	for c: Array in L.slice(0, 260):
		if clear.call(p, roads.ped_at(c[1], c[2])):
			return [c[1], c[2], c[0]]
	return a


func _part(out: PackedVector3Array, l: int, s0: float, s1: float) -> void:
	var lo := minf(s0, s1)
	var hi := maxf(s0, s1)
	var mid: Array[Vector3] = []
	for i in range(roads.ped_first[l], roads.ped_first[l + 1]):
		if roads.ped_acc[i] > lo + 0.3 and roads.ped_acc[i] < hi - 0.3:
			mid.append(roads.ped_pts[i])
	if s1 < s0:
		mid.reverse()
	out.append(roads.ped_at(l, s0))
	for p in mid:
		out.append(p)
	out.append(roads.ped_at(l, s1))


## Points à suivre au volant. « facing » : direction du véhicule, pour partir dans le bon sens.
func drive(from: Vector3, to: Vector3, facing := Vector3.ZERO) -> PackedVector3Array:
	var out := PackedVector3Array([from])
	var ends := _lanes_for(to, Vector3.ZERO)
	var exact := ends.filter(func(q: Array) -> bool: return q[2] < 4.5)          # un arrêt précis : on y va vraiment, quitte à faire le tour
	var found := _link(from, facing, exact) if exact.size() > 0 and exact.size() < ends.size() else []
	if found.is_empty():
		found = _link(from, facing, ends)
	if found.is_empty():
		return walk(from, to)
	var ids: PackedInt64Array = found[0]
	for i in ids.size():
		var l := int(ids[i])
		_lane(out, l, found[1][1] if i == 0 else 0.0, found[2][1] if i == ids.size() - 1 else roads.lane_len[l])
	return out


## Meilleur enchaînement de voies jusqu'à l'une des arrivées : [voies, départ, arrivée], vide si aucun.
func _link(from: Vector3, facing: Vector3, ends: Array) -> Array:
	var best := INF
	var ids: PackedInt64Array
	var st := []
	var en := []
	for a: Array in _lanes_for(from, facing):
		for b: Array in ends:
			if a[0] == b[0] and b[1] > a[1]:
				var g: float = b[1] - a[1] + a[2] * 3.0 + b[2] * 3.0
				if g < best:
					best = g
					st = a
					en = b
					ids = PackedInt64Array([a[0]])
				continue
			var p := _road.get_id_path(a[0], b[0])
			if p.is_empty() or a[0] == b[0]:
				continue
			var d: float = roads.lane_len[a[0]] - a[1] + b[1] + a[2] * 3.0 + b[2] * 3.0
			for k in range(1, p.size() - 1):
				d += roads.lane_len[p[k]] * (1.0 if roads.open[p[k]] else 2.0)
			if d < best:
				best = d
				st = a
				en = b
				ids = p
	return [] if ids.is_empty() else [ids, st, en]


func _lane(out: PackedVector3Array, l: int, s0: float, s1: float) -> void:
	out.append(roads.at(l, s0))
	for i in range(roads.lane_first[l], roads.lane_first[l + 1]):
		if roads.lane_acc[i] > s0 + 0.3 and roads.lane_acc[i] < s1 - 0.3:
			out.append(roads.lane_pts[i])
	out.append(roads.at(l, s1))


## Voies candidates autour d'un point : [voie, distance le long, écart pondéré], les meilleures d'abord.
func _lanes_for(p: Vector3, f: Vector3) -> Array:
	var c := []
	for r: float in [30.0, 80.0]:
		for l in roads.lanes_near(p, r):
			if not roads.main[l] & (1 if f == Vector3.ZERO else 2) or (roads.kind[l] == 1 and f == Vector3.ZERO):
				continue
			var q := roads._near(roads.lane_pts, roads.lane_acc, roads.lane_first[l], roads.lane_first[l + 1], p)
			if q.y > r:
				continue
			var d := q.y + (0.0 if roads.open[l] else 6.0)
			if f != Vector3.ZERO:
				d += (1.0 - roads.dir(l, q.x).dot(f)) * 7.0
			c.append([l, q.x, d])
		if c.size() > 2:
			break
	if f != Vector3.ZERO:                          # déjà sur une voie : on y reste ; un demi-tour coûte cher
		var on := []
		for q: Array in c:
			var along_ := roads.dir(q[0], q[1]).dot(f)
			var off := roads.at(q[0], q[1])
			var y := Vector2(off.x - p.x, off.z - p.z).length()
			if y < 3.4 and along_ > 0.35:
				on.append(q)
			elif y < 9.0 and along_ < -0.5 and roads.kind[q[0]] == 0:
				on.append([q[0], q[1], q[2] + 45.0])
		if on.any(func(q: Array) -> bool: return q[2] < 40.0):
			c = on
	c.sort_custom(func(a: Array, b: Array) -> bool: return a[2] < b[2])
	return c.slice(0, 5)


static func length(p: PackedVector3Array) -> float:
	var d := 0.0
	for i in p.size() - 1:
		d += p[i].distance_to(p[i + 1])
	return d


## Projette un point sur le trajet : [indice du segment, distance au trajet, distance restante].
static func along(p: PackedVector3Array, at: Vector3) -> Array:
	var best := [0, INF, 0.0]
	var where := 0.0
	var acc := 0.0
	for i in p.size() - 1:
		var a := Vector2(p[i].x, p[i].z)
		var b := Vector2(p[i + 1].x, p[i + 1].z)
		var q := Geometry2D.get_closest_point_to_segment(Vector2(at.x, at.z), a, b)
		var d := q.distance_to(Vector2(at.x, at.z))
		if d < best[1]:
			best[0] = i
			best[1] = d
			where = acc + a.distance_to(q)
		acc += a.distance_to(b)
	best[2] = acc - where
	return best
