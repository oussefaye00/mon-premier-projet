class_name Rooms
extends Node3D
## Intérieurs où l'on peut vraiment entrer. Les pièces sont construites à la demande, loin au-dessus de la ville, et libérées en sortant.
## Les commerces sont inventés ; seules les rues où ils se trouvent sont réelles.

const HIGH := 420.0
const CARE := 1000                    # prix d'un soin (FCFA)
const S := 2048.0
const CELL := {
	sign_chambre = [0, 1728, 512, 112], sign_atelier = [512, 1728, 512, 112], sign_gargote = [1024, 1728, 512, 112], sign_boutique = [1536, 1728, 512, 112],
	floor_chambre = [0, 1840, 192, 192], floor_atelier = [192, 1840, 192, 192], floor_gargote = [384, 1840, 192, 192], floor_boutique = [192, 1840, 192, 192],
	sign_sante = [1536, 1936, 512, 112], door_sante = [888, 1840, 104, 208],
	door_chambre = [576, 1840, 104, 208], door_atelier = [680, 1840, 104, 208], door_gargote = [784, 1840, 104, 208], door_boutique = [888, 1840, 104, 208],
	ardoise = [992, 1840, 192, 192], calendrier = [1184, 1840, 144, 192], radio = [1328, 1840, 192, 112], planche = [1152, 1456, 128, 128], natte = [1024, 1456, 128, 128], tole = [1280, 1456, 128, 128],
	wax0 = [0, 896, 128, 128], wax1 = [128, 896, 128, 128], wax2 = [256, 896, 128, 128], wax3 = [384, 896, 128, 128], wax4 = [512, 896, 128, 128], wax5 = [640, 896, 128, 128], wax6 = [768, 896, 128, 128], wax7 = [896, 896, 128, 128],
	mangues = [1024, 896, 128, 128], tomates = [1152, 896, 128, 128], oranges = [1280, 896, 128, 128], oignons = [1408, 896, 128, 128], legumes = [1536, 896, 128, 128],
	affiche0 = [0, 1024, 128, 176], affiche2 = [256, 1024, 128, 176], affiche3 = [384, 1024, 128, 176], affiche4 = [512, 1024, 128, 176], affiche7 = [896, 1024, 128, 176],
	casier0 = [1216, 1112, 64, 88], casier1 = [1280, 1112, 64, 88], sac_riz = [1472, 1112, 128, 88], carton = [1600, 1112, 128, 88],
}
const INFO := {
	chambre = {name = "Chez Tata Coumba", icon = "bed", size = Vector3(4.4, 2.8, 3.8), wall = Color("e8dcc0"), low = Color("3a78a8")},
	atelier = {name = "Atelier de Maïmouna", icon = "content_cut", size = Vector3(5.6, 2.9, 4.4), wall = Color("efe3cd"), low = Color("8c3a4e")},
	gargote = {name = "Gargote du Rail", icon = "restaurant", size = Vector3(6.6, 2.9, 5.0), wall = Color("f0dfae"), low = Color("c2632e")},
	sante = {name = "Poste de santé", icon = "local_hospital"},
	boutique = {name = "Boutique Sunu Kër", icon = "storefront", size = Vector3(4.8, 2.9, 3.8), wall = Color("e6e6d2"), low = Color("3c8a62")},
}
## Emplacement des portes sur de vraies rues : point au sol devant la façade, puis normale de la façade (trouvés par rayons, voir docs).
const PLACES := {
	chambre = [Vector3(-170.19, 5.39, -604.68), 0.686],        # rue Joris, près de la gare
	gargote = [Vector3(-181.06, 5.91, -599.59), 0.199],        # rue Joris
	atelier = [Vector3(-588.64, 25.13, -91.01), -1.570],       # avenue du Président Lamine Gueye, face à Sandaga
	boutique = [Vector3(-80.51, 18.96, -66.80), 1.564],        # avenue Léopold Sédar Senghor, place de l'Indépendance
	sante = [Vector3(-361.10, 26.33, 229.12), 1.624],          # rue Moussé Diop (on se fait soigner au guichet, sans entrer)
}
var g: Game
var doors: Array = []                # {id, name, icon, pos, yaw, out}
var here := ""
var node: Node3D
var entry := Vector3.ZERO
var people := {}                     # personnages de la pièce
var fan: Node3D
var _mat: StandardMaterial3D
var _plain: StandardMaterial3D
var _lamp: OmniLight3D
var _day: MeshInstance3D
var _day_mat: StandardMaterial3D
var _from := {}


func _init(game: Game) -> void:
	g = game
	name = "Rooms"


func _ready() -> void:
	_mat = StandardMaterial3D.new()
	_mat.albedo_texture = load("res://assets/tex/props_atlas.png")
	_mat.vertex_color_use_as_albedo = true
	_mat.vertex_color_is_srgb = true
	_mat.roughness = 0.82
	_mat.metallic_specular = 0.25
	_plain = StandardMaterial3D.new()
	_plain.vertex_color_use_as_albedo = true
	_plain.vertex_color_is_srgb = true
	_plain.roughness = 0.78
	_plain.metallic_specular = 0.3
	for id: String in PLACES:
		var q: Array = PLACES[id]
		var p: Vector3 = q[0]
		var yaw: float = q[1]
		doors.append({id = id, name = INFO[id].name, icon = INFO[id].icon, pos = p, yaw = yaw})
		_front(id, p, yaw)


