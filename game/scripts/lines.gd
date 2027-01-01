class_name Lines
extends Node3D
## Les lignes du TER et du BRT : voies, stations, trains et bus qui roulent vraiment d'un bout à l'autre et s'arrêtent partout.
## Le tracé et les arrêts viennent des données ouvertes ; le dessin des stations et les couleurs sont interprétés.

const SHOW := 1100.0
const STEP := 8.0
var world: World
var list: Array = []                 # {nom, color, p, ways, names, coaches, stops}
var mat: ShaderMaterial
var _parts := {}                     # morceau de voie ou station -> Node3D
var _models := {}
var _tick := 0.0


class Way:
	var pts := PackedVector3Array()
	var acc := PackedFloat32Array()
	var stops: Array = []              # [s, numéro de la station]
	var loop := false
	var length := 0.0

	func close() -> void:
		acc.resize(pts.size())
		for i in range(1, pts.size()):
			acc[i] = acc[i - 1] + pts[i].distance_to(pts[i - 1])
		length = acc[-1]

	func at(s: float) -> Vector3:
		if loop:
			s = fposmod(s, length)
		s = clampf(s, 0.0, length)
		var i := clampi(acc.bsearch(s) - 1, 0, pts.size() - 2)
		return pts[i].lerp(pts[i + 1], clampf((s - acc[i]) / maxf(acc[i + 1] - acc[i], 0.001), 0.0, 1.0))


class Coach:
	var kind := ""
	var line: Dictionary
	var way: Way
	var s := 0.0                       # avant du convoi
	var v := 0.0
	var wait := 0.0
	var next := 0
	var gate := 0.0                    # ouverture des portes
	var sections: Array = []           # [longueur, retrait depuis l'avant]
	var nodes: Array = []
	var skin: ShaderMaterial
	var wheels: Array = []
	var total := 0.0
	var side := 1.0
	var blocked := false
	var roll := 0.0

	func xf(i: int) -> Transform3D:
		var a := way.at(s - sections[i][1] - 1.2)
		var b := way.at(s - sections[i][1] - sections[i][0] + 1.2)
		var f := (a - b).normalized()
		return Transform3D(Basis.looking_at(-f, Vector3.UP), (a + b) * 0.5)

	func yaw() -> float:
		var f := xf(0).basis.z
		return atan2(f.x, f.z)

	func velocity() -> Vector3:
		return xf(0).basis.z * v

	func seat() -> Transform3D:
		var t := xf(1)
		return t * Transform3D(Basis.IDENTITY, Vector3(-0.55 * side, 2.35 if kind == "TER" else 1.95, 1.5))

	func open() -> bool:
		return gate > 0.8

	func door() -> Transform3D:
		var t := xf(0)
		var q := t * Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3(side * ((2.85 if kind == "TER" else 2.55) * 0.5 + 0.9), 0.45, 0.0))
		return q

	func line_name() -> String:
		return "TER vers " + line.names[-1 if way == line.ways[0] else 0] if kind == "TER" else "SunuBRT"

	func next_name() -> String:
		return line.names[way.stops[next][1]]

	func color() -> Color:
		return line.color


func _ready() -> void:
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/line.gdshader")
	for l: Dictionary in world.region.head.lignes:
		var p := PackedVector3Array()
		for q: Array in l.p:
			p.append(Vector3(q[0], q[2], -q[1]))
		var ter: bool = l.nom == "TER"
		var stops: Array = l.arrets.map(func(x: float) -> int: return int(x))
		var d := {nom = l.nom, color = Color("1d62b3") if ter else Color("d8392b"), p = p, names = l.noms, stops = stops, holes = {}, coaches = [], ways = [], ter = ter}
		for x: float in l.trous:
			d.holes[int(x)] = true
		_ways(d)
		list.append(d)
		_fill(d)


