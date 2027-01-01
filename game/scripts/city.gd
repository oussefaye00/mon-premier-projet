class_name City
extends Node3D
## La ville en flux continu : seules les dalles proches existent en détail. Rien d'autre n'est gardé en mémoire.

const TILE := 128.0
const NX := 11
const NY := 11
const WEST := -768.0
const SOUTH := -640.0

class Slot:
	var node: Node3D
	var mid_i: MeshInstance3D
	var data: TileMid
	var near: Node3D
	var state := 0          # 0 rien, 1 moyen, 2 proche
	var want := 0
	var shape: Resource

signal near_ready(id: Vector2i)

var focus := Vector3.ZERO
var ahead := Vector3.ZERO
var near_r := 72.0
var mid_r := 360.0
var slots := {}
var far_node: Node3D
var mat := {}
var parked_dirty := true
var _pending := ""            # chargement en cours (un seul à la fois)
var _pending_id := Vector2i.ZERO
var _mask_img: Image
var _mask_tex: ImageTexture
var _threaded := not OS.has_feature("web")
var loads := 0
## Dit si le fichier d'une dalle est déjà là. Sans réponse, il l'est toujours : dans l'application, toute la ville est sur le téléphone.
var there := Callable()
var _net: JavaScriptObject            # dans un navigateur, la page web télécharge les dalles au fil du jeu
var _net_at := Vector2i(-99, -99)


func _ready() -> void:
	_mask_img = Image.create(NX + 2, NY + 2, false, Image.FORMAT_R8)
	_mask_tex = ImageTexture.create_from_image(_mask_img)
	if OS.has_feature("web"):
		_net = JavaScriptBridge.get_interface("Ville")
		if _net:
			there = func(f: String) -> bool: return FileAccess.file_exists(f)
	_materials()
	_far()


static func tile_of(p: Vector3) -> Vector2i:
	return Vector2i(int(floor((p.x - WEST) / TILE)), int(floor((-p.z - SOUTH) / TILE)))


func file_of(kind: int, id: Vector2i) -> String:
	return "%s/%s_%d_%d.res" % ["/tmp/ville" if _net else "res://assets/tiles", "m" if kind == 1 else "n", id.x, id.y]


func by_net() -> bool:
	return _net != null


## Le menu est à l'écran : la page web peut lever son rideau.
func opened() -> void:
	if _net:
		_net.pret()


## Le sol détaillé est-il en place sous ce point ? Hors de la zone, il n'y a rien à attendre.
func ready_at(p: Vector3) -> bool:
	var id := tile_of(p)
	return id.x < 0 or id.y < 0 or id.x >= NX or id.y >= NY or is_near(p)


static func rect_dist(id: Vector2i, p: Vector3) -> float:
	var x := WEST + (id.x + 0.5) * TILE
	var y := SOUTH + (id.y + 0.5) * TILE
	var dx := maxf(absf(p.x - x) - TILE * 0.5, 0.0)
	var dy := maxf(absf(-p.z - y) - TILE * 0.5, 0.0)
	return sqrt(dx * dx + dy * dy)


func _shader(name: String, tex: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % name)
	for k: String in tex:
		m.set_shader_parameter(k, tex[k])
	return m


