class_name State
extends RefCounted
## Tout ce qui fait une partie : argent, santé, confiance, sac, missions. Sauvegardé dans un seul fichier, avec copie de secours.

static var home := "user://"           # dossier de la partie, des réglages et de l'album ; les essais en prennent un autre
static var PATH: String:
	get: return home + "partie.json"
const VERSION := 1
const RANKS := ["Inconnu", "Visage connu", "Personne de parole", "Enfant du quartier"]
const RANK_AT := [0.0, 20.0, 50.0, 85.0]
const SKILLS := {marche = "Marche", volant = "Volant", tchatche = "Tchatche", debrouille = "Débrouille"}
var name := "Modou"
var money := 5000
var energy := 0.85                    # 0 à 1
var health := 1.0
var hour := 7.6
var day := 1
var pos := Vector3.ZERO
var yaw := 0.0
var outfit := "jean"
var outfits: Array = ["jean"]
var bag := {}                         # objet -> nombre
var trust := {coumba = 0.0, sarr = 0.0, pape = 0.0, sokhna = 0.0, maimouna = 0.0}
var fame := 0.0                       # réputation générale, 0 à 100
var skills := {marche = 0.0, volant = 0.0, tchatche = 0.0, debrouille = 0.0}
var quests := {}                      # mission -> étape (99 : terminée)
var tracked := ""
var flags := {}
var pages: Array = []
var photos := {}                      # lieu -> note
var rides := {}                       # véhicule -> {pos, yaw}
var debt := {}                        # {montant, jour}
var stats := {metres = 0.0, courses = 0, livraisons = 0, saluts = 0, services = 0, gagne = 0, nuits = 0}
var weather := [0.3, 0.35, 0.0]
var saved_at := ""
var room := ""
signal changed(what: String, delta: float)
signal levelled(skill: String, level: int)
signal ranked(rank: int)

const KEEP := ["name", "money", "energy", "health", "hour", "day", "pos", "yaw", "outfit", "outfits", "bag", "trust", "fame", "skills", "quests", "tracked", "flags", "pages", "photos", "rides", "debt", "stats", "weather", "saved_at", "room"]


static func exists() -> bool:
	return FileAccess.file_exists(PATH) or FileAccess.file_exists(PATH + ".bak")


func write() -> bool:
	saved_at = Time.get_datetime_string_from_system(false, true).substr(0, 16)
	var d := {version = VERSION}
	for k: String in KEEP:
		d[k] = _pack(get(k))
	var txt := JSON.stringify(d, "\t")
	var f := FileAccess.open(PATH + ".tmp", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(txt)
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
				if j.has(k):
					s._unpack(k, j[k])
			return s
	return null


static func erase() -> void:
	for p in [PATH, PATH + ".bak"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _pack(v: Variant) -> Variant:
	if v is Vector3:
		return [v.x, v.y, v.z]
	if v is Dictionary:
		var o := {}
		for k: Variant in v:
			o[k] = _pack(v[k])
		return o
	return v


func _unpack(k: String, v: Variant) -> void:
	var old: Variant = get(k)
	if old is Vector3:
		set(k, Vector3(v[0], v[1], v[2]))
	elif old is Dictionary:
		var d: Dictionary = old
		for q: String in v:
			var x: Variant = v[q]
			if k in ["bag", "quests"] or (k == "stats" and q != "metres"):
				x = int(x)
			d[q] = x
	elif old is Array:
		set(k, (v as Array).duplicate())
	else:
		set(k, type_convert(v, typeof(old)))


# ---------- argent, corps ----------
func pay(n: int) -> bool:
	if money < n:
		return false
	money -= n
	changed.emit("money", -n)
	return true


func earn(n: int) -> void:
	money += n
	stats.gagne = int(stats.gagne) + n
	changed.emit("money", n)


func feed(e: float, h := 0.0) -> void:
	energy = clampf(energy + e, 0.0, 1.0)
	health = clampf(health + h, 0.0, 1.0)
	changed.emit("body", e)


func hurt(h: float) -> void:
	health = clampf(health - h, 0.0, 1.0)
	changed.emit("hurt", h)


# ---------- objets ----------
func capacity() -> int:
	return 6 + level("debrouille") * 2


func load_count() -> int:
	var n := 0
	for k: String in bag:
		if not Goods.LIST[k].get("mission", false):
			n += int(bag[k])
	return n


func give(id: String, n := 1) -> bool:
	if not Goods.LIST[id].get("mission", false) and load_count() + n > capacity():
		return false
	bag[id] = int(bag.get(id, 0)) + n
	changed.emit("bag", n)
	return true


func take(id: String, n := 1) -> bool:
	if int(bag.get(id, 0)) < n:
		return false
	bag[id] = int(bag[id]) - n
	if bag[id] <= 0:
		bag.erase(id)
	changed.emit("bag", -n)
	return true


func has(id: String) -> bool:
	return int(bag.get(id, 0)) > 0


# ---------- confiance ----------
func rank() -> int:
	var r := 0
	for i in RANK_AT.size():
		if fame >= RANK_AT[i]:
			r = i
	return r


func renown(n: float) -> void:
	var a := rank()
	fame = clampf(fame + n, 0.0, 100.0)
	changed.emit("fame", n)
	if rank() != a:
		ranked.emit(rank())


func rely(who: String, n: float) -> void:
	trust[who] = clampf(float(trust.get(who, 0.0)) + n, 0.0, 100.0)
	changed.emit("trust:" + who, n)
	renown(n * 0.35)


# ---------- compétences ----------
func level(k: String) -> int:
	return clampi(int(sqrt(float(skills[k]) / 25.0)), 0, 10)


## Avancement dans le niveau en cours, de 0 à 1.
func progress(k: String) -> float:
	var l := level(k)
	if l >= 10:
		return 1.0
	return clampf((float(skills[k]) - l * l * 25.0) / float((2 * l + 1) * 25), 0.0, 1.0)


func train(k: String, xp: float) -> void:
	var a := level(k)
	skills[k] = float(skills[k]) + xp
	if level(k) > a:
		levelled.emit(k, level(k))


func flag(k: String) -> bool:
	return bool(flags.get(k, false))


## Prix après réputation et bagout : jusqu'à un quart de moins.
func price(base: int, haggle := 0.0) -> int:
	var k := 1.0 - rank() * 0.03 - level("tchatche") * 0.012 - haggle
	return maxi(50, int(round(base * k / 50.0)) * 50)


## Première impression : tenue et réputation.
func flair() -> float:
	return Wardrobe.OUTFITS[outfit].flair * 0.06 + rank() * 0.05 + level("tchatche") * 0.03
