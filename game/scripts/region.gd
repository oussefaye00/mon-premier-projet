class_name Region
extends Node3D
## Toute la région de Dakar, fabriquée autour du joueur à partir d'un seul fichier compact (voir tools/region).
## Trois couches : le relief habillé par l'image satellite, des volumes simples au loin, et les vrais quartiers (murs, toits, rues, arbres) de près.

const SEC := 256.0
const ZX0 := -768.0                  # Plateau détaillé, géré par City
const ZX1 := 640.0
const ZZ0 := -768.0
const ZZ1 := 640.0
const TREES := ["neem", "cailcedrat", "flamboyant", "cocotier", "royal", "baobab"]
enum { LAMP, PYLON, STOP, CATEN, STALL, CAR }

class Sector:
	var id: Vector2i
	var node: Node3D
	var ints: PackedInt32Array
	var trees := {}                  # espèce -> tampon de MultiMesh
	var objs := {}                   # genre -> tampon
	var lamps := PackedVector3Array()
	var cars: Array = []
	var body: StaticBody3D
	var solid_asked := false

class Ground:                       # carreau de relief
	var mi: MeshInstance3D
	var level: int
	var id: Vector2i

static var me: Region
var focus := Vector3.ZERO
var ahead := Vector3.ZERO
var near_r := 300.0
var box_r := 1300.0
var big_r := 5000.0
var solid_r := 90.0
var head := {}
var west: float
var south: float
var nx: int
var ny: int
var hx: int
var hy: int
var sectors := {}
var boxes := {}
var grounds := {}
var mat := {}
var city: City
var dirty := true                   # les listes d'arbres et d'objets doivent être refaites
var cars_dirty := true
var built := 0
var _f: FileAccess
var _base := 0
var _relief: PackedByteArray
var _index: PackedInt32Array
var _bindex: PackedInt32Array
var _mask: Image
var _mask_tex: ImageTexture
var _threaded := not OS.has_feature("web")
var _jobs: Array[Job] = []
var _busy := {}
var _mm := {}
var _gi: PackedInt32Array
var _last := Vector3.INF
var _scan := 0.0
var _empty := {}
var names: Array = []


func _init() -> void:
	me = self
	name = "Region"


func open() -> void:
	_f = FileAccess.open("res://assets/data/dakar.bin", FileAccess.READ)
	_f.get_32()
	var c := _f.get_32()
	var n := _f.get_32()
	head = JSON.parse_string(_f.get_buffer(c).decompress(n, FileAccess.COMPRESSION_DEFLATE).get_string_from_utf8())
	_base = 12 + c
	var g: Dictionary = head.grille
	names = head.noms
	west = g.west; south = g.south; nx = int(g.nx); ny = int(g.ny); hx = int(g.hx); hy = int(g.hy)
	_index = _blob(head.index).to_int32_array()
	_bindex = _blob(head.boxes).to_int32_array()
	_relief = _blob(head.relief)


func _blob(a: Array) -> PackedByteArray:
	return _raw(int(a[0]), int(a[1])).decompress(int(a[2]), FileAccess.COMPRESSION_DEFLATE)


func _raw(o: int, c: int) -> PackedByteArray:
	_f.seek(_base + o)
	return _f.get_buffer(c)


func _ready() -> void:
	if head.is_empty():
		open()
	_mask = Image.create(nx, ny, false, Image.FORMAT_R8)
	_mask_tex = ImageTexture.create_from_image(_mask)
	_materials()
	_grid_index()
	_props()


# ---------- relief ----------
func node_h(i: int, j: int) -> float:
	return _relief.decode_s16((clampi(j, 0, hy - 1) * hx + clampi(i, 0, hx - 1)) * 2) * 0.05


## Hauteur du sol, sur les mêmes triangles que l'image.
func h(x: float, z: float) -> float:
	var fx := clampf((x - west) * 0.0625, 0.0, hx - 1.001)
	var fy := clampf((-z - south) * 0.0625, 0.0, hy - 1.001)
	var i := int(fx)
	var j := int(fy)
	var u := fx - i
	var v := fy - j
	var o := (j * hx + i) * 2
	var a := _relief.decode_s16(o) * 0.05
	var d := _relief.decode_s16(o + hx * 2 + 2) * 0.05
	if u > v:
		var b := _relief.decode_s16(o + 2) * 0.05
		return a + (b - a) * u + (d - b) * v
	var c := _relief.decode_s16(o + hx * 2) * 0.05
	return a + (d - c) * u + (c - a) * v


static func in_zone(p: Vector3, m := 0.0) -> bool:
	return p.x >= ZX0 - m and p.x < ZX1 + m and p.z >= ZZ0 - m and p.z < ZZ1 + m


func inside(p: Vector3, m := 0.0) -> bool:
	return p.x > west + m and p.x < west + nx * SEC - m and -p.z > south + m and -p.z < south + ny * SEC - m


func sec_of(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x - west) / SEC), floori((-p.z - south) / SEC))


func sec_dist(id: Vector2i, p: Vector3, size := SEC) -> float:
	var x := west + (id.x + 0.5) * size
	var y := south + (id.y + 0.5) * size
	return Vector2(maxf(absf(p.x - x) - size * 0.5, 0.0), maxf(absf(-p.z - y) - size * 0.5, 0.0)).length()


func _shader(n: String, tex: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % n)
	for k: String in tex:
		m.set_shader_parameter(k, tex[k])
	return m


func _materials() -> void:
	var fa: Texture = load("res://assets/tex/facade_a.png")
	var fb: Texture = load("res://assets/tex/facade_b.png")
	var ga: Texture = load("res://assets/tex/ground_a.png")
	var gb: Texture = load("res://assets/tex/ground_b.png")
	var acc := PackedColorArray()
	for c in [[36, 84, 140], [30, 108, 96], [92, 58, 36], [232, 232, 226], [24, 116, 156], [66, 98, 58], [120, 38, 32], [120, 124, 126], [44, 62, 84], [196, 150, 46], [150, 104, 66], [60, 140, 120]]:
		acc.append(Color8(c[0], c[1], c[2]))
	var zl: Texture2D = load("res://assets/tex/zone_light.png")
	var w := nx * SEC
	var d := ny * SEC
	var tm: Texture2D = city._mask_tex if city else null
	mat.ground = _shader("region_ground", {sol = load("res://assets/region/sol.png"), rect = Vector4(west, -(south + d), w, d), toits = load("res://assets/region/toits.png"), tex_a = ga, tex_b = gb, noise = load("res://assets/tex/noise.png"), zone_light = zl, tile_mask = tm})
	mat.road = _shader("region_road", {tex_a = ga, tex_b = gb, noise = load("res://assets/tex/noise.png"), zone_light = zl, tile_mask = tm})
	mat.wall = _shader("region_wall", {tex_a = fa, tex_b = fb, zone_light = zl, accents = acc})
	mat.box = _shader("region_box", {tex_a = fa, zone_light = zl, accents = acc, sec_mask = _mask_tex, tile_mask = tm, origin = Vector2(west, south)})
	mat.cut = _shader("cutout", {atlas = load("res://assets/tex/cut.png"), zone_light = zl})
	mat.facade = _shader("facade", {tex_a = fa, tex_b = fb, zone_light = zl, accents = acc})
	mat.details = _shader("details", {atlas = load("res://assets/tex/props_atlas.png"), zone_light = zl})


