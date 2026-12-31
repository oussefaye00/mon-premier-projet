"""Étape 1 : données brutes -> géométrie propre de la zone (rues, bâtiments, côte, relief)."""
import pickle
import numpy as np, pandas as pd, shapely, rasterio
from rasterio.warp import reproject, Resampling
from rasterio.transform import from_origin
from scipy import ndimage as nd
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union, substring
from common import *

out_box = box(*OUTER)
zone_box = box(*ZONE)


def load(name, clip=out_box):
    d = pd.read_parquet(f"{WORK}/overture/{name}.parquet")
    g = to_local(shapely.from_wkb(d.geometry.values))
    m = shapely.intersects(g, clip)
    d = d[m].reset_index(drop=True)
    return d, g[m]


# ---------- relief ----------
def terrain():
    """Hauteurs du sol nu sur une grille de 8 m alignée sur les dalles."""
    x0, y0, x1, y1 = OUTER
    w = int((x1 - x0) / CELL) + 1
    h = int((y1 - y0) / CELL) + 1
    # le centre de chaque pixel tombe sur un noeud de la grille ; ligne 0 = nord
    tr = from_origin(X0 + x0 - CELL / 2, Y0 + y1 + CELL / 2, CELL, CELL)
    z = np.zeros((h, w), "float32")
    with rasterio.open(f"{WORK}/raster/dem.tif") as s:
        reproject(rasterio.band(s, 1), z, dst_transform=tr, dst_crs="EPSG:32628", resampling=Resampling.cubic)
    g = nd.percentile_filter(z, 12, size=int(140 / CELL))
    g = nd.gaussian_filter(g, 60 / CELL)
    return g[::-1].copy()          # ligne 0 = sud


# ---------- terre et mer ----------
land_d, land_g = load("base_land")
land = unary_union([g for g, st, cl in zip(land_g, land_d.subtype, land_d["class"]) if st == "land" and shapely.get_type_id(g) in (3, 6)]).intersection(out_box)
beach = [g for g, cl in zip(land_g, land_d["class"]) if cl == "beach"]
trees = [(g.x, g.y, primary_name(n)) for g, cl, n in zip(land_g, land_d["class"], land_d.names) if cl == "tree"]
tree_rows = [np.array(g.coords) for g, cl in zip(land_g, land_d["class"]) if cl == "tree_row"]
wat_d, wat_g = load("base_water")
pools = [g for g, cl in zip(wat_g, wat_d["class"]) if cl == "swimming_pool" and shapely.get_type_id(g) == 3]
inf_d, inf_g = load("base_infrastructure")
piers = [g for g, cl in zip(inf_g, inf_d["class"]) if cl == "pier"]
land = unary_union([land] + [p if p.geom_type != "LineString" else p.buffer(1.5) for p in piers]).buffer(0)

T = terrain()
gx = np.arange(OUTER[0], OUTER[2] + 1, CELL)
gy = np.arange(OUTER[1], OUTER[3] + 1, CELL)
XX, YY = np.meshgrid(gx, gy)
inland = shapely.contains_xy(land, XX, YY)
d_in = nd.distance_transform_edt(inland) * CELL
# les quais et le rivage restent au-dessus de l'eau
floor_h = 1.7 + np.clip(d_in / 40.0, 0, 1) * 0.5
T = np.where(inland, np.maximum(T, floor_h), T)
# prolonge le relief côté mer pour que les triangles du bord restent cohérents
idx = nd.distance_transform_edt(~inland, return_distances=False, return_indices=True)
T = np.where(inland, T, T[idx[0], idx[1]])
T = np.maximum(T, 1.7).astype("float32")


def height(x, y):
    fx = (np.asarray(x, float) - OUTER[0]) / CELL
    fy = (np.asarray(y, float) - OUTER[1]) / CELL
    return nd.map_coordinates(T, [fy, fx], order=1, mode="nearest")


# ---------- bâtiments ----------
b_d, b_g = load("buildings_building")
sat = rasterio.open(f"{WORK}/raster/ob_dakar_2m.tif")
band = sat.read(1)
inv = ~sat.transform


def sat_height(poly):
    """Percentile 70 de la hauteur satellite sous l'emprise (pixels de 2 m)."""
    p = poly.buffer(-1.0)
    if p.is_empty:
        p = poly
    x0, y0, x1, y1 = p.bounds
    xs = np.arange(x0, x1 + 1, 2.0)
    ys = np.arange(y0, y1 + 1, 2.0)
    X, Y = np.meshgrid(xs, ys)
    m = shapely.contains_xy(p, X, Y)
    if not m.any():
        X = np.array([[poly.centroid.x]]); Y = np.array([[poly.centroid.y]]); m = np.array([[True]])
    c, r = inv * (X[m] + X0, Y[m] + Y0)
    c = np.clip(np.floor(c).astype(int), 0, band.shape[1] - 1)
    r = np.clip(np.floor(r).astype(int), 0, band.shape[0] - 1)
    v = band[r, c]
    v = v[v > 1.5]
    return float(np.percentile(v, 70)) if len(v) >= 1 else np.nan


