extends "res://tests/partie.gd"
## Loin du Plateau : on vole, on marche, on court, on conduit ; l'interface masquée revient d'un toucher ; les vendeurs regardent leur étal. -- [part]

const SPOTS := [[-1700, -1600, "Médina"], [5200, -11400, "Guédiawaye"], [6200, -9000, "Pikine"], [16900, -5300, "Rufisque"]]


func run() -> void:
	var a := OS.get_cmdline_user_args()
	var s: Array = SPOTS[int(a[0]) if a.size() else 0]
	await g.enter()
	await g.travel(Vector3(s[0], 0, s[1]), s[2])
	await wait(1.0)
	print(s[2], " ", g.at().round(), " ", g.hud.street)
	for v: Array in [["marche", Vector2(0, 0.55), false, 1.0, 1.7], ["course", Vector2(0, 1), false, 3.2, 4.1], ["sprint", Vector2(0, 1), true, 5.0, 6.6]]:
		await g.travel(Vector3(s[0], 0, s[1]), s[2])
		await wait(0.5)
		g.controls.bot = {move = v[1], sprint = v[2]}
		var top := 0.0
		for i in 150:
			await process_frame
			top = maxf(top, g.hero.person.speed)
		check(top > v[3] and top < v[4], "%s : %.1f m/s" % [v[0], top])
	g.controls.bot = {}
	await wait(0.6)
	check(g.world.crowd.peds.size() > 15 and g.world.traffic.cars.size() > 3, "du monde : %d passants, %d voitures" % [g.world.crowd.peds.size(), g.world.traffic.cars.size()])
	g.hud.hidden = true
	await process_frame
	var e := InputEventScreenTouch.new()
	e.pressed = true
	e.position = Vector2(300, 300)
	root.push_input(e, true)
	Input.parse_input_event(e)
	await wait(0.1)
	check(not g.hud.hidden, "interface masquée : un toucher la remet")
	e = e.duplicate()
	e.pressed = false
	root.push_input(e, true)
	g.toggle_fly()
	g.controls.bot = {lift = 1.0}
	await wait(1.5)
	g.controls.bot = {move = Vector2(0, 1)}
	var p0 := g.at()
	await wait(4.0)
	check(g.hero.flying and g.at().distance_to(p0) > 80.0, "vol : %.0f m en 4 s, à %.0f m de haut" % [g.at().distance_to(p0), g.at().y])
	g.controls.bot = {}
	g.toggle_fly()
	await wait(8.0)
	check(g.hero.is_on_floor(), "retour au sol sans se blesser")
	await g.travel(Vector3(s[0], 0, s[1]), s[2])
	await g.summon("taxi")
	await wait(0.5)
	check(g.ride != null, "véhicule reçu et conduit")
	if g.ride:
		p0 = g.at()
		var top := 0.0
		g.controls.bot = {gas = 1.0}
		for i in 240:
			await process_frame
			top = maxf(top, g.ride.fwd_speed if g.ride else 0.0)
		g.controls.bot = {brake = 1.0}
		await wait(0.8)
		g.controls.bot = {}
		check(top > 4.0 and g.at().distance_to(p0) > 8.0, "conduite : %.0f km/h, %.0f m" % [top * 3.6, g.at().distance_to(p0)])
		check(g.at().y > g.world.region.h(g.at().x, g.at().z) - 0.5, "le véhicule reste sur le sol")