func side_of(p: PackedVector3Array, i: int) -> Vector3:
	var t := p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]
	return Vector3(-t.z, 0, t.x).normalized()                 # à droite quand on va vers la fin


## Écart de chaque voie à l'axe. TER : deux voies, une seule aux terminus. BRT : elles contournent le quai central des stations.
func gap(d: Dictionary, i: int) -> float:
	if d.ter:
		var e := float(mini(i, d.p.size() - 1 - i)) * STEP
		return 2.1 * smoothstep(90.0, 190.0, e)
	var near := 1e9
	for s: int in d.stops:
		near = minf(near, absf(float(s - i)) * STEP)
	return lerpf(3.95, 1.85, smoothstep(34.0, 74.0, near))


func _ways(d: Dictionary) -> void:
	var p: PackedVector3Array = d.p
	var n := p.size()
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	for i in n:
		var r := side_of(p, i) * gap(d, i)
		a.append(p[i] + r)
		b.append(p[i] - r)
	b.reverse()
	if d.ter:
		var half := 36.0
		for k in 2:
			var w := Way.new()
			w.pts = a if k == 0 else b
			w.close()
			for j in d.stops.size():
				var q: int = d.stops[j] if k == 0 else n - 1 - d.stops[d.stops.size() - 1 - j]
				w.stops.append([clampf(w.acc[q] + half, half * 2.0 + 2.0, w.length - 2.0), j if k == 0 else d.stops.size() - 1 - j])
			d.ways.append(w)
	else:
		var w := Way.new()
		w.loop = true
		var add := func(e: Vector3, from: Vector3, to: Vector3) -> void:       # boucle de retournement au bout de la ligne
			var out := ((from + to) * 0.5 - e).normalized() * -1.0
			var c := (from + to) * 0.5 + out * 13.0
			var x := (from - to).normalized()
			for j in range(0, 13):
				var t := -0.35 + (PI + 0.7) * j / 12.0
				w.pts.append(c + (x * cos(t) + out * sin(t)) * 9.5)
		w.pts.append_array(a)
		add.call(p[n - 1 - 3], a[n - 1], b[0])
		w.pts.append_array(b)
		add.call(p[3], b[n - 1], a[0])
		w.pts.append(a[0])
		w.close()
		var m := a.size()
		for j in d.stops.size():
			w.stops.append([w.acc[mini(maxi(d.stops[j], 2), n - 1)] + 9.0, j])
		for j in range(d.stops.size() - 1, -1, -1):
			w.stops.append([w.acc[m + 13 + n - 1 - d.stops[j]] + 9.0, j])
		d.ways.append(w)


func _fill(d: Dictionary) -> void:
	var total := 24 if d.ter else 44
	for i in total:
		var c := Coach.new()
		c.kind = d.nom
		c.line = d
		if d.ter:
			c.way = d.ways[i % 2]
			c.s = lerpf(80.0, c.way.length - 10.0, (i / 2 + 0.5) / (total / 2))
			c.sections = [[18.0, 0.0], [18.0, 18.0], [18.0, 36.0], [18.0, 54.0]]
			c.side = -1.0   # portes à droite (x négatif quand on roule vers +z)
		else:
			c.way = d.ways[0]
			c.s = c.way.length * (i + 0.5) / total
			c.sections = [[9.6, 0.0], [8.2, 9.9]]
			c.side = 1.0
		c.total = c.sections[-1][1] + c.sections[-1][0]
		_aim(c)
		d.coaches.append(c)


func _aim(c: Coach) -> void:
	c.next = 0
	for i in c.way.stops.size():
		if c.way.stops[i][0] > c.s + 1.0:
			c.next = i
			return


# ---------- marche ----------
func _physics_process(dt: float) -> void:
	if get_tree().paused:
		return
	var f := world.focus
	for d: Dictionary in list:
		for c: Coach in d.coaches:
			_drive(c, dt, f)


