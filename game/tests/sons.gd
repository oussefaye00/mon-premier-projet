extends "res://tests/bot.gd"
## Chaque son demandé par le jeu existe, chaque fichier sert, et les bons sons partent au bon moment.
## godot --headless --fixed-fps 60 -s res://tests/sons.gd -- [bavard]

func run() -> void:
	var used := {}
	var re := RegEx.create_from_string("(?:sound\\.|\\b)(play|at|loop|music)\\(([^\\n]*)")
	var quoted := RegEx.create_from_string("\"([a-z_]+[0-9]?)\"")
	var bank := {}
	for f in ResourceLoader.list_directory(Sound.DIR):
		bank[f.get_basename()] = true
	var base := func(k: String) -> String: return k.rstrip("0123456789")
	var names := {}
	for k: String in bank:
		names[k] = true
		names[base.call(k)] = true
	for f in DirAccess.get_files_at("res://scripts"):
		if not f.ends_with(".gd"):
			continue
		for line in FileAccess.get_file_as_string("res://scripts/" + f).split("\n"):
			var m := re.search(line)
			if m == null or not (line.contains("sound.") or f == "sound.gd"):
				continue
			for q in quoted.search_all(m.get_string(2)):
				if names.has(q.get_string(1)):
					used[q.get_string(1)] = true
				elif not q.get_string(1) in ["eau", "cafe", "bissap", "moto", "volant", "job", "kind", "who", "course"]:
					check(false, "son absent : %s (%s)" % [q.get_string(1), f])
	for k: String in ["moteur", "moteur_moto", "jour", "nuit", "conduite", "menu", "interieur"]:
		used[k] = true
	for k: String in bank:
		check_quiet(used.has(k) or used.has(base.call(k)), "fichier jamais utilisé : %s" % k)
		var s: AudioStream = load(Sound.DIR + k + ".ogg")
		check_quiet(s != null and s.get_length() > 0.01, "fichier lisible : %s" % k)
	check(used.size() >= 40, "%d sons demandés, %d fichiers" % [used.size(), bank.size()])
	var L := g.sound.log
	check(L.has("menu"), "musique du menu")
	await g.new_game("Awa")
	g._tune_t = 0.0
	g.world.light.hour = 11.0
	await frames(30)
	check(g.sound._track == "jour", "musique de jour")
	g._tune_t = 160.0
	await frames(3)
	check(g.sound._track == "", "la musique laisse la place à la ville")
	await walk(g.at() + Vector3(8, 0, 6), 1.0, 8.0)
	check(int(L.get("pas_dalle", 0)) + int(L.get("pas_sable", 0)) >= 5, "bruits de pas (%d)" % (int(L.get("pas_dalle", 0)) + int(L.get("pas_sable", 0))))
	g.controls.hit("jump")
	await frames(90)
	check(L.has("saut") and L.has("atterrit"), "saut et réception")
	check(L.has("rue") and L.has("foule") and L.has("oiseaux"), "ambiance : rue, foule, oiseaux")
	g.world.light.hour = 22.5
	g._tune_t = 0.0
	await frames(120)
	check(g.sound._track == "nuit" and L.has("grillons"), "nuit : musique et grillons (%s, nuit %.2f, pluie %.2f, %s)" % [g.sound._track, g.world.light.night, g.world.light.rain, L.has("grillons")])
	g.world.light.hour = 11.0
	g.story._taxi()
	var p := Vector3(-145.16, 20.17, -74.49)
	await g.drop_at(p + Vector3(2.4, 0, 0), 0.0)
	g.park("taxi", p + Vector3.UP * 0.2, 1.613)
	await frames(20)
	g.board(g.rides.taxi)
	await until(func() -> bool: return g.ride != null, 4.0)
	g.controls.bot = {steer = 0.0, gas = 0.8, brake = 0.0, hand = false, horn = true}
	await frames(100)
	check(L.has("demarrage") and L.has("moteur") and L.has("roulement"), "démarrage, moteur, roulement")
	check(L.has("klaxon"), "klaxon")
	g.controls.bot = {steer = 1.0, gas = 0.0, brake = 0.0, hand = true}
	await frames(150)
	check(L.has("crissement"), "crissement des pneus")
	g.controls.bot = {}
	await until(func() -> bool: return absf(g.ride.fwd_speed) < 0.4, 8.0)
	g.leave()
	await until(func() -> bool: return g.ride == null, 3.0)
	await frames(200)
	check(not g.sound.engine.playing and not g.sound._loops.roulement.playing, "le moteur et les pneus se taisent en descendant")
	check(L.has("portiere"), "portière")
	await g.rooms.enter("chambre")
	await frames(30)
	check(g.sound._track == "interieur" and L.has("piece") and L.has("porte"), "intérieur : musique, pièce, porte")
	await g.rooms.leave()
	g.world.light.rain = 0.9
	g.world.light.rain_target = 0.9
	await frames(60)
	check(L.has("pluie") and g.sound._loops.pluie.playing, "pluie")
	g.menus.pause()
	await frames(5)
	for b: Button in g.menus.root.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and not b.disabled:
			b.pressed.emit()
			break
	await frames(5)
	check(L.has("clic"), "clic des menus")


func check_quiet(ok: bool, what: String) -> void:
	if not ok:
		check(false, what)
