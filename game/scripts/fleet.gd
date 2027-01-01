class_name Fleet
extends Node3D
## Dessine tous les véhicules, garés ou en mouvement, avec très peu d'appels : un lot par modèle et par niveau de détail.

const MODELS: Array[String] = ["berline", "compacte", "suv", "pickup", "taxi", "van", "minibus", "car_rapide", "bus", "moto_pilote", "moto"]
const PAINTS := ["d8d9d6", "b9bcc0", "2e3236", "7f1d22", "24405f", "e9e7e0", "5d6468", "8c6b3a", "1f5a52", "c7c2b4", "3b3f44", "9aa3ab"]
const CAP: Array[int] = [26, 60, 130]
var near_d := 26.0
var mid_d := 85.0
var far_d := 340.0
var data: VehicleData
var mat: ShaderMaterial
var blob: MultiMeshInstance3D
var beam: MultiMeshInstance3D           # lumière des phares sur la chaussée
var guests: Callable                      # donne les véhicules du joueur : ombre et phares comme les autres
var _mm: Array[MultiMesh] = []
var _node: Array[MultiMeshInstance3D] = []
var _parked := PackedInt32Array()          # nombre de garés dans chaque lot
var _live := PackedInt32Array()
var _blob_parked := 0
var _blob_live := 0
var _beams := 0
var _cars: Array = []                      # garés connus : [modèle, Transform3D, teinte, position]
var _solid := {}                           # dalle -> volume physique de ses voitures garées
var _last := Vector3.INF
var _lastf := Vector3.ZERO
var _eye := Vector3.ZERO
var _fwd := Vector3.FORWARD
static var paints: Array[Color] = []


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	data = load("res://assets/vehicles/vehicles.res")
	if paints.is_empty():
		for c: String in PAINTS:
			paints.append(Color(c).srgb_to_linear())
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/vehicle.gdshader")
	mat.set_shader_parameter("veh_a", load("res://assets/tex/veh_a.png"))
	mat.set_shader_parameter("veh_b", load("res://assets/tex/veh_b.png"))
	mat.set_shader_parameter("zone_light", load("res://assets/tex/zone_light.png"))
	for m in MODELS.size():
		for l in 3:
			var mm := _multi(data.meshes["%s_%d" % [MODELS[m], l]], CAP[l])
			var n := MultiMeshInstance3D.new()
			n.multimesh = mm
			n.material_override = mat
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if l < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.visible = false
			add_child(n)
			_mm.append(mm)
			_node.append(n)
	_parked.resize(_mm.size())
	_live.resize(_mm.size())
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE
	blob = MultiMeshInstance3D.new()
	blob.multimesh = _multi(pm, 220)
	beam = MultiMeshInstance3D.new()
	beam.multimesh = _multi(pm, 40)
	for q: Array in [[blob, "blob"], [beam, "beam"]]:
		var bm := ShaderMaterial.new()
		bm.shader = load("res://shaders/%s.gdshader" % q[1])
		q[0].material_override = bm
		q[0].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(q[0])


func _multi(mesh: Mesh, cap: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = cap
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-40000, -60, -40000), Vector3(80000, 600, 80000))
	return mm


## Relit les voitures garées des dalles présentes.
func set_parked(city: City, region: Region) -> void:
	_cars.clear()
	for id: Vector2i in city.slots:
		var s: City.Slot = city.slots[id]
		var p := s.data.parked
		var fresh := not _solid.has(id)
		if fresh:
			_solid[id] = StaticBody3D.new()
			_solid[id].collision_layer = 4
			_solid[id].collision_mask = 0
		for i in range(0, p.size(), 6):
			var pos := s.data.origin + Vector3(p[i + 1], p[i + 2], p[i + 3])
			_cars.append([int(p[i]), parked_xf(pos, p[i + 4]), p[i + 5], pos])
			if fresh:
				var d: Dictionary = data.dims[MODELS[int(p[i])]]
				var c := CollisionShape3D.new()
				c.shape = BoxShape3D.new()
				c.shape.size = Vector3(d.W, d.H - 0.25, d.L)
				c.transform = parked_xf(pos, p[i + 4]).translated_local(Vector3(0, d.H * 0.5 + 0.12, 0))
				_solid[id].add_child(c)
		if fresh:
			add_child(_solid[id])
	for id: Vector2i in region.sectors:
		var s: Region.Sector = region.sectors[id]
		var k := id + Vector2i(1000, 1000)
		var fresh: bool = s.body != null and not _solid.has(k) and not s.cars.is_empty()
		if fresh:
			_solid[k] = StaticBody3D.new()
			_solid[k].collision_layer = 4
			_solid[k].collision_mask = 0
		for q: Array in s.cars:
			var pos := Vector3(q[1], q[2], q[3])
			_cars.append([q[0], parked_xf(pos, q[4]), q[5], pos])
			if fresh:
				var d: Dictionary = data.dims[MODELS[q[0]]]
				var c := CollisionShape3D.new()
				c.shape = BoxShape3D.new()
				c.shape.size = Vector3(d.W, d.H - 0.25, d.L)
				c.transform = parked_xf(pos, q[4]).translated_local(Vector3(0, d.H * 0.5 + 0.12, 0))
				_solid[k].add_child(c)
		if fresh:
			add_child(_solid[k])
	for id: Vector2i in _solid.keys():
		if not city.slots.has(id) and not (id.x >= 1000 and region.sectors.has(id - Vector2i(1000, 1000)) and region.sectors[id - Vector2i(1000, 1000)].body):
			_solid[id].queue_free()
			_solid.erase(id)
	_last = Vector3.INF