func _drive(c: Coach, dt: float, f: Vector3) -> void:
	var ter := c.kind == "TER"
	if c.wait > 0.0:
		c.wait -= dt
		c.gate = move_toward(c.gate, 1.0 if c.wait > 2.2 else 0.0, dt * 0.9)
		if c.wait > 0.0:
			_pose(c, f)
			return
		c.gate = 0.0
		if ter and c.next == c.way.stops.size() - 1:                # terminus : le train repart dans l'autre sens
			c.way = c.line.ways[1 - c.line.ways.find(c.way)]
			c.s = c.way.stops[0][0]
			c.next = 1
		else:
			c.next = (c.next + 1) % c.way.stops.size()
	var left: float = c.way.stops[c.next][0] - c.s
	if c.way.loop and left < -1.0:
		left += c.way.length
	var top := 30.0 if ter else 13.5
	if not ter:
		var h0 := c.way.at(c.s + 1.0) - c.way.at(c.s - 5.0)
		var h1 := c.way.at(c.s + 14.0) - c.way.at(c.s + 8.0)
		top = minf(top, lerpf(13.5, 3.6, clampf(absf(wrapf(atan2(h1.x, h1.z) - atan2(h0.x, h0.z), -PI, PI)) * 1.5, 0.0, 1.0)))
	else:
		top = lerpf(9.0, 30.0, clampf(left / 300.0 + 0.1, 0.0, 1.0)) if left < 300.0 else 30.0
	var brake := 0.95
	var want := minf(top, sqrt(maxf(2.0 * brake * (left - 0.05), 0.0)))
	c.blocked = false
	if c.way.at(c.s).distance_squared_to(f) < 40000.0:             # on ne roule sur personne
		var q := world.lane_block(c.way, c.s, 0.9 if ter else 1.45, c.v * c.v / 2.6 + 6.0, c)
		if q < 1e8:
			want = minf(want, sqrt(maxf(2.0 * 1.3 * (q - 2.5), 0.0)))
			c.blocked = want < 0.2
	c.v = move_toward(c.v, want, dt * (0.9 if want > c.v else 2.4))
	c.s += c.v * dt
	if c.way.loop and c.s > c.way.length:
		c.s -= c.way.length
	if left < 0.35 and c.v < 1.0:
		c.v = 0.0
		c.wait = 20.0 if ter else 13.0
	_pose(c, f)


func _pose(c: Coach, f: Vector3) -> void:
	var d := c.way.at(c.s - c.total * 0.5).distance_to(f)
	var far := 2200.0 if c.kind == "TER" else 900.0
	if d > far:
		if not c.nodes.is_empty():
			for n: Node in c.nodes:
				n.queue_free()
			c.nodes.clear()
			c.wheels.clear()
		return
	if c.nodes.is_empty():
		_dress(c)
	c.skin.set_shader_parameter("doors", smoothstep(0.0, 1.0, c.gate))
	for i in c.sections.size():
		(c.nodes[i] as Node3D).global_transform = c.xf(i)
	c.roll += c.v * get_physics_process_delta_time() / 0.48
	for w: Node3D in c.wheels:
		w.rotation.x = c.roll


