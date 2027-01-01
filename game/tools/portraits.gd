extends SceneTree
## Portraits du carnet et photo de Sokhna, tirés des personnages et de la ville du jeu. À relancer si un personnage change.
## godot --path game --rendering-method gl_compatibility --fixed-fps 60 -s res://tools/portraits.gd -- <dossier> portraits|photo
## Puis : python tools/chars/portraits.py <dossier> game/assets/tex

## Tend la main droite vers un point : épaule et coude calculés, pour la pose de la photo.
class Reach extends SkeletonModifier3D:
	var to := Vector3.ZERO           # poignet, dans le monde
	var open := Basis.IDENTITY

	func _process_modification_with_delta(_dt: float) -> void:
		var s := get_skeleton()
		var a := s.find_bone("upperarm_r")
		var b := s.find_bone("lowerarm_r")
		var h := s.find_bone("hand_r")
		var A := s.get_bone_global_pose(a)
		var B := s.get_bone_global_pose(b)
		var H := s.get_bone_global_pose(h)
		var l1 := A.origin.distance_to(B.origin)
		var l2 := B.origin.distance_to(H.origin)
		var t := s.global_transform.affine_inverse() * to
		var d := t - A.origin
		var n := clampf(d.length(), 0.15, (l1 + l2) * 0.985)
		d = d.normalized()
		var x := (l1 * l1 - l2 * l2 + n * n) / (2.0 * n)
		var pole := Vector3(-0.35, -1.0, -0.25)
		pole = (pole - d * pole.dot(d)).normalized()
		var e := A.origin + d * x + pole * sqrt(maxf(l1 * l1 - x * x, 0.0))
		var w := A.origin + d * n
		var q := Basis(Quaternion((B.origin - A.origin).normalized(), (e - A.origin).normalized()))
		s.set_bone_global_pose(a, Transform3D(q * A.basis, A.origin))
		var B2 := s.get_bone_global_pose(b)
		var H2 := s.get_bone_global_pose(h)
		var r := Basis(Quaternion((H2.origin - B2.origin).normalized(), (w - e).normalized()))
		s.set_bone_global_pose(b, Transform3D(r * B2.basis, e))


const WHO := [["coumba", 0.55, "1c7a86", 0.22], ["sarr", 0.15, "31508f", -0.24], ["pape", 0.65, "b4402c", 0.20], ["sokhna", 0.35, "c98a1c", -0.22], ["maimouna", 0.30, "3b6e4f", 0.24], ["ibou", 0.50, "24386f", -0.20]]
var out := ""


func _init() -> void:
	call_deferred("_go")


func _go() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[0]
	if "portraits" in a:
		await _faces()
	if "photo" in a:
		await _photo()
	quit()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _bone(p: Person, nm: String) -> Vector3:
	return p.skel.global_transform * p.skel.get_bone_global_pose(p.skel.find_bone(nm)).origin


func _faces() -> void:
	var sv := SubViewport.new()
	sv.size = Vector2i(512, 512)
	sv.own_world_3d = true
	sv.msaa_3d = Viewport.MSAA_4X
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.80, 0.86, 1.0)
	e.ambient_light_energy = 0.75
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_white = 7.0
	var w := WorldEnvironment.new()
	w.environment = e
	sv.add_child(w)
	for q: Array in [[Vector3(0.75, 0.55, 1.0), Color(1.0, 0.90, 0.76), 1.9], [Vector3(-1.0, 0.5, -0.55), Color(1.0, 0.72, 0.42), 1.5]]:
		var l := DirectionalLight3D.new()
		sv.add_child(l)
		l.look_at_from_position(Vector3.ZERO, -q[0])
		l.light_color = q[1]
		l.light_energy = q[2]
	var cam := Camera3D.new()
	cam.fov = 17.5
	sv.add_child(cam)
	for q: Array in WHO:
		var p := Person.make(q[0], Wardrobe.CAST[q[0]], 1)
		sv.add_child(p)
		p.position = Vector3(-28, 0, 20)                 # au milieu de la place : aucune ombre de façade dans la carte de lumière
		p.rotation.y = q[3]
		p.smile(q[1])
		e.background_color = Color(q[2])
		await _frames(30)
		var h := _bone(p, "head")
		cam.look_at_from_position(h + Vector3(0, 0.06, 1.62), h + Vector3(0, -0.015, 0))
		while p._blink < 0.4:                            # yeux ouverts
			await _frames(1)
		await _frames(4)
		sv.get_texture().get_image().save_png("%s/%s.png" % [out, q[0]])
		if "tours" in OS.get_cmdline_user_args():        # contrôle : profil, dos, buste
			for k in 3:
				var d: Vector3 = [Vector3(1.9, 0.25, 0.5), Vector3(-0.7, 0.35, -1.9), Vector3(0.3, -0.1, 3.0)][k]
				cam.look_at_from_position(h + d, h + Vector3(0, -0.02 if k < 2 else -0.22, 0))
				await _frames(4)
				sv.get_texture().get_image().save_png("%s/%s_%d.png" % [out, q[0], k])
		print("portrait ", q[0])
		p.queue_free()
		await _frames(1)


