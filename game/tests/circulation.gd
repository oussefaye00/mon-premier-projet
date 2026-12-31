extends SceneTree
## Laisse vivre la rue plusieurs minutes et cherche les embouteillages sans fin et les piétons coincés.
## godot --headless --fixed-fps 60 -s res://tests/circulation.gd -- <x,z> [minutes]

func _init() -> void:
	call_deferred("_go")


func _go() -> void:
	var a := OS.get_cmdline_user_args()
	var xz := a[0].split_floats(",")
	var minutes := float(a[1]) if a.size() > 1 else 5.0
	var w := World.new()
	w.level = 1
	root.add_child(w)
	var p := Vector3(xz[0], 20, xz[1])
	w.focus = p
	w.light.hour = 10.0
	while w.city.settle(p, 60000) < 1.0:
		pass
	w.arrive(p)
	var dt := 1.0 / 30.0
	var seen := {}
	var slow := {}
	var merged := {}
	var worst := 0.0
	var moved := 0.0
	var n := int(minutes * 60.0 / dt)
	for i in n:
		w.traffic.focus = p
		w.crowd.focus = p
		w.crowd.hour = 10.0
		w.traffic.step(dt)
		w.crowd.step(dt)
		if i % 300 == 0:
			await process_frame
		if i % 30 == 0:
			for c in w.traffic.cars:
				moved += c.v
				worst = maxf(worst, c.wait if c.wait < 90.0 else 0.0)
				if c.wait > 45.0 and c.wait < 90.0 and not seen.has(c):
					seen[c] = true
					var t := ""
					if c.why == "pieton":
						for d in w.crowd.peds:
							if d.on_cross >= 0 and d.pos.distance_to(c.xf.origin) < 14.0:
								t += " [piéton passage %d lien %d s %.1f/%.1f v %.2f mode %d attend %.1f suivant %d]" % [d.on_cross, d.link, d.s, w.roads.ped_len[d.link], d.v, d.mode, d.wait, d.nxt]
					if c.why == "file":              # qui est devant ?
						for f in w.traffic.cars:
							if f != c and (f.lane == c.lane and f.s > c.s or f.lane in c.plan) and f.xf.origin.distance_to(c.xf.origin) < 16.0:
								t += " [devant : %s voie %d s %.1f/%.1f v %.1f attend %.0f %s droits %s suite %s]" % [Fleet.MODELS[f.model], f.lane, f.s, w.roads.lane_len[f.lane], f.v, f.wait, f.why, f.grants, f.plan]
					elif c.by >= 0:
						t += " à cause de %d (%.1f m)" % [c.by, w.roads.lane_len[c.by]]
						for f in w.traffic.cars:
							if f != c and (f.lane == c.by or c.by in f.grants):
								t += " [%s voie %d s %.1f/%.1f v %.1f attend %.0f %s par %d droits %s suite %s]" % [Fleet.MODELS[f.model], f.lane, f.s, w.roads.lane_len[f.lane], f.v, f.wait, f.why, f.by, f.grants, f.plan]
					print("  arrêt long : %s voie %d (%s) s %.1f/%.1f suite %s, %s%s à %s" % [Fleet.MODELS[c.model], c.lane, w.roads.names[w.roads.name_id[c.lane]] if w.roads.name_id[c.lane] >= 0 else "?", c.s, w.roads.lane_len[c.lane], c.plan, c.why, t, c.xf.origin.snappedf(0.1)])
			for a1 in w.traffic.cars.size():      # deux véhicules l'un dans l'autre ?
				for b1 in range(a1 + 1, w.traffic.cars.size()):
					var u := w.traffic.cars[a1]
					var v := w.traffic.cars[b1]
					var e: Vector3 = u.xf.affine_inverse() * v.xf.origin
					if absf(e.y) < 2.0 and absf(e.x) < (u.w + v.w) * 0.5 - 0.35 and absf(e.z) < (u.wb + u.fo + u.ro + v.wb + v.fo + v.ro) * 0.5 - 0.3 and absf(u.xf.basis.z.dot(v.xf.basis.z)) > 0.8:
						var key := [mini(u.get_instance_id(), v.get_instance_id()), maxi(u.get_instance_id(), v.get_instance_id())]
						if not merged.has(key):
							merged[key] = true
							print("  chevauchement : %s voie %d s %.1f / %s voie %d s %.1f à %s" % [Fleet.MODELS[u.model], u.lane, u.s, Fleet.MODELS[v.model], v.lane, v.s, u.xf.origin.snappedf(0.1)])
			for d in w.crowd.peds:
				if d.mode == Crowd.WALK and d.v < 0.1 and not d.dead:
					slow[d] = int(slow.get(d, 0)) + 1
					if slow[d] == 40:
						print("  piéton immobile 40 s : lien %d s %.1f/%.1f attend %.1f suivant %d à %s" % [d.link, d.s, w.roads.ped_len[d.link], d.wait, d.nxt, d.pos.snappedf(0.1)])
				else:
					slow.erase(d)
	var secs := n * dt
	print("%s : %.0f min, %d voitures, %d passants, vitesse moyenne %.1f km/h, plus long arrêt %.0f s, %d arrêts de plus de 45 s, %d chevauchements" % [a[0], minutes, w.traffic.cars.size(), w.crowd.peds.size(), moved / maxf(secs * w.traffic.cars.size(), 1.0) * 3.6, worst, seen.size(), merged.size()])
	quit(0 if seen.is_empty() and merged.size() < 4 else 1)      # un bus qui coupe un virage frôle parfois son voisin