func _dress(c: Coach) -> void:
	c.skin = mat.duplicate()
	for i in c.sections.size():
		var key := "%s%d" % [c.kind, i]
		if not _models.has(key):
			_models[key] = _build(c.kind, i, c.sections.size()).mesh()
		var b := AnimatableBody3D.new()
		b.sync_to_physics = false
		b.collision_layer = 4
		b.collision_mask = 0
		var m := MeshInstance3D.new()
		m.mesh = _models[key]
		m.material_override = c.skin
		b.add_child(m)
		var h := 3.95 if c.kind == "TER" else 3.25
		var sh := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(2.85 if c.kind == "TER" else 2.55, h - 0.2, c.sections[i][0])
		sh.shape = bx
		sh.position.y = h * 0.5 + 0.1
		b.add_child(sh)
		add_child(b)
		c.nodes.append(b)
		if c.kind == "BRT":
			if not _models.has("roue"):
				var k := Kit.new()
				k.tube(Vector3(-0.14, 0, 0), Vector3(0.14, 0, 0), 0.48, Color("1c1d20"), Kit.MAT, 16)
				for s: int in [-1, 1]:
					k.tube(Vector3(s * 0.14, 0, 0), Vector3(s * 0.155, 0, 0), 0.27, Color("a9adb0"), Kit.PAINT, 10)
					for e in 5:
						k.tube(Vector3(s * 0.155, cos(e * TAU / 5) * 0.17, sin(e * TAU / 5) * 0.17), Vector3(s * 0.17, cos(e * TAU / 5) * 0.17, sin(e * TAU / 5) * 0.17), 0.03, Color("4a4d50"), Kit.MAT, 5)
				_models.roue = k.mesh()
			for z: float in ([2.7, -2.7] if i == 0 else [-1.3]):
				for s: int in [-1, 1]:
					var w := MeshInstance3D.new()
					w.mesh = _models.roue
					w.material_override = mat
					w.position = Vector3(s * 1.14, 0.48, z)
					b.add_child(w)
					c.wheels.append(w)


func _build(kind: String, i: int, n: int) -> Kit:
	if kind == "TER":
		var k := Kit.car(17.7, 2.85, 3.95, 0.85, [-4.6, 4.6], -1, 2.6 if i == 0 else 0.0, 2.6 if i == n - 1 else 0.0, Color("f1efe8"), Color("1f5fa8"), Color("c9852b"))
		for z: float in [-5.2, 5.2]:                                # bogies
			k.box(Vector3(0, 0.35, z), Vector3(2.2, 0.5, 3.0), Color("1f2124"))
			for w: float in [-1.0, 1.0]:
				k.tube(Vector3(-0.85, 0.28, z + w), Vector3(0.85, 0.28, z + w), 0.42, Color("2c2f33"), Kit.MAT, 10)
		if i == 1:                                                  # pantographe
			k.tube(Vector3(0, 4.1, 2), Vector3(0, 4.7, 0.9), 0.04, Color("3a3d41"), Kit.MAT, 5)
			k.tube(Vector3(0, 4.7, 0.9), Vector3(0, 5.25, 2), 0.04, Color("3a3d41"), Kit.MAT, 5)
			k.box(Vector3(0, 5.28, 2), Vector3(1.6, 0.06, 0.3), Color("3a3d41"))
		return k
	var k := Kit.car(9.6 if i == 0 else 8.2, 2.55, 3.25, 0.42, [3.55, -0.2] if i == 0 else [1.4], 1, 0.5 if i == 0 else 0.0, 0.3 if i == n - 1 else 0.0, Color("f4f3ee"), Color("1a8a6e"), Color("17456b"), true)
	if i == 0:
		for j in 5:                                                 # soufflet
			k.box(Vector3(0, 1.75, -4.85 - j * 0.14), Vector3(2.4 - (j % 2) * 0.14, 2.75, 0.12), Color("2a2c30"))
	return k


# ---------- voies et stations autour du joueur ----------
func _process(dt: float) -> void:
	_tick -= dt
	if _tick > 0.0:
		return
	_tick = 0.1
	refresh()


func refresh(all_ := false) -> void:
	var f := world.focus
	var made := 0
	var keep := {}
	for k in list.size():
		var d: Dictionary = list[k]
		var p: PackedVector3Array = d.p
		for a in range(0, p.size() - 1, 16):
			var b := mini(a + 16, p.size() - 1)
			if p[(a + b) / 2].distance_squared_to(f) > SHOW * SHOW:
				continue
			var id := Vector3i(k, 0, a)
			keep[id] = true
			if not _parts.has(id) and (all_ or made < 1):
				_parts[id] = _track(d, a, b)
				made += 1
		for j in d.stops.size():
			if p[d.stops[j]].distance_squared_to(f) > 640000.0:
				continue
			var id := Vector3i(k, 1, j)
			keep[id] = true
			if not _parts.has(id) and (all_ or made < 1):
				_parts[id] = _station(d, j)
				made += 1
	for id: Vector3i in _parts.keys():
		if not keep.has(id):
			_parts[id].queue_free()
			_parts.erase(id)


