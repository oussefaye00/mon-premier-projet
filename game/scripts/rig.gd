class_name Rig
extends Node3D
## La caméra : à pied (proche ou large), en véhicule (poursuite, large, habitacle), et plans de dialogue.

enum { FOOT, CAR, TALK, FREE, EYE }
var cam: Camera3D
var controls: Controls
var mode := FOOT
var yaw := 0.0                       # 0 = regarde vers le nord (−Z)
var pitch := -0.14
var foot_view := 0                   # 0 proche, 1 large
var car_view := 0                    # 0 poursuite, 1 large, 2 habitacle
var hero: Hero
var car: Ride
var idle := 0.0                      # temps sans toucher à la caméra
var shake := 0.0
var auto_follow := true
var _dist := 3.0
var _at := Vector3.ZERO
var _off := 0.42
var _cast: ShapeCast3D
var _fov := 62.0
var _talk := {}
var _from := Transform3D.IDENTITY
var _blend := 1.0
var _in_yaw := 0.0
var zoom := false                    # viseur : grand angle ou téléobjectif


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam = Camera3D.new()
	cam.near = 0.12
	cam.fov = 62
	add_child(cam)
	_cast = ShapeCast3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.17
	_cast.shape = s
	_cast.collision_mask = 1
	_cast.enabled = false
	_cast.max_results = 1
	add_child(_cast)


func cut() -> void:
	_blend = 1.0
	_at = Vector3.INF


func follow(m: int) -> void:
	_from = cam.global_transform
	_blend = 0.0
	mode = m


## Plan rapproché de deux personnes qui parlent.
func talk(a: Vector3, b: Vector3, side := 1.0, height := 1.42) -> void:
	_talk = {a = a, b = b, side = side, h = height}
	follow(TALK)


func toggle() -> void:
	if mode == EYE:
		zoom = not zoom
	elif mode == CAR:
		car_view = (car_view + 1) % (3 if car and car.has_cabin else 2)
	else:
		foot_view = 1 - foot_view


## À pied, les véhicules arrêtent la caméra comme les murs. Au volant, elle passe au-dessus d'eux.
func _reach(from: Vector3, to: Vector3) -> Vector3:
	_cast.collision_mask = 5 if mode == FOOT else 1
	_cast.global_position = from
	_cast.target_position = to - from
	_cast.force_shapecast_update()
	if _cast.is_colliding():
		return from + (to - from) * maxf(_cast.get_closest_collision_safe_fraction(), 0.06)
	return to


func update(dt: float) -> void:
	var l := controls.look if controls else Vector2.ZERO
	if l.length() > 0.0004:
		idle = 0.0
	else:
		idle += dt
	yaw = wrapf(yaw - l.x, -PI, PI)
	pitch = clampf(pitch - l.y, -1.05, 0.62)
	var t := Transform3D.IDENTITY
	match mode:
		FOOT: t = _foot(dt)
		CAR: t = _drive(dt)
		TALK: t = _dialog()
		FREE: t = cam.global_transform
		EYE: t = _eye(dt)
	if _blend < 1.0:
		_blend = minf(1.0, _blend + dt * 2.2)
		var k := smoothstep(0.0, 1.0, _blend)
		t = Transform3D(Basis(_from.basis.get_rotation_quaternion().slerp(t.basis.get_rotation_quaternion(), k)), _from.origin.lerp(t.origin, k))
	if shake > 0.0:
		shake = maxf(0.0, shake - dt * 2.4)
		var s := shake * shake * 0.06
		t.origin += t.basis * Vector3(randf_range(-s, s), randf_range(-s, s), 0)
	cam.global_transform = t
	cam.fov = lerpf(cam.fov, _fov, 1.0 - exp(-dt * 5.0))


func _look(dir_yaw: float, dir_pitch: float) -> Basis:
	return Basis(Vector3.UP, dir_yaw) * Basis(Vector3.RIGHT, dir_pitch)


