class_name World
extends Node3D
## Le monde : ville, lumière, circulation et foule, avancés ensemble autour d'un point d'attention.

const ORIGIN := Vector2(14.6694, -17.4318)
var _slot: PhysicsShapeQueryParameters3D
var city: City
var region: Region
var light: Daylight
var roads: Roads
var fleet: Fleet
var traffic: Traffic
var crowd: Crowd
var marks: Landmarks
var lines: Lines                     # TER et BRT
var cam: Camera3D
var focus := Vector3.ZERO
var level := 1
var running := true
var soft := 1.0:                      # part des points calculés quand le téléphone ne suit plus, même au réglage le plus léger
	set(v):
		soft = v
		_resolution()
var _q: Dictionary
signal quality_changed(level: int)


func _init() -> void:
	name = "World"


func _ready() -> void:
	roads = load("res://assets/data/roads.res")
	roads.build_grid()
	_plateau = roads
	light = Daylight.new()
	add_child(light)
	city = City.new()
	add_child(city)
	region = Region.new()
	region.city = city
	add_child(region)
	fleet = Fleet.new()
	add_child(fleet)
	traffic = Traffic.new()
	traffic.roads = roads
	traffic.fleet = fleet
	traffic.fits = fits
	add_child(traffic)
	crowd = Crowd.new()
	crowd.roads = roads
	crowd.traffic = traffic
	crowd.ground = ground_y
	crowd.soil = region.h
	add_child(crowd)
	lines = Lines.new()
	lines.world = self
	add_child(lines)
	marks = Landmarks.new()
	marks.world = self
	add_child(marks)
	set_level(level)
	get_tree().root.size_changed.connect(_resolution)


func set_level(l: int) -> void:
	level = clampi(l, 0, Quality.LEVELS.size() - 1)
	_q = Quality.LEVELS[level]
	city.near_r = _q.near
	city.mid_r = _q.mid
	city.fine_shadows = level >= 2
	region.near_r = _q.sec
	region.box_r = _q.box
	region.big_r = _q.big
	region.tree_r = _q.tree
	light.set_quality(_q)
	traffic.target = _q.cars
	crowd.target = _q.peds
	crowd.shadows_on = _q.shadow > 0.0
	fleet.near_d = [16.0, 22.0, 28.0][level]
	fleet.mid_d = [55.0, 80.0, 100.0][level]
	fleet.far_d = [170.0, 230.0, 380.0][level]
	crowd.near_d = [5.0, 7.5, 11.0][level]
	crowd.mid_d = [22.0, 30.0, 38.0][level]
	crowd.far_d = [70.0, 90.0, 110.0][level]
	if is_inside_tree():
		var v := get_viewport()
		_resolution()
		v.msaa_3d = Viewport.MSAA_2X if _q.msaa > 0 else Viewport.MSAA_DISABLED
	if cam:
		cam.far = _q.far
	quality_changed.emit(level)


## Distance libre devant un train ou un bus : joueur, véhicule du joueur, autres voitures, passants.
func lane_block(w: Lines.Way, s: float, half: float, reach: float, _who: Variant) -> float:
	var best := 1e9
	var a := w.at(s)
	var f := (w.at(s + 4.0) - a).normalized()
	var r := Vector3(-f.z, 0, f.x)
	var see := func(p: Vector3, rad: float) -> void:
		var q := p - a
		var z := q.dot(f) - rad
		if z > -1.5 and z < minf(reach, best) and absf(q.y) < 3.0:
			var c := w.at(s + maxf(z + rad, 0.0))
			if absf((p - c).dot(r)) < half + rad:
				best = z
	for o: Array in traffic.obstacles:
		see.call(o[0], o[1])
	for c in traffic.cars:
		if c.xf.origin.distance_squared_to(a) < 1600.0:
			see.call(c.xf.origin, 1.1)
	for d in crowd.peds:
		if d.pos.distance_squared_to(a) < 900.0:
			see.call(d.pos, 0.3)
	return best