func _grid_index() -> void:
	_gi = PackedInt32Array()
	for j in 16:
		for i in 16:
			var a := j * 17 + i
			_gi.append_array([a, a + 18, a + 1, a, a + 17, a + 18])
	for s in 4:                                       # jupes : elles bouchent les fentes entre deux finesses
		for k in 16:
			var a: int = [k, 272 + k, k * 17, k * 17 + 16][s]
			var b: int = [k + 1, 273 + k, (k + 1) * 17, (k + 1) * 17 + 16][s]
			var c := 289 + s * 17 + k
			if s == 0 or s == 3:
				_gi.append_array([a, b, c, b, c + 1, c])
			else:
				_gi.append_array([a, c, b, b, c, c + 1])


## Un carreau de relief de 16 x 16 mailles. Niveau 0 : 16 m, 1 : 64 m, 2 : 256 m.
func _ground(level: int, id: Vector2i) -> Ground:
	var k: int = [1, 4, 16][level]
	var size := 256.0 * k
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	v.resize(357)
	n.resize(357)
	var step := 16.0 * k
	var bi := id.x * 16 * k
	var bj := id.y * 16 * k
	for j in 17:
		for i in 17:
			var a := bi + i * k
			var b := bj + j * k
			var y := node_h(a, b)
			if level > 0:
				y = y + level * 0.5 if y > 0.08 else minf(y * 3.0 - 4.0, -4.0)
			v[j * 17 + i] = Vector3(i * step, y, -j * step)
			n[j * 17 + i] = Vector3(node_h(a - k, b) - node_h(a + k, b), 2.0 * step, node_h(a, b + k) - node_h(a, b - k)).normalized()
	for s in 4:
		for q in 17:
			var a: int = [q, 272 + q, q * 17, q * 17 + 16][s]
			v[289 + s * 17 + q] = v[a] - Vector3(0, step * 0.12 + 1.0, 0)
			n[289 + s * 17 + q] = n[a]
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_INDEX] = _gi
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var g := Ground.new()
	g.level = level
	g.id = id
	g.mi = _mi(m, mat.ground, self, false)
	g.mi.position = Vector3(west + id.x * size, 0, -(south + id.y * size))
	g.mi.visible = false
	return g


func _mi(mesh: Mesh, m: Material, parent: Node, shadow := true) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = mesh
	i.material_override = m
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	i.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(i)
	return i


const SPLIT: Array[float] = [0.0, 520.0, 3600.0]
var _budget := 0

func _terrain(many := 3) -> bool:
	_budget = many
	var bx := ceili(nx / 16.0)
	var by := ceili(ny / 16.0)
	for i in bx:
		for j in by:
			_visit(2, Vector2i(i, j))
	for k: Vector3i in grounds.keys():               # oublie ce qui est loin
		var g: Ground = grounds[k]
		if g.level < 2 and sec_dist(Vector2i(g.id.x >> 2, g.id.y >> 2), focus, 256.0 * [4, 16][g.level]) > SPLIT[g.level + 1] + [250.0, 900.0][g.level]:
			g.mi.queue_free()
			grounds.erase(k)
	return _budget > 0


func _have(level: int, id: Vector2i) -> Ground:
	var k := Vector3i(id.x, id.y, level)
	if grounds.has(k):
		return grounds[k]
	if _budget <= 0 and level < 2:
		return null
	_budget -= 1 if level < 2 else 0
	var g := _ground(level, id)
	grounds[k] = g
	return g


func _visit(level: int, id: Vector2i) -> bool:
	var g := _have(level, id)
	if g == null:
		return false
	if level > 0 and sec_dist(id, focus, 256.0 * [1, 4, 16][level]) < SPLIT[level]:
		var ok := true
		for i in 4:
			for j in 4:
				if not _have(level - 1, id * 4 + Vector2i(i, j)):
					ok = false
		if ok:
			g.mi.visible = false
			for i in 4:
				for j in 4:
					_visit(level - 1, id * 4 + Vector2i(i, j))
			return true
	if not g.mi.visible:
		g.mi.visible = true
		if level > 0:
			_hide(level - 1, id)
	return true


func _hide(level: int, id: Vector2i) -> void:
	for i in 4:
		for j in 4:
			var c := id * 4 + Vector2i(i, j)
			var g: Ground = grounds.get(Vector3i(c.x, c.y, level))
			if g:
				g.mi.visible = false
				if level > 0:
					_hide(level - 1, c)


# ---------- travail en arrière-plan ----------
func _ask(kind: int, id: Vector2i, raw: PackedByteArray, size: int, ints := PackedInt32Array()) -> void:
	var j := Job.new()
	j.kind = kind
	j.id = id
	j.raw = raw
	j.size = size
	j.d = ints
	j.r = self
	_busy[Vector3i(id.x, id.y, kind)] = true
	if _threaded:
		j.task = WorkerThreadPool.add_task(j.all)
	_jobs.append(j)


func step(budget_us := 2500) -> bool:
	var t := Time.get_ticks_usec()
	var did := false
	var i := 0
	while i < _jobs.size():
		var j := _jobs[i]
		if _threaded:
			if not WorkerThreadPool.is_task_completed(j.task):
				i += 1
				continue
			WorkerThreadPool.wait_for_task_completion(j.task)
		else:
			while not j.step():
				if Time.get_ticks_usec() - t > budget_us:
					return true
		_jobs.remove_at(i)
		_busy.erase(Vector3i(j.id.x, j.id.y, j.kind))
		_install(j)
		did = true
		if Time.get_ticks_usec() - t > budget_us:
			break
	return did or not _jobs.is_empty()


func _want() -> void:
	var p := focus + ahead
	var room := (4 if _threaded else 1) - _jobs.size()
	# 1. quartiers proches
	var c := sec_of(focus)
	var n := ceili((near_r + 60.0) / SEC) + 1
	while room > 0:
		var best := 1e9
		var bid := Vector2i.ZERO
		for i in range(c.x - n, c.x + n + 1):
			for j in range(c.y - n, c.y + n + 1):
				var id := Vector2i(i, j)
				if i < 0 or j < 0 or i >= nx or j >= ny or sectors.has(id) or _busy.has(Vector3i(i, j, 0)) or _empty.has(id):
					continue
				var q := sec_dist(id, focus)
				if q < near_r:
					q = minf(q, sec_dist(id, p))
					if q < best:
						best = q
						bid = id
		if best > 1e8:
			break
		var o := (bid.y * nx + bid.x) * 3
		if _index[o + 1] == 0:
			_empty[bid] = true
			continue
		_ask(0, bid, _raw(_index[o], _index[o + 1]), _index[o + 2])
		room -= 1
	# 2. sols et murs solides sous le joueur
	for id: Vector2i in sectors:
		var s: Sector = sectors[id]
		var q := sec_dist(id, focus)
		if not s.solid_asked and minf(q, sec_dist(id, p)) < solid_r:
			s.solid_asked = true
			_ask(1, id, PackedByteArray(), 0, s.ints)
		elif s.body and q > solid_r + 120.0:
			s.body.queue_free()
			s.body = null
			cars_dirty = true
			s.solid_asked = false
	# 3. volumes lointains
	var bw := int(head.grille.bx)
	var bh := int(head.grille.by)
	var bs := SEC * 4.0
	var cb := Vector2i(c.x >> 2, c.y >> 2)
	var m := ceili(big_r / bs)
	while room > 0:
		var best := 1e9
		var bid := Vector2i.ZERO
		for i in range(maxi(cb.x - m, 0), mini(cb.x + m + 1, bw)):
			for j in range(maxi(cb.y - m, 0), mini(cb.y + m + 1, bh)):
				if boxes.has(Vector2i(i, j)) or _busy.has(Vector3i(i, j, 2)) or _bindex[(j * bw + i) * 3 + 1] == 0:
					continue
				var q := sec_dist(Vector2i(i, j), focus, bs)
				if q < big_r and q < best:
					best = q
					bid = Vector2i(i, j)
		if best > 1e8:
			break
		var o := (bid.y * bw + bid.x) * 3
		_ask(2, bid, _raw(_bindex[o], _bindex[o + 1]), _bindex[o + 2])
		room -= 1