# étalonnage relevé sur 549 bâtiments dont les étages sont connus (voir docs/02)
SAT = np.array([0, 6.4, 8.2, 10.4, 12.6, 14.4, 16.7, 21.5, 23.4, 29.9, 34.4, 38.0, 42.0, 60.0, 90.0])
LEV = np.array([1, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11.5, 13, 18, 27])

buildings = []
for i in range(len(b_d)):
    g = b_g[i]
    if g.geom_type == "MultiPolygon":
        g = max(g.geoms, key=lambda q: q.area)
    g = Polygon(g.exterior).buffer(0)
    if g.is_empty or g.geom_type != "Polygon":
        continue
    s = g.simplify(0.35)
    if s.is_valid and s.area > 0:
        g = s
    if g.area < 9:
        continue
    hs = sat_height(g)
    nf = b_d.num_floors[i]
    known = nf is not None and nf == nf and nf > 0
    if known:
        floors = int(nf)
    elif hs == hs:
        floors = int(round(np.interp(hs, SAT, LEV)))
    else:
        r = rng("fl", round(g.centroid.x), round(g.centroid.y))
        floors = int(r.choice([1, 2, 3], p=[0.5, 0.3, 0.2]))
    buildings.append(dict(poly=g, floors=max(1, min(floors, 27)), hs=hs, known=bool(known), name=primary_name(b_d.names[i]),
                          cls=b_d["class"][i], sub=b_d.subtype[i], src=str(b_d.sources[i][0]["dataset"]) if b_d.sources[i] is not None else ""))
print("bâtiments", len(buildings))

# recouvrements entre sources : on garde le plus grand, on rogne le plus petit
order = sorted(range(len(buildings)), key=lambda k: -buildings[k]["poly"].area)
polys = [buildings[k]["poly"] for k in order]
tree = STRtree(polys)
kept = {}
for n, p in enumerate(polys):
    q = p
    for m in tree.query(p):
        if m < n and m in kept and q.intersects(kept[m]):
            q = q.difference(kept[m].buffer(0.02))
            if q.is_empty:
                break
    if q.is_empty:
        continue
    if q.geom_type != "Polygon":
        parts = [a for a in getattr(q, "geoms", []) if a.geom_type == "Polygon"]
        if not parts:
            continue
        q = max(parts, key=lambda a: a.area)
    if q.area < 9 or q.area < 0.35 * p.area:
        continue
    q = Polygon(q.exterior).simplify(0.2)
    if q.is_valid and q.area > 8:
        kept[n] = q
B = []
for n, q in kept.items():
    b = dict(buildings[order[n]])
    b["poly"] = shapely.geometry.polygon.orient(q, 1.0)
    B.append(b)
print("après nettoyage", len(B))

# ---------- rues ----------
s_d, s_g = load("transportation_segment")
CLASS_W = {  # largeur de chaussée : min, idéale, max
    "primary": (7.0, 10.0, 13.0), "secondary": (7.0, 9.0, 12.0), "tertiary": (6.0, 7.5, 10.0), "residential": (4.6, 6.2, 8.0),
    "unclassified": (4.6, 6.0, 8.0), "living_street": (4.0, 5.0, 6.0), "service": (3.2, 4.0, 5.5), "motorway": (10, 12, 15), "trunk": (8, 11, 14)}
DRIVE = set(CLASS_W)
b_tree = STRtree([b["poly"] for b in B])
b_polys = np.array([b["poly"] for b in B], dtype=object)


def free_side(line, s, side, reach=24.0):
    """Distance libre jusqu'à la première façade, à l'abscisse s, à gauche (+1) ou à droite (-1)."""
    a = np.array(line.interpolate(max(0, s - 0.5)).coords[0]); c = np.array(line.interpolate(min(line.length, s + 0.5)).coords[0])
    t = c - a; L = np.hypot(*t)
    if L < 1e-6:
        return reach
    t /= L
    n = np.array([-t[1], t[0]]) * side
    p = np.array(line.interpolate(s).coords[0])
    ray = LineString([p, p + n * reach])
    best = reach
    for k in b_tree.query(ray, predicate="intersects"):
        d = b_polys[k].distance(Point(p))
        inter = b_polys[k].intersection(ray)
        if not inter.is_empty:
            best = min(best, inter.distance(Point(p)))
    return best