func _node(k: Kit, solid: Kit = null) -> Node3D:
	var m := MeshInstance3D.new()
	m.mesh = k.mesh()
	m.material_override = mat
	add_child(m)
	if solid:
		var b := StaticBody3D.new()
		b.collision_layer = 1
		var s := CollisionShape3D.new()
		var c := ConcavePolygonShape3D.new()
		var t := PackedVector3Array()
		for i in solid.ix:
			t.append(solid.v[i])
		c.set_faces(t)
		c.backface_collision = true
		s.shape = c
		b.add_child(s)
		m.add_child(b)
	return m


## Balaie un profil [(écart à droite, hauteur)] le long de l'axe, de i à j.
func _sweep(k: Kit, d: Dictionary, i: int, j: int, prof: Callable, col: Color, m: int) -> void:
	var p: PackedVector3Array = d.p
	for a in range(i, j):
		var r0 := side_of(p, a)
		var r1 := side_of(p, a + 1)
		var q0: Array = prof.call(a)
		var q1: Array = prof.call(a + 1)
		for e in q0.size() - 1:
			k.quad(p[a] + r0 * q0[e].x + Vector3.UP * q0[e].y, p[a] + r0 * q0[e + 1].x + Vector3.UP * q0[e + 1].y, p[a + 1] + r1 * q1[e + 1].x + Vector3.UP * q1[e + 1].y, p[a + 1] + r1 * q1[e].x + Vector3.UP * q1[e].y, col, m, 0.0,
				[Vector2(q0[e].x, a * STEP), Vector2(q0[e + 1].x, a * STEP), Vector2(q1[e + 1].x, (a + 1) * STEP), Vector2(q1[e].x, (a + 1) * STEP)])


func _track(d: Dictionary, a: int, b: int) -> Node3D:
	var k := Kit.new()
	if d.ter:
		var lift := 0.28
		_sweep(k, d, a, b, func(_i: int) -> Array: return [Vector2(-5.6, -1.6), Vector2(-3.9, lift - 0.16), Vector2(3.9, lift - 0.16), Vector2(5.6, -1.6)], Color("8d857a"), Kit.BALLAST)
		for s: int in [-1, 1]:
			for r: float in [-0.72, 0.72]:
				_sweep(k, d, a, b, func(i: int) -> Array: return [Vector2(s * gap(d, i) + r - 0.035, lift - 0.16), Vector2(s * gap(d, i) + r - 0.035, lift), Vector2(s * gap(d, i) + r + 0.035, lift), Vector2(s * gap(d, i) + r + 0.035, lift - 0.16)], Color("7b6f66"), Kit.RAIL)
		return _node(k)
	# BRT : chaussée réservée en béton clair, bordures interrompues aux carrefours
	_sweep(k, d, a, b, func(i: int) -> Array:
		var g := gap(d, i) + 1.8
		return [Vector2(-g, 0.0), Vector2(-g, 0.07), Vector2(g, 0.07), Vector2(g, 0.0)], Color("8f8b86"), Kit.CONCRETE)
	for i in range(a, b):
		if d.holes.has(i) or d.holes.has(i + 1) or i < 3 or i > d.p.size() - 5:
			continue
		for s: int in [-1, 1]:
			_sweep(k, d, i, i + 1, func(j: int) -> Array:
				var g: float = s * (gap(d, j) + 1.95)
				return [Vector2(g - 0.15, 0.0), Vector2(g - 0.13, 0.24), Vector2(g + 0.13, 0.24), Vector2(g + 0.15, 0.0)], Color("d8d4c8") if i % 2 else Color("c8402e"), Kit.MAT)
	return _node(k)


