class_name World
extends Node3D
## Le monde : ville, lumière, circulation et foule, avancés ensemble autour d'un point d'attention.

const ORIGIN := Vector2(14.6694, -17.4318)
var _slot: PhysicsShapeQueryParameters3D
var city: City
var light: Daylight
var roads: Roads
var fleet: Fleet
var traffic: Traffic
var crowd: Crowd
var cam: Camera3D
var focus := Vector3.ZERO
var level := 1
var running := true
var rain_fx: GPUParticles3D
var _q: Dictionary
signal quality_changed(level: int)


func _init() -> void:
	name = "World"


func _ready() -> void:
	roads = load("res://assets/data/roads.res")
	roads.build_grid()
	light = Daylight.new()
	add_child(light)
	city = City.new()
	add_child(city)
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
	add_child(crowd)
	set_level(level)


func set_level(l: int) -> void:
	level = clampi(l, 0, Quality.LEVELS.size() - 1)
	_q = Quality.LEVELS[level]
	city.near_r = _q.near
	city.mid_r = _q.mid
	city.fine_shadows = level >= 2
	light.set_quality(_q)
	traffic.target = _q.cars
	crowd.target = _q.peds
	crowd.shadows_on = _q.shadow > 0.0
	fleet.near_d = [16.0, 22.0, 28.0][level]
	fleet.mid_d = [55.0, 80.0, 100.0][level]
	fleet.far_d = [220.0, 300.0, 380.0][level]
	crowd.near_d = [6.0, 9.0, 11.0][level]
	crowd.mid_d = [22.0, 30.0, 38.0][level]
	crowd.far_d = [70.0, 90.0, 110.0][level]
	if is_inside_tree():
		var v := get_viewport()
		v.scaling_3d_scale = _q.scale
		v.msaa_3d = Viewport.MSAA_2X if _q.msaa > 0 else Viewport.MSAA_DISABLED
	if cam:
		cam.far = _q.far
	quality_changed.emit(level)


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


## Une voiture tient-elle là, sur la chaussée, sans rien toucher du décor ?
func fits(p: Vector3, d: Vector3, half: float) -> bool:
	var r := Vector3(-d.z, 0, d.x) * half
	for k: float in [-1.0, 1.0]:
		var y := ground_y(p + r * k, 1.2, 1.0)
		if is_nan(y) or absf(y - p.y) > 0.1:
			return false
	if _slot == null:
		_slot = PhysicsShapeQueryParameters3D.new()
		_slot.shape = BoxShape3D.new()
		_slot.collision_mask = 1
	(_slot.shape as BoxShape3D).size = Vector3(half * 2.0 + 0.2, 0.9, 1.4)
	_slot.transform = Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), p + Vector3(0, 0.95, 0))
	return get_world_3d().direct_space_state.intersect_shape(_slot, 1).is_empty()


func high_ground(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x + 0.0037, 120, p.z + 0.0023), Vector3(p.x + 0.0037, -20, p.z + 0.0023), 1)
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	return h.position if h else p


## Charge tout ce qui entoure un point, puis peuple la rue.
func arrive(p: Vector3, fill := true) -> void:
	focus = p
	city.focus = p
	traffic.focus = p
	crowd.focus = p
	var eye := cam.global_transform if cam else Transform3D(Basis.IDENTITY, p)
	traffic.eye = eye
	crowd.eye = eye
	if fill:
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
	traffic.focus = focus
	crowd.focus = focus
	traffic.eye = cam.global_transform
	crowd.eye = cam.global_transform
	traffic.night = light.night > 0.35 or light.rain > 0.5
	crowd.hour = light.hour
	crowd.rain = light.rain
	if city.parked_dirty:
		city.parked_dirty = false
		fleet.set_parked(city)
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
