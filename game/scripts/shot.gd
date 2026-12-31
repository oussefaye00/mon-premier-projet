extends Node3D
## Banc de prises de vue pour les contrôles : charge la ville, laisse vivre la rue, photographie, mesure.
## godot --path game res://scenes/shot.tscn -- <sortie> <heure> [rain|haze|vide|q0|q1|q2|t<secondes>] x,z,hauteur,cap,site ...

var world: World


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	world = World.new()
	world.level = 2
	for v in a:
		if v in ["q0", "q1", "q2"]:
			world.level = int(v[1])
	add_child(world)
	var cam := Camera3D.new()
	cam.fov = 62
	cam.near = 0.15
	add_child(cam)
	world.cam = cam
	world.set_process(false)
	world.set_level(world.level)
	world.light.paused = true
	world.light.hour = float(a[1])
	world.light.env.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	var live := 5.0
	var k := 0
	for v in a.slice(2):
		if v.begins_with("rain"):
			world.light.rain = 1.0; world.light.rain_target = 1.0; world.light.cloud = 1.0; world.light.cloud_target = 1.0
			continue
		if v.begins_with("haze"):
			world.light.haze = 1.0; world.light.haze_target = 1.0
			continue
		if v == "vide":
			live = -1.0
			continue
		if v.begins_with("t"):
			live = float(v.substr(1))
			continue
		if v.begins_with("q"):
			continue
		var spot: Crowd.Place = null
		var p: PackedFloat64Array
		if v.begins_with("@"):                       # @type,x,z,n[,distance,côté,hauteur] : cadre le n-ième lieu de vie de ce type autour d'un point
			var g := v.substr(1).split_floats(",")
			var l := world.crowd.places.filter(func(c: Crowd.Place) -> bool: return c.kind == int(g[0]))
			l.sort_custom(func(x: Crowd.Place, y: Crowd.Place) -> bool: return x.pos.distance_to(Vector3(g[1], x.pos.y, g[2])) < y.pos.distance_to(Vector3(g[1], y.pos.y, g[2])))
			spot = l[int(g[3])]
			var ds := g[4] if g.size() > 4 else 3.6
			var o := spot.pos + spot.basis * Vector3(g[5] if g.size() > 5 else 0.9, 0, ds)
			var lk := spot.pos - o
			p = PackedFloat64Array([o.x, o.z, g[6] if g.size() > 6 else 1.55, rad_to_deg(atan2(lk.x, -lk.z)), -7.0, spot.pos.y])
		else:
			p = v.split_floats(",")
		var pos := Vector3(p[0], 0, p[1])
		var t := Time.get_ticks_msec()
		while world.city.settle(pos, 60000) < 1.0:
			pass
		var tl := Time.get_ticks_msec() - t
		await get_tree().physics_frame
		await get_tree().physics_frame
		var h: Vector3 = world.high_ground(pos)
		if p.size() > 5:
			h.y = p[5]
		pos.y = h.y + p[2]
		cam.position = pos
		cam.rotation_degrees = Vector3(p[4], -p[3], 0)       # cap en degrés : 0 nord, 90 est
		world.light.apply(true)
		var fwd := -cam.global_basis.z
		world.arrive(pos + Vector3(fwd.x, 0, fwd.z) * 14.0, live >= 0.0)
		world.fleet.set_parked(world.city)
		for i in int(maxf(live, 0.0) * 30):
			world.traffic.step(1.0 / 30.0)
			world.crowd.step(1.0 / 30.0)
		world.draw()
		for i in 4:
			await get_tree().process_frame
		var f := "%s_%d.png" % [a[0], k]
		get_viewport().get_texture().get_image().save_png(f)
		print("%s  sol %.1f  dessins %d  triangles %d  textures %d Mo  tampons %d Mo  chargement %d ms  véhicules %d  passants %d  | visibles %d tri %d dessins, ombres %d tri %d dessins" % [f.get_file(), h.y, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576, tl, world.traffic.cars.size(), world.crowd.peds.size(), info(0, 1), info(0, 2), info(1, 1), info(1, 2)])
		k += 1
	get_tree().quit()


func info(kind: int, what: int) -> int:
	return RenderingServer.viewport_get_render_info(get_viewport().get_viewport_rid(), kind, what)