func _foot(dt: float) -> Transform3D:
	var p := hero.get_global_transform_interpolated().origin
	if _at == Vector3.INF:
		_at = p
		_dist = 3.0
	# suit doucement en hauteur, sans traîner à plat
	_at = Vector3(p.x, lerpf(_at.y, p.y, 1.0 - exp(-dt * 10.0)), p.z)
	if absf(_at.y - p.y) > 1.2:
		_at.y = p.y
	if auto_follow and idle > 1.6 and hero.speed > 1.0 and controls and not hero.frozen:     # se replace derrière quand on ne la touche plus
		var back := wrapf(hero.heading + PI, -PI, PI)
		var d := wrapf(back - yaw, -PI, PI)
		if absf(d) < 2.6:
			yaw += clampf(d, -1.0, 1.0) * dt * 1.1
		pitch = lerpf(pitch, -0.16, 1.0 - exp(-dt * 0.8))
	var b := _look(yaw, pitch)
	var far: float = [2.45, 4.3][foot_view]
	far += clampf(hero.speed - 3.0, 0.0, 3.4) * 0.16
	_off = lerpf(_off, [0.46, 0.2][foot_view], 1.0 - exp(-dt * 6.0))
	var head := _at + Vector3(0, 1.56, 0)
	var side := _reach(head, head + b.x * _off)
	var want := side + b.z * far + Vector3(0, 0.08, 0)
	var got := _reach(side, want)
	var d := side.distance_to(got)
	_dist = minf(d, lerpf(_dist, d, 1.0 - exp(-dt * 7.0)))
	_fov = 62.0 + clampf(hero.speed - 4.0, 0.0, 3.0) * 2.4
	var o := side + (want - side).normalized() * _dist
	hero.person.visible = hero.active and o.distance_to(head) > 0.55
	return Transform3D(b, o)


## L'œil dans le viseur : à la première personne, sans son propre corps dans le cadre.
func _eye(dt: float) -> Transform3D:
	var p := hero.get_global_transform_interpolated().origin
	if _at == Vector3.INF or absf(_at.y - p.y) > 1.2:
		_at = p
	_at = Vector3(p.x, lerpf(_at.y, p.y, 1.0 - exp(-dt * 10.0)), p.z)
	_fov = 30.0 if zoom else 56.0
	hero.person.visible = false
	return Transform3D(_look(yaw, pitch), _at + Vector3(0, 1.62, 0))


func _drive(dt: float) -> Transform3D:
	var c := car.get_global_transform_interpolated()
	var v := car.fwd_speed
	if car_view == 2 and car.has_cabin:
		_in_yaw = wrapf(_in_yaw - controls.look.x, -PI, PI)
		_in_yaw = clampf(_in_yaw, -2.0, 2.0)
		if idle > 1.2:
			_in_yaw = lerpf(_in_yaw, clampf(-car.steer * 0.35, -0.3, 0.3), 1.0 - exp(-dt * 3.0))
			pitch = lerpf(pitch, -0.06, 1.0 - exp(-dt * 2.0))
		_fov = 72.0
		yaw = wrapf(car.global_rotation.y + PI + _in_yaw, -PI, PI)
		return Transform3D(c.basis * Basis(Vector3.UP, PI + _in_yaw) * Basis(Vector3.RIGHT, clampf(pitch, -0.6, 0.4)), c * car.eye)
	_in_yaw = 0.0
	var f := c.basis.z
	var back := atan2(-f.x, -f.z)
	if v < -1.5:
		back = wrapf(back + PI, -PI, PI)
	if idle > 0.9 or absf(v) > 9.0 and idle > 0.5:
		var d := wrapf(back - yaw, -PI, PI)
		yaw += d * (1.0 - exp(-dt * lerpf(1.2, 4.2, clampf(absf(v) / 9.0, 0.0, 1.0))))
		pitch = lerpf(pitch, -0.17 - 0.03 * car_view, 1.0 - exp(-dt * 1.6))
	var b := _look(yaw, pitch)
	var head := c.origin + Vector3(0, car.height * 0.78 + 0.25, 0)
	var far: float = car.length * [1.22, 1.75][car_view] + 1.0 + clampf(absf(v), 0.0, 20.0) * 0.045
	var got := _reach(head, head + b.z * far + Vector3(0, 0.35, 0))
	var d := head.distance_to(got)
	_dist = minf(d, lerpf(_dist, d, 1.0 - exp(-dt * 4.0)))
	_fov = 62.0 + clampf(absf(v) - 6.0, 0.0, 18.0) * 0.6
	return Transform3D(b, head + (got - head).normalized() * _dist)


func _dialog() -> Transform3D:
	var a: Vector3 = _talk.a
	var b: Vector3 = _talk.b
	var d := (b - a)
	d.y = 0.0
	d = d.normalized()
	var r := d.cross(Vector3.UP) * float(_talk.side)
	var o := a - d * 0.72 + r * 0.62 + Vector3(0, 1.58, 0)
	o = _reach(a + Vector3(0, 1.5, 0), o)
	var look := b + Vector3(0, float(_talk.h), 0) - r * 0.12
	_fov = 44.0
	return Transform3D(Basis.looking_at(look - o, Vector3.UP), o)
