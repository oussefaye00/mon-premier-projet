class_name Ride
extends RigidBody3D
## Véhicule conduit par le joueur : quatre roues suspendues, adhérence limitée, transfert de charge, frein à main.
## L'avant est vers +Z, la gauche vers +X.

const SPEC := {
	taxi = {mass = 1180.0, acc = 3.3, top = 27.0, grip = 1.05, lock = 0.60, hero = "taxi_hero", glass = "taxi_vitre", sound = "auto", dash = 0.72, glace = [1.2745, 0.345, 0.911, 0.9565, 0.888]},
	compacte = {mass = 980.0, acc = 3.5, top = 28.0, grip = 1.08, lock = 0.63, hero = "compacte_hero", glass = "compacte_vitre", sound = "auto", dash = 0.64, glace = [1.3045, 0.305, 0.885, 0.9605, 0.788]},
	moto = {mass = 210.0, acc = 4.4, top = 24.0, grip = 1.15, lock = 0.62, hero = "moto_pilote_0", glass = "", sound = "moto"},
}
var model := "taxi"
var _needles: Array = []             # compteur de vitesse, compte-tours
var _dial := [0.0, 0.0]
var _glace: MeshInstance3D           # rétroviseurs
var _behind: SubViewport             # ce qu'on voit derrière, au niveau de qualité « Élevé »
var controls: Controls
var driving := false
var steer := 0.0
var fwd_speed := 0.0
var side_speed := 0.0
var gear := 1
var rpm := 0.0                       # 0 à 1
var throttle := 0.0
var braking := 0.0
var grip_bonus := 0.0
var length := 4.4
var width := 1.7
var height := 1.47
var eye := Vector3(0.36, 1.2, 0.03)
var has_cabin := true
var paint := Color.WHITE
var lights_on := false
var blinker := 0
var on_ground := 0
var skid := 0.0
var odometer := 0.0
var lat_g := 0.0
var long_g := 0.0
var driver: Person
var limit := 1.0                     # accélérateur bridé par l'état du joueur ou une mission
var _w: Array = []
var _comp: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _spin := 0.0
var _r := 0.31
var _mm: MultiMesh
var _node: MultiMeshInstance3D
var _parked_mesh: Mesh
var _hero_mesh: Mesh
var _glass: MeshInstance3D
var _mat: ShaderMaterial
var _lamp: SpotLight3D
var _shape: BoxShape3D
var _t := 0.0
var _lean := 0.0
var _flip := 0.0
var _last_v := Vector3.ZERO
var _hold := Vector3.INF
var _mass4 := 295.0
var _k := 23500.0
var _c := 2300.0
var _shock := 0.0
var _kept: Array[Vector3] = []        # élan gardé pendant que le quartier se charge
const REST := 0.34
signal shocked(strength: float, other: Object)


static func build(m: String, fleet: Fleet, colour := Color.WHITE) -> Ride:
	var r := Ride.new()
	r.model = m
	r.paint = colour
	r._make(fleet)
	return r