# ---------- petite géométrie ----------
class Kit:
	var st := SurfaceTool.new()              # faces illustrées, prises dans l'atlas du mobilier
	var pl := SurfaceTool.new()              # faces unies
	var n_st := 0
	var n_pl := 0

	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		pl.begin(Mesh.PRIMITIVE_TRIANGLES)

	func uv_of(cell: String) -> Rect2:
		var c: Array = Rooms.CELL[cell]
		return Rect2(Vector2(c[0] + 1.0, c[1] + 1.0) / S, Vector2(c[2] - 2.0, c[3] - 2.0) / S)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, r := Rect2(), shade := [1.0, 1.0, 1.0, 1.0]) -> void:
		var plain := r.size == Vector2.ZERO
		var o := pl if plain else st
		if plain:
			n_pl += 1
		else:
			n_st += 1
		var n := (b - a).cross(c - a).normalized()
		var p := [a, b, c, d]
		var t := [r.position + Vector2(0, r.size.y), r.end, r.position + Vector2(r.size.x, 0), r.position]
		for i: int in [0, 2, 1, 0, 3, 2]:
			o.set_normal(n)
			o.set_color(Color(col.r * shade[i], col.g * shade[i], col.b * shade[i]))
			o.set_uv(t[i])
			o.add_vertex(p[i])

	func box(at: Vector3, size: Vector3, col: Color, cell := "", yaw := 0.0, only := "") -> void:
		var h := size * 0.5
		var b := Basis(Vector3.UP, yaw)
		var P := func(x: float, y: float, z: float) -> Vector3: return at + b * Vector3(x * h.x, y * h.y, z * h.z)
		var r := uv_of(cell) if cell != "" else Rect2()
		var w := Color.WHITE if cell != "" and only != "" else col
		quad(P.call(-1, -1, 1), P.call(1, -1, 1), P.call(1, 1, 1), P.call(-1, 1, 1), w, r if only in ["", "z", "devant"] else Rect2(), [0.8, 0.8, 1.0, 1.0])
		quad(P.call(1, -1, -1), P.call(-1, -1, -1), P.call(-1, 1, -1), P.call(1, 1, -1), col, r if only in ["", "z"] else Rect2(), [0.8, 0.8, 1.0, 1.0])
		quad(P.call(1, -1, 1), P.call(1, -1, -1), P.call(1, 1, -1), P.call(1, 1, 1), col, r if only == "" else Rect2(), [0.75, 0.75, 0.95, 0.95])
		quad(P.call(-1, -1, -1), P.call(-1, -1, 1), P.call(-1, 1, 1), P.call(-1, 1, -1), col, r if only == "" else Rect2(), [0.75, 0.75, 0.95, 0.95])
		quad(P.call(-1, 1, 1), P.call(1, 1, 1), P.call(1, 1, -1), P.call(-1, 1, -1), w if only == "dessus" else col, r if only in ["", "dessus"] else Rect2())
		quad(P.call(-1, -1, -1), P.call(1, -1, -1), P.call(1, -1, 1), P.call(-1, -1, 1), col, Rect2(), [0.5, 0.5, 0.5, 0.5])

	func tube(at: Vector3, r0: float, r1: float, h: float, col: Color, n := 14, axis := Vector3.UP, cap := true) -> void:
		var b := Basis(Quaternion(Vector3.UP, axis.normalized())) if axis != Vector3.UP else Basis.IDENTITY
		for i in n:
			var a0 := TAU * i / n
			var a1 := TAU * (i + 1) / n
			var p := func(a: float, r: float, y: float) -> Vector3: return at + b * Vector3(cos(a) * r, y, sin(a) * r)
			quad(p.call(a1, r0, 0.0), p.call(a0, r0, 0.0), p.call(a0, r1, h), p.call(a1, r1, h), col, Rect2(), [0.8, 0.8, 1.0, 1.0])
			if cap:
				quad(p.call(a1, r1, h), p.call(a0, r1, h), at + b * Vector3(0, h, 0), at + b * Vector3(0, h, 0), col)

	func done(parent: Node3D, m: Material, plain: Material) -> MeshInstance3D:
		var i := MeshInstance3D.new()
		var a := ArrayMesh.new()
		if n_st > 0:
			st.commit(a)
			a.surface_set_material(a.get_surface_count() - 1, m)
		if n_pl > 0:
			pl.commit(a)
			a.surface_set_material(a.get_surface_count() - 1, plain)
		i.mesh = a
		i.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		parent.add_child(i)
		return i


# ---------- devantures ----------
func _front(id: String, p: Vector3, yaw: float) -> void:
	var n := Node3D.new()
	n.name = "Porte_" + id
	add_child(n)
	n.position = p
	n.rotation.y = yaw
	var k := Kit.new()
	var stone := Color("cbbfa6")
	k.box(Vector3(0, 1.08, 0.02), Vector3(1.0, 2.16, 0.10), stone)
	k.box(Vector3(0, 1.05, 0.075), Vector3(0.86, 2.06, 0.05), Color("4a4038"), "door_" + id, 0.0, "devant")
	for x: float in [-0.56, 0.56]:
		k.box(Vector3(x, 1.1, 0.07), Vector3(0.14, 2.24, 0.16), stone)
	k.box(Vector3(0, 2.24, 0.07), Vector3(1.26, 0.14, 0.18), stone)
	k.box(Vector3(0, 0.05, 0.28), Vector3(1.3, 0.12, 0.5), Color("a89c86"))
	k.box(Vector3(0, 2.72, 0.12), Vector3(2.5, 0.56, 0.06), Color("3a2a20"), "sign_" + id, 0.0, "devant")
	k.tube(Vector3(0.95, 2.18, 0.2), 0.05, 0.09, 0.14, Color("f4e3a8"), 10)
	k.done(n, _mat, _plain)
	var l := OmniLight3D.new()
	l.position = Vector3(0.6, 2.2, 0.8)
	l.light_color = Color(1.0, 0.82, 0.55)
	l.omni_range = 5.0
	l.light_energy = 1.2
	l.distance_fade_enabled = true
	l.distance_fade_begin = 30.0
	l.distance_fade_length = 10.0
	l.visible = false
	l.name = "Lampe"
	n.add_child(l)