func _station(d: Dictionary, j: int) -> Node3D:
	var p: PackedVector3Array = d.p
	var n := p.size()
	var c: int = d.stops[j]
	var k := Kit.new()
	var body := Kit.new()
	var signs: Array = []
	var col: Color = d.color
	if d.ter:
		var i0 := clampi(c - 5, 0, n - 11)
		var i1 := i0 + 10
		for s: int in [-1, 1]:
			var prof := func(i: int) -> Array:
				var e := gap(d, i) + 1.62
				var q := [Vector2(s * e, -1.2), Vector2(s * e, 0.42), Vector2(s * (e + 4.6), 0.42), Vector2(s * (e + 4.6), -1.5)]
				if s < 0:
					q.reverse()
				return q
			_sweep(k, d, i0, i1, prof, Color("c9c2b4"), Kit.CONCRETE)
			_sweep(body, d, i0, i1, prof, Color.WHITE, 0)
			_sweep(k, d, i0, i1, func(i: int) -> Array:               # bande de sécurité
				var e := gap(d, i) + 1.62
				var q := [Vector2(s * (e + 0.55), 0.43), Vector2(s * (e + 0.75), 0.43)]
				if s < 0:
					q.reverse()
				return q, Color("f2c230"), Kit.MAT)
			for e: int in [i0, i1]:                                       # rampes aux deux bouts
				var r := side_of(p, e)
				var t := Vector3(r.z, 0, -r.x) * (1.0 if e == i1 else -1.0)
				var g := gap(d, e) + 1.62
				var A := p[e] + r * s * g + Vector3.UP * 0.42
				var B := p[e] + r * s * (g + 4.6) + Vector3.UP * 0.42
				for q: Kit in [k, body]:
					q.quad(A, B, B + t * 5.0 - Vector3.UP * 0.75, A + t * 5.0 - Vector3.UP * 0.75, Color("c9c2b4"), Kit.CONCRETE, 0.0, [], true)
			for i in range(i0 + 2, i1 - 1, 1):                           # auvent
				var r := side_of(p, i) * s
				var e := gap(d, i) + 1.62
				var o := p[i] + r * (e + 3.4)
				k.tube(o + Vector3.UP * 0.4, o + Vector3.UP * 3.5, 0.09, Color("e9e7e0"), Kit.PAINT, 6, false)
				k.tube(o + Vector3.UP * 3.5, o - r * 2.6 + Vector3.UP * 3.9, 0.06, Color("e9e7e0"), Kit.PAINT, 5, false)
			_sweep(k, d, i0 + 2, i1 - 2, func(i: int) -> Array:
				var e := gap(d, i) + 1.62
				var q := [Vector2(s * (e + 0.5), 3.95), Vector2(s * (e + 4.3), 3.6)]
				if s < 0:
					q.reverse()
				return q, col, Kit.PAINT)
			_sweep(k, d, i0 + 2, i1 - 2, func(i: int) -> Array:
				var e := gap(d, i) + 1.62
				var q := [Vector2(s * (e + 4.3), 3.56), Vector2(s * (e + 0.5), 3.91)]
				if s < 0:
					q.reverse()
				return q, Color("dfe3e6"), Kit.CABIN)
			var m := (i0 + i1) / 2
			for e: int in [m - 2, m + 2]:
				var r := side_of(p, e) * s
				var g := gap(d, e) + 1.62
				var o := p[e] + r * (g + 3.3) + Vector3.UP * 0.42
				var t := Vector3(-r.z, 0, r.x)
				var q := Transform3D(Basis(t, Vector3.UP, -r if t.cross(Vector3.UP).dot(-r) > 0.0 else r), o)
				var bench := Kit.new()
				bench.box(Vector3(0, 0.45, 0), Vector3(2.4, 0.07, 0.45), Color("a8703c"))
				for x: float in [-0.9, 0.9]:
					bench.box(Vector3(x, 0.22, 0), Vector3(0.08, 0.44, 0.4), Color("5d6266"))
				_blend(k, bench, q)
				signs.append([d.names[j], o + Vector3.UP * 2.45 - r * 0.9, atan2(-r.x, -r.z), 0.34, col])
	else:
		c = clampi(c, 3, n - 4)
		var i0 := c - 3
		var i1 := c + 3
		var prof := func(_i: int) -> Array: return [Vector2(-2.3, -0.4), Vector2(-2.3, 0.34), Vector2(2.3, 0.34), Vector2(2.3, -0.4)]
		_sweep(k, d, i0, i1, prof, Color("cfc8ba"), Kit.CONCRETE)
		_sweep(body, d, i0, i1, prof, Color.WHITE, 0)
		for s: int in [-1, 1]:
			_sweep(k, d, i0, i1, func(_i: int) -> Array: return [Vector2(s * 1.95 - 0.1, 0.35), Vector2(s * 1.95 + 0.1, 0.35)], Color("f2c230"), Kit.MAT)
		for e: int in [i0, i1]:
			var r := side_of(p, e)
			var t := Vector3(r.z, 0, -r.x) * (1.0 if e == i1 else -1.0)
			var A := p[e] - r * 2.3 + Vector3.UP * 0.34
			var B := p[e] + r * 2.3 + Vector3.UP * 0.34
			for q: Kit in [k, body]:
				q.quad(A, B, B + t * 4.0 - Vector3.UP * 0.34, A + t * 4.0 - Vector3.UP * 0.34, Color("cfc8ba"), Kit.CONCRETE, 0.0, [], true)
		for i in range(i0, i1 + 1):
			for s: int in [-1, 1]:
				var o := p[i] + side_of(p, i) * s * 1.35
				k.tube(o + Vector3.UP * 0.3, o + Vector3.UP * 3.5, 0.08, Color("e9e7e0"), Kit.PAINT, 6, false)
		_sweep(k, d, i0, i1, func(_i: int) -> Array: return [Vector2(-2.7, 3.42), Vector2(-2.7, 3.55), Vector2(0, 3.95), Vector2(2.7, 3.55), Vector2(2.7, 3.42)], Color("1a8a6e"), Kit.PAINT)
		_sweep(k, d, i0, i1, func(_i: int) -> Array: return [Vector2(2.68, 3.42), Vector2(-2.68, 3.42)], Color("e6e8e6"), Kit.CABIN)
		for i: int in [c - 2, c + 1]:                                  # bancs dos à dos
			var r := side_of(p, i)
			var q := Transform3D(Basis(Vector3(-r.z, 0, r.x), Vector3.UP, -r), (p[i] + p[i + 1]) * 0.5 + Vector3.UP * 0.34)
			var b := Kit.new()
			b.box(Vector3(0, 0.45, 0), Vector3(2.6, 0.07, 0.9), Color("a8703c"))
			b.box(Vector3(0, 0.7, 0), Vector3(2.6, 0.45, 0.06), Color("a8703c"))
			for x: float in [-1.0, 1.0]:
				b.box(Vector3(x, 0.22, 0), Vector3(0.08, 0.44, 0.7), Color("5d6266"))
			_blend(k, b, q)
		for e: int in [i0, i1]:
			var r := side_of(p, e)
			var t := Vector3(r.z, 0, -r.x) * (1.0 if e == i1 else -1.0)
			signs.append([d.names[j], p[e] + Vector3.UP * 3.05 + t * 0.1, atan2(t.x, t.z), 0.30, Color("17456b")])
		for s: int in [-1, 1]:
			var r := side_of(p, c) * s
			signs.append([d.names[j], p[c] + r * 1.5 + Vector3.UP * 2.75, atan2(r.x, r.z), 0.34, Color("17456b")])
	var o := _node(k, body)
	for s: Array in signs:
		_sign(o, s[0], s[1], s[2], s[3], s[4])
	return o


