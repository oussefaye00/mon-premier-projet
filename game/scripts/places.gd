class_name Places
extends RefCounted
## Les lieux de la carte : noms et positions viennent des données ouvertes (voir docs/SOURCES.md).

const KINDS := {
	"monument": ["Monuments", "museum", Color("d8392b")], "TER": ["TER", "train", Color("1d62b3")], "BRT": ["BRT", "directions_bus", Color("d8392b")], "gare": ["Gares", "train", Color("1d62b3")],
	"marché": ["Marchés", "storefront", Color("e07b1c")], "culte": ["Lieux de culte", "mosque", Color("2f9a5f")], "culture": ["Culture", "star", Color("8a4bb0")], "port": ["Port et mer", "sailing", Color("1d7f9a")],
	"sport": ["Sport", "flag", Color("2f9a5f")], "nature": ["Nature", "local_florist", Color("2f9a5f")], "commune": ["Communes", "location_on", Color("f7b91c")], "quartier": ["Quartiers", "home", Color("f7b91c")],
}
const ORDER := ["monument", "culture", "commune", "quartier", "TER", "BRT", "marché", "culte", "sport", "nature", "port", "gare"]
static var all: Array = []            # {n, pos, f}


static func load_all() -> void:
	if not all.is_empty():
		return
	for d: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/lieux.json")):
		all.append({n = d.n, pos = Vector3(d.x, 0, -float(d.y)), f = d.f, v = Vector3(d.v[0], 0, -float(d.v[1])) if d.has("v") else Vector3.INF})


static func of(kind: String) -> Array:
	var o := all.filter(func(d: Dictionary) -> bool: return d.f == kind)
	if not kind in ["TER", "BRT"]:          # les stations gardent l'ordre de la ligne
		o.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.n as String).naturalnocasecmp_to(b.n) < 0)
	return o


## Lieu ou quartier le plus proche d'un point.
static func nearest(p: Vector3, kinds: Array, reach: float) -> Dictionary:
	var best := {}
	for d: Dictionary in all:
		if d.f in kinds:
			var l := Vector2(d.pos.x - p.x, d.pos.z - p.z).length()
			if l < reach:
				reach = l
				best = d
	return best