## Point devant une porte, côté rue.
func door_out(id: String) -> Vector3:
	for d: Dictionary in doors:
		if d.id == id:
			return d.pos + Vector3(sin(d.yaw), 0, cos(d.yaw)) * 1.15
	return Vector3.ZERO


func outside() -> Vector3:
	return door_out(here)


func exit_point() -> Vector3:
	return entry


# ---------- entrer et sortir ----------
func enter(id: String, silent := false) -> void:
	if g._busy and not silent:
		return
	if not silent:
		g._busy = true
		g.sound.play("porte", -6.0)
		await g.fade_out("", 0.25)
	_build(id)
	here = id
	g.room = id
	g.world.running = false
	g.world.visible = false
	g.limits.visible = false
	for d in get_children():
		if d.name.begins_with("Porte_"):
			d.visible = false
	await get_tree().physics_frame
	await get_tree().physics_frame
	g.hero.teleport(entry, PI)
	g._safe = entry
	g.rig.yaw = 0.0
	g.rig.pitch = -0.16
	g.rig.foot_view = 0
	g.rig.cut()
	g.world.light.indoor = true
	g.world.light.env.background_mode = Environment.BG_COLOR
	g.world.light.env.background_color = Color("120e0b")
	g.story.entered(id)
	if not silent:
		g._busy = false
		await g.fade_in(0.35)


func leave(silent := false) -> void:
	if here == "":
		return
	var id := here
	if not silent:
		if g._busy:
			return
		g._busy = true
		g.sound.play("porte", -6.0)
		await g.fade_out("", 0.25)
	for k: String in people.keys():
		if g.cast.people.has(k):
			g.cast.drop(k)
	people.clear()
	if node:
		node.queue_free()
		node = null
	here = ""
	g.room = ""
	g.world.visible = true
	g.limits.visible = true
	g.world.running = true
	g.world.light.indoor = false
	g.world.light.env.background_mode = Environment.BG_SKY
	for d in get_children():
		if d.name.begins_with("Porte_"):
			d.visible = true
	if not silent:
		var p := door_out(id)
		await g.bring(p)
		var yaw := 0.0
		for d: Dictionary in doors:
			if d.id == id:
				yaw = d.yaw
		g.hero.teleport(g.world.stand(p), yaw)
		g.release()
		g.rig.yaw = wrapf(yaw + PI, -PI, PI)
		g.rig.cut()
		g.story.exited(id)
		g._busy = false
		await g.fade_in(0.35)


func tick(dt: float) -> void:
	var night := g.world.light.night
	for d in get_children():
		if d.name.begins_with("Porte_"):
			(d.get_node("Lampe") as OmniLight3D).visible = night > 0.4 and d.visible
	if fan and is_instance_valid(fan) and here != "":
		fan.rotation.y += dt * 5.0
	if here != "" and _day_mat:
		var c := Color(0.95, 0.88, 0.72).lerp(Color(0.05, 0.07, 0.16), night)
		_day_mat.albedo_color = c
		_day_mat.emission = c
		_lamp.light_energy = lerpf(1.35, 1.05, night)