func _make(fleet: Fleet) -> void:
	var s: Dictionary = SPEC[model]
	var d: Dictionary = fleet.data.dims["moto" if model == "moto" else model]
	length = d.L
	width = d.W
	height = d.H
	_r = d.R
	eye = Vector3(d.eye[0], d.eye[1], d.eye[2])
	has_cabin = s.glass != ""
	mass = s.mass
	_mass4 = mass / 4.0
	_k = _mass4 * 9.81 / 0.12
	_c = 2.0 * 0.5 * sqrt(_k * _mass4)
	collision_layer = 8
	collision_mask = 1 | 4 | 8
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.30 if model != "moto" else 0.22, (d.zf + d.zr) * 0.5)
	contact_monitor = true
	max_contacts_reported = 6
	continuous_cd = true
	linear_damp = 0.0
	angular_damp = 0.6
	can_sleep = false
	var pm := PhysicsMaterial.new()
	pm.friction = 0.25
	pm.bounce = 0.08
	physics_material_override = pm
	var c := CollisionShape3D.new()
	_shape = BoxShape3D.new()
	_shape.size = Vector3(width - 0.06, height * 0.42, length - 0.08)
	c.shape = _shape
	c.position.y = 0.34 + _shape.size.y * 0.5
	add_child(c)
	var c2 := CollisionShape3D.new()
	var b2 := BoxShape3D.new()
	b2.size = Vector3(width * 0.78, height * 0.36, length * 0.46)
	c2.shape = b2
	c2.position = Vector3(0, height - 0.04 - b2.size.y * 0.5, -0.25)
	add_child(c2)
	var tx: float = maxf(d.tx, 0.22)
	for q in 4:                                # avant gauche, avant droite, arrière gauche, arrière droite
		_w.append(Vector3(tx if q % 2 == 0 else -tx, 0.0, d.zf if q < 2 else d.zr))
	_hero_mesh = fleet.data.meshes[s.hero]
	_parked_mesh = fleet.data.meshes["moto_0" if model == "moto" else model + "_0"]
	_mat = fleet.mat.duplicate()
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = _parked_mesh
	_mm.instance_count = 1
	_mm.set_instance_transform(0, Transform3D.IDENTITY)
	_node = MultiMeshInstance3D.new()
	_node.multimesh = _mm
	_node.material_override = _mat
	add_child(_node)
	if has_cabin:
		_glass = MeshInstance3D.new()
		_glass.mesh = fleet.data.meshes[s.glass]
		var gm := ShaderMaterial.new()
		gm.shader = load("res://shaders/vehicle_glass.gdshader")
		_glass.material_override = gm
		_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_glass.visible = false
		add_child(_glass)
		_needles = [_needle(0.0938, s.dash), _needle(-0.0938, s.dash)]
		_mirrors(s.glace)
	_lamp = SpotLight3D.new()
	_lamp.position = Vector3(0, 0.72, d.zf + 0.55)
	_lamp.rotation = Vector3(deg_to_rad(-6), PI, 0)
	_lamp.spot_range = 30.0
	_lamp.spot_angle = 34.0
	_lamp.spot_attenuation = 0.9
	_lamp.light_energy = 5.0
	_lamp.light_color = Color(1.0, 0.93, 0.80)
	_lamp.visible = false
	add_child(_lamp)
	_paint()