static func _blend(k: Kit, o: Kit, t: Transform3D) -> void:
	var b := k.v.size()
	var flip := t.basis.determinant() < 0.0
	for i in o.v.size():
		k.v.append(t * o.v[i])
		k.n.append((t.basis * o.n[i]).normalized())
		k.c.append(o.c[i])
		k.u.append(o.u[i])
		k.u2.append(o.u2[i])
	for i in range(0, o.ix.size(), 3):
		k.ix.append_array([b + o.ix[i], b + o.ix[i + (2 if flip else 1)], b + o.ix[i + (1 if flip else 2)]])


## Plaque et nom de station, lisibles des deux côtés.
func _sign(parent: Node3D, text: String, p: Vector3, yaw: float, size: float, col: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = Ui.font("label", 700)
	l.font_size = 64
	l.pixel_size = size / 64.0
	l.outline_size = 0
	l.double_sided = false
	l.shaded = false
	l.modulate = Color("fffaf0")
	l.position = p + Vector3(sin(yaw), 0, cos(yaw)) * 0.04
	l.rotation.y = yaw
	l.visibility_range_end = 140.0
	var w := l.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x * l.pixel_size + size
	var k := Kit.new()
	k.box(Vector3.ZERO, Vector3(w, size * 1.7, 0.05), col, Kit.PAINT)
	var m := MeshInstance3D.new()
	m.mesh = k.mesh()
	m.material_override = mat
	m.position = p
	m.rotation.y = yaw
	parent.add_child(m)
	parent.add_child(l)
	var b := l.duplicate() as Label3D
	b.position = p - Vector3(sin(yaw), 0, cos(yaw)) * 0.04
	b.rotation.y = yaw + PI
	parent.add_child(b)


# ---------- pour le joueur et la circulation ----------
## Où attendre sur le quai d'une station : [position, cap] ; vide si ce n'est pas une station.
func platform(nm: String) -> Array:
	for d: Dictionary in list:
		for j in d.names.size():
			if "%s %s" % [d.nom, d.names[j]] != nm:
				continue
			var i := clampi(d.stops[j], 4, d.p.size() - 5)
			var r := side_of(d.p, i)
			if d.ter:
				return [d.p[i] + r * (gap(d, i) + 3.6) + Vector3.UP * 0.44, atan2(-r.x, -r.z)]
			return [d.p[i - 1] + Vector3.UP * 0.36, atan2(-r.z, r.x)]
	return []
## Le convoi à quai, portes ouvertes, le plus proche du joueur.
func near(p: Vector3) -> Variant:
	for d: Dictionary in list:
		for c: Coach in d.coaches:
			if c.nodes.is_empty() or not c.open():
				continue
			for i in c.sections.size():
				var q := c.xf(i).affine_inverse() * p
				if absf(q.z) < c.sections[i][0] * 0.5 and q.x * c.side > 0.9 and q.x * c.side < 4.7 and absf(q.y) < 2.5:
					return c
	return null


## Obstacles [position, rayon, vitesse] que forment les bus du BRT pour la circulation.
func obstacles(p: Vector3, reach: float) -> Array:
	var o := []
	for d: Dictionary in list:
		if d.ter:
			continue
		for c: Coach in d.coaches:
			if c.nodes.is_empty() or c.way.at(c.s).distance_to(p) > reach:
				continue
			for i in c.sections.size():
				var t := c.xf(i)
				for z: float in [-3.0, 0.0, 3.0]:
					o.append([t * Vector3(0, 0, z), 1.35, c.v])
	return o