# ---------- les pièces ----------
func _build(id: String) -> void:
	if node:
		node.queue_free()
	var q: Dictionary = INFO[id]
	var z: Vector3 = q.size
	node = Node3D.new()
	node.position = Vector3(0, HIGH, 0)
	add_child(node)
	var k := Kit.new()
	var hx := z.x * 0.5
	var hz := z.z * 0.5
	# sol en carreaux de ciment
	var tile := 0.8
	var fr := k.uv_of("floor_" + id)
	var nx := int(ceil(z.x / tile))
	var nz := int(ceil(z.z / tile))
	for i in nx:
		for j in nz:
			var x0 := -hx + i * tile
			var z0 := -hz + j * tile
			var x1 := minf(x0 + tile, hx)
			var z1 := minf(z0 + tile, hz)
			var r := Rect2(fr.position, Vector2(fr.size.x * (x1 - x0) / tile, fr.size.y * (z1 - z0) / tile))
			var e := func(x: float, w: float) -> float: return clampf(0.62 + 0.55 * minf(minf(hx - absf(x), hz - absf(w)), 0.7), 0.6, 1.0)
			k.quad(Vector3(x0, 0, z1), Vector3(x1, 0, z1), Vector3(x1, 0, z0), Vector3(x0, 0, z0), Color.WHITE, r, [e.call(x0, z1), e.call(x1, z1), e.call(x1, z0), e.call(x0, z0)])
	# murs : bas peint à l'huile, haut clair, plinthe
	var walls := [[Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz)], [Vector3(hx, 0, -hz), Vector3(hx, 0, hz)], [Vector3(hx, 0, hz), Vector3(-hx, 0, hz)], [Vector3(-hx, 0, hz), Vector3(-hx, 0, -hz)]]
	for w: Array in walls:
		var a: Vector3 = w[0]
		var b: Vector3 = w[1]
		var n := 6
		for i in n:
			var p := a.lerp(b, float(i) / n)
			var p2 := a.lerp(b, float(i + 1) / n)
			var s0 := 0.78 if i == 0 else 1.0
			var s1 := 0.78 if i == n - 1 else 1.0
			k.quad(p, p2, p2 + Vector3(0, 1.15, 0), p + Vector3(0, 1.15, 0), q.low, Rect2(), [s0 * 0.75, s1 * 0.75, s1, s0])
			k.quad(p + Vector3(0, 1.15, 0), p2 + Vector3(0, 1.15, 0), p2 + Vector3(0, 1.20, 0), p + Vector3(0, 1.20, 0), Color("f4efe0"))
			k.quad(p + Vector3(0, 1.20, 0), p2 + Vector3(0, 1.20, 0), p2 + Vector3(0, z.y, 0), p + Vector3(0, z.y, 0), q.wall, Rect2(), [s0, s1, s1 * 0.8, s0 * 0.8])
	k.quad(Vector3(-hx, z.y, -hz), Vector3(hx, z.y, -hz), Vector3(hx, z.y, hz), Vector3(-hx, z.y, hz), Color("d9d2c0"), Rect2(), [0.7, 0.7, 0.7, 0.7])
	# porte (mur sud) et fenêtre (mur nord)
	k.box(Vector3(0, 1.04, hz - 0.03), Vector3(0.98, 2.08, 0.06), Color("5a4a3a"))
	k.box(Vector3(0, 1.02, hz - 0.07), Vector3(0.86, 2.02, 0.05), Color("4a4038"), "door_" + id, PI, "devant")
	k.box(Vector3(0, 0.012, hz - 0.62), Vector3(0.9, 0.02, 0.55), Color("8a5a3a"), "natte", 0.0, "dessus")
	entry = Vector3(0, HIGH + 0.02, hz - 0.95)
	var furniture := []                          # [centre, taille] : collisions
	call("_" + id, k, hx, hz, furniture)
	k.done(node, _mat, _plain)
	# lumière du plafonnier et du jour
	_lamp = OmniLight3D.new()
	_lamp.position = Vector3(0, z.y - 0.45, 0.1)
	_lamp.omni_range = maxf(z.x, z.z) * 1.7
	_lamp.omni_attenuation = 0.7
	_lamp.light_color = Color(1.0, 0.88, 0.70)
	_lamp.light_energy = 1.3
	node.add_child(_lamp)
	var fill := OmniLight3D.new()
	fill.position = Vector3(hx * 0.4, 1.5, -hz + 0.5)
	fill.omni_range = 4.5
	fill.light_color = Color(0.85, 0.92, 1.0)
	fill.light_energy = 0.45 * (1.0 - g.world.light.night * 0.8)
	node.add_child(fill)
	var b := StaticBody3D.new()
	b.collision_layer = 1
	node.add_child(b)
	var t := 0.4
	for q2: Array in [[Vector3(0, -t * 0.5, 0), Vector3(z.x + 1, t, z.z + 1)], [Vector3(0, z.y + t * 0.5, 0), Vector3(z.x + 1, t, z.z + 1)], [Vector3(-hx - t * 0.5, z.y * 0.5, 0), Vector3(t, z.y, z.z + 1)], [Vector3(hx + t * 0.5, z.y * 0.5, 0), Vector3(t, z.y, z.z + 1)], [Vector3(0, z.y * 0.5, -hz - t * 0.5), Vector3(z.x + 1, z.y, t)], [Vector3(0, z.y * 0.5, hz + t * 0.5), Vector3(z.x + 1, z.y, t)]] + furniture:
		var c := CollisionShape3D.new()
		var s := BoxShape3D.new()
		s.size = q2[1]
		c.shape = s
		c.position = q2[0]
		b.add_child(c)


func _window(k: Kit, p: Vector3, yaw: float, curtain := "") -> void:
	var b := Basis(Vector3.UP, yaw)
	k.box(p, Vector3(1.24, 1.14, 0.07), Color("6b4a30"), "", yaw)
	_day_mat = StandardMaterial3D.new()
	_day_mat.emission_enabled = true
	_day_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_day = MeshInstance3D.new()
	var m := QuadMesh.new()
	m.size = Vector2(1.08, 0.98)
	_day.mesh = m
	_day.material_override = _day_mat
	_day.position = p + b * Vector3(0, 0, 0.042)
	_day.rotation.y = yaw
	node.add_child(_day)
	for i in 6:                                   # persiennes
		k.box(p + b * Vector3(0, -0.40 + i * 0.16, 0.06), Vector3(1.08, 0.035, 0.03), Color("4a7a9a"), "", yaw)
	k.box(p + b * Vector3(0, 0, 0.06), Vector3(0.05, 1.0, 0.04), Color("6b4a30"), "", yaw)
	if curtain != "":
		for s: float in [-1.0, 1.0]:
			for i in 3:
				k.box(p + b * Vector3(s * (0.50 + i * 0.09), -0.10, 0.10 + (i % 2) * 0.03), Vector3(0.10, 1.40, 0.03), Color.WHITE, curtain, yaw, "z")
		k.tube(p + b * Vector3(-0.85, 0.62, 0.11), 0.012, 0.012, 1.7, Color("8a7a5a"), 6, b * Vector3.RIGHT)