## Les trois rétroviseurs : le central voit toute la largeur, les deux autres chacun leur côté.
func _mirrors(q: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# centre, demi-largeur, demi-hauteur, inclinaison, bord droit et gauche dans l'image, réglage vers la route
	for m: Array in [[Vector3(0, q[0], q[1] - 0.002), 0.115, 0.0285, 0.0, 0.10, 0.90, -0.10], [Vector3(q[2], q[3], q[4] - 0.002), 0.080, 0.056, 0.0055, 0.57, 1.0, 0.13], [Vector3(-q[2], q[3], q[4] - 0.002), 0.080, 0.056, 0.0055, 0.0, 0.43, 0.13]]:
		st.set_normal(Vector3(0, m[6], -1).normalized())
		for c: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			st.set_uv(Vector2(lerpf(m[4], m[5], c.x * 0.5 + 0.5), 0.5 - c.y * 0.5))
			st.set_uv2(c * 0.5 + Vector2(0.5, 0.5))
			st.add_vertex((m[0] as Vector3) + Vector3(c.x * m[1], c.y * m[2], c.y * m[3]))
	_glace = MeshInstance3D.new()
	_glace.mesh = st.commit()
	var mt := ShaderMaterial.new()
	mt.shader = load("res://shaders/mirror.gdshader")
	_glace.material_override = mt
	_glace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glace.visible = false
	add_child(_glace)


func _look_back(on: bool) -> void:
	if on and _behind == null:
		_behind = SubViewport.new()
		_behind.size = Vector2i(400, 120)
		_behind.positional_shadow_atlas_size = 0
		_behind.gui_disable_input = true
		_behind.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var c := Camera3D.new()
		c.fov = 20.5
		c.near = 0.2
		c.far = 220.0
		c.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_behind.add_child(c)
		add_child(_behind)
		(_glace.material_override as ShaderMaterial).set_shader_parameter("back", _behind.get_texture())
	if _glace:
		_glace.visible = driving
		var mt := _glace.material_override as ShaderMaterial
		mt.set_shader_parameter("live", 1.0 if on else 0.0)
		if get_world_3d().environment:
			mt.set_shader_parameter("sky", get_world_3d().environment.fog_light_color)
	if on and Engine.get_process_frames() % 2 == 0:              # une image sur deux suffit à l'œil
		(_behind.get_child(0) as Camera3D).global_transform = get_global_transform_interpolated() * Transform3D(Basis(Vector3.RIGHT, -0.035), Vector3(0, 1.32, -length * 0.5 - 0.05))
		_behind.render_target_update_mode = SubViewport.UPDATE_ONCE


## Aiguille de compteur, posée sur le cadran de la planche de bord (l'inclinaison vient de tools/vehicles/build.py).
func _needle(x: float, dash: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q: Vector2 in [Vector2(-0.012, -0.0032), Vector2(0.054, 0.0), Vector2(-0.012, 0.0032)]:
		st.add_vertex(Vector3(q.x, q.y, 0))
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	var c := StandardMaterial3D.new()
	c.albedo_color = Color("ff5a2c")
	c.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	c.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.material_override = c
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	var n := Vector3(0, 0.4326, -0.9016)
	m.set_meta("cadran", Transform3D(Basis(Vector3.LEFT, Vector3(0, 0.9016, 0.4326), n), Vector3(0.36 + x, 0.9343, dash - 0.0595) + n * 0.003))
	add_child(m)
	return m


func place(p: Vector3, yaw: float) -> void:
	freeze = false
	global_transform = Transform3D(Basis(Vector3.UP, yaw), p + Vector3(0, 0.05, 0))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_last_v = Vector3.ZERO
	_hold = Vector3.INF
	_kept.clear()
	_comp = [0.12, 0.12, 0.12, 0.12]
	steer = 0.0
	reset_physics_interpolation()


## Le sol devant n'est pas encore chargé : on suspend le véhicule, puis il repart avec son élan.
func suspend(on: bool) -> void:
	if on and _kept.is_empty():
		_kept.assign([linear_velocity, angular_velocity])
		freeze = true
	elif not on and not _kept.is_empty():
		freeze = false
		linear_velocity = _kept[0]
		angular_velocity = _kept[1]
		_last_v = _kept[0]
		_kept.clear()


## Monte à bord : on passe au modèle avec habitacle.
func board(p: Person) -> void:
	driving = true
	_mm.mesh = _hero_mesh
	if _glass:
		_glass.visible = true
	if p and has_cabin:
		driver = p
		seat(p, Vector3(eye.x, eye.y, eye.z), "drive")


func leave() -> void:
	suspend(false)
	driving = false
	throttle = 0.0
	braking = 0.0
	_mm.mesh = _parked_mesh
	if _glass:
		_glass.visible = false
	if driver:
		unseat(driver)
		driver = null
	_hold = Vector3.INF


func seat(p: Person, at: Vector3, clip := "sit") -> void:
	if p.get_parent():
		p.get_parent().remove_child(p)
	add_child(p)
	p.hold(clip)
	p.speed = 0.0
	p.tweaks.plant = false
	p.tweaks.folded = true
	p.position = at - (Vector3(0, 1.33, -0.16) if clip == "drive" else Vector3(0, 1.32, -0.05))
	p.rotation = Vector3.ZERO
	p.visible = true


func unseat(p: Person) -> void:
	p.tweaks.folded = false
	p.hold("")
	for b: String in ["calf_l", "calf_r"]:
		p.skel.set_bone_pose_scale(p.skel.find_bone(b), Vector3.ONE)
	if p.get_parent() == self:
		remove_child(p)


## Endroit libre à côté de la portière, ou null si tout est bouché.
func exit_spot(world: World) -> Variant:
	var sp := get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = 0.27
	cap.height = 1.6
	for o: Vector3 in [Vector3(1, 0, 0.1), Vector3(-1, 0, 0.1), Vector3(1, 0, -0.8), Vector3(-1, 0, -0.8), Vector3(0, 0, -1), Vector3(0, 0, 1)]:
		var p := global_transform * Vector3(o.x * (width * 0.5 + 0.55), 0.6, o.z if o.x != 0.0 else o.z * (length * 0.5 + 0.6))
		var y := world.ground_y(p, 1.2, 2.5)
		if is_nan(y):
			continue
		p.y = y
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cap
		q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 0.98, 0))
		q.collision_mask = 1 | 4 | 8
		if sp.intersect_shape(q, 1).is_empty():
			return p
	return null


