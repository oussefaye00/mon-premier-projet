"""Étape 3 : plan détaillé (revêtements, bordures, marquage, passages piétons, clôtures). Résultat en cache dans plan.pkl."""
import pickle, time
import numpy as np, shapely
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union, substring, linemerge
from common import *

Z = pickle.load(open(f"{OUT}/zone.pkl", "rb"))
P = pickle.load(open(f"{OUT}/ground.pkl", "rb"))
L = dict(P["layers"]); land = P["land"]; blds = P["blds"]
t0 = time.time()


def lap(m):
    print(f"{time.time() - t0:6.1f} s  {m}", flush=True)


def polys(g):
    if g is None or g.is_empty:
        return []
    if g.geom_type == "Polygon":
        return [g]
    return [q for q in getattr(g, "geoms", []) if q.geom_type == "Polygon"]


def local(g, q, m=2.0):
    """Morceau de g autour de q : évite de manipuler toute la zone."""
    b = q.bounds
    c = shapely.clip_by_rect(g, b[0] - m, b[1] - m, b[2] + m, b[3] + m)
    return c if c.is_valid else shapely.make_valid(c)


# ---------- découpe des couches ----------
road, serv, walk, park, beach, quay, yard = (L[k] for k in ("road", "service", "walk", "park", "beach", "quay", "yard"))
zext = box(ZONE[0] - 128, ZONE[1] - 128, ZONE[2] + 128, ZONE[3] + 128)

# esplanades : îlots sans bâtiment qui bordent un jardin public, et terre-pleins
b_tree = STRtree([b["poly"] for b in Z["buildings"]])
plaza_parts, yard_parts = [], []
MARKET = Point(-636, 50)                 # esplanade devant la halle de Sandaga : ouverte au public, elle accueille les étals (voir street.py)
for q in polys(yard):
    qb = q.buffer(0.3)
    nb = sum(Z["buildings"][k]["poly"].area for k in b_tree.query(qb, predicate="intersects"))
    near_park = nb < 160 and local(park, q).distance(q) < 0.5
    (plaza_parts if (near_park or (nb < 20 and q.area < 500) or q.contains(MARKET)) else yard_parts).append(q)
plaza = unary_union(plaza_parts + [Polygon()])
station = [a["poly"] for a in Z["areas"] if a["cls"] == "pedestrian"]
plaza = unary_union([plaza] + [walk.intersection(s) for s in station])
walk = walk.difference(plaza)
yard = unary_union(yard_parts)
# les jardins de la zone ont des allées : bande claire en périphérie et axes
paths_in = []
for q in polys(park):
    if q.area > 1200:
        c = q.centroid
        r = q.minimum_rotated_rectangle
        cs = np.array(r.exterior.coords)[:4]
        e0, e1 = cs[1] - cs[0], cs[2] - cs[1]
        ax = e0 if np.hypot(*e0) > np.hypot(*e1) else e1
        ay = e1 if ax is e0 else e0
        ax = ax / np.hypot(*ax); ay = ay / np.hypot(*ay)
        cc = np.array([c.x, c.y])
        g = [LineString([cc - ax * 200, cc + ax * 200]).buffer(2.4)]
        for k in np.arange(-4, 5):
            g.append(LineString([cc + ax * k * 34 - ay * 200, cc + ax * k * 34 + ay * 200]).buffer(1.5))
        g.append(Point(cc).buffer(8.5))
        paths_in.append(unary_union(g).intersection(q))
if paths_in:
    pin = unary_union(paths_in)
    lawn = park.difference(pin); plaza = unary_union([plaza, pin])
else:
    lawn = park
curb_src = unary_union([road, serv])
raised = unary_union([walk, plaza])
curb = unary_union(polys(curb_src.buffer(0.17, join_style="mitre").intersection(raised)))
walk = unary_union(polys(walk.difference(curb))); plaza = unary_union(polys(plaza.difference(curb)))

# revêtement des trottoirs : un choix par îlot
walk_mat = {"pavers": [], "slab": [], "tiles": []}
for q in polys(walk):
    c = q.representative_point()
    walk_mat[str(rng("w", round(c.x), round(c.y)).choice(["pavers", "slab", "tiles"], p=[0.45, 0.35, 0.20]))].append(q)