func _fan(at: Vector3) -> void:
	fan = Node3D.new()
	fan.position = at
	node.add_child(fan)
	var k := Kit.new()
	k.tube(Vector3(0, 0, 0), 0.07, 0.09, 0.12, Color("d8d4c8"), 10)
	k.tube(Vector3(0, 0.1, 0), 0.015, 0.015, 0.3, Color("a8a498"), 6)
	for i in 3:
		var a := TAU * i / 3
		k.box(Vector3(cos(a), 0.0, -sin(a)) * 0.38, Vector3(0.62, 0.012, 0.13), Color("ece6d6"), "", a)
	k.done(fan, _mat, _plain)


func _shelf(k: Kit, p: Vector3, w: float, h: float, rows: int, yaw := 0.0) -> void:
	var b := Basis(Vector3.UP, yaw)
	for s: float in [-0.5, 0.5]:
		k.box(p + b * Vector3(s * w, h * 0.5, 0), Vector3(0.05, h, 0.36), Color("7a5636"), "", yaw)
	for i in rows + 1:
		k.box(p + b * Vector3(0, 0.04 + i * (h - 0.06) / rows, 0), Vector3(w, 0.035, 0.36), Color("8a6440"), "", yaw)


func _table(k: Kit, p: Vector3, s: Vector3, col: Color, top := "") -> void:
	k.box(p + Vector3(0, s.y - 0.025, 0), Vector3(s.x, 0.05, s.z), col, top, 0.0, "dessus" if top != "" else "")
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			k.box(p + Vector3(x * (s.x * 0.5 - 0.06), (s.y - 0.05) * 0.5, z * (s.z * 0.5 - 0.06)), Vector3(0.06, s.y - 0.05, 0.06), col.darkened(0.25))


func _stool(k: Kit, p: Vector3) -> void:
	k.box(p + Vector3(0, 0.43, 0), Vector3(0.34, 0.05, 0.34), Color("9a6a3e"))
	for x: float in [-0.13, 0.13]:
		for z: float in [-0.13, 0.13]:
			k.box(p + Vector3(x, 0.205, z), Vector3(0.045, 0.41, 0.045), Color("6e4a2c"))


func _chambre(k: Kit, hx: float, hz: float, f: Array) -> void:
	_window(k, Vector3(0.75, 1.55, -hz + 0.035), 0.0, "wax4")
	# lit en fer, dessus-de-lit en wax
	var c := Vector3(-hx + 0.62, 0, -hz + 1.05)
	k.box(c + Vector3(0, 0.40, 0), Vector3(1.04, 0.10, 1.92), Color("5a5f66"))
	k.box(c + Vector3(0, 0.53, 0.02), Vector3(1.02, 0.18, 1.88), Color("e9e2d2"))
	for i in 3:
		for j in 2:
			k.box(c + Vector3(-0.255 + j * 0.51, 0.628, -0.28 + i * 0.5), Vector3(0.51, 0.02, 0.5), Color("c26a3a"), "wax1", 0.0, "dessus")
	for i in 3:
		k.box(c + Vector3(0.52, 0.52, -0.28 + i * 0.5), Vector3(0.02, 0.24, 0.5), Color("c26a3a"), "wax1")
	k.box(c + Vector3(0, 0.66, -0.74), Vector3(0.72, 0.13, 0.34), Color("f4efe2"))
	for z: float in [-0.95, 0.95]:
		var h := 1.05 if z < 0 else 0.72
		for x: float in [-0.5, 0.5]:
			k.tube(c + Vector3(x, 0, z), 0.022, 0.022, h, Color("3f464e"), 8)
		k.tube(c + Vector3(-0.5, h - 0.03, z), 0.02, 0.02, 1.0, Color("3f464e"), 8, Vector3.RIGHT)
		for i in 4:
			k.tube(c + Vector3(-0.3 + i * 0.2, 0.4, z), 0.010, 0.010, h - 0.43, Color("3f464e"), 6)
	f.append([c + Vector3(0, 0.33, 0), Vector3(1.1, 0.66, 1.96)])
	# armoire
	var a := Vector3(hx - 0.32, 0, -0.35)
	k.box(a + Vector3(0, 0.98, 0), Vector3(0.56, 1.96, 1.30), Color("7a5030"))
	for s: float in [-0.32, 0.32]:
		k.box(a + Vector3(-0.29, 0.98, s), Vector3(0.03, 1.80, 0.60), Color("96673f"))
		k.box(a + Vector3(-0.312, 1.0, s * 0.18), Vector3(0.02, 0.12, 0.02), Color("d8b860"))
	f.append([a + Vector3(0, 0.98, 0), Vector3(0.6, 1.96, 1.34)])
	# table, radio, thermos
	_table(k, Vector3(0.75, 0, -hz + 0.36), Vector3(1.05, 0.74, 0.52), Color("8a6038"))
	k.box(Vector3(0.52, 0.88, -hz + 0.30), Vector3(0.42, 0.25, 0.14), Color("4a342a"), "radio", 0.12, "devant")
	k.tube(Vector3(1.04, 0.74, -hz + 0.34), 0.055, 0.055, 0.24, Color("c8321f"), 12)
	k.tube(Vector3(1.04, 0.98, -hz + 0.34), 0.05, 0.035, 0.06, Color("f1ede2"), 12)
	f.append([Vector3(0.75, 0.37, -hz + 0.36), Vector3(1.05, 0.74, 0.52)])
	_stool(k, Vector3(0.75, 0, -hz + 0.98))
	f.append([Vector3(0.75, 0.22, -hz + 0.98), Vector3(0.34, 0.45, 0.34)])
	# murs : calendrier, affiches ; natte au sol
	k.box(Vector3(-hx + 0.02, 1.65, 0.9), Vector3(0.36, 0.48, 0.02), Color("e8e0d0"), "calendrier", PI * 0.5, "devant")
	k.box(Vector3(-hx + 0.02, 1.75, -0.85), Vector3(0.44, 0.60, 0.02), Color("e8e0d0"), "affiche2", PI * 0.5, "devant")
	k.box(Vector3(hx - 0.02, 1.6, 1.0), Vector3(0.44, 0.60, 0.02), Color("e8e0d0"), "affiche7", -PI * 0.5, "devant")
	k.box(Vector3(0.35, 0.012, 0.25), Vector3(1.9, 0.02, 1.25), Color("a8804a"), "natte", 0.05, "dessus")
	k.tube(Vector3(-hx + 0.35, 0, hz - 0.4), 0.15, 0.18, 0.30, Color("2f6fb0"), 14, Vector3.UP, false)
	_fan(Vector3(0, 2.42, 0.1))