func _physics_process(dt: float) -> void:
	if not _kept.is_empty():
		return
	var s: Dictionary = SPEC[model]
	var b := global_transform.basis
	var f := b.z
	var up := b.y
	fwd_speed = linear_velocity.dot(f)
	side_speed = linear_velocity.dot(b.x)
	var gas := 0.0
	var brk := 0.0
	var hand := false
	var turn := 0.0
	if driving and controls:
		gas = controls.gas * limit
		brk = controls.brake
		hand = controls.hand
		turn = -controls.steer                    # + = gauche
	if fwd_speed < 0.8 and brk > 0.05 and gas < 0.05 and driving:         # à l'arrêt, le frein devient marche arrière
		gas = -brk * 0.75
		brk = 0.0
	elif fwd_speed < -0.6 and gas > 0.05:
		brk = gas
		gas = 0.0
	throttle = move_toward(throttle, gas, dt * 4.0)
	braking = brk
	var av := absf(fwd_speed)
	var lock: float = lerpf(s.lock, 0.10, smoothstep(2.0, 26.0, av))
	steer = move_toward(steer, turn * lock, dt * lerpf(2.6, 0.9, clampf(av / 22.0, 0.0, 1.0)) * (1.5 if absf(turn) < 0.1 else 1.0))
	var pw: float = s.acc * mass
	var push := 0.0
	if throttle > 0.0:
		push = throttle * pw * clampf(1.12 - pow(maxf(fwd_speed, 0.0) / s.top, 1.6), 0.0, 1.0)
	elif throttle < 0.0:
		push = throttle * pw * 0.62 * clampf(1.0 - absf(minf(fwd_speed, 0.0)) / 6.5, 0.0, 1.0)
	var idle := (not driving) or (absf(throttle) < 0.02 and brk < 0.02 and av < 0.35)
	var mu: float = (s.grip + grip_bonus) * lerpf(1.0, 0.72, _wet())
	var sp := get_world_3d().direct_space_state
	var com := global_transform * center_of_mass
	on_ground = 0
	skid = 0.0
	for i in 4:
		var top: Vector3 = global_transform * (_w[i] + Vector3(0, _r + 0.26, 0))
		var reach := 0.26 + REST - 0.12 + _r
		var q := PhysicsRayQueryParameters3D.create(top, top - up * (reach + 0.12), 1)
		var h := sp.intersect_ray(q)
		if h.is_empty():
			_comp[i] = move_toward(_comp[i], 0.0, dt * 2.0)
			continue
		on_ground += 1
		var dist: float = top.distance_to(h.position)
		var c := clampf(0.12 + (_r + 0.26 - dist), 0.0, 0.30)
		var n: Vector3 = h.normal
		var load := maxf(0.0, _k * c + _c * (c - _comp[i]) / dt)
		load = minf(load, _mass4 * 60.0)
		_comp[i] = c
		var r: Vector3 = h.position - com
		var v := linear_velocity + angular_velocity.cross(r)
		var wf := f.rotated(up, steer) if i < 2 else f
		wf = (wf - n * wf.dot(n)).normalized()
		var ws := n.cross(wf)
		var vl := v.dot(wf)
		var vs := v.dot(ws)
		var fs := -vs * _mass4 / dt * 0.42
		var fl := push * 0.25
		var g := mu
		if brk > 0.0:
			fl -= signf(vl) * minf(brk * _mass4 * 9.6 * (1.2 if i < 2 else 0.8), absf(vl) * _mass4 / dt * 0.6)
		if hand and i >= 2:
			fl -= signf(vl) * minf(_mass4 * 9.0, absf(vl) * _mass4 / dt * 0.6)
			g *= 0.62
		if idle:
			fl = -vl * _mass4 / dt * 0.5
		var m := Vector2(fl, fs)
		var most := g * maxf(load, _mass4 * 3.0)
		if m.length() > most:
			skid = maxf(skid, clampf(m.length() / most - 1.0, 0.0, 1.0) * clampf(v.length() / 5.0, 0.0, 1.0))
			m = m.normalized() * most
		apply_force(up * load, top - up * _r - global_position)
		apply_force(wf * m.x + ws * m.y, h.position + up * (0.16 if model != "moto" else 0.2) - global_position)
	# air, roulement, stabilité
	apply_central_force(-linear_velocity * (linear_velocity.length() * 0.42 + 9.0) * mass / 1180.0)
	var av3 := angular_velocity
	apply_torque(-up * av3.dot(up) * mass * 0.9 - f * av3.dot(f) * mass * 0.35)
	if model == "moto":                           # une moto tient debout tant qu'on la conduit ou qu'elle est sur béquille
		var tilt := up.cross(Vector3.UP)
		apply_torque(tilt * mass * 26.0 - Vector3(av3.x, 0, av3.z) * mass * 4.0)
	if on_ground == 0:
		apply_torque(up.cross(Vector3.UP) * mass * 3.0)
	_flip = _flip + dt if up.y < 0.45 and linear_velocity.length() < 1.5 else 0.0
	if _flip > 1.6:                               # retournée : on la remet sur ses roues
		_flip = 0.0
		place(global_position + Vector3(0, 0.6, 0), atan2(f.x, f.z))
	var dv := (linear_velocity - _last_v) / dt
	_last_v = linear_velocity
	long_g = lerpf(long_g, dv.dot(f) / 9.81, 0.25)
	lat_g = lerpf(lat_g, dv.dot(b.x) / 9.81, 0.25)
	_spin = fposmod(_spin + fwd_speed * dt / _r, TAU)
	odometer += av * dt
	_shock = maxf(0.0, _shock - dt)
	# boîte et régime moteur (son)
	var marks: Array[float] = [0.0, 5.0, 10.0, 16.0, 40.0]
	gear = 0 if fwd_speed < -0.4 else 1
	for g in range(1, 4):
		if av > marks[g]:
			gear = g + 1
	var lo: float = marks[maxi(gear - 1, 0)]
	var hi: float = marks[maxi(gear, 1)] if gear < 4 else 27.0
	rpm = lerpf(rpm, clampf(0.18 + 0.62 * (av - lo) / (hi - lo) + absf(throttle) * 0.2, 0.12, 1.0), 1.0 - exp(-dt * 8.0))