func _materials() -> void:
	var fa: TextureLayered = load("res://assets/tex/facade_a.png")
	var fb: TextureLayered = load("res://assets/tex/facade_b.png")
	var ga: TextureLayered = load("res://assets/tex/ground_a.png")
	var gb: TextureLayered = load("res://assets/tex/ground_b.png")
	var zl: Texture2D = load("res://assets/tex/zone_light.png")
	var acc := PackedColorArray()
	for c in [[36, 84, 140], [30, 108, 96], [92, 58, 36], [232, 232, 226], [24, 116, 156], [66, 98, 58], [120, 38, 32], [120, 124, 126], [44, 62, 84], [196, 150, 46], [150, 104, 66], [60, 140, 120]]:
		acc.append(Color8(c[0], c[1], c[2]))
	var sh: Texture2D = load("res://assets/tex/shore.png")
	var rect := Vector4(-2656, -2656, 5184, 5184)
	mat.facade = _shader("facade", {tex_a = fa, tex_b = fb, zone_light = zl, accents = acc})
	mat.facade_far = _shader("facade_far", {tex_a = fa, accents = acc, tile_mask = _mask_tex, zone_light = zl})
	mat.ground = _shader("ground", {tex_a = ga, tex_b = gb, zone_light = zl})
	mat.ground_far = _shader("ground_far", {tex = load("res://assets/tex/outer_ground.jpg"), tile_mask = _mask_tex, zone_light = zl, shore = sh, shore_rect = rect})
	mat.details = _shader("details", {atlas = load("res://assets/tex/props_atlas.png"), zone_light = zl})
	mat.cut = _shader("cutout", {atlas = load("res://assets/tex/cut.png"), zone_light = zl})
	mat.sea = _shader("sea", {noise = load("res://assets/tex/noise.png"), shore = sh, shore_rect = rect, zone_light = zl})


func _mi(mesh: Mesh, m: Material, parent: Node, shadow := true) -> MeshInstance3D:
	if mesh == null:
		return null
	var i := MeshInstance3D.new()
	i.mesh = mesh
	i.material_override = m
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	i.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(i)
	return i


func _far() -> void:
	far_node = Node3D.new()
	add_child(far_node)
	var f: FarData = load("res://assets/tiles/far.res")
	for k in f.names.size():
		var b := f.names[k].begins_with("b")
		var i := _mi(f.meshes[k], mat.facade_far if b else mat.ground_far, far_node, false)
		i.position = f.origins[k]
		if b:
			i.extra_cull_margin = 4.0
	# mer : anneaux de plus en plus larges
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[float] = [0.0, 20, 45, 80, 130, 200, 300, 450, 700, 1200, 2400, 6000]
	var seg := 40
	for r in rings.size():
		for s in seg + 1:
			var a := TAU * s / seg
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(cos(a) * rings[r], 0, sin(a) * rings[r]))
	for r in rings.size() - 1:
		for s in seg:
			var a := r * (seg + 1) + s
			var b := a + seg + 1
			for q: int in [a, a + 1, b, a + 1, b + 1, b]:
				st.add_index(q)
	sea = _mi(st.commit(), mat.sea, self, false)

var sea: MeshInstance3D


func _process(_dt: float) -> void:
	sea.position = Vector3(snappedf(focus.x, 4.0), 0.0, snappedf(focus.z, 4.0))
	step()


## Avance d'un petit pas : au plus une ressource terminée par image, pour ne jamais bloquer le jeu.
func step(sync := false) -> bool:
	if _pending != "":
		if _threaded and not sync:
			var s := ResourceLoader.load_threaded_get_status(_pending)
			if s == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				return true
		var r: Resource = ResourceLoader.load_threaded_get(_pending) if _threaded else ResourceLoader.load(_pending, "", ResourceLoader.CACHE_MODE_IGNORE)
		_pending = ""
		loads += 1
		if r:
			_install(_pending_id, r)
		return true
	# que faut-il ? les dalles les plus proches d'abord, en anticipant le déplacement
	var best := 1e9
	var bid := Vector2i.ZERO
	var kind := 0
	var p := focus + ahead
	if _net and tile_of(focus) != _net_at:
		_net_at = tile_of(focus)
		_net.at(_net_at.x, _net_at.y)
	for i in NX:
		for j in NY:
			var id := Vector2i(i, j)
			var d := rect_dist(id, focus)
			var s: Slot = slots.get(id)
			if s == null:
				if d < mid_r:
					var c := minf(d, rect_dist(id, p))
					if c < best and (not there.is_valid() or there.call(file_of(1, id))):
						best = c; bid = id; kind = 1
			else:
				if d > mid_r + 50.0:
					s.node.queue_free()
					slots.erase(id)
					_mask(id, 0.0)
					parked_dirty = true
				elif s.state == 2 and d > near_r + 34.0:
					s.near.queue_free()
					s.near = null
					s.state = 1
					s.mid_i.visible = true
					_vis(s, true)
				elif s.state == 1 and minf(d, rect_dist(id, p)) < near_r:
					var c := minf(d, rect_dist(id, p)) - 30.0
					if c < best and (not there.is_valid() or there.call(file_of(2, id))):
						best = c; bid = id; kind = 2
	if kind == 0:
		return false
	_pending = file_of(kind, bid)
	_pending_id = bid
	if _threaded:
		ResourceLoader.load_threaded_request(_pending, "", false, ResourceLoader.CACHE_MODE_IGNORE)
	return true


