class_name Limits
extends Node3D
## Bord de la zone construite. Le joueur est arrêté par des barrières de chantier et prévenu honnêtement : la suite n'existe pas encore.

const X0 := -758.0
const X1 := 630.0
const Z0 := -758.0
const Z1 := 630.0
var g: Game
var gates: Array = []                # [position, direction, largeur]
var _t := 0.0


func _init(game: Game) -> void:
	g = game
	name = "Limits"


func _ready() -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 8 | 1024
	b.collision_mask = 0
	add_child(b)
	var mid := Vector3((X0 + X1) * 0.5, 20, (Z0 + Z1) * 0.5)
	for q: Array in [[Vector3(X0 - 1, 20, mid.z), Vector3(2, 140, Z1 - Z0 + 8)], [Vector3(X1 + 1, 20, mid.z), Vector3(2, 140, Z1 - Z0 + 8)], [Vector3(mid.x, 20, Z0 - 1), Vector3(X1 - X0 + 8, 140, 2)], [Vector3(mid.x, 20, Z1 + 1), Vector3(X1 - X0 + 8, 140, 2)]]:
		var c := CollisionShape3D.new()
		var s := BoxShape3D.new()
		s.size = q[1]
		c.shape = s
		c.position = q[0]
		b.add_child(c)
	_find()
	_build()


## Endroits où une voie franchit la limite.
func _find() -> void:
	var r := g.world.roads
	for l in r.lane_len.size():
		if r.kind[l] == 1:
			continue
		for i in range(r.lane_first[l], r.lane_first[l + 1] - 1):
			var a := r.lane_pts[i]
			var b := r.lane_pts[i + 1]
			var ia := a.x > X0 and a.x < X1 and a.z > Z0 and a.z < Z1
			var ib := b.x > X0 and b.x < X1 and b.z > Z0 and b.z < Z1
			if ia == ib:
				continue
			var d := (b - a).normalized() * (1.0 if ia else -1.0)
			d.y = 0.0
			var p := a if ia else b
			var known := false
			for q: Array in gates:
				if (q[0] as Vector3).distance_to(p) < 16.0:
					q[0] = (q[0] + p) * 0.5
					q[2] = 7.0
					known = true
			if not known:
				gates.append([p, d.normalized(), 4.2])


## Un maillage par passage : on ne dessine que les barrières proches.
func _build() -> void:
	var st := SurfaceTool.new()
	var box := func(x: Transform3D, size: Vector3, c: Color) -> void:
		var m := BoxMesh.new()
		m.size = size
		var a := m.get_mesh_arrays()
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for i: int in a[Mesh.ARRAY_INDEX]:
			st.set_color(c)
			st.set_normal(x.basis * n[i])
			st.add_vertex(x * v[i])
	var red := Color("c8321f").srgb_to_linear()
	var white := Color("f1ede2").srgb_to_linear()
	var grey := Color("55585c").srgb_to_linear()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.8
	for q: Array in gates:
		var d: Vector3 = q[1]
		var at := Transform3D.IDENTITY
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for side: float in [-1.0, 1.0]:                          # deux barrières rayées, passage central pour la circulation
			for k in 2:
				var o := Vector3(side * (q[2] * 0.5 + 1.0 + k * 0.05), 0, k * -1.6)
				for y: float in [0.55, 0.95]:
					for i in 6:
						box.call(at * Transform3D(Basis.IDENTITY, o + Vector3((i - 2.5) * 0.32, y, 0)), Vector3(0.32, 0.22, 0.04), red if i % 2 == 0 else white)
				for x: float in [-0.8, 0.8]:
					box.call(at * Transform3D(Basis.IDENTITY, o + Vector3(x, 0.55, 0)), Vector3(0.06, 1.2, 0.06), grey)
					box.call(at * Transform3D(Basis.IDENTITY, o + Vector3(x, 0.03, 0)), Vector3(0.08, 0.06, 0.6), grey)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = m
		mi.visibility_range_end = 160.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		mi.transform = Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), q[0] - d * 1.5)
		add_child(mi)


func tick(dt: float) -> void:
	_t -= dt
	if _t > 0.0 or g.room != "":
		return
	var p := g.at()
	var d := minf(minf(p.x - X0, X1 - p.x), minf(p.z - Z0, Z1 - p.z))
	if d < 9.0:
		_t = 9.0
		var where := "la Médina" if p.x < X0 + 12 or p.z < Z0 + 12 else ("le sud du Plateau" if p.z > Z1 - 12 else "la mer")
		g.hud.tip("Route en travaux : %s n'est pas encore construite dans cette version du jeu." % where, "construction", 6.0)