func _photo() -> void:
	var g: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	State.home = "user://essais/photo/"
	DirAccess.make_dir_recursive_absolute(State.home)
	root.add_child(g)
	current_scene = g
	while g.menus == null:
		await process_frame
	RenderingServer.render_loop_enabled = false          # rien à dessiner avant la prise de vue (demande --fixed-fps)
	g.bot = true
	await g.new_game("Photo")
	g.world.set_level(2)
	g.world.light.hour = 12.69
	var c := Vector3(315.6, 0, -84.0)
	await g.drop_at(c, PI)
	g.hero.visible = false
	var s := g.get_world_3d().direct_space_state
	var two: Array[Person] = []
	for q: Array in [["ibou", Vector3(-0.46, 0, 0), PI * 0.5 - 0.22, 0.35], ["maimouna", Vector3(0.46, 0, 0.0), -PI * 0.5 + 0.62, 0.25]]:
		var p := Person.make(q[0], Wardrobe.CAST[q[0]], 1)
		g.add_child(p)
		var at: Vector3 = c + Vector3(0, 30, 0) + q[1]
		var h := s.intersect_ray(PhysicsRayQueryParameters3D.create(at, at - Vector3(0, 60, 0), 1))
		p.position = h.position
		p.rotation.y = q[2]
		p.tweaks.plant = true
		p.smile(q[3])
		two.append(p)
	var cam := Camera3D.new()
	cam.fov = 21.0
	g.add_child(cam)
	var mid := (two[0].position + two[1].position) * 0.5
	cam.look_at_from_position(mid + Vector3(1.1, 1.56, 5.0), mid + Vector3(0.10, 1.24, 0))
	cam.make_current()
	await _frames(240)                                  # le temps que la rue se peuple
	# la feuille pliée passe d'une main à l'autre
	var give := mid + Vector3(0, 1.13, 0.10)
	for k in 2:
		var h := Reach.new()
		two[k].skel.add_child(h)
		h.to = give + Vector3(-0.13 if k == 0 else 0.14, 0.01 if k == 0 else -0.03, 0.0)
		two[k].tweaks.look_at_point = give if k == 1 else two[1].position + Vector3(0, 1.55, 0)
	var m := MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v: Vector3 in [Vector3(-0.075, 0.0, -0.10), Vector3(0.0, 0.018, -0.10), Vector3(0.0, 0.018, 0.10), Vector3(-0.075, 0.0, -0.10), Vector3(0.0, 0.018, 0.10), Vector3(-0.075, 0.0, 0.10), Vector3(0.0, 0.018, -0.10), Vector3(0.075, 0.0, -0.10), Vector3(0.075, 0.0, 0.10), Vector3(0.0, 0.018, -0.10), Vector3(0.075, 0.0, 0.10), Vector3(0.0, 0.018, 0.10)]:
		st.add_vertex(v)
	st.generate_normals()
	m.mesh = st.commit()
	var mt := StandardMaterial3D.new()
	mt.albedo_color = Color("f8f3e4")
	mt.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.material_override = mt
	g.add_child(m)
	m.transform = Transform3D(Basis(Vector3.RIGHT, 0.75) * Basis(Vector3.BACK, -0.08), give + Vector3(0.0, 0.025, 0.03))
	await _frames(40)
	while two[0]._blink < 0.4 or two[1]._blink < 0.4:
		await _frames(1)
	g.hud.process_mode = Node.PROCESS_MODE_DISABLED
	RenderingServer.render_loop_enabled = true
	var o := root.size
	root.size = Vector2i(160, 90)                        # la lumière du ciel se règle sur plusieurs images : en tout petit
	paused = true
	await _frames(26)
	root.size = o
	for cl in g.find_children("*", "CanvasLayer", true, false):
		(cl as CanvasLayer).visible = false
	await _frames(6)
	root.get_texture().get_image().save_png(out + "/photo_a.png")
	for p in two:
		p.visible = false
	m.visible = false
	await _frames(3)
	root.get_texture().get_image().save_png(out + "/photo_b.png")
	print("photo")