func _forget() -> void:
	for id: Vector2i in sectors.keys():
		if sec_dist(id, focus) > near_r + 110.0 and not _busy.has(Vector3i(id.x, id.y, 1)):
			var s: Sector = sectors[id]
			s.node.queue_free()
			if s.body:
				s.body.queue_free()
			sectors.erase(id)
			_set_mask(id, 0.0)
			dirty = true
			cars_dirty = true
	for id: Vector2i in boxes.keys():
		var d := sec_dist(id, focus, SEC * 4.0)
		var b: Array = boxes[id]
		if d > big_r + 1100.0:
			b[0].queue_free()
			boxes.erase(id)
		else:
			b[0].multimesh.visible_instance_count = b[1] if d < box_r else (b[2] if d < big_r else 0)


func _set_mask(id: Vector2i, v: float) -> void:
	_mask.set_pixel(id.x, id.y, Color(v, v, v))
	_mask_tex.update(_mask)


func _mesh(a: Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m


func _install(j: Job) -> void:
	if j.kind == 0:
		var s := Sector.new()
		s.id = j.id
		s.ints = j.d
		s.node = Node3D.new()
		s.node.position = Vector3(west + j.id.x * SEC, 0, -(south + j.id.y * SEC))
		add_child(s.node)
		if not j.walls.is_empty():
			_mi(_mesh(j.walls), mat.wall, s.node)
		if not j.roads.is_empty():
			_mi(_mesh(j.roads), mat.road, s.node, false)
		s.trees = j.trees
		s.objs = j.objs
		s.lamps = j.lamps
		s.cars = j.cars
		sectors[j.id] = s
		built += 1
		_set_mask(j.id, 1.0)
		dirty = true
		cars_dirty = true
	elif j.kind == 1:
		var s: Sector = sectors.get(j.id)
		if s == null:
			return
		cars_dirty = true
		s.body = StaticBody3D.new()           # même vide : le secteur est alors connu comme prêt
		s.body.collision_layer = 1
		s.body.collision_mask = 0
		s.body.position = Vector3(west + j.id.x * SEC, 0, -(south + j.id.y * SEC))
		if not j.faces.is_empty():
			var c := CollisionShape3D.new()
			c.shape = j.shape
			s.body.add_child(c)
		add_child(s.body)
	else:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = _cube()
		mm.instance_count = j.count
		mm.buffer = j.buf
		var i := MultiMeshInstance3D.new()
		i.multimesh = mm
		i.material_override = mat.box
		i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		i.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		i.position = Vector3(west + j.id.x * SEC * 4.0, 0, -(south + j.id.y * SEC * 4.0))
		add_child(i)
		boxes[j.id] = [i, j.count, j.big]


var _cube_mesh: ArrayMesh

func _cube() -> Mesh:
	if _cube_mesh == null:
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var uv := PackedVector2Array()
		var ix := PackedInt32Array()
		for f in 5:
			var a: Array = [[Vector3(-.5, 0, .5), Vector3(.5, 0, .5), Vector3(0, 0, 1)], [Vector3(.5, 0, .5), Vector3(.5, 0, -.5), Vector3(1, 0, 0)], [Vector3(.5, 0, -.5), Vector3(-.5, 0, -.5), Vector3(0, 0, -1)], [Vector3(-.5, 0, -.5), Vector3(-.5, 0, .5), Vector3(-1, 0, 0)], [Vector3(-.5, 1, .5), Vector3(.5, 1, .5), Vector3.UP]][f]
			var o := v.size()
			var up := Vector3(0, 1, 0) if f < 4 else Vector3(0, 0, -1)
			v.append_array([a[0], a[1], a[1] + up, a[0] + up])
			uv.append_array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
			for k in 4:
				n.append(a[2])
			ix.append_array([o, o + 2, o + 1, o, o + 3, o + 2])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_INDEX] = ix
		_cube_mesh = ArrayMesh.new()
		_cube_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _cube_mesh


# ---------- arbres et objets : un seul lot par modèle ----------
func _props() -> void:
	var f: FarData = load("res://assets/region/objets.res")
	for k in f.names.size():
		var n := f.names[k]                          # « neem:0:cut », « lamp:0:det »
		var b := n.split(":")
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = f.meshes[k]
		var i := MultiMeshInstance3D.new()
		i.multimesh = mm
		i.material_override = mat.cut if b[2] == "cut" else mat.details
		i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if b[1] == "0" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		i.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		i.custom_aabb = AABB(Vector3(-40000, -50, -40000), Vector3(80000, 400, 80000))
		add_child(i)
		if not _mm.has(b[0]):
			_mm[b[0]] = [[], []]
		_mm[b[0]][int(b[1])].append(i)


var tree_r := 520.0
var tree_full := 70.0

func _gather() -> void:
	var near := {}
	var far := {}
	for id: Vector2i in sectors:
		var s: Sector = sectors[id]
		var d := sec_dist(id, focus)
		if d > tree_r:
			continue
		var t: Dictionary = near if d < tree_full else far
		for k: String in s.trees:
			if not t.has(k):
				t[k] = PackedFloat32Array()
			t[k].append_array(s.trees[k])
		for k: String in s.objs:
			if d < (200.0 if k.begins_with("stall") else 460.0):
				if not near.has(k):
					near[k] = PackedFloat32Array()
				near[k].append_array(s.objs[k])
	for k: String in _mm:
		for l in 2:
			var b: PackedFloat32Array = (near if l == 0 else far).get(k, PackedFloat32Array())
			for i: MultiMeshInstance3D in _mm[k][l]:
				var c := b.size() / 16
				i.multimesh.instance_count = c
				i.visible = c > 0
				if c > 0:
					i.multimesh.buffer = b
	_lamps()


# ---------- lampadaires : petite carte de lumière qui suit le joueur ----------
var _lamp_img := Image.create(160, 160, false, Image.FORMAT_R8)
var _lamp_tex: ImageTexture
var _spot := PackedFloat32Array()

func _lamps() -> void:
	if _spot.is_empty():
		for y in range(-4, 5):
			for x in range(-4, 5):
				_spot.append(exp(-(x * x + y * y) * 9.0 / 75.0))
	_lamp_img.fill(Color.BLACK)
	var o := Vector2(snappedf(focus.x, 3.0) - 240.0, snappedf(focus.z, 3.0) - 240.0)
	for id: Vector2i in sectors:
		if sec_dist(id, focus) > 240.0:
			continue
		for q: Vector3 in sectors[id].lamps:
			var i := int((q.x - o.x) / 3.0)
			var j := int((q.z - o.y) / 3.0)
			if i < 5 or j < 5 or i > 154 or j > 154:
				continue
			var k := 0
			for y in range(-4, 5):
				for x in range(-4, 5):
					var v := _lamp_img.get_pixel(i + x, j + y).r
					_lamp_img.set_pixel(i + x, j + y, Color(minf(1.0, v + _spot[k] * 0.9), 0, 0))
					k += 1
	if _lamp_tex == null:
		_lamp_tex = ImageTexture.create_from_image(_lamp_img)
		RenderingServer.global_shader_parameter_set("g_lampmap", _lamp_tex)
	else:
		_lamp_tex.update(_lamp_img)
	RenderingServer.global_shader_parameter_set("g_lamprect", Vector4(o.x, o.y, 480.0, 480.0))