static func parked_xf(pos: Vector3, a: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, atan2(cos(a), -sin(a))), pos)


## Début d'image : replace les garés si le regard a changé, vide les places mobiles.
func begin(eye: Transform3D) -> void:
	_eye = eye.origin
	_fwd = -eye.basis.z
	if _eye.distance_squared_to(_last) > 25.0 or _fwd.dot(_lastf) < 0.985:
		_last = _eye
		_lastf = _fwd
		_parked.fill(0)
		_blob_parked = 0
		for c: Array in _cars:
			var e: Vector3 = c[3] - _eye
			var d := e.length()
			if d < far_d and (d < 14.0 or e.dot(_fwd) > d * -0.05):
				var h := int(c[2]) % 1000
				_add(_parked, c[0], c[1], tint(c[0], h), 0.0, 0.0, 0, d)
				if d < 60.0 and _blob_parked < 120:
					_shade(_blob_parked, c[1], MODELS[c[0]], d)
					_blob_parked += 1
	for i in _live.size():
		_live[i] = _parked[i]
	_blob_live = _blob_parked
	_beams = 0


static func tint(model: int, h: int) -> Color:
	var c := paints[h % paints.size()] if model < 4 or model >= 9 else (paints[5 if h % 3 else 1] if model == 5 else Color.WHITE)
	c.a = float(h % 97) / 97.0
	return c


func put(model: int, xf: Transform3D, paint: Color, spin: float, steer: float, bits: int) -> void:
	var e := xf.origin - _eye
	var d := e.length()
	if bits & 2:
		_light(xf, MODELS[model], d)
	if d > far_d or (d > 12.0 and e.dot(_fwd) < d * 0.1) or (d < 8.0 and _inside(xf, MODELS[model])):
		return
	_add(_live, model, xf, paint, spin, steer, bits, d)
	if d < 60.0 and _blob_live < 220:
		_shade(_blob_live, xf, MODELS[model], d)
		_blob_live += 1


## La caméra se trouve dans la caisse : on ne dessine pas ce véhicule, sinon il boucherait la vue.
func _inside(xf: Transform3D, nm: String) -> bool:
	var q: Dictionary = data.dims[nm]
	var p := (_eye - xf.origin) * xf.basis
	return absf(p.x) < q.W * 0.5 + 0.15 and absf(p.z) < q.L * 0.5 + 0.15 and p.y > -0.2 and p.y < q.H + 0.12


func _add(count: PackedInt32Array, model: int, xf: Transform3D, paint: Color, spin: float, steer: float, bits: int, d: float) -> void:
	var l := 0 if d < near_d else (1 if d < mid_d else 2)
	var k := model * 3 + l
	while count[k] >= CAP[l]:
		l += 1
		k += 1
		if l > 2:
			return
	var i := count[k]
	count[k] = i + 1
	var mm := _mm[k]
	mm.set_instance_transform(i, xf)
	mm.set_instance_color(i, paint)
	mm.set_instance_custom_data(i, Color(spin, steer, float(bits), 0.0))


func _shade(i: int, xf: Transform3D, nm: String, d: float) -> void:
	var q: Dictionary = data.dims[nm]
	var b := xf.basis * Basis.from_scale(Vector3(q.W + 0.7, 1.0, q.L + 0.7))
	blob.multimesh.set_instance_transform(i, Transform3D(b, xf.origin + Vector3(0, 0.012, 0)))
	blob.multimesh.set_instance_color(i, Color(0, 0, 0, 0.62 * smoothstep(60.0, 40.0, d)))


## Nappe de lumière devant les phares. On la voit arriver avant la voiture qui nous suit.
func _light(xf: Transform3D, nm: String, d: float) -> void:
	if d > 95.0 or _beams >= 40 or (xf.origin + xf.basis.z * 12.0 - _eye).dot(_fwd) < 0.0:
		return
	var q: Dictionary = data.dims[nm]
	var b := xf.basis * Basis.from_scale(Vector3(6.4 + q.W * 2.4, 1.0, 24.0))
	beam.multimesh.set_instance_transform(_beams, Transform3D(b, xf * Vector3(0, 0.03, q.L * 0.5 + 11.6)))
	beam.multimesh.set_instance_color(_beams, Color(1, 1, 1, smoothstep(95.0, 55.0, d)))
	_beams += 1


func finish() -> void:
	if guests.is_valid():
		for r: Ride in guests.call():
			if r.visible and r.is_inside_tree():
				var xf := r.get_global_transform_interpolated()
				var d := xf.origin.distance_to(_eye)
				if d < 60.0 and _blob_live < 220:
					_shade(_blob_live, xf, r.model, d)
					_blob_live += 1
				if r.driving and r.lights_on:
					_light(xf, r.model, d)
	beam.visible = _beams > 0
	beam.multimesh.visible_instance_count = _beams
	for k in _mm.size():
		var n := _live[k]
		_node[k].visible = n > 0
		if n != _mm[k].visible_instance_count:
			_mm[k].visible_instance_count = n
	blob.multimesh.visible_instance_count = _blob_live