# ---------- réseau local hors du Plateau ----------
var _plateau: Roads
var _job: LocalRoads
var _task := -1
var _net_at := Vector3.INF           # centre du réseau en service ; INF : Plateau
var _lane_keys := PackedInt64Array()
var _link_keys := PackedInt64Array()

func _in_plateau(p: Vector3, m := 0.0) -> bool:
	return absf(p.x + 64.0) < 704.0 - m and absf(p.z + 64.0) < 704.0 - m


## Fait suivre au réseau de rues les déplacements du joueur. now : tout de suite (après un voyage).
func network(now := false) -> void:
	if _in_plateau(focus, -40.0 if _net_at == Vector3.INF else 40.0):
		if _net_at != Vector3.INF:
			_drop_job()
			_net_at = Vector3.INF
			_switch(_plateau, PackedInt64Array(), PackedInt64Array())
		return
	var need := _net_at == Vector3.INF or _net_at.distance_to(focus) > 210.0
	if _job and (now or _job.centre.distance_to(focus) > 330.0):
		_drop_job()
	if _job == null:
		if not need:
			return
		_job = LocalRoads.new(region, Vector3(focus.x, 0, focus.z) + (Vector3(region.ahead.x, 0, region.ahead.z).limit_length(120.0) if not now else Vector3.ZERO))
	if now:
		while not _job.gather():
			pass
		_job.step()
	elif not _job.gather():
		return
	elif region._threaded:
		if _task < 0:
			_task = WorkerThreadPool.add_task(_job.step.bind(0))
			return
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	elif not _job.step(3000):
		return
	_net_at = _job.centre
	_switch(_job.roads, _job.lane_key, _job.link_key)
	_job = null


func _drop_job() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_job = null


func _switch(r: Roads, lanes: PackedInt64Array, links: PackedInt64Array) -> void:
	traffic.soil = Callable() if r == _plateau else region.h
	traffic.rebase(r, _map(_lane_keys, lanes), _map(_link_keys, links))
	crowd.rebase(r, _map(_link_keys, links))
	roads = r
	_lane_keys = lanes
	_link_keys = links


func _map(a: PackedInt64Array, b: PackedInt64Array) -> PackedInt32Array:
	var d := {}
	for i in b.size():
		d[b[i]] = i
	var o := PackedInt32Array()
	o.resize(a.size())
	for i in a.size():
		o[i] = d.get(a[i], -1)
	return o


func far() -> float:
	return _q.far


func ahead(v: Vector3) -> void:
	city.ahead = v
	region.ahead = v


func _resolution() -> void:
	if is_inside_tree():
		var v := get_tree().root
		v.scaling_3d_scale = minf(_q.scale, _q.lines / maxf(v.size.y, 1.0)) * soft


## Hauteur du sol sous un point (sol, trottoir, marche), NAN si rien n'est chargé.
func ground_y(p: Vector3, up := 1.4, down := 2.5) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, up, 0), p - Vector3(0, down, 0), 1)
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	if h.is_empty():                               # pile sur la jointure de deux dalles : on regarde juste à côté
		q.from += Vector3(0.017, 0, 0.013)
		q.to += Vector3(0.017, 0, 0.013)
		h = get_world_3d().direct_space_state.intersect_ray(q)
	return h.position.y if h else NAN


## Distance entre l'axe d'une voie et la bordure du trottoir, à droite (le sol doit être chargé).
func kerb(l: int, s: float) -> float:
	var p := roads.at(l, s)
	var d := roads.dir(l, s)
	var right := Vector3(-d.z, 0, d.x)
	var last := ground_y(p)
	var o := 0.8
	while o < 7.0 and not is_nan(last):            # la bordure monte sur trente centimètres
		var y := ground_y(p + right * (o + 0.3))
		if is_nan(y):
			break
		if y - last > 0.07:
			return o + 0.1
		last = ground_y(p + right * (o - 0.1))
		o += 0.1
	return 1.75


