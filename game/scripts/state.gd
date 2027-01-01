class_name State
extends RefCounted
## Ce qu'on retrouve en revenant : l'endroit, l'heure, le temps, la tenue, les véhicules sortis. Un seul fichier, avec copie de secours.

static var home := "user://"           # dossier de la visite et des réglages ; les essais en prennent un autre
static var PATH: String:
	get: return home + "visite.json"
const VERSION := 2
var hour := 9.0
var day := 1
var pos := Vector3.ZERO
var yaw := 0.0
var flying := false
var outfit := "jean"
var rides := {}                       # véhicule -> {pos, yaw}
var weather := [0.3, 0.3, 0.0]
var metres := 0.0                     # distance à pied
const KEEP := ["hour", "day", "pos", "yaw", "flying", "outfit", "rides", "weather", "metres"]


static func exists() -> bool:
	return FileAccess.file_exists(PATH) or FileAccess.file_exists(PATH + ".bak")


func write() -> bool:
	var d := {version = VERSION}
	for k: String in KEEP:
		var v: Variant = get(k)
		d[k] = [v.x, v.y, v.z] if v is Vector3 else v
	var f := FileAccess.open(PATH + ".tmp", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(d, "\t"))
	f.close()
	if FileAccess.file_exists(PATH):
		DirAccess.rename_absolute(PATH, PATH + ".bak")
	return DirAccess.rename_absolute(PATH + ".tmp", PATH) == OK


static func read() -> State:
	for p in [PATH, PATH + ".bak"]:
		if not FileAccess.file_exists(p):
			continue
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
		if j is Dictionary and int(j.get("version", 0)) == VERSION:
			var s := State.new()
			for k: String in KEEP:
				if not j.has(k):
					continue
				var old: Variant = s.get(k)
				if old is Vector3:
					s.set(k, Vector3(j[k][0], j[k][1], j[k][2]))
				elif old is Dictionary or old is Array:
					s.set(k, j[k].duplicate())
				else:
					s.set(k, type_convert(j[k], typeof(old)))
			if not Wardrobe.OUTFITS.has(s.outfit):
				s.outfit = "jean"
			return s
	return null