func _process(dt: float) -> void:
	step()
	_scan -= dt
	if _scan <= 0.0 or _last.distance_squared_to(focus) > 400.0:
		_scan = 0.25
		_tick()


func _tick() -> void:
	if _last.distance_squared_to(focus) > 900.0:
		_last = focus
		dirty = true
	_terrain()
	_forget()
	_want()
	if dirty:
		dirty = false
		_gather()


## Le sol est-il solide sous ce point ?
func ready_at(p: Vector3) -> bool:
	if in_zone(p) or not inside(p, 2.0):
		return true
	var id := sec_of(p)
	var s: Sector = sectors.get(id)
	return _empty.has(id) or s != null and s.body != null


## Charge tout de suite les alentours d'un point ; rend la part déjà prête.
func settle(p: Vector3, ms := 25) -> float:
	focus = p
	ahead = Vector3.ZERO
	var t := Time.get_ticks_msec()
	var need := 0
	var ok := 0
	while true:
		_forget()
		var flat := _terrain(20)
		_want()
		var more := step(ms * 1000)
		need = 0
		ok = 0
		var c := sec_of(p)
		var n := ceili(near_r / SEC) + 1
		for i in range(c.x - n, c.x + n + 1):
			for j in range(c.y - n, c.y + n + 1):
				var id := Vector2i(i, j)
				if i < 0 or j < 0 or i >= nx or j >= ny or _index[(j * nx + i) * 3 + 1] == 0:
					continue
				var d := sec_dist(id, p)
				if d < near_r:
					need += 1
					ok += 1 if sectors.has(id) else 0
				if d < solid_r:
					need += 1
					ok += 1 if sectors.has(id) and sectors[id].body else 0
		if not more and _jobs.is_empty() and ok == need and flat:
			break
		if Time.get_ticks_msec() - t > ms:
			break
		if _threaded:
			OS.delay_msec(1)
	dirty = true
	if ok == need:
		_last = focus
		_tick()
	return float(ok) / need if need > 0 else 1.0


# ---------- consulter les rues ----------
var _seen := {}                       # secteur -> données décompressées, pour la carte et les noms de rues

func ints(id: Vector2i) -> PackedInt32Array:
	if _seen.has(id):
		return _seen[id]
	if _seen.size() > 90:
		for k: Vector2i in _seen.keys().slice(0, 40):
			_seen.erase(k)
	var o := PackedInt32Array()
	if id.x >= 0 and id.y >= 0 and id.x < nx and id.y < ny:
		var k := (id.y * nx + id.x) * 3
		if _index[k + 1] > 0:
			o = _raw(_index[k], _index[k + 1]).decompress(_index[k + 2], FileAccess.COMPRESSION_DEFLATE).to_int32_array()
	_seen[id] = o
	return o


## Rues d'un secteur : [points du monde, classe, drapeaux, largeur, nom].
func streets(id: Vector2i) -> Array:
	var d := ints(id)
	var out := []
	if d.is_empty():
		return out
	var ox := west + id.x * SEC - 400.0
	var oz := -(south + id.y * SEC) + 400.0
	var o := 10 + d[5]
	for k in d[1]:
		var q := d[o + 2]
		var n := (q >> 20) & 255
		var p := PackedVector3Array()
		for e in n:
			var v := d[o + 5 + e]
			p.append(Vector3(ox + (v & 0xffff) * 0.02, 0, oz - ((v >> 16) & 0xffff) * 0.02))
		out.append([p, q & 15, (q >> 4) & 255, ((q >> 12) & 255) * 0.1, names[d[o + 3]] if d[o + 3] >= 0 and d[o + 3] < names.size() else "", d[o], d[o + 1], d[o + 4]])
		o += 5 + n
	return out


## La rue la plus proche d'un point : {pos, dir, d, name, w, cls}. walk : là où l'on peut poser un piéton.
const COMFORT := [260.0, 160.0, 0.0, 0.0, 10.0, 35.0, 60.0, 130.0, 250.0, 200.0, 120.0, 250.0]

## main_ : préfère une vraie rue animée, même un peu plus loin.
func nearest_street(p: Vector3, reach := 300.0, named := false, main_ := false) -> Dictionary:
	var best := {}
	var n := ceili(reach / SEC)
	var c := sec_of(p)
	for ring in n + 1:
		if not best.is_empty() and best.d < (ring - 1) * SEC:
			break
		for i in range(c.x - ring, c.x + ring + 1):
			for j in range(c.y - ring, c.y + ring + 1):
				if maxi(absi(i - c.x), absi(j - c.y)) != ring:
					continue
				for s: Array in streets(Vector2i(i, j)):
					if s[1] == 12 or s[2] & 8 or (named and s[4] == "") or (not named and (s[2] & 2 or s[7] != 0)):
						continue
					var w: PackedVector3Array = s[0]
					for k in w.size() - 1:
						var a := w[k]
						var b := w[k + 1]
						var ab := b - a
						var q := a + ab * clampf((Vector3(p.x, 0, p.z) - a).dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0)
						var l: float = Vector2(q.x - p.x, q.z - p.z).length() + (COMFORT[s[1]] if main_ else 0.0)
						if l < reach and not (main_ and h(q.x, q.z) < 0.4):
							reach = l
							best = {pos = q, dir = ab.normalized(), d = l, name = s[4], w = s[3], cls = s[1]}
	return best


const INK := [Color("f7b91c"), Color("f7b91c"), Color("f2cf6b"), Color("f6e3a6"), Color("fff6df"), Color("ffffff"), Color("ffffff"), Color("f6f1e6"), Color("d9c8a2"), Color("d9c8a2"), Color("f2e8d4"), Color("d9c8a2"), Color("1d62b3")]

## Dessine un secteur de la carte : bâtiments puis rues. xf : monde (x, z) -> pixels.
func paint(c: CanvasItem, id: Vector2i, xf: Transform2D, houses := true) -> void:
	var d := ints(id)
	if d.is_empty():
		return
	var ox := west + id.x * SEC - 400.0
	var oz := -(south + id.y * SEC) + 400.0
	var px := xf.get_scale().x
	if houses:
		var o := 10
		var v := PackedVector2Array()
		var ix := PackedInt32Array()
		for k in d[0]:
			var nv := d[o] & 255
			var nt := (d[o] >> 8) & 255
			var b := v.size()
			for e in nv:
				var q := d[o + 5 + e]
				v.append(xf * Vector2(ox + (q & 0xffff) * 0.02, oz - ((q >> 16) & 0xffff) * 0.02))
			for e in nt:
				var q := d[o + 5 + nv + e]
				ix.append(b + (q & 255)); ix.append(b + ((q >> 8) & 255)); ix.append(b + ((q >> 16) & 255))
			o += 5 + nv + nt
		if ix.size() > 2:
			RenderingServer.canvas_item_add_triangle_array(c.get_canvas_item(), ix, v, PackedColorArray([Color("c9a87c")]))
	var all_ := streets(id)
	for s: Array in all_:
		if s[2] & 8:
			continue
		var w: PackedVector3Array = s[0]
		var q := PackedVector2Array()
		for e in w:
			q.append(xf * Vector2(e.x, e.z))
		c.draw_polyline(q, INK[clampi(s[1], 0, 12)], maxf((s[3] + 1.0) * px, 1.4))


