class_name Person
extends Node3D
## Un personnage animé : joueur ou personnage de l'histoire. Le visage est tourné vers +Z.
## Règle : l'animation de marche avance avec la distance parcourue, jamais avec le temps. Un pied posé ne glisse pas.

const GAIT_SPEED: Array[float] = [1.5, 3.9, 6.4]          # marche, course, sprint (m/s)
const GAITS := ["walk", "jog", "sprint"]
const START := 0.9                                        # en dessous de cette allure, les pas raccourcissent
static var _tex := {}

var data: BodyData
var outfit: BodyData
var skel: Skeleton3D
var meshes: Array[MeshInstance3D] = []
var _shade: MeshInstance3D
var mat: ShaderMaterial
var player: AnimationPlayer
var tree: AnimationTree
var tweaks: BodyTweaks
var speed := 0.0
var turning := 0.0             # vitesse de rotation (rad/s), pour les petits pas sur place
var airborne := 0.0
var state := ""                # geste tenu : "", sit, talk...
var talking := false
var travelled := 0.0           # cycles parcourus (contrôles)
var _slot := 0
var _blink := 2.0
var _mouth := 0.0
var _mouth_t := 0.0
var _syll := 0.0
var _smile := 0.25
var _strides: Array[float] = []
var _shot_until := 0.0
var _move := 0.0


static func make(body: String, look: Dictionary, far := 1) -> Person:
	var p := Person.new()
	p.data = load("res://assets/chars/%s.res" % body)
	p._build(far)
	p.wear(p.data, look)
	return p


func _build(far: int) -> void:
	skel = Skeleton3D.new()
	skel.name = "Skeleton3D"
	for i in data.bone_names.size():
		skel.add_bone(data.bone_names[i])
	for i in data.bone_names.size():
		skel.set_bone_parent(i, data.bone_parents[i])
		skel.set_bone_rest(i, Transform3D(Basis.IDENTITY, data.bone_offsets[i]))
	skel.reset_bone_poses()
	add_child(skel)
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/people.gdshader")
	if _tex.is_empty():
		_tex = {face = load("res://assets/tex/face.png"), cloth = load("res://assets/tex/cloth.png"), zone_light = load("res://assets/tex/zone_light.png")}
	for k: String in _tex:
		mat.set_shader_parameter(k, _tex[k])
	for l in mini(data.lods.size(), far + 1):
		var m := MeshInstance3D.new()
		m.material_override = mat
		m.extra_cull_margin = 0.6
		skel.add_child(m)
		m.skeleton = NodePath("..")
		meshes.append(m)
	if data.lods.size() > 1:
		meshes[0].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # de près, l'ombre vient du modèle simplifié, quatre fois plus léger
		_shade = MeshInstance3D.new()
		_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		_shade.material_override = mat
		_shade.extra_cull_margin = 0.6
		skel.add_child(_shade)
		_shade.skeleton = NodePath("..")
	if meshes.size() > 1:
		_shade.visibility_range_end = 9.0
		meshes[0].visibility_range_end = 9.0
		meshes[1].visibility_range_begin = 9.0
		meshes[1].visibility_range_end = 90.0
	player = AnimationPlayer.new()
	player.name = "Anims"
	add_child(player)
	player.add_animation_library("", data.anims)
	_tree()
	tweaks = BodyTweaks.new()
	tweaks.person = self
	skel.add_child(tweaks)
	for g: String in GAITS:
		if data.clips.has(g):
			_strides.append(data.clips[g][1])


func _anim(nm: String) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = nm
	return a


func _tree() -> void:
	var t := AnimationNodeBlendTree.new()
	t.add_node("idle", _anim("idle"))
	var g := AnimationNodeBlendSpace1D.new()
	g.min_space = 0.0
	g.max_space = 2.0
	g.sync = true
	for i in GAITS.size():
		if data.clips.has(GAITS[i]):
			g.add_blend_point(_anim(GAITS[i]), float(i), -1, GAITS[i])
	t.add_node("gait", g)
	t.add_node("pace", AnimationNodeTimeScale.new())
	t.connect_node("pace", 0, "gait")
	t.add_node("move", AnimationNodeBlend2.new())
	t.connect_node("move", 0, "idle")
	t.connect_node("move", 1, "pace")
	t.add_node("air", _anim("air" if data.clips.has("air") else "idle"))
	t.add_node("jump", AnimationNodeBlend2.new())
	t.connect_node("jump", 0, "move")
	t.connect_node("jump", 1, "air")
	t.add_node("pose1", _anim("idle"))
	t.add_node("pose2", _anim("idle"))
	var s := AnimationNodeTransition.new()
	s.xfade_time = 0.28
	for n in ["move", "pose1", "pose2"]:
		s.add_input(n)
	t.add_node("state", s)
	t.connect_node("state", 0, "jump")
	t.connect_node("state", 1, "pose1")
	t.connect_node("state", 2, "pose2")
	t.add_node("clip", _anim("idle"))
	var o := AnimationNodeOneShot.new()
	o.fadein_time = 0.16
	o.fadeout_time = 0.25
	for i in data.bone_names.size():       # quand on marche, un geste ne concerne que le haut du corps
		var n := data.bone_names[i]
		if not (n in ["Root", "pelvis", "spine_01"] or n.begins_with("thigh") or n.begins_with("calf") or n.begins_with("foot") or n.begins_with("ball")):
			o.set_filter_path(NodePath("Skeleton3D:" + n), true)
	t.add_node("shot", o)
	t.connect_node("shot", 0, "state")
	t.connect_node("shot", 1, "clip")
	t.connect_node("output", 0, "shot")
	tree = AnimationTree.new()
	tree.tree_root = t
	add_child(tree)
	tree.anim_player = tree.get_path_to(player)
	tree.active = true
	tree.set("parameters/state/transition_request", "move")


