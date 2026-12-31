extends Node3D
## Contrôle visuel des personnages dans la ville. godot res://scenes/people_test.tscn -- <sortie> <heure> <mode>

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var city := City.new()
	var light := Daylight.new()
	var cam := Camera3D.new()
	cam.fov = 40
	add_child(light); add_child(city); add_child(cam)
	light.paused = true
	light.hour = float(a[1])
	light.set_quality(Quality.LEVELS[2])
	light.env.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	get_viewport().msaa_3d = Viewport.MSAA_2X
	var c := Vector3(-28, 0, 20)
	while city.settle(c, 60000) < 1.0:
		pass
	await get_tree().physics_frame
	await get_tree().physics_frame
	var all := []
	var who := ["hero:jean", "ibou", "coumba", "sarr", "sokhna", "maimouna", "pape", "hero:wax", "hero:sport", "hero:caftan", "hero:boubou"]
	var acts := ["", "talk", "listen", "", "phone", "idle2", "greet", "", "", "sit_talk", ""]
	for i in who.size():
		var p: Person
		if who[i].begins_with("hero:"):
			var o: String = who[i].substr(5)
			p = Person.make("hero_jean", Wardrobe.hero_look(o))
			p.wear(load("res://assets/chars/%s.res" % Wardrobe.OUTFITS[o].body), Wardrobe.hero_look(o))
		else:
			p = Person.make(who[i], Wardrobe.CAST[who[i]])
		add_child(p)
		var pos := c + Vector3((i % 6 - 2.5) * 1.05, 0, -1.6 * (i / 6))
		var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3(0, 60, 0), pos + Vector3(0, -50, 0)))
		p.position = h.position
		p.tweaks.plant = true
		if acts[i] == "greet":
			p.gesture("greet")
		elif acts[i] != "":
			p.hold(acts[i])
		if i in [7, 8]:
			p.speed = 1.5 if i == 7 else 4.0
		all.append(p)
	var base: Vector3 = all[2].position
	light.apply(true)
	Engine.max_fps = 0
	var views := [[Vector3(0.5, 1.5, 7.6), Vector3(0, 0.95, 0), 40.0], [Vector3(-1.6, 1.66, 1.35), Vector3(-1.95, 1.60, 0), 34.0], [Vector3(-0.35, 1.62, 1.25), Vector3(-0.55, 1.52, 0), 34.0], [Vector3(1.55, 1.62, 1.3), Vector3(1.5, 1.58, 0), 34.0], [Vector3(-6.5, 2.2, -5.4), Vector3(0, 0.9, -0.8), 40.0]]
	for k in views.size():
		cam.position = base + views[k][0] + Vector3(0.525 * 0, 0, 0)
		cam.look_at(base + views[k][1])
		cam.fov = views[k][2]
		for f in 5:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s_%d.png" % [a[0], k])
	print("personnages ok, dessins ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	get_tree().quit()