func _exit_tree() -> void:
	if _threaded:
		for j in _jobs:
			WorkerThreadPool.wait_for_task_completion(j.task)
	_jobs.clear()
	if me == self:
		me = null


# ---------- fabrication d'un secteur ----------
class Job:
	var kind := 0                    # 0 quartier, 1 solides, 2 volumes lointains
	var id: Vector2i
	var raw: PackedByteArray
	var size := 0
	var d: PackedInt32Array
	var r: Region
	var task := -1
	var walls := []
	var roads := []
	var trees := {}
	var objs := {}
	var lamps := PackedVector3Array()
	var cars: Array = []
	var faces := PackedVector3Array()
	var shape: ConcavePolygonShape3D
	var buf := PackedFloat32Array()
	var count := 0
	var big := 0
	var _st := 0
	var _o := 0
	var _k := 0
	var _v := PackedVector3Array()
	var _n := PackedVector3Array()
	var _uv := PackedVector2Array()
	var _uv2 := PackedVector2Array()
	var _c := PackedColorArray()
	var _u := PackedByteArray()
	var _i := PackedInt32Array()
	const WALLS: Array[Color] = [Color8(150, 146, 138), Color8(244, 238, 224), Color8(236, 224, 196), Color8(228, 206, 164), Color8(214, 184, 136), Color8(240, 226, 176), Color8(232, 196, 160), Color8(224, 172, 148), Color8(206, 214, 206), Color8(190, 210, 214), Color8(178, 200, 186), Color8(222, 222, 220), Color8(200, 196, 188), Color8(250, 248, 242), Color8(196, 142, 104), Color8(172, 190, 208)]

	func all() -> void:
		while not step():
			pass

	func step() -> bool:
		match _st:
			0:
				if size > 0:
					d = raw.decompress(size, FileAccess.COMPRESSION_DEFLATE).to_int32_array()
					raw = PackedByteArray()
				_st = [1, 10, 20][kind]
				_o = 10
				_k = d[0] if kind < 2 else 0
			1:
				_houses(40)
				if _k <= 0:
					_fences()
					walls = _take()
					_o = 10 + d[5]
					_k = d[1]
					_st = 2
			2:
				_streets(30)
				if _k <= 0:
					roads = _take()
					_st = 3
			3:
				_things()
				return true
			10:
				_solid_houses(60)
				if _k <= 0:
					_solid_rest()
					shape = ConcavePolygonShape3D.new()
					shape.set_faces(faces)
					return true
			20:
				_volumes()
				return true
		return false

	func _take() -> Array:
		if _v.is_empty():
			return []
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = _v
		a[Mesh.ARRAY_NORMAL] = _n
		a[Mesh.ARRAY_TEX_UV] = _uv
		a[Mesh.ARRAY_TEX_UV2] = _uv2
		a[Mesh.ARRAY_COLOR] = _c
		a[Mesh.ARRAY_CUSTOM0] = _u
		a[Mesh.ARRAY_INDEX] = _i
		_v = PackedVector3Array(); _n = PackedVector3Array(); _uv = PackedVector2Array(); _uv2 = PackedVector2Array()
		_c = PackedColorArray(); _u = PackedByteArray(); _i = PackedInt32Array()
		return a

	func _quad(a: Vector3, b: Vector3, top: float, n: Vector3, l: float, hh: float, base: float, col: Color, cus: int) -> void:
		var o := _v.size()
		_v.append(a); _v.append(b); _v.append(Vector3(b.x, top, b.z)); _v.append(Vector3(a.x, top, a.z))
		for k in 4:
			_n.append(n); _c.append(col)
			_u.append(cus & 255); _u.append((cus >> 8) & 255); _u.append((cus >> 16) & 255); _u.append((cus >> 24) & 255)
			_uv2.append(Vector2(l, hh))
		_uv.append(Vector2(0, a.y - base)); _uv.append(Vector2(l, b.y - base)); _uv.append(Vector2(l, top - base)); _uv.append(Vector2(0, top - base))
		_i.append(o); _i.append(o + 2); _i.append(o + 1); _i.append(o); _i.append(o + 3); _i.append(o + 2)

	func _houses(many: int) -> void:
		while many > 0 and _k > 0:
			many -= 1
			_k -= 1
			var i0 := d[_o]
			var i1 := d[_o + 1]
			var i2 := d[_o + 2]
			var i3 := d[_o + 3]
			var fm := d[_o + 4]
			var nv := i0 & 255
			var nt := (i0 >> 8) & 255
			var win := (i0 >> 16) & 255
			var n := (i0 >> 24) & 127
			var w := (i1 >> 16) & 255
			var fl := (i1 >> 24) & 255
			var base := ((i2 & 0xffff) - 2000) * 0.01
			var hh := ((i2 >> 16) & 0xffff) * 0.01 + ((i3 >> 24) & 127) * 0.05
			var top := base + hh
			var col := WALLS[w & 15]
			var seed_ := float((i3 * 7 + d[_o + 5] * 13) & 255) / 255.0
			col.a = seed_
			var shed := fl & 1
			var p := PackedVector3Array()
			p.resize(nv)
			for k in nv:
				var q := d[_o + 5 + k]
				p[k] = Vector3((q & 0xffff) * 0.02 - 400.0, base - 0.5, -(((q >> 16) & 0xffff) * 0.02 - 400.0))
			var tail := ((i1 & 255) << 8) | ((w >> 4) << 16)
			for k in nv:
				var a := p[k]
				var b := p[(k + 1) % nv]
				var t := b - a
				var l := t.length()
				if l < 0.05:
					continue
				var front := k < 30 and (fm >> k) & 1 == 1
				_quad(a, b, top, Vector3(-t.z / l, 0, t.x / l), l, hh, base, col, win | tail | ((n | (128 if front else 0)) << 24))
			# toit : terrasse en retrait derrière l'acrotère, ou tôle
			var o := _v.size()
			var ry := top - (0.0 if shed or n == 0 else 0.5)
			var rl := (i1 >> 8) & 255
			var rc := Color8(i3 & 255, (i3 >> 8) & 255, (i3 >> 16) & 255, int(seed_ * 255.0))
			for k in nv:
				_v.append(Vector3(p[k].x, ry, p[k].z)); _n.append(Vector3.UP); _c.append(rc)
				_uv.append(Vector2(p[k].x, p[k].z)); _uv2.append(Vector2(-1, hh))
				_u.append(rl); _u.append(0); _u.append(0); _u.append(0)
			for k in nt:
				var q := d[_o + 5 + nv + k]
				_i.append(o + (q & 255)); _i.append(o + ((q >> 8) & 255)); _i.append(o + ((q >> 16) & 255))
			if fl & 2 and nv >= 4:                       # cage d'escalier au-dessus de la terrasse
				_cage(p, ry, col, seed_)
			elif fl & 4 and nv >= 4:
				_irons(p, top)
			_o += 5 + nv + nt

	func _cage(p: PackedVector3Array, y: float, col: Color, s: float) -> void:
		var e := (p[1] - p[0])
		var l := e.length()
		var g := (p[2] - p[1])
		var m := g.length()
		if l < 4.5 or m < 4.5:
			return
		e /= l
		g /= m
		var c := p[0] + e * (0.4 + s * (l - 3.6)) + g * 0.4
		var q := [c, c + e * 2.6, c + e * 2.6 + g * 3.0, c + g * 3.0]
		for k in 4:
			var a: Vector3 = q[k]
			var b: Vector3 = q[(k + 1) % 4]
			a.y = y
			b.y = y
			var t := b - a
			var ln := t.length()
			_quad(a, b, y + 2.5, Vector3(-t.z / ln, 0, t.x / ln), ln, 2.5, y, col, 10 if k == 2 else 0)
		var o := _v.size()
		for k in 4:
			_v.append(Vector3(q[k].x, y + 2.5, q[k].z)); _n.append(Vector3.UP); _c.append(Color(0.72, 0.68, 0.62, s)); _uv.append(Vector2(q[k].x, q[k].z)); _uv2.append(Vector2(-1, 2.5))
			_u.append_array([48, 0, 0, 0])
		_i.append_array([o, o + 1, o + 2, o, o + 2, o + 3])

	func _irons(p: PackedVector3Array, y: float) -> void:      # fers en attente : la maison grandira d'un étage
		for k in mini(p.size(), 4):
			var a := p[k].lerp(p[(k + 2) % p.size()], 0.03)
			a.y = y - 0.5
			for e: Vector3 in [Vector3(0.05, 0, 0), Vector3(0.20, 0, 0.16), Vector3(0.02, 0, 0.2)]:
				_quad(a + e, a + e + Vector3(0.035, 0, 0.035), y + 0.45 + e.x, Vector3(0.7, 0, 0.7), 0.1, 0.4, y, Color(0.30, 0.20, 0.15, 0.3), 1)

	func _fences() -> void:
		var o := 10 + d[5] + d[6] + d[7] + d[8]
		var ox := r.west + id.x * 256.0
		var oz := -(r.south + id.y * 256.0)
		for k in d[4]:
			var c := d[o] & 255
			var q := PackedVector3Array()
			for j in c:
				var e := d[o + 1 + j]
				var x := (e & 0xffff) * 0.02 - 400.0
				var z := -(((e >> 16) & 0xffff) * 0.02 - 400.0)
				q.append(Vector3(x, r.h(ox + x, oz + z) - 0.3, z))
			for j in c - 1:
				var t := q[j + 1] - q[j]
				t.y = 0
				var l := maxf(t.length(), 0.01)
				_quad(q[j], q[j + 1], maxf(q[j].y, q[j + 1].y) + 2.6, Vector3(-t.z / l, 0, t.x / l), l, 2.3, q[j].y + 0.3, Color(0.86, 0.80, 0.70, 0.4), 55 | 128 << 24 if false else 1)
			o += 1 + c

	# ---------- rues ----------
	## Ruban de chaussée. Au sol (drape), chaque bord suit le relief ; sur un pont, la chaussée reste plane en travers.
	func _ribbon(c: PackedVector3Array, side: PackedVector3Array, acc: PackedFloat32Array, half: float, kind_: int, lift: float, flag: int, seed_: int, drape := true) -> void:
		var o := _v.size()
		var m := c.size()
		var l := acc[m - 1]
		var ox := r.west + id.x * 256.0
		var oz := -(r.south + id.y * 256.0)
		var w := 3 if drape and half > 2.4 else 2
		for k in m:
			for s in w:
				var e := s * 2.0 / (w - 1) - 1.0
				var p := c[k] + side[k] * (half * e)
				if drape:
					p.y = r.h(ox + p.x, oz + p.z)
				p.y += lift
				_v.append(p); _n.append(Vector3.UP)
				_uv.append(Vector2(half * (1.0 + e), acc[k])); _uv2.append(Vector2(half * 2.0, l))
				_c.append(Color8(kind_ * 16, flag, seed_ & 255, 255))
				_u.append_array([int(lift * 1000.0), 0, 0, 0])
			if k < m - 1:
				for s in w - 1:
					var a := o + k * w + s
					_i.append(a); _i.append(a + w + 1); _i.append(a + 1); _i.append(a); _i.append(a + w); _i.append(a + w + 1)

	## Bout arrondi : il remplit les carrefours et les coudes.
	func _cap(c: Vector3, t: Vector3, half: float, kind_: int, lift: float, seed_: int, drape := true) -> void:
		var o := _v.size()
		var s := Vector3(-t.z, 0, t.x)
		_v.append(c + Vector3(0, lift, 0))
		for k in 6:
			var a := PI * k / 5.0
			var p := c + (s * cos(a) + t * sin(a)) * half
			if drape:
				p.y = r.h(r.west + id.x * 256.0 + p.x, -(r.south + id.y * 256.0) + p.z)
			_v.append(p + Vector3(0, lift, 0))
		for k in 7:
			_n.append(Vector3.UP); _uv.append(Vector2(half, -9.0)); _uv2.append(Vector2(half * 2.0, 1.0)); _c.append(Color8(kind_ * 16, 8, seed_ & 255, 255)); _u.append_array([int(lift * 1000.0), 0, 0, 0])
		for k in 5:
			_i.append(o); _i.append(o + 2 + k); _i.append(o + 1 + k)

	## Ligne d'une rue, redécoupée pour épouser le relief. Rend [points, côtés, distances].
	func _line(o: int, far := 9.0) -> Array:
		var n := (d[o + 2] >> 20) & 255
		var ox := r.west + id.x * 256.0
		var oz := -(r.south + id.y * 256.0)
		var ua := (d[o + 4] & 0xffff) * 0.01
		var ub := ((d[o + 4] >> 16) & 0xffff) * 0.01
		var raw_ := PackedVector3Array()
		for k in n:
			var e := d[o + 5 + k]
			raw_.append(Vector3((e & 0xffff) * 0.02 - 400.0, 0, -(((e >> 16) & 0xffff) * 0.02 - 400.0)))
		var c := PackedVector3Array()
		var side := PackedVector3Array()
		var acc := PackedFloat32Array()
		var s := 0.0
		for k in n:
			var t0 := (raw_[k] - raw_[k - 1]).normalized() if k > 0 else Vector3.ZERO
			var t1 := (raw_[k + 1] - raw_[k]).normalized() if k < n - 1 else Vector3.ZERO
			var t := (t0 + t1).normalized()
			if t == Vector3.ZERO:
				t = t0 if t0 != Vector3.ZERO else Vector3.RIGHT
			var mi := 1.0 / maxf(t.dot(t1 if k < n - 1 else t0), 0.55)
			c.append(raw_[k])
			side.append(Vector3(-t.z, 0, t.x) * mi)
			acc.append(s)
			if k < n - 1:
				var l := raw_[k].distance_to(raw_[k + 1])
				var parts := ceili(l / far)
				for q in range(1, parts):
					c.append(raw_[k].lerp(raw_[k + 1], float(q) / parts))
					side.append(Vector3(-t1.z, 0, t1.x))
					acc.append(s + l * q / parts)
				s += l
		var m := c.size()
		var ya := r.h(ox + c[0].x, oz + c[0].z) + ua
		var yb := r.h(ox + c[m - 1].x, oz + c[m - 1].z) + ub
		for k in m:
			var g := r.h(ox + c[k].x, oz + c[k].z)
			if ua + ub > 0.05:
				g = maxf(g, lerpf(ya, yb, acc[k] / maxf(s, 0.01)))
			c[k].y = g
		return [c, side, acc]

	func _streets(many: int) -> void:
		while many > 0 and _k > 0:
			many -= 1
			_k -= 1
			var a := d[_o]
			var b := d[_o + 1]
			var i2 := d[_o + 2]
			var cls := i2 & 15
			var fl := (i2 >> 4) & 255
			var half := ((i2 >> 12) & 255) * 0.05
			var n := (i2 >> 20) & 255
			var up := d[_o + 4]
			var o := _o
			_o += 5 + n
			if fl & 8:                                       # tunnel
				continue
			var paved := fl & 4 > 0
			var ln := _line(o)
			var c: PackedVector3Array = ln[0]
			var side: PackedVector3Array = ln[1]
			var acc: PackedFloat32Array = ln[2]
			var m := c.size()
			var da := (a >> 20) & 7
			var db := (b >> 20) & 7
			var kind_ := cls
			var lift := 0.055 - cls * 0.002
			if cls == 12:
				lift = 0.03
			elif not paved:
				kind_ = 13 if cls <= 7 else (14 if cls == 8 else 15)
				lift = 0.018
			elif cls >= 9:
				kind_ = 9
				lift = 0.03
			var flag := (1 if fl & 1 else 0) | (2 if da > 2 else 0) | (4 if db > 2 else 0)
			if paved and cls >= 1 and cls <= 5 and not fl & 16 and up == 0:      # trottoir de part et d'autre
				_ribbon(c, side, acc, half + (2.2 if cls < 5 else 1.5), 10, 0.022, 0, a)
			_ribbon(c, side, acc, half, kind_, lift, flag, a, up == 0)
			var t0 := (c[0] - c[1]).normalized()
			var t1 := (c[m - 1] - c[m - 2]).normalized()
			if cls != 12:
				if da >= 2:
					_cap(c[0], t0, half, kind_, lift, a, up == 0)
				if db >= 2:
					_cap(c[m - 1], t1, half, kind_, lift, a, up == 0)
			if up != 0:
				_bridge(c, side, acc, half, fl, cls)

	func _bridge(c: PackedVector3Array, side: PackedVector3Array, acc: PackedFloat32Array, half: float, fl: int, cls: int) -> void:
		var ox := r.west + id.x * 256.0
		var oz := -(r.south + id.y * 256.0)
		var m := c.size()
		var next := 9.0
		for k in m:
			var g := r.h(ox + c[k].x, oz + c[k].z)
			if k < m - 1:
				var g1 := r.h(ox + c[k + 1].x, oz + c[k + 1].z)
				for s: float in [-1.0, 1.0]:
					var p := c[k] + side[k] * (half + 0.15) * s
					var q := c[k + 1] + side[k + 1] * (half + 0.15) * s
					var low := p.y - 1.1
					var low1 := q.y - 1.1
					if not fl & 2:                            # rampe pleine : talus maçonné jusqu'au sol
						low = g - 0.3
						low1 = g1 - 0.3
					if p.y - g < 0.25 and q.y - g1 < 0.25:
						continue
					_plate(p, q, low, low1, p.y + (0.9 if cls <= 8 else 1.1), q.y + (0.9 if cls <= 8 else 1.1), side[k] * s)
				if fl & 2 and c[k].y - g > 2.0:             # dessous du tablier
					var o := _v.size()
					for q: Vector3 in [c[k] - side[k] * half, c[k] + side[k] * half, c[k + 1] + side[k + 1] * half, c[k + 1] - side[k + 1] * half]:
						_v.append(q - Vector3(0, 1.0, 0)); _n.append(Vector3.DOWN); _uv.append(Vector2(q.x, q.z)); _uv2.append(Vector2(4, 1)); _c.append(Color8(11 * 16, 0, 90, 255)); _u.append_array([0, 0, 0, 0])
					_i.append_array([o, o + 2, o + 1, o, o + 3, o + 2])
			if fl & 2 and acc[k] >= next and c[k].y - g > 3.0:
				next = acc[k] + 24.0
				var w := minf(half * 0.5, 2.2)
				var x := side[k].normalized() * w
				var t := Vector3(x.z, 0, -x.x).normalized() * 0.55
				var q := [c[k] - x - t, c[k] + x - t, c[k] + x + t, c[k] - x + t]
				for e in 4:
					_plate(q[e], q[(e + 1) % 4], g - 0.5, g - 0.5, c[k].y - 0.9, c[k].y - 0.9, (q[e] + q[(e + 1) % 4]) * 0.5 - c[k])

	func _plate(a: Vector3, b: Vector3, la: float, lb: float, ta: float, tb: float, out: Vector3) -> void:
		var o := _v.size()
		var n := (b - a).cross(Vector3.UP).normalized()
		if n.dot(out) < 0.0:
			n = -n
		var l := a.distance_to(b)
		_v.append(Vector3(a.x, la, a.z)); _v.append(Vector3(b.x, lb, b.z)); _v.append(Vector3(b.x, tb, b.z)); _v.append(Vector3(a.x, ta, a.z))
		_uv.append(Vector2(0, la)); _uv.append(Vector2(l, lb)); _uv.append(Vector2(l, tb)); _uv.append(Vector2(0, ta))
		for k in 4:
			_n.append(n); _uv2.append(Vector2(4, 1)); _c.append(Color8(11 * 16, 0, 160, 255)); _u.append_array([0, 0, 0, 0])
		_i.append_array([o, o + 2, o + 1, o, o + 3, o + 2])

	# ---------- arbres, lampadaires, étals, voitures ----------
	func _row(t: Dictionary, k: String, p: Vector3, a: float, s: float, c: Color) -> void:
		if not t.has(k):
			t[k] = PackedFloat32Array()
		var x := cos(a) * s
		var z := sin(a) * s
		t[k].append_array([x, 0.0, z, p.x, 0.0, s, 0.0, p.y, -z, 0.0, x, p.z, c.r, c.g, c.b, c.a])

	func _things() -> void:
		var ox := r.west + id.x * 256.0
		var oz := -(r.south + id.y * 256.0)
		var o := 10 + d[5] + d[6]
		for k in d[2]:
			var q := d[o]
			var e := d[o + 1]
			o += 2
			var x := ox + (q & 0xffff) * 0.02 - 400.0
			var z := oz - (((q >> 16) & 0xffff) * 0.02 - 400.0)
			var s := 0.72 + ((e >> 8) & 255) / 255.0 * 0.55
			var v := 0.84 + ((e >> 16) & 63) / 63.0 * 0.3
			_row(trees, TREES[e & 255], Vector3(x, r.h(x, z) - 0.05, z), ((e >> 16) & 255) * 0.0246, s, Color(v, v, v * 0.97, 1.0))
		for k in d[3]:
			var q := d[o]
			var e := d[o + 1]
			var up := d[o + 2] * 0.01
			o += 3
			var x := ox + (q & 0xffff) * 0.02 - 400.0
			var z := oz - (((q >> 16) & 0xffff) * 0.02 - 400.0)
			var p := Vector3(x, r.h(x, z) + up, z)
			var a := ((e >> 4) & 1023) / 1023.0 * TAU
			var val := (e >> 14) & 255
			match e & 15:
				LAMP:
					_row(objs, "lamp", p, a, 1.0, Color.WHITE)
					lamps.append(p + Vector3(cos(a), 0, -sin(a)) * 1.6)
				PYLON: _row(objs, "pylon", p, a, 1.0, Color.WHITE)
				STOP: _row(objs, "stop", p, a, 1.0, Color.WHITE)
				CATEN: _row(objs, "caten", p, a, 1.0, Color.WHITE)
				STALL: _row(objs, "stall%d" % (val % 7), p, a, 1.0, Color.WHITE)
				CAR: cars.append([val & 7, x, p.y + 0.02, z, a, val >> 3])

	# ---------- volumes solides ----------
	func _wall(a: Vector3, b: Vector3, lo: float, hi: float) -> void:
		var c := Vector3(b.x, hi, b.z)
		faces.append(Vector3(a.x, lo, a.z)); faces.append(c); faces.append(Vector3(b.x, lo, b.z))
		faces.append(Vector3(a.x, lo, a.z)); faces.append(Vector3(a.x, hi, a.z)); faces.append(c)

	func _solid_houses(many: int) -> void:
		while many > 0 and _k > 0:
			many -= 1
			_k -= 1
			var i0 := d[_o]
			var nv := i0 & 255
			var nt := (i0 >> 8) & 255
			var i2 := d[_o + 2]
			var base := ((i2 & 0xffff) - 2000) * 0.01
			var top := base + ((i2 >> 16) & 0xffff) * 0.01 + ((d[_o + 3] >> 24) & 127) * 0.05
			var p := PackedVector3Array()
			p.resize(nv)
			for k in nv:
				var q := d[_o + 5 + k]
				p[k] = Vector3((q & 0xffff) * 0.02 - 400.0, 0, -(((q >> 16) & 0xffff) * 0.02 - 400.0))
			for k in nv:
				_wall(p[k], p[(k + 1) % nv], base - 0.5, top)
			var up := Vector3(0, top - (0.0 if (d[_o + 1] >> 24) & 1 else 0.5), 0)
			for k in nt:
				var q := d[_o + 5 + nv + k]
				var a := p[q & 255]
				var b := p[(q >> 8) & 255]
				var c := p[(q >> 16) & 255]
				if (b - a).cross(c - a).y > 0.0:
					faces.append(a + up); faces.append(c + up); faces.append(b + up)
				else:
					faces.append(a + up); faces.append(b + up); faces.append(c + up)
			_o += 5 + nv + nt

	func _solid_rest() -> void:
		var ox := r.west + id.x * 256.0
		var oz := -(r.south + id.y * 256.0)
		_o = 10 + d[5]
		for k in d[1]:                                    # ponts et rampes
			var n := (d[_o + 2] >> 20) & 255
			if d[_o + 4] != 0 and not (d[_o + 2] >> 4) & 8:
				var half := ((d[_o + 2] >> 12) & 255) * 0.05
				var ln := _line(_o, 14.0)
				var c: PackedVector3Array = ln[0]
				var side: PackedVector3Array = ln[1]
				for j in c.size() - 1:
					var a := c[j] - side[j] * half
					var b := c[j] + side[j] * half
					var e := c[j + 1] - side[j + 1] * half
					var f := c[j + 1] + side[j + 1] * half
					faces.append_array([a, f, b, a, e, f] if (f - a).cross(b - a).y < 0.0 else [a, b, f, a, f, e])
					if c[j].y - r.h(ox + c[j].x, oz + c[j].z) > 0.6:
						for q: Array in [[a, e], [b, f]]:
							var hi: float = maxf(q[0].y, q[1].y) + 0.95
							_wall(q[0], q[1], minf(q[0].y, q[1].y) - 1.0, hi)
							_wall(q[1], q[0], minf(q[0].y, q[1].y) - 1.0, hi)
			_o += 5 + n
		var o := 10 + d[5] + d[6]
		for k in d[2]:                                    # troncs
			var q := d[o]
			o += 2
			_post((q & 0xffff) * 0.02 - 400.0, -(((q >> 16) & 0xffff) * 0.02 - 400.0), 0.26, 3.0, ox, oz)
		for k in d[3]:
			var q := d[o]
			var e := d[o + 1] & 15
			if d[o + 2] == 0 and e != CAR:
				_post((q & 0xffff) * 0.02 - 400.0, -(((q >> 16) & 0xffff) * 0.02 - 400.0), [0.12, 1.6, 0.8, 0.2, 0.9][e], [5.0, 20.0, 2.4, 6.0, 1.3][e], ox, oz)
			o += 3
		for k in d[4]:
			var c := d[o] & 255
			for j in c - 1:
				var q := d[o + 1 + j]
				var e := d[o + 2 + j]
				var a := Vector3((q & 0xffff) * 0.02 - 400.0, 0, -(((q >> 16) & 0xffff) * 0.02 - 400.0))
				var b := Vector3((e & 0xffff) * 0.02 - 400.0, 0, -(((e >> 16) & 0xffff) * 0.02 - 400.0))
				var y := r.h(ox + a.x, oz + a.z)
				_wall(a, b, y - 0.5, y + 2.3)
				_wall(b, a, y - 0.5, y + 2.3)
			o += 1 + c
		# relief, trois centimètres plus haut : la semelle se pose sur la chaussée, pas dedans
		for j in 16:
			for i in 16:
				var x := i * 16.0
				var y := j * 16.0
				if Region.in_zone(Vector3(ox + x + 8.0, 0, oz - y - 8.0)):
					continue
				var bi := id.x * 16 + i
				var bj := id.y * 16 + j
				var a := Vector3(x, r.node_h(bi, bj) + 0.03, -y)
				var b := Vector3(x + 16.0, r.node_h(bi + 1, bj) + 0.03, -y)
				var c := Vector3(x, r.node_h(bi, bj + 1) + 0.03, -y - 16.0)
				var e := Vector3(x + 16.0, r.node_h(bi + 1, bj + 1) + 0.03, -y - 16.0)
				faces.append(a); faces.append(e); faces.append(b); faces.append(a); faces.append(c); faces.append(e)

	func _post(x: float, z: float, w: float, hh: float, ox: float, oz: float) -> void:
		var y := r.h(ox + x, oz + z)
		var a := Vector3(x - w, 0, z + w)
		var b := Vector3(x + w, 0, z + w)
		var c := Vector3(x + w, 0, z - w)
		var e := Vector3(x - w, 0, z - w)
		_wall(a, b, y - 0.5, y + hh); _wall(b, c, y - 0.5, y + hh); _wall(c, e, y - 0.5, y + hh); _wall(e, a, y - 0.5, y + hh)

	# ---------- volumes lointains ----------
	func _volumes() -> void:
		count = d[0]
		big = d[1]
		buf.resize(count * 20)
		var o := 2
		var k := 0
		for i in count:
			var q := d[o]
			var w := (d[o + 1] & 0xffff) * 0.05
			var l := ((d[o + 1] >> 16) & 0xffff) * 0.05
			var y := ((d[o + 2] & 0xffff) - 2000) * 0.01
			var hh := ((d[o + 2] >> 16) & 0xffff) * 0.01
			var c := d[o + 3]
			var a := ((c >> 24) & 127) / 127.0 * PI * 0.5
			var e := d[o + 4]
			var t := WALLS[e & 15]
			var ca := cos(a)
			var sa := sin(a)
			buf[k] = ca * w; buf[k + 1] = 0.0; buf[k + 2] = sa * l; buf[k + 3] = (q & 0xffff) * 0.025 - 400.0
			buf[k + 4] = 0.0; buf[k + 5] = hh + 2.0; buf[k + 6] = 0.0; buf[k + 7] = y - 2.0
			buf[k + 8] = -sa * w; buf[k + 9] = 0.0; buf[k + 10] = ca * l; buf[k + 11] = -(((q >> 16) & 0xffff) * 0.025 - 400.0)
			buf[k + 12] = t.r; buf[k + 13] = t.g; buf[k + 14] = t.b; buf[k + 15] = float((e >> 4) & 15) / 15.0
			buf[k + 16] = (c & 255) / 255.0; buf[k + 17] = ((c >> 8) & 255) / 255.0; buf[k + 18] = ((c >> 16) & 255) / 255.0; buf[k + 19] = float((e >> 8) & 255) + float((e >> 24) & 127) * 64.0
			o += 5
			k += 20