edges = []
paths = []
rails = []
nodes = {}
con_d = {}
for i in range(len(s_d)):
    g = s_g[i]
    cl = s_d["class"][i]
    st = s_d.subtype[i]
    if g.geom_type != "LineString" or g.length < 1:
        continue
    if st == "rail":
        rails.append(np.array(g.coords)); continue
    if st != "road":
        continue
    lvl = 0
    if s_d.level_rules[i] is not None:
        lvl = int(s_d.level_rules[i][0]["value"])
    nm = primary_name(s_d.names[i])
    sub = s_d.subclass[i]
    if cl not in DRIVE:
        paths.append(dict(line=g, cls=cl, name=nm)); continue
    ow = 0
    if s_d.access_restrictions[i] is not None:
        for a in s_d.access_restrictions[i]:
            w = a.get("when")
            if a.get("access_type") == "denied" and w and w.get("heading"):
                ow = 1 if w["heading"] == "backward" else -1
    cons = sorted([(float(c["at"]), c["connector_id"]) for c in s_d.connectors[i]])
    L = g.length
    for (a0, c0), (a1, c1) in zip(cons[:-1], cons[1:]):
        if a1 - a0 < 1e-6:
            continue
        ln = substring(g, a0 * L, a1 * L)
        if ln.geom_type != "LineString" or ln.length < 0.3:
            continue
        if ow == -1:
            ln = LineString(list(ln.coords)[::-1]); c0, c1 = c1, c0
        nodes.setdefault(c0, Point(ln.coords[0])); nodes.setdefault(c1, Point(ln.coords[-1]))
        edges.append(dict(line=ln, cls=cl, sub=sub, name=nm, oneway=ow != 0, a=c0, b=c1, level=lvl, seg=s_d.id[i]))
print("arêtes", len(edges), "noeuds", len(nodes))

in_zone = box(ZONE[0] - 60, ZONE[1] - 60, ZONE[2] + 60, ZONE[3] + 60)
for e in edges:
    lo, idl, hi = CLASS_W.get(e["cls"], (4.6, 6, 8))
    ln = e["line"]
    if ln.intersects(in_zone):
        L = ln.length
        ss = np.arange(3.0, max(L - 2.9, 3.1), 5.0) if L > 8 else np.array([L / 2])
        le = np.array([free_side(ln, s, 1) for s in ss]); ri = np.array([free_side(ln, s, -1) for s in ss])
        e["free_l"] = float(np.percentile(le, 25)); e["free_r"] = float(np.percentile(ri, 25))
        tot = e["free_l"] + e["free_r"]
        w = np.clip(0.60 * tot, lo, hi) if tot < 44 else idl
        if e["sub"] in ("parking_aisle", "driveway"):
            w = min(w, 4.0)
        # ne pas toucher les façades : au moins 0,9 m de trottoir de chaque côté
        w = min(w, 2 * max(1.5, min(e["free_l"], e["free_r"]) - 0.9)) if e["cls"] != "service" else min(w, 2 * max(1.4, min(e["free_l"], e["free_r"]) - 0.3))
    else:
        e["free_l"] = e["free_r"] = 12.0
        w = idl
    e["width"] = float(max(w, 2.8))

# lissage : une même rue garde une largeur régulière
by = {}
for e in edges:
    by.setdefault((e["seg"]), []).append(e)
for k, es in by.items():
    W = np.average([e["width"] for e in es], weights=[e["line"].length for e in es])
    for e in es:
        e["width"] = 0.35 * e["width"] + 0.65 * W

use_d, use_g = load("base_land_use")
areas = []
for i in range(len(use_d)):
    if use_g[i].geom_type in ("Polygon", "MultiPolygon") and use_d["class"][i] not in ("residential",):
        areas.append(dict(poly=use_g[i].buffer(0), cls=use_d["class"][i], sub=use_d.subtype[i], name=primary_name(use_d.names[i])))
infra = []
for i in range(len(inf_d)):
    infra.append(dict(geom=inf_g[i], cls=inf_d["class"][i], sub=inf_d.subtype[i], name=primary_name(inf_d.names[i])))
pl_d, pl_g = load("places_place")
places = [dict(x=g.x, y=g.y, name=primary_name(n), cat=c, conf=float(cf) if cf == cf else 0) for g, n, c, cf in zip(pl_g, pl_d.names, pl_d.basic_category, pl_d.confidence)]

pickle.dump(dict(land=land, beach=beach, trees=trees, tree_rows=tree_rows, pools=pools, piers=piers, T=T, buildings=B, edges=edges, paths=paths, rails=rails,
                 nodes={k: (p.x, p.y) for k, p in nodes.items()}, areas=areas, infra=infra, places=places), open(f"{OUT}/zone.pkl", "wb"))
iz = [e for e in edges if e["line"].intersects(zone_box)]
print("dans la zone : arêtes", len(iz), "km", round(sum(e["line"].intersection(zone_box).length for e in iz) / 1000, 1))
for c in sorted({e["cls"] for e in iz}):
    v = [e for e in iz if e["cls"] == c]
    print(f"  {c:12s} n={len(v):4d} façade à façade médian {np.median([e['free_l'] + e['free_r'] for e in v]):5.1f} m  chaussée {np.median([e['width'] for e in v]):4.1f} m  sens unique {np.mean([e['oneway'] for e in v]):.0%}")
zb = [b for b in B if b["poly"].intersects(zone_box)]
f = np.array([b["floors"] for b in zb])
print("bâtiments zone", len(zb), "étages", np.bincount(f)[1:].tolist())
print("relief zone", T.min(), T.max())
