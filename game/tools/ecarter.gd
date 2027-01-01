extends SceneTree
## Écarte un peu les voies qui frôlent un mur ou un poteau (certaines emprises des données ouvertes débordent sur la rue).
## godot --headless --fixed-fps 60 -s res://tools/ecarter.gd -- [essai] [place=1.06]      (place voulue de chaque côté de l'axe, en mètres)
## Chaque point serré pousse les voies de même sens qui passent là, de quelques décimètres, avec un raccord doux sur 11 m.

const REACH := 11.0
var HALF := 1.06


func _init() -> void:
	call_deferred("_go")


func _go() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("place="):
			HALF = float(a.trim_prefix("place="))
	var w := World.new()
	w.level = 0
	root.add_child(w)
	w.running = false
	w.set_process(false)
	var r: Roads = load("res://assets/data/roads.res")
	var list := []
	for l in r.lane_len.size():
		if r.open[l] == 0:
			continue
		var s := 0.0
		while s <= r.lane_len[l]:
			var p := r.at(l, s)
			if absf(p.x + 64) < 694 and absf(p.z + 64) < 694:
				var t := City.tile_of(p)
				list.append([t.x * 100 + t.y, l, s])
			s += 0.5
	list.sort()
	var push := []                           # [point, sens, poussée]
	var last := -1
	for q: Array in list:
		var p := r.at(q[1], q[2])
		if q[0] != last or not w.city.is_near(p):
			last = q[0]
			while w.city.settle(p, 60000) < 1.0:
				pass
			await physics_frame
			await physics_frame
		var d := r.dir(q[1], q[2])
		var n := Vector3(-d.z, 0, d.x).normalized()
		var room := [3.0, 3.0]
		for h: float in [0.35, 0.9, 1.6]:
			for k in 2:
				var a := p + Vector3(0, h, 0)
				var y := PhysicsRayQueryParameters3D.create(a, a + n * (3.0 if k == 0 else -3.0), 1)
				y.hit_back_faces = true
				var hit := w.get_world_3d().direct_space_state.intersect_ray(y)
				if hit:
					room[k] = minf(room[k], a.distance_to(hit.position))
		if minf(room[0], room[1]) < HALF and maxf(room[0], room[1]) > HALF + 0.1:
			var k := 0 if room[0] < room[1] else 1
			var want: float = minf(HALF - room[k], room[1 - k] - HALF)
			push.append([p, d, n * (-want if k == 0 else want)])
	print("points serrés : ", push.size(), ", plus forte poussée ", push.reduce(func(m: float, x: Array) -> float: return maxf(m, (x[2] as Vector3).length()), 0.0))
	if "essai" in OS.get_cmdline_user_args() or push.is_empty():
		quit()
		return
	var first := PackedInt32Array([0])
	var pts := PackedVector3Array()
	var acc := PackedFloat32Array()
	var moved := 0
	for l in r.lane_len.size():
		var near := []
		for q: Array in push:
			var s := 0.0
			while s <= r.lane_len[l] + 0.9:
				if r.at(l, s).distance_squared_to(q[0]) < REACH * REACH:
					near.append(q)
					break
				s += 2.0
		var P := PackedVector3Array()
		if near.is_empty():
			P = r.lane_pts.slice(r.lane_first[l], r.lane_first[l + 1])
		else:
			var s := 0.0
			var stops := Array(r.lane_acc.slice(r.lane_first[l], r.lane_first[l + 1]))
			while s < r.lane_len[l]:
				stops.append(s)
				s += 1.5
			stops.sort()
			var was := -1.0
			for t: float in stops:
				if t - was < 0.05 and t < r.lane_len[l] - 0.001:
					continue
				was = t
				var p := r.at(l, t)
				var d := r.dir(l, t)
				var best := Vector3.ZERO
				for q: Array in near:
					var f := smoothstep(1.0, 0.0, p.distance_to(q[0]) / REACH) * smoothstep(0.3, 0.85, d.dot(q[1]))
					if (q[2] as Vector3).length() * f > best.length():
						best = q[2] * f
				if best.length() > 0.02:
					moved += 1
				P.append(p + best)
		var a := 0.0
		for i in P.size():
			if i > 0:
				a += P[i].distance_to(P[i - 1])
			pts.append(P[i])
			acc.append(a)
		r.lane_len[l] = a
		first.append(pts.size())
	r.lane_first = first
	r.lane_pts = pts
	r.lane_acc = acc
	ResourceSaver.save(r, "res://assets/data/roads.res", ResourceSaver.FLAG_COMPRESS)
	print("points déplacés : ", moved)
	quit()