func _vis(s: Slot, mid: bool) -> void:
	for c in s.node.get_children():
		if c.has_meta("mid"):
			c.visible = mid


func _install(id: Vector2i, r: Resource) -> void:
	if r is TileMid:
		if slots.has(id):
			return
		var s := Slot.new()
		s.data = r
		s.node = Node3D.new()
		s.node.position = r.origin
		add_child(s.node)
		_mi(r.ground, mat.ground, s.node, false)
		s.mid_i = _mi(r.mid, mat.facade, s.node)
		var t := _mi(r.trees, mat.cut, s.node)
		if s.mid_i == null:
			s.mid_i = MeshInstance3D.new()
			s.node.add_child(s.mid_i)
		for q: Node in [s.mid_i, t]:
			if q:
				q.set_meta("mid", true)
		s.state = 1
		slots[id] = s
		_mask(id, 1.0)
		parked_dirty = true
	elif slots.has(id):
		var s: Slot = slots[id]
		if s.state == 2:
			return
		s.near = Node3D.new()
		s.node.add_child(s.near)
		_mi(r.near, mat.facade, s.near)
		var det := _mi(r.det, mat.details, s.near)
		if det:
			det.set_meta("det", true)
		_mi(r.cut, mat.cut, s.near, false)
		var sh := _mi(s.data.trees, mat.cut, s.near)          # l'ombre des arbres vient du feuillage simplifié, quatre fois plus léger
		if sh:
			sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		_shade(s)
		if r.col:
			var b := StaticBody3D.new()
			b.collision_layer = 1
			b.collision_mask = 0
			var c := CollisionShape3D.new()
			c.shape = r.col
			b.add_child(c)
			s.near.add_child(b)
		s.state = 2
		_vis(s, false)
		near_ready.emit(id)


## Les petits objets ne projettent une ombre qu'en qualité élevée.
func _shade(s: Slot) -> void:
	for c in s.near.get_children():
		if c.has_meta("det"):
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if fine_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


var fine_shadows := true:
	set(v):
		fine_shadows = v
		for id: Vector2i in slots:
			if slots[id].near:
				_shade(slots[id])


func _mask(id: Vector2i, v: float) -> void:
	_mask_img.set_pixel(id.x + 1, id.y + 1, Color(v, v, v))
	_mask_tex.update(_mask_img)


func is_near(p: Vector3) -> bool:
	var s: Slot = slots.get(tile_of(p))
	return s != null and s.state == 2


## Charge tout de suite ce qu'il faut autour d'un point (nouvelle partie, téléportation). Rend la fraction restante.
func settle(p: Vector3, budget_ms := 25) -> float:
	focus = p
	ahead = Vector3.ZERO
	var t := Time.get_ticks_msec()
	while step(budget_ms > 100) and Time.get_ticks_msec() - t < budget_ms:
		pass
	var need := 0
	var ok := 0
	for i in NX:
		for j in NY:
			var id := Vector2i(i, j)
			var d := rect_dist(id, p)
			var s: Slot = slots.get(id)
			if d < mid_r:
				need += 1
				ok += 1 if s else 0
			if d < near_r:
				need += 1
				ok += 1 if s and s.state == 2 else 0
	return float(ok) / maxi(need, 1)
