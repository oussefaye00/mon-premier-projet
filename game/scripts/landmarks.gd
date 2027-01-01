class_name Landmarks
extends Node3D
## Bâtiments repères de la région (tools/region/monuments.py) : maillages, murs solides et enseignes.

var world: World
var _solid := {}                     # numéro -> StaticBody3D
var _tick := 0.0
var _data: FarData
var _nodes: Array[MeshInstance3D] = []


func _ready() -> void:
	_data = load("res://assets/region/reperes.res")
	for i in _data.names.size():
		var m := MeshInstance3D.new()
		m.mesh = _data.meshes[i]
		m.material_override = world.region.mat.facade if _data.names[i].ends_with(":M") else world.region.mat.details
		m.position = _data.origins[i]
		add_child(m)
		_nodes.append(m)
	for s: Array in JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/reperes.json")):
		var l := Label3D.new()
		l.text = s[0]
		l.font = Ui.font("label", 700)
		l.font_size = 96
		l.pixel_size = float(s[5]) / 96.0
		l.outline_size = 0
		l.double_sided = false
		l.modulate = Color(s[6])
		l.position = Vector3(s[1], s[2], s[3])
		l.rotation.y = s[4]
		l.visibility_range_end = 400.0
		add_child(l)


func _process(dt: float) -> void:
	_tick -= dt
	if _tick > 0.0:
		return
	_tick = 0.4
	refresh()


func refresh() -> void:
	for i in _nodes.size():
		var d := _nodes[i].position.distance_to(world.focus)
		if d < 420.0 and not _solid.has(i):
			var b := StaticBody3D.new()
			b.collision_layer = 1
			var s := CollisionShape3D.new()
			s.shape = _data.meshes[i].create_trimesh_shape()
			b.add_child(s)
			_nodes[i].add_child(b)
			_solid[i] = b
		elif d > 700.0 and _solid.has(i):
			_solid[i].queue_free()
			_solid.erase(i)
