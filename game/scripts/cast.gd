class_name Cast
extends Node3D
## Les personnages de l'histoire : présents à leur place, ils respirent, regardent le joueur et parlent.

class Npc extends Node3D:
	var id := ""
	var who: Person
	var yaw := 0.0
	var base := 0.0
	var clip := ""
	var body: StaticBody3D
	var watch := true
	var busy := false
	var path: Array[Vector3] = []
	var pace := 1.4
	signal arrived

const NAMES := {coumba = "Tata Coumba", sarr = "Vieux Sarr", pape = "Pape", sokhna = "Sokhna", maimouna = "Maïmouna", ibou = "Tonton Ibou"}
var g: Game
var people := {}


func _init(game: Game) -> void:
	g = game
	name = "Cast"


func put(id: String, p: Vector3, yaw: float, clip := "") -> Npc:
	var n: Npc = people.get(id)
	if n == null:
		n = Npc.new()
		n.id = id
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		n.who = Person.make(id, Wardrobe.CAST[id], 1)
		n.add_child(n.who)
		n.body = StaticBody3D.new()
		n.body.collision_layer = 4
		n.body.collision_mask = 0
		var c := CollisionShape3D.new()
		var s := CapsuleShape3D.new()
		s.radius = 0.24
		s.height = 1.6
		c.shape = s
		c.position.y = 0.85
		n.body.add_child(c)
		n.add_child(n.body)
		add_child(n)
		people[id] = n
	n.position = p
	n.base = yaw
	n.yaw = yaw
	n.rotation.y = yaw
	n.path.clear()
	pose(id, clip)
	return n


func pose(id: String, clip: String) -> void:
	var n: Npc = people[id]
	n.clip = clip
	n.who.hold(clip)


func drop(id: String) -> void:
	if people.has(id):
		people[id].queue_free()
		people.erase(id)


func clear() -> void:
	for id: String in people.keys():
		drop(id)


func has(id: String) -> bool:
	return people.has(id)


func at(id: String) -> Vector3:
	return people[id].global_position if people.has(id) else Vector3.INF


## Marche jusqu'à un point en suivant une liste de positions.
func walk(id: String, pts: Array[Vector3], pace := 1.4) -> void:
	var n: Npc = people[id]
	n.who.hold("")
	n.path = pts.duplicate()
	n.pace = pace


func tick(dt: float) -> void:
	var h := g.at()
	for id: String in people:
		var n: Npc = people[id]
		var d := n.global_position.distance_to(h)
		var near := d < 95.0
		if n.visible != near:
			n.visible = near
			n.who.process_mode = Node.PROCESS_MODE_INHERIT if near else Node.PROCESS_MODE_DISABLED
		if not near:
			continue
		var want := n.base
		if not n.path.is_empty():
			var e := n.path[0] - n.position
			e.y = 0.0
			if e.length() < 0.2:
				n.path.pop_front()
				if n.path.is_empty():
					n.base = n.yaw
					n.who.speed = 0.0
					n.who.hold(n.clip)
					n.arrived.emit()
				continue
			want = atan2(e.x, e.z)
			var dy := wrapf(want - n.yaw, -PI, PI)
			n.yaw += clampf(dy, -5.0 * dt, 5.0 * dt)
			var v := n.pace * (1.0 if absf(dy) < 0.8 else 0.25)
			v = minf(v, e.length() * 2.5 + 0.3) if n.path.size() == 1 else v
			n.who.speed = move_toward(n.who.speed, v, dt * 4.0)
			n.position += Vector3(sin(n.yaw), 0, cos(n.yaw)) * n.who.speed * dt
			if g.room == "":
				var y := g.world.ground_y(n.position)
				if not is_nan(y):
					n.position.y = lerpf(n.position.y, y, 1.0 - exp(-dt * 12.0))
			n.rotation.y = n.yaw
			n.who.turning = 0.0
			continue
		n.who.speed = 0.0
		if n.busy and not n.clip.begins_with("sit"):
			var e := h - n.global_position
			want = atan2(e.x, e.z)
		var t := clampf(wrapf(want - n.yaw, -PI, PI) * 5.0, -3.6, 3.6)
		n.yaw += t * dt
		n.who.turning = t if absf(t) > 0.12 else 0.0
		n.rotation.y = n.yaw
		n.who.tweaks.look_at_point = h + Vector3(0, 1.55, 0) if d < 5.5 and n.watch else Vector3.INF
