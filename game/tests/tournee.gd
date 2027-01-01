extends "res://tests/partie.gd"
## Va à chaque lieu de la carte : on arrive debout, sur le sol, ni sous terre ni sur un toit. -- <part> <parts>

func run() -> void:
	var a := OS.get_cmdline_user_args()
	var k := int(a[0]) if a.size() > 1 else 0
	var m := int(a[1]) if a.size() > 1 else 1
	await g.enter()
	var n := 0
	var worst := 0
	for i in Places.all.size():
		if i % m != k:
			continue
		var d: Dictionary = Places.all[i]
		var t := Time.get_ticks_msec()
		await g.travel(d.pos, d.n)
		await wait(0.7)
		worst = maxi(worst, Time.get_ticks_msec() - t)
		n += 1
		var p := g.at()
		var h := g.world.region.h(p.x, p.z)
		if not (p.y > h - 0.6 and p.y < h + 3.5 and g.hero.is_on_floor()):
			check(false, "%s : %s, sol %.1f, debout %s" % [d.n, p.round(), h, g.hero.is_on_floor()])
		elif g.world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.2, p + Vector3.UP * 1.2 + g.hero.facing() * 1.3, 1)):
			check(false, "%s : nez contre un mur en %s" % [d.n, p.round()])
	check(n > 0, "%d lieux visités, le plus lent en %d ms" % [n, worst])
