class_name Hero
extends CharacterBody3D
## Le joueur à pied : marche, course, sprint, saut, petites marches, chute.

const TURN := 11.0
const GRAVITY := 13.5
const JUMP := 4.7
var person: Person
var controls: Controls
var rig: Rig
var crowd: Crowd
var outfit := "jean"
var heading := 0.0
var speed := 0.0
var energy := 1.0                    # facteur transmis par l'état du joueur : 0 = épuisé
var stamina := 1.0                   # souffle pour le sprint
var frozen := false                  # dialogue, animation, véhicule
var creep := false                   # petits pas : l'œil est dans le viseur
var goal := Vector3.INF              # déplacement imposé (scènes)
var carry := ""
var walked := 0.0
var fall := 0.0
var air := 0.0
var active := true
var _yv := 0.0
var _jump_buffer := 0.0
var _coyote := 0.0
var _blocked := 0.0
signal stepped(run: bool)
signal landed(v: float)
signal jumped


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4 | 8
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(52)
	platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING
	platform_floor_layers = 1
	var c := CollisionShape3D.new()
	var s := CapsuleShape3D.new()
	s.radius = 0.27
	s.height = 1.74
	c.shape = s
	c.position.y = 0.87
	add_child(c)
	person = Person.make("hero_jean", Wardrobe.hero_look(outfit), 0)
	person.tweaks.plant = true
	add_child(person)
	dress(outfit)


func dress(id: String) -> void:
	outfit = id
	person.wear(load("res://assets/chars/%s.res" % Wardrobe.OUTFITS[id].body), Wardrobe.hero_look(id))


func teleport(p: Vector3, yaw := 0.0) -> void:
	global_position = p + Vector3(0, 0.03, 0)
	velocity = Vector3.ZERO
	heading = yaw
	person.rotation.y = yaw
	speed = 0.0
	_yv = 0.0
	person.tweaks.release()
	reset_physics_interpolation()


func facing() -> Vector3:
	return Vector3(sin(heading), 0, cos(heading))


func set_active(on: bool) -> void:
	active = on
	visible = on
	(get_child(0) as CollisionShape3D).disabled = not on
	set_physics_process(on)


func _physics_process(dt: float) -> void:
	var want := Vector3.ZERO
	var pace := 0.0
	if goal != Vector3.INF:
		var d := goal - global_position
		d.y = 0.0
		if d.length() < 0.18:
			goal = Vector3.INF
		else:
			want = d.normalized()
			pace = minf(1.5, d.length() * 2.0 + 0.4)
	elif not frozen and controls and rig:
		var m := controls.move
		var k := m.length()
		if k > 0.08:
			var f := Vector3(-sin(rig.yaw), 0, -cos(rig.yaw))
			var r := Vector3(cos(rig.yaw), 0, -sin(rig.yaw))
			want = (r * m.x + f * m.y).normalized()
			pace = lerpf(0.6, Person.GAIT_SPEED[0], k / 0.55) if k < 0.55 else lerpf(Person.GAIT_SPEED[0], Person.GAIT_SPEED[1], (k - 0.55) / 0.45)
			if controls.sprint and k > 0.6 and stamina > 0.02 and energy > 0.0 and not creep:
				pace = Person.GAIT_SPEED[2]
			elif energy <= 0.0 or creep:
				pace = minf(pace, Person.GAIT_SPEED[0])
	var on := is_on_floor()
	var turn := 0.0
	if want != Vector3.ZERO:
		var a := atan2(want.x, want.z)
		var diff := wrapf(a - heading, -PI, PI)
		var rate := lerpf(TURN, 5.5, clampf(speed / 6.0, 0.0, 1.0)) if on else 2.5
		turn = clampf(diff * 9.0, -rate, rate)
		heading += turn * dt
		if absf(diff) > 1.4 and on:                 # demi-tour : on freine, puis on repart
			pace *= 0.18 if speed > 0.5 else 0.0
	speed = move_toward(speed, pace, dt * ((9.0 if pace > speed else 13.0) if on else 2.0))
	if pace > 5.0 and speed > 4.5:
		stamina = maxf(0.0, stamina - dt * 0.085)
	else:
		stamina = minf(1.0, stamina + dt * (0.14 if speed < 2.0 else 0.06))
	_coyote = 0.12 if on else _coyote - dt
	_jump_buffer -= dt
	if controls and not frozen and not creep and controls.took("jump"):
		_jump_buffer = 0.14
	if _jump_buffer > 0.0 and _coyote > 0.0 and energy > 0.0:
		_jump_buffer = 0.0
		_coyote = 0.0
		_yv = JUMP
		on = false
		jumped.emit()
	if on and _yv <= 0.0:
		if air > 0.18:
			landed.emit(fall)
			if fall > 3.2 and person.data.clips.has("land"):
				person.gesture("land")
		air = 0.0
		fall = 0.0
		_yv = -0.5
	else:
		_yv -= GRAVITY * dt
		air += dt
		fall = maxf(fall, -_yv)
	var f := facing()
	var push := crowd.push_out(global_position) if crowd else Vector3.ZERO
	velocity = f * speed + push * 9.0
	velocity.y = _yv
	var before := global_position
	move_and_slide()
	if is_on_wall() and on and speed > 0.4:
		_step(f, dt)
	var went := global_position - before
	went.y = 0.0
	var real := went.length() / dt
	walked += went.length()
	# l'animation suit la vitesse réellement obtenue : contre un mur, on s'arrête de marcher
	_blocked = lerpf(_blocked, clampf(real / maxf(speed, 0.01), 0.0, 1.0) if speed > 0.3 else 1.0, 1.0 - exp(-dt * 12.0))
	if _blocked < 0.5 and speed > 0.5:
		speed = move_toward(speed, maxf(real, 0.35), dt * 16.0)
	person.speed = minf(speed, real + 0.25) if on or air < 0.12 else speed
	person.turning = turn
	person.airborne = move_toward(person.airborne, 1.0 if air > 0.1 else 0.0, dt * 7.0)
	person.rotation.y = heading
	if global_position.y < -8.0:                      # sécurité : jamais sous la ville
		teleport(before + Vector3(0, 12, 0), heading)


## Petite marche ou bordure : on monte dessus si le dessus est libre.
func _step(f: Vector3, dt: float) -> void:
	var up := Vector3(0, 0.36, 0)
	var t := global_transform
	if test_move(t, up):
		return
	t.origin += up
	var fwd := f * maxf(speed * dt, 0.09)
	if test_move(t, fwd):
		return
	t.origin += fwd
	var hit := KinematicCollision3D.new()
	if test_move(t, -up * 1.05, hit) and hit.get_normal().y > 0.7:
		global_position = t.origin + hit.get_travel()