## Place de stationnement contre le trottoir de droite : [position, orientation].
func curbside(l: int, s: float, half_width: float) -> Array:
	var d := roads.dir(l, s)
	var p := roads.at(l, s) + Vector3(-d.z, 0, d.x) * (kerb(l, s) - half_width - 0.18)
	var y := ground_y(p)
	if not is_nan(y):
		p.y = y
	return [p, atan2(d.x, d.z)]


## Une voiture tient-elle là, sur la chaussée, sans rien toucher du décor ni des voitures garées ?
func fits(p: Vector3, d: Vector3, half: float) -> bool:
	var r := Vector3(-d.z, 0, d.x) * half
	var y0 := ground_y(p - r, 1.2, 1.0)
	var y1 := ground_y(p + r, 1.2, 1.0)
	if is_nan(y0) or is_nan(y1) or absf((y0 + y1) * 0.5 - p.y) > 0.062 or absf(y0 - y1) > 0.36:          # une marche d'un seul côté : trottoir
		return false
	if _slot == null:
		_slot = PhysicsShapeQueryParameters3D.new()
		_slot.shape = BoxShape3D.new()
		_slot.collision_mask = 1 | 4
	(_slot.shape as BoxShape3D).size = Vector3(half * 2.0 + 0.2, 0.9, 1.4)
	_slot.transform = Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), p + Vector3(0, 0.95, 0))
	return get_world_3d().direct_space_state.intersect_shape(_slot, 1).is_empty()


## Endroit libre où poser quelqu'un, au plus près de p. Une hauteur connue évite de finir sur un toit ou un auvent.
func stand(p: Vector3) -> Vector3:
	var known := absf(p.y) > 0.01
	var q := PhysicsShapeQueryParameters3D.new()
	var c := CapsuleShape3D.new()
	c.radius = 0.31
	c.height = 1.7
	q.shape = c
	q.collision_mask = 1 | 4
	for ring in 14:
		for k in (1 if ring == 0 else 10):
			var a := k * TAU / 10.0 + ring * 0.3
			var at := p + Vector3(cos(a), 0, sin(a)) * ring * 0.4
			at.y = ground_y(at, 1.7, 4.0) if known else high_ground(at).y
			if is_nan(at.y) or known and absf(at.y - p.y) > 2.6:
				continue
			q.transform.origin = at + Vector3(0, 0.95, 0)
			if get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
				return at
	return high_ground(p)


func high_ground(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x + 0.0037, 400, p.z + 0.0023), Vector3(p.x + 0.0037, -20, p.z + 0.0023), 1)
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	return h.position if h else p


## Charge tout ce qui entoure un point, puis peuple la rue.
func arrive(p: Vector3, fill := true) -> void:
	focus = p
	city.focus = p
	region.focus = p
	traffic.focus = p
	crowd.focus = p
	var eye := cam.global_transform if cam else Transform3D(Basis.IDENTITY, p)
	traffic.eye = eye
	crowd.eye = eye
	if fill:
		network(true)
		traffic.clear()
		crowd.clear()
		crowd.hour = light.hour
		traffic.busy.clear()
		for i in 3:
			traffic.populate(12.0, 200.0)
		crowd.populate(true)


func _process(dt: float) -> void:
	if cam == null:
		return
	dt = minf(dt, 0.1)
	city.focus = focus
	region.focus = focus
	traffic.focus = focus
	crowd.focus = focus
	traffic.eye = cam.global_transform
	crowd.eye = cam.global_transform
	traffic.night = light.night > 0.35 or light.rain > 0.5
	crowd.hour = light.hour
	crowd.rain = light.rain
	if city.parked_dirty or region.cars_dirty:
		city.parked_dirty = false
		region.cars_dirty = false
		fleet.set_parked(city, region)
	if running and focus.y < 260.0:
		network()
	if running:
		traffic.step(dt)
		crowd.step(dt)


## Après le placement définitif de la caméra (appelé par la scène principale, ou à défaut ici).
func draw() -> void:
	traffic.eye = cam.global_transform
	crowd.eye = cam.global_transform
	traffic.draw()
	crowd.draw()
	fleet.finish()