func _integrate_forces(st: PhysicsDirectBodyState3D) -> void:
	if _shock > 0.0:
		return
	for i in st.get_contact_count():
		var n := st.get_contact_local_normal(i)
		if n.y > 0.75:
			continue
		var k := st.get_contact_impulse(i).length() / mass
		if k > 0.55:
			_shock = 0.45
			shocked.emit.call_deferred(k, st.get_contact_collider_object(i))
			return


func _wet() -> float:
	return clampf(rain, 0.0, 1.0)

var rain := 0.0


func _process(dt: float) -> void:
	_t += dt
	_paint()
	if model == "moto":
		var want := clampf(steer * fwd_speed * 0.16, -0.55, 0.55) if driving else 0.12
		_lean = lerpf(_lean, want, 1.0 - exp(-dt * 6.0))
		_node.rotation.z = -_lean
	_lamp.visible = driving and lights_on
	if driving and controls:
		blinker = 4 if steer > 0.16 and absf(fwd_speed) < 12.0 else (8 if steer < -0.16 and absf(fwd_speed) < 12.0 else 0)
	else:
		blinker = 0


func _paint() -> void:
	var bits := 0
	if driving:
		bits = (1 if braking > 0.05 or (fwd_speed > 0.0 and throttle < 0.0) else 0) | (2 if lights_on else 0) | (blinker if fmod(_t, 0.8) < 0.42 else 0)
	_mm.set_instance_color(0, paint)
	_mm.set_instance_custom_data(0, Color(_spin, steer, float(bits), 0.0))
	_mat.set_shader_parameter("susp", Vector4(_comp[0] - 0.12, _comp[1] - 0.12, _comp[2] - 0.12, _comp[3] - 0.12))


func inside(on: bool, mirror := false) -> void:
	_look_back(on and mirror)
	for i in _needles.size():
		var m: MeshInstance3D = _needles[i]
		m.visible = on
		if on:                                    # vitesse de 0 à 160 km/h, puis régime moteur
			var f := absf(fwd_speed) * 3.6 / 160.0 if i == 0 else rpm * 0.85
			_dial[i] = lerpf(_dial[i], clampf(f, 0.0, 1.0), 0.2)
			m.transform = (m.get_meta("cadran") as Transform3D) * Transform3D(Basis(Vector3.BACK, deg_to_rad(210.0 - 240.0 * _dial[i])), Vector3.ZERO)
	if _glass:
		(_glass.material_override as ShaderMaterial).set_shader_parameter("inside", 1.0 if on else 0.0)
	if driver:
		driver.visible = not on
