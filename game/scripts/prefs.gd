class_name Prefs
extends RefCounted
## Réglages du joueur, gardés à part de la partie.

static var PATH: String:
	get: return State.home + "reglages.json"
static var quality := -1             # -1 automatique, sinon 0, 1, 2
static var fps := 60
static var music := 0.7
static var ambience := 0.8
static var effects := 0.9
static var sensitivity := 1.0
static var invert := false
static var follow := true            # la caméra revient seule derrière le joueur
static var buttons := 1.0            # taille des commandes tactiles
static var big_text := false
static var vibrate := true
static var stick_free := true        # le joystick apparaît sous le pouce
static var show_fps := false
const KEYS := ["quality", "fps", "music", "ambience", "effects", "sensitivity", "invert", "follow", "buttons", "big_text", "vibrate", "stick_free", "show_fps"]


static func _me() -> Script:
	return load("res://scripts/prefs.gd")


static func read() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if j is Dictionary:
		for k: String in KEYS:
			if j.has(k):
				var old: Variant = _me().get(k)
				_me().set(k, type_convert(j[k], typeof(old)))


static func write() -> void:
	var d := {}
	for k: String in KEYS:
		d[k] = _me().get(k)
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d, "\t"))