LAY = [("asphalt", road, 0.0), ("service", serv, 0.0), ("curb", curb, SIDEWALK_H), ("plaza", plaza, SIDEWALK_H), ("grass", lawn, 0.22), ("dirt", yard, 0.10), ("quay", quay, 0.02), ("sand", beach, 0.0)]
LAY += [(k, unary_union(v), SIDEWALK_H) for k, v in walk_mat.items() if v]
shore = land.boundary
lap("revêtements")

# ---------- marquage ----------
paint = []      # (polygone, couleur)
WHITE, YELLOW = (232, 230, 220), (236, 190, 60)
node_e = {}
for e in Z["edges"]:
    if e["level"] == 0 and e["cls"] != "service":
        node_e.setdefault(e["a"], []).append(e); node_e.setdefault(e["b"], []).append(e)


def trimmed(e, extra=1.5):
    """Tronçon hors carrefours."""
    L0 = e["line"].length
    ta = tb = 0.0
    for nd_, is_a in ((e["a"], True), (e["b"], False)):
        o = [q for q in node_e.get(nd_, []) if q is not e]
        if len(o) >= 2 or (len(o) == 1 and (o[0]["seg"] != e["seg"] and o[0]["name"] != e["name"])):
            t = max(q["width"] for q in o) / 2 + extra
            if is_a: ta = t
            else: tb = t
    if L0 - ta - tb < 6:
        return None
    return substring(e["line"], ta, L0 - tb)


for e in Z["edges"]:
    if e["cls"] not in ("primary", "tertiary", "secondary") or e["level"] != 0 or not e["line"].intersects(box(*ZONE)):
        continue
    ln = trimmed(e, 4.0)
    if ln is None:
        continue
    if (not e["oneway"] and e["width"] >= 6.5) or (e["oneway"] and e["width"] >= 7.4):
        for s in np.arange(0, ln.length - 3, 9.0):
            paint.append((substring(ln, s, s + 3.0).buffer(0.065, cap_style="flat"), WHITE))

road_e = [e for e in Z["edges"] if e["cls"] != "service" and e["level"] == 0 and e["line"].intersects(zext)]
road_t = STRtree([e["line"] for e in road_e])


def zebra(pt, e):
    ln = e["line"]; s = ln.project(pt)
    a = np.array(ln.interpolate(max(s - 1, 0)).coords[0]); b = np.array(ln.interpolate(min(s + 1, ln.length)).coords[0])
    t = b - a; t /= np.hypot(*t) + 1e-9
    n = np.array([-t[1], t[0]]); c = np.array(ln.interpolate(s).coords[0]); w = e["width"]
    k = max(int((w - 0.5) / 1.0), 3)
    for i in range(k):
        o = c + n * ((i - (k - 1) / 2) * (w - 0.7) / (k - 1 + 1e-9))
        q = Polygon([o - t * 1.5 - n * .25, o + t * 1.5 - n * .25, o + t * 1.5 + n * .25, o - t * 1.5 + n * .25])
        paint.append((q, WHITE))
    return c, t, n, w


crossings = []
for f in Z["infra"]:
    if f["cls"] == "crossing" and f["geom"].geom_type == "Point" and f["geom"].within(zext):
        k = road_t.nearest(f["geom"])
        if road_e[k]["line"].distance(f["geom"]) < 4 and all(np.hypot(f["geom"].x - c[0][0], f["geom"].y - c[0][1]) > 6 for c in crossings):
            crossings.append(zebra(f["geom"], road_e[k]))
signals = []
for f in Z["infra"]:
    if f["cls"] == "traffic_signals":
        signals.append(np.array(f["geom"].coords[0]))
# passages piétons aux branches des carrefours à feux
sig_nodes = set()
for s in signals:
    best = min(((np.hypot(*(np.array(Z["nodes"][n]) - s)), n) for n in node_e if len(node_e[n]) >= 3), default=(1e9, None))
    if best[0] < 45:
        sig_nodes.add(best[1])