func _atelier(k: Kit, hx: float, hz: float, f: Array) -> void:
	_window(k, Vector3(-1.35, 1.6, -hz + 0.035), 0.0)
	# table de couture et machine rouge
	var t := Vector3(-1.35, 0, -hz + 0.62)
	_table(k, t, Vector3(1.7, 0.76, 0.75), Color("93673e"))
	k.box(t + Vector3(0.1, 0.80, 0), Vector3(0.52, 0.07, 0.22), Color("b0281f"))
	k.box(t + Vector3(0.30, 0.95, 0), Vector3(0.11, 0.25, 0.16), Color("c8321f"))
	k.box(t + Vector3(0.08, 1.05, 0), Vector3(0.50, 0.10, 0.13), Color("c8321f"))
	k.box(t + Vector3(-0.13, 0.94, 0), Vector3(0.08, 0.16, 0.10), Color("b0281f"))
	k.tube(t + Vector3(0.37, 0.98, 0), 0.085, 0.085, 0.03, Color("2a2a2c"), 16, Vector3.RIGHT)
	k.box(t + Vector3(-0.50, 0.785, 0.1), Vector3(0.62, 0.02, 0.5), Color.WHITE, "wax2", 0.1, "dessus")
	f.append([t + Vector3(0, 0.38, 0), Vector3(1.7, 0.76, 0.75)])
	# rayonnage de tissus
	var sh := Vector3(1.55, 0, -hz + 0.24)
	_shelf(k, sh, 2.1, 2.1, 4)
	for r in 4:
		for i in 9:
			var c := "wax%d" % ((r * 3 + i * 5) % 8)
			k.box(sh + Vector3(-0.92 + i * 0.23, 0.10 + r * 0.51 + 0.15, 0.02), Vector3(0.20, 0.28 + 0.05 * ((i + r) % 3), 0.26), Color.WHITE, c)
	f.append([sh + Vector3(0, 1.0, 0), Vector3(2.2, 2.1, 0.45)])
	# table de coupe
	var tc := Vector3(1.3, 0, 0.55)
	_table(k, tc, Vector3(1.7, 0.86, 0.85), Color("9a7046"))
	for i in 3:
		k.box(tc + Vector3(-0.42 + i * 0.5, 0.875, 0.0), Vector3(0.5, 0.02, 0.6), Color.WHITE, "wax5", 0.0, "dessus")
	k.box(tc + Vector3(0.62, 0.89, 0.2), Vector3(0.22, 0.012, 0.03), Color("9aa0a6"), "", 0.5)
	f.append([tc + Vector3(0, 0.43, 0), Vector3(1.7, 0.86, 0.85)])
	# miroir
	k.box(Vector3(-hx + 0.03, 1.15, 0.6), Vector3(0.86, 1.86, 0.05), Color("7a5030"), "", PI * 0.5)
	k.box(Vector3(-hx + 0.06, 1.15, 0.6), Vector3(0.74, 1.74, 0.02), Color("8fa3ad"), "", PI * 0.5)
	# vêtements suspendus
	k.tube(Vector3(-hx + 0.12, 1.98, -1.25), 0.015, 0.015, 1.2, Color("9aa0a6"), 6, Vector3(0, 0, 1))
	for i in 5:
		k.box(Vector3(-hx + 0.16, 1.45, -1.12 + i * 0.24), Vector3(0.03, 0.95, 0.20), Color.WHITE, "wax%d" % [1, 6, 3, 0, 7][i])
	k.box(Vector3(hx - 0.02, 1.7, 0.6), Vector3(0.44, 0.60, 0.02), Color("e8e0d0"), "affiche0", -PI * 0.5, "devant")
	_stool(k, Vector3(-1.35, 0, -hz + 1.30))
	_fan(Vector3(0.1, 2.5, 0.2))


