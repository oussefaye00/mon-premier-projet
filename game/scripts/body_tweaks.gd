class_name BodyTweaks
extends SkeletonModifier3D
## Après l'animation : pose les pieds sur le sol réel (trottoirs, pentes, marches) et tourne la tête vers ce qui compte.

var person: Person
var look_at_point := Vector3.INF         # où regarder, en coordonnées du monde
var plant := false                       # vrai pour le joueur et les personnages proches
var ground: Array[float] = [0.0, 0.0]    # écart de sol sous chaque pied
var _pel := 0.0
var _yaw := 0.0
var _pitch := 0.0
var _ids := {}
var _mask := 1


func _ready() -> void:
	for n in ["pelvis", "neck_01", "head", "thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r"]:
		_ids[n] = get_skeleton().find_bone(n)


func _process_modification_with_delta(dt: float) -> void:
	var s := get_skeleton()
	if s == null:
		return
	_head(s, dt)
	if plant:
		_feet(s, dt)


func _head(s: Skeleton3D, dt: float) -> void:
	var ty := 0.0
	var tp := 0.0
	if look_at_point != Vector3.INF:
		var h := s.get_bone_global_pose(_ids.head).origin
		var d := s.global_transform.affine_inverse() * look_at_point - h
		ty = atan2(d.x, d.z)
		tp = -atan2(d.y, Vector2(d.x, d.z).length())
		if absf(ty) > 1.9:
			ty = 0.0; tp = 0.0
		ty = clampf(ty, -1.05, 1.05)
		tp = clampf(tp, -0.45, 0.45)
	var k := 1.0 - exp(-dt * 5.0)
	_yaw = lerpf(_yaw, ty, k)
	_pitch = lerpf(_pitch, tp, k)
	if absf(_yaw) + absf(_pitch) < 0.005:
		return
	for b: String in ["neck_01", "head"]:
		var i: int = _ids[b]
		var g := s.get_bone_global_pose(i)
		g.basis = Basis(Vector3.UP, _yaw * 0.5) * Basis(Vector3.RIGHT.rotated(Vector3.UP, _yaw), _pitch * 0.5) * g.basis
		s.set_bone_global_pose(i, g)


func _feet(s: Skeleton3D, dt: float) -> void:
	var w := s.global_transform
	var sp := person.get_world_3d().direct_space_state
	var k := 1.0 - exp(-dt * 16.0)
	var low := 0.0
	var tgt: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	for i in 2:
		var f := s.get_bone_global_pose(_ids["foot_l" if i == 0 else "foot_r"]).origin
		var p := w * f
		var d := 0.0
		if person.airborne < 0.5:
			var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, w.origin.y + 0.55, p.z), Vector3(p.x, w.origin.y - 0.50, p.z), _mask)
			var h := sp.intersect_ray(q)
			if h:
				d = clampf(h.position.y - w.origin.y, -0.42, 0.42)
		ground[i] = lerpf(ground[i], d, k)
		tgt[i] = f + Vector3(0, ground[i], 0)
		low = minf(low, ground[i])
	_pel = lerpf(_pel, low, k)
	if absf(_pel) < 0.002 and absf(ground[0]) < 0.004 and absf(ground[1]) < 0.004:
		return
	var pg := s.get_bone_global_pose(_ids.pelvis)
	pg.origin.y += _pel
	s.set_bone_global_pose(_ids.pelvis, pg)
	for i in 2:
		_leg(s, "l" if i == 0 else "r", tgt[i])


func _leg(s: Skeleton3D, q: String, t: Vector3) -> void:
	var it: int = _ids["thigh_" + q]
	var ic: int = _ids["calf_" + q]
	var ig: int = _ids["foot_" + q]
	var gt := s.get_bone_global_pose(it)
	var gc := s.get_bone_global_pose(ic)
	var gf := s.get_bone_global_pose(ig)
	var a := gt.origin.distance_to(gc.origin)
	var b := gc.origin.distance_to(gf.origin)
	var d := t - gt.origin
	var r := clampf(d.length(), absf(a - b) + 0.01, (a + b) * 0.9995)
	var u := d.normalized()
	var pole := gc.origin - gt.origin + Vector3(0, 0, 0.05)
	pole = (pole - u * pole.dot(u)).normalized()
	var x := (a * a - b * b + r * r) / (2.0 * r)
	var y := sqrt(maxf(a * a - x * x, 0.0))
	var knee := gt.origin + u * x + pole * y
	var foot := gt.origin + u * r
	gt.basis = Basis(Quaternion((gc.origin - gt.origin).normalized(), (knee - gt.origin).normalized())) * gt.basis
	var cb := Basis(Quaternion((gf.origin - gc.origin).normalized(), (foot - knee).normalized())) * gc.basis
	s.set_bone_global_pose(it, gt)
	s.set_bone_global_pose(ic, Transform3D(cb, knee))
	s.set_bone_global_pose(ig, Transform3D(gf.basis, foot))