## Change de tenue ; le squelette reste le même.
func wear(o: BodyData, look: Dictionary) -> void:
	outfit = o
	for i in meshes.size():
		meshes[i].mesh = o.lods[mini(i, o.lods.size() - 1)]
	if _shade:
		_shade.mesh = o.lods[mini(1, o.lods.size() - 1)]
	for k: String in look:
		mat.set_shader_parameter(k, look[k])


## Foulée (m par cycle) à une allure donnée.
func stride(v: float) -> float:
	if _strides.size() == 1 or v <= GAIT_SPEED[0]:
		return _strides[0]
	if v <= GAIT_SPEED[1]:
		return lerpf(_strides[0], _strides[1], inverse_lerp(GAIT_SPEED[0], GAIT_SPEED[1], v))
	return lerpf(_strides[1], _strides[2], clampf(inverse_lerp(GAIT_SPEED[1], GAIT_SPEED[2], v), 0.0, 1.0))


func hold(nm: String) -> void:
	if nm == state:
		return
	state = nm
	if nm == "" or not data.clips.has(nm):
		state = ""
		tree.set("parameters/state/transition_request", "move")
	else:
		_slot = 1 if _slot != 1 else 2
		(tree.tree_root as AnimationNodeBlendTree).get_node("pose%d" % _slot).animation = nm
		tree.set("parameters/state/transition_request", "pose%d" % _slot)
	mat.set_shader_parameter("phone", 1.0 if state == "phone" else 0.0)


func gesture(nm: String) -> float:
	if not data.clips.has(nm):
		return 0.0
	var root := tree.tree_root as AnimationNodeBlendTree
	(root.get_node("clip") as AnimationNodeAnimation).animation = nm
	(root.get_node("shot") as AnimationNodeOneShot).filter_enabled = _move > 0.15 or state != ""
	tree.set("parameters/shot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	return data.clips[nm][0]


func stop_gesture() -> void:
	tree.set("parameters/shot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)


func _process(dt: float) -> void:
	var v := speed
	var step := clampf(absf(turning) * 0.28, 0.0, 0.5) if v < 0.3 else 0.0     # demi-tour sur place : petits pas
	_move = move_toward(_move, clampf(maxf(v / START, step), 0.0, 1.0), dt * 6.0)
	var g := 0.0
	if v > GAIT_SPEED[1]:
		g = 1.0 + clampf(inverse_lerp(GAIT_SPEED[1], GAIT_SPEED[2], v), 0.0, 1.0)
	elif v > GAIT_SPEED[0]:
		g = inverse_lerp(GAIT_SPEED[0], GAIT_SPEED[1], v)
	var pace := maxf(v, step * START) / (stride(v) * maxf(_move, 0.05))
	travelled += pace * dt
	tree.set("parameters/gait/blend_position", g)
	tree.set("parameters/pace/scale", pace)
	tree.set("parameters/move/blend_amount", _move)
	tree.set("parameters/jump/blend_amount", airborne * 0.62)
	_face(dt)


func _face(dt: float) -> void:
	if outfit == null or outfit.lods[0].get_blend_shape_count() < 3 or not meshes[0].is_visible_in_tree():
		return
	_blink -= dt
	if _blink < -0.13:
		_blink = randf_range(1.8, 5.5)
	var c := 1.0 - absf(_blink + 0.065) / 0.065 if _blink < 0.0 else 0.0
	if talking:                      # syllabes : la bouche suit un rythme de parole
		_syll -= dt
		if _syll <= 0.0:
			_syll = randf_range(0.07, 0.17)
			_mouth_t = 0.0 if randf() < 0.22 else randf_range(0.25, 0.95)
	else:
		_mouth_t = 0.0
	_mouth = lerpf(_mouth, _mouth_t, 1.0 - exp(-dt * 22.0))
	meshes[0].set_blend_shape_value(0, clampf(c, 0.0, 1.0))
	meshes[0].set_blend_shape_value(1, _mouth)
	meshes[0].set_blend_shape_value(2, _smile)


func smile(v: float) -> void:
	_smile = v