func _gargote(k: Kit, hx: float, hz: float, f: Array) -> void:
	_window(k, Vector3(2.1, 1.6, -hz + 0.035), 0.0, "wax2")
	# comptoir et marmites
	var c := Vector3(-0.9, 0, -hz + 1.05)
	k.box(c + Vector3(0, 0.48, 0), Vector3(3.4, 0.96, 0.6), Color("b8763e"), "planche", 0.0, "z")
	k.box(c + Vector3(0, 0.985, 0), Vector3(3.5, 0.05, 0.70), Color("e8dcc0"))
	f.append([c + Vector3(0, 0.5, 0), Vector3(3.5, 1.0, 0.7)])
	for i in 3:
		var p := c + Vector3(-1.1 + i * 0.85, 1.01, 0)
		k.tube(p, 0.20, 0.24, 0.22, Color("8f959b"), 18, Vector3.UP, false)
		k.tube(p + Vector3(0, 0.17, 0), 0.23, 0.23, 0.01, [Color("c8642a"), Color("d8b05a"), Color("8a4a24")][i], 18)
	k.box(c + Vector3(1.35, 1.10, 0), Vector3(0.36, 0.20, 0.30), Color.WHITE, "mangues", 0.0, "dessus")
	k.box(Vector3(-1.2, 1.95, -hz + 0.03), Vector3(0.95, 0.95, 0.03), Color("4a3626"), "ardoise", 0.0, "devant")
	_shelf(k, Vector3(-2.55, 0, -hz + 0.22), 1.1, 2.0, 4)
	for r in 4:
		for i in 6:
			k.tube(Vector3(-2.98 + i * 0.17, 0.08 + r * 0.485, -hz + 0.22), 0.055, 0.055, 0.20, [Color("c8321f"), Color("e0b040"), Color("3a78a8"), Color("3c8a62")][(i + r) % 4], 10)
	f.append([Vector3(-2.55, 1.0, -hz + 0.22), Vector3(1.15, 2.0, 0.42)])
	# tables et bancs
	for q: Vector3 in [Vector3(1.75, 0, -0.25), Vector3(1.75, 0, 1.45), Vector3(-1.7, 0, 1.05)]:
		_table(k, q, Vector3(1.25, 0.74, 0.72), Color("3a78a8"))
		k.box(q + Vector3(0, 0.752, 0), Vector3(1.2, 0.012, 0.68), Color.WHITE, "wax4", 0.0, "dessus")
		f.append([q + Vector3(0, 0.37, 0), Vector3(1.25, 0.74, 0.72)])
		for s: float in [-1.0, 1.0]:
			k.box(q + Vector3(0, 0.43, s * 0.60), Vector3(1.2, 0.05, 0.28), Color("96673f"))
			for x: float in [-0.5, 0.5]:
				k.box(q + Vector3(x, 0.205, s * 0.60), Vector3(0.05, 0.41, 0.22), Color("6e4a2c"))
			f.append([q + Vector3(0, 0.22, s * 0.60), Vector3(1.2, 0.45, 0.28)])
		k.tube(q + Vector3(0.35, 0.755, 0.08), 0.12, 0.17, 0.05, Color("f1ede2"), 16)
		k.tube(q + Vector3(0.35, 0.79, 0.08), 0.13, 0.13, 0.02, Color("cf7a34"), 14)
		k.tube(q + Vector3(-0.30, 0.755, -0.1), 0.035, 0.04, 0.12, Color("8c1c34"), 10)
	k.box(Vector3(hx - 0.02, 1.75, -0.2), Vector3(0.48, 0.66, 0.02), Color("e8e0d0"), "affiche3", -PI * 0.5, "devant")
	k.box(Vector3(hx - 0.02, 1.75, 1.4), Vector3(0.48, 0.66, 0.02), Color("e8e0d0"), "affiche0", -PI * 0.5, "devant")
	k.box(Vector3(-hx + 0.02, 1.7, 1.3), Vector3(0.40, 0.54, 0.02), Color("e8e0d0"), "calendrier", PI * 0.5, "devant")
	_fan(Vector3(0.6, 2.5, 0.4))