for n in sig_nodes:
    for e in node_e[n]:
        t = trimmed(e, 2.6)
        if t is None:
            continue
        p = Point(t.coords[0] if e["a"] == n else t.coords[-1])
        if e["line"].length > 22 and all(np.hypot(*(np.array(p.coords[0]) - c[0])) > 11 for c in crossings):
            crossings.append(zebra(p, e))
inner = road.buffer(-0.1)
shapely.prepare(inner)
paint = [(q if inner.contains(q) else q.intersection(local(inner, q)), c) for q, c in paint]
paint = [(r, c) for q, c in paint for r in polys(q)]
lap("marquage")
print("marquages", len(paint), "passages", len(crossings), "carrefours à feux", len(sig_nodes))

# ---------- clôtures ----------
public = unary_union([walk, curb, plaza, road, lawn]).buffer(0.12, quad_segs=2)
near_b = blds.buffer(0.55, join_style="mitre")
serv_b = serv.buffer(0.5)
shore_b = shore.buffer(3.0)
lap("voisinages")
fences = []
for q, isq in [(a, False) for a in polys(yard)] + [(a, True) for a in polys(quay)]:
    c = q.representative_point(); r = rng("f", round(c.x), round(c.y))
    if not isq and q.area < 40:
        continue
    if not isq and r.random() < 0.06:
        continue
    b = q.boundary.intersection(local(public, q)).difference(local(near_b, q)).difference(local(serv_b, q)).difference(local(shore_b, q))
    b = linemerge(b) if b.geom_type == "MultiLineString" else b
    for ln in ([b] if b.geom_type == "LineString" else list(getattr(b, "geoms", []))):
        if ln.geom_type != "LineString" or ln.length < 0.9:
            continue
        ln = ln.simplify(0.15)
        fences.append(dict(line=ln, h=float(3.0 if isq else r.uniform(2.1, 2.7)), port=isq, seed=int(r.integers(1e9))))


def reach(ln):
    """Prolonge les bouts d'un mur jusqu'au bâtiment voisin : sinon il reste un trou de 50 cm où l'on se glisse."""
    c = [np.array(p) for p in ln.coords]
    for first in (True, False):
        a, b = (c[0], c[1]) if first else (c[-1], c[-2])
        g = local(blds, Point(a).buffer(1.6))
        if g.is_empty or not .02 < g.distance(Point(a)) < .95:
            continue
        d = (a - b) / (np.hypot(*(a - b)) + 1e-9)
        hit = LineString([a, a + d * 1.4]).intersection(g)
        e = a + d * (Point(a).distance(hit) + .12) if not hit.is_empty else None
        if e is None:
            n = np.array(shapely.ops.nearest_points(g, Point(a))[0].coords[0]); e = n + (n - a) / (np.hypot(*(n - a)) + 1e-9) * .12
        if LineString([a, e]).intersects(serv):
            continue
        c = [e] + c if first else c + [e]
    return LineString(c)


for f in fences:
    f["line"] = reach(f["line"])
# les monuments restent ouverts sur la rue : pas de mur devant leurs entrées
OPEN = [(-160, 686, 55), (3, 318, 50), (-103, 111, 30), (308.6, 119.8, 46), (-632, -436, 46)]
fences = [f for f in fences if all(f["line"].distance(Point(x, y)) > d for x, y, d in OPEN)]
print("clôtures", len(fences), "longueur", round(sum(f["line"].length for f in fences)))

raised_edge = curb.boundary.intersection(unary_union([road, serv]).buffer(0.03))
raised_edge = linemerge(raised_edge) if raised_edge.geom_type == "MultiLineString" else raised_edge
lap("bordures")
pickle.dump(dict(shore=shore, raised_edge=raised_edge, paint=paint, walk=walk, curb=curb, plaza=plaza, lawn=lawn, yard=yard, road=road, serv=serv, quay=quay, beach=beach, crossings=crossings, signals=signals, sig_nodes=sig_nodes, fences=fences, LAY=LAY),
            open(f"{OUT}/plan.pkl", "wb"))
lap("fin")
