"""Étape 2 : plan au sol de la zone. Chaussées, trottoirs, places, jardins, quais, cours : des polygones qui ne se chevauchent pas."""
import pickle
import numpy as np, shapely
from shapely.geometry import LineString, Point, Polygon, box, MultiPolygon
from shapely.ops import unary_union
from common import *

Z = pickle.load(open(f"{OUT}/zone.pkl", "rb"))
ext = box(ZONE[0] - 160, ZONE[1] - 160, ZONE[2] + 160, ZONE[3] + 160)
land = Z["land"].intersection(ext)
E = [e for e in Z["edges"] if e["line"].intersects(ext) and e["level"] <= 0 or (e["level"] > 0 and e["line"].intersects(ext))]
B = [b for b in Z["buildings"] if b["poly"].intersects(ext)]
blds = unary_union([b["poly"] for b in B])


def flat(g):
    """Ne garde que des polygones propres."""
    if g.is_empty:
        return []
    gs = [g] if g.geom_type == "Polygon" else [q for q in getattr(g, "geoms", []) if q.geom_type in ("Polygon", "MultiPolygon")]
    r = []
    for q in gs:
        r += [q] if q.geom_type == "Polygon" else list(q.geoms)
    return [q for q in r if q.area > 0.05]


# degré des noeuds, pour arrondir les carrefours
deg = {}
for e in E:
    deg[e["a"]] = deg.get(e["a"], 0) + 1
    deg[e["b"]] = deg.get(e["b"], 0) + 1

# ---------- chaussée ----------
road_parts, walk_parts, serv_parts = [], [], []
for e in E:
    ln, w = e["line"], e["width"]
    minor = e["cls"] == "service"
    (serv_parts if minor else road_parts).append(ln.buffer(w / 2, cap_style="round", join_style="round", quad_segs=6))
    if not minor:
        side = float(np.clip(min(e["free_l"], e["free_r"]) - w / 2, 1.2, 3.6 if e["cls"] == "residential" else 5.0))
        walk_parts.append(ln.buffer(w / 2 + side, cap_style="round", quad_segs=4))
road = unary_union(road_parts)
# congés de trottoir aux angles : fermeture morphologique de 3 m
road = road.buffer(3.0, quad_segs=5).buffer(-3.0, quad_segs=5)
serv = unary_union(serv_parts)
road = road.difference(blds.buffer(0.5))
serv = serv.difference(blds.buffer(0.2)).difference(road)

# ---------- places, jardins ----------
A = Z["areas"]
parks = [a for a in A if a["cls"] in ("park", "garden", "grass") and a["name"] != "Pullman Beach Club"]
park = unary_union([a["poly"] for a in parks]).difference(road)
island = unary_union([a["poly"] for a in A if a["cls"] == "traffic_island"])
ped = unary_union([a["poly"] for a in A if a["cls"] == "pedestrian"])
port = unary_union([a["poly"] for a in A if a["cls"] in ("commercial", "industrial") and a["name"] and ("Port" in a["name"] or "Mole" in a["name"])] + [box(-1, -1, -0.9, -0.9)])
beach = unary_union(Z["beach"]) if Z["beach"] else Polygon()

walk = unary_union(walk_parts + [ped, island.buffer(1.5)])
# un trottoir qui frôle une façade va jusqu'à elle ; les petits îlots entre deux voies deviennent des terre-pleins
walk = walk.buffer(1.2, quad_segs=3).buffer(-1.2, quad_segs=3)
# (les emprises OSM / Google sont souvent posées un peu en retrait de la vraie façade)
solid = unary_union([walk, road, serv, blds])
R = 2.6
closed = solid.buffer(R, join_style="mitre", mitre_limit=2.0).buffer(-R, join_style="mitre", mitre_limit=2.0)
fill = closed.difference(solid)
near = walk.buffer(0.3)
shapely.prepare(near)
walk = unary_union([walk] + [q for q in flat(fill) if q.area > 0.3 and near.intersects(q)])
walk = walk.difference(road).difference(serv)
gap = land.difference(road).difference(walk).difference(serv)
small = [q for q in flat(gap) if q.area < 60 and q.buffer(-2.2).is_empty]
walk = unary_union([walk] + small)

road = road.intersection(land); serv = serv.intersection(land)
park = park.difference(serv).intersection(land)
walk = walk.difference(park).intersection(land)
beach = beach.intersection(land).difference(road).difference(walk).difference(serv)
rest = land.difference(unary_union([road, serv, walk, park, beach]))
quay = rest.intersection(port)
yard = rest.difference(port)
swim = unary_union([p for p in Z["pools"]] + [Polygon()]).intersection(yard)
yard = yard.difference(swim)

layers = {"road": road, "service": serv, "walk": walk, "park": park, "beach": beach, "quay": quay, "yard": yard, "pool": swim}
for k, g in layers.items():
    print(f"{k:8s} {g.intersection(box(*ZONE)).area / 1e4:7.2f} ha  polygones {len(flat(g))}")
pickle.dump(dict(layers=layers, land=land, blds=blds), open(f"{OUT}/ground.pkl", "wb"))

if __name__ == "__main__":
    import matplotlib; matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.path import Path; from matplotlib.patches import PathPatch
    COL = {"road": "#4a4a50", "service": "#6b675f", "walk": "#cbbfa8", "park": "#7fa65a", "beach": "#e8d8a6", "quay": "#a9a59c", "yard": "#d8c7a3", "pool": "#5cc3e0"}

    def patch(ax, g, **k):
        for q in flat(g):
            q = shapely.geometry.polygon.orient(q)
            v, c = [], []
            for r in [q.exterior] + list(q.interiors):
                a = np.array(r.coords); v.append(a); c += [Path.MOVETO] + [Path.LINETO] * (len(a) - 2) + [Path.CLOSEPOLY]
            ax.add_patch(PathPatch(Path(np.vstack(v), c), lw=0, **k))
    for nm, bb in {"place": (-260, -210, 200, 250), "gare": (-420, 380, 120, 768), "zone": ZONE}.items():
        fig, ax = plt.subplots(figsize=(11, 11 * (bb[3] - bb[1]) / (bb[2] - bb[0])), dpi=110)
        ax.set_facecolor("#1c5f8a")
        for k in COL:
            patch(ax, layers[k].intersection(box(*bb)), fc=COL[k])
        patch(ax, blds.intersection(box(*bb)), fc="#b5552b", alpha=0.9)
        ax.set_xlim(bb[0], bb[2]); ax.set_ylim(bb[1], bb[3]); ax.set_xticks([]); ax.set_yticks([])
        fig.savefig(f"{OUT}/dbg_{nm}.png", bbox_inches="tight", pad_inches=0.02); plt.close(fig)