func _boutique(k: Kit, hx: float, hz: float, f: Array) -> void:
	_window(k, Vector3(1.7, 1.7, -hz + 0.035), 0.0)
	var c := Vector3(-0.2, 0, -0.35)
	k.box(c + Vector3(0, 0.5, 0), Vector3(3.0, 1.0, 0.5), Color("3c8a62"), "planche", 0.0, "z")
	k.box(c + Vector3(0, 1.02, 0), Vector3(3.1, 0.05, 0.60), Color("e8dcc0"))
	f.append([c + Vector3(0, 0.5, 0), Vector3(3.1, 1.05, 0.6)])
	for q: Array in [[Vector3(-1.4, 0, -hz + 0.22), 1.7], [Vector3(0.4, 0, -hz + 0.22), 1.5]]:
		_shelf(k, q[0], q[1], 2.3, 5)
		f.append([q[0] + Vector3(0, 1.1, 0), Vector3(q[1] + 0.1, 2.3, 0.4)])
		var n := int(q[1] / 0.15)
		for r in 5:
			for i in n:
				var h := 0.16 + 0.10 * fmod((i * 7 + r * 3) * 0.37, 1.0)
				k.box(q[0] + Vector3(-q[1] * 0.5 + 0.11 + i * 0.145, 0.08 + r * 0.448 + h * 0.5, 0.03), Vector3(0.115, h, 0.16), [Color("d8392b"), Color("f7b91c"), Color("1d62b3"), Color("f1ede2"), Color("2f9a5f"), Color("e07a2c")][(i * 5 + r * 3) % 6])
	for i in 3:
		k.box(Vector3(hx - 0.36, 0.22 + i * 0.30, 0.9), Vector3(0.60, 0.28, 0.42), Color("ece4d0"), "sac_riz", -PI * 0.5, "devant")
	f.append([Vector3(hx - 0.36, 0.5, 0.9), Vector3(0.5, 1.0, 0.7)])
	for i in 4:
		k.box(Vector3(-hx + 0.35, 0.2 + (i / 2) * 0.36, 0.6 + (i % 2) * 0.42), Vector3(0.40, 0.34, 0.38), Color.WHITE, "casier%d" % (i % 2))
	f.append([Vector3(-hx + 0.35, 0.4, 0.8), Vector3(0.42, 0.8, 0.85)])
	k.box(c + Vector3(0.9, 1.13, 0), Vector3(0.42, 0.16, 0.34), Color.WHITE, "oranges", 0.0, "dessus")
	k.box(c + Vector3(-1.1, 1.14, 0), Vector3(0.30, 0.20, 0.26), Color("c8a070"), "carton", 0.0, "z")
	k.box(Vector3(-hx + 0.02, 1.8, 0.2), Vector3(0.44, 0.60, 0.02), Color("e8e0d0"), "affiche4", PI * 0.5, "devant")
	k.box(Vector3(hx - 0.02, 1.8, 0.1), Vector3(0.36, 0.48, 0.02), Color("e8e0d0"), "calendrier", -PI * 0.5, "devant")
	_fan(Vector3(0, 2.5, 0.7))


## Personnage à placer dans la pièce, en coordonnées de la pièce.
func staff(id: String, p: Vector3, yaw: float, clip := "") -> void:
	g.cast.put(id, p + Vector3(0, HIGH, 0), yaw, clip)
	people[id] = true


# ---------- actions ----------
## Au guichet du poste de santé : l'argent contre la santé, vingt minutes d'attente.
func _care() -> void:
	if g._busy:
		return
	if g.state.money < CARE:
		g.hud.toast("Il te manque %s" % Ui.francs(CARE - g.state.money), "payments", Ui.RED, 3.0)
		return
	g._busy = true
	g.hero.frozen = true
	await g.fade_out("L'infirmier s'occupe de toi…", 0.5)
	g.state.pay(CARE)
	g.state.health = 1.0
	g.world.light.pass_time(20.0 / 60.0)
	g.hero.frozen = false
	g._busy = false
	await g.fade_in(0.5)
	g.hud.toast("Te voilà remis sur pied", "local_hospital", Ui.GREEN, 3.0)
	g.save(true)


func actions(p: Vector3, _f: Vector3) -> Array:
	var out: Array = []
	if here == "":
		for d: Dictionary in doors:
			var o := door_out(d.id)
			if Vector2(o.x - p.x, o.z - p.z).length() < 1.5 and absf(o.y - p.y) < 2.5:
				var id: String = d.id
				if id == "sante":
					if g.state.health < 0.97:
						out.append({label = "Se faire soigner (%s)" % Ui.francs(CARE), icon = "local_hospital", d = 0.2, fn = _care})
					else:
						out.append({label = "Demander conseil", icon = "local_hospital", d = 1.4, fn = func() -> void: g.hud.toast(["« Tout va bien. Bois de l'eau, il fait chaud. »", "« Rien à signaler. Reviens si tu te blesses. »"][randi() % 2], "local_hospital", Ui.GREEN, 3.5)})
				elif g.story.open_door(id):
					out.append({label = "Entrer", icon = "door_open", d = 0.2, fn = enter.bind(id)})
				else:
					out.append({label = "Fermé", icon = "lock", d = 0.2, fn = func() -> void: g.hud.toast(g.story.door_note(id), "lock", Ui.YELLOW, 3.0)})
		return out
	var l := p - Vector3(0, HIGH, 0)
	var z: Vector3 = INFO[here].size
	if l.z > z.z * 0.5 - 1.6 and absf(l.x) < 1.0:
		out.append({label = "Sortir", icon = "logout", d = 0.7 if _f.z < 0.3 else -0.4, fn = leave})
	match here:
		"chambre":
			if l.x < -z.x * 0.5 + 1.9 and l.z < 0.9:
				out.append({label = "Dormir", icon = "bed", d = 0.5, fn = g.menus.sleep})
			if l.x > z.x * 0.5 - 1.3 and l.z > -1.4 and l.z < 0.7:
				out.append({label = "Se changer", icon = "checkroom", d = 0.6, fn = g.menus.book.bind("tenues")})
		"atelier":
			if l.x < -z.x * 0.5 + 1.3 and l.z > -0.2 and l.z < 1.5:
				out.append({label = "Voir les tenues", icon = "checkroom", d = 0.6, fn = g.menus.outfits_shop})
		"gargote":
			if l.z < 0.6 and l.x < 1.2 and l.z > -z.z * 0.5 + 1.3:
				out.append({label = "Commander", icon = "restaurant", d = 0.6, fn = g.menus.canteen})
		"boutique":
			if l.z > -0.2 and l.z < 1.0 and absf(l.x) < 1.6:
				out.append({label = "Acheter", icon = "shopping_bag", d = 0.6, fn = g.menus.shop.bind("kiosque", null)})
	return out
