"""Étape 4 : maillage du sol par dalle de 128 m (chaussée, bordures, trottoirs, marquage, quais, rochers)."""
import pickle
import numpy as np, shapely, mapbox_earcut as earcut
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon, box, MultiPolygon
from shapely.ops import unary_union, substring, linemerge
from scipy import ndimage as nd
from common import *
from relief import T, height, normal
from meshkit import Mesh, g3

# couches du tableau de textures « sol » (même ordre dans tools/models/textures_sol.py)
G = dict(asphalt=0, service=1, pavers=2, slab=3, curb=4, grass=5, dirt=6, quay=7, plaza=8, sand=9, rock=10, paint=11, tiles=12, cobble=13)
OFF = dict(road=0.0, service=0.0, curb=SIDEWALK_H, walk=SIDEWALK_H, plaza=SIDEWALK_H, park=0.24, beach=0.0, quay=0.02, yard=0.10)

Z = pickle.load(open(f"{OUT}/zone.pkl", "rb"))
land = pickle.load(open(f"{OUT}/ground.pkl", "rb"))["land"]
PL = pickle.load(open(f"{OUT}/plan.pkl", "rb"))
road, serv, quay, beach, shore, raised_edge, LAY = (PL[k] for k in ("road", "serv", "quay", "beach", "shore", "raised_edge", "LAY"))
paint = PL["paint"]; paint_t = STRtree([q for q, _ in paint])


def polys(g):
    if g is None or g.is_empty:
        return []
    if g.geom_type == "Polygon":
        return [g]
    return [q for q in getattr(g, "geoms", []) if q.geom_type == "Polygon"]


def tri(p):
    """Triangule un polygone (avec trous) ; triangles dans le sens horaire vus du dessus dans Godot."""
    rings = [np.asarray(p.exterior.coords)[:-1]] + [np.asarray(r.coords)[:-1] for r in p.interiors]
    v = np.concatenate(rings)[:, :2]
    e = np.cumsum([len(r) for r in rings]).astype("u4")
    i = earcut.triangulate_float64(v, e).reshape(-1, 3)
    if len(i) == 0:
        return v, i
    a, b, c = v[i[:, 0]], v[i[:, 1]], v[i[:, 2]]
    s = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0])
    i = i[np.abs(s) > 1e-5]; s = s[np.abs(s) > 1e-5]
    # vu du dessus (est à droite, nord en haut), avant = sens horaire
    i[s > 0] = i[s > 0][:, ::-1]
    return v, i


def beach_h(x, y):
    d = shapely.distance(shapely.points(x, y), shore)
    return np.minimum(height(x, y), 0.12 + d * 0.10)


def split_tiles(geom, bb=None, out=None, zone=None):
    """Découpe récursive d'une grande géométrie : {(i, j): morceau}. Bien plus rapide que dalle par dalle."""
    first = out is None
    if first:
        zone = ZONE
        n = 16
        bb = (0, 0, n, n); out = {}
        geom = geom.intersection(box(*ZONE))
    if geom.is_empty:
        return out
    i0, j0, i1, j1 = bb
    if i1 - i0 == 1:
        out[(i0, j0)] = geom
        return out
    im, jm = (i0 + i1) // 2, (j0 + j1) // 2
    for a in ((i0, j0, im, jm), (im, j0, i1, jm), (i0, jm, im, j1), (im, jm, i1, j1)):
        r = (zone[0] + a[0] * TILE, zone[1] + a[1] * TILE, zone[0] + a[2] * TILE, zone[1] + a[3] * TILE)
        try:
            c = shapely.clip_by_rect(geom, *r)
            if not c.is_valid:
                c = shapely.make_valid(c)
        except shapely.errors.GEOSException:      # anneau dégénéré sur le bord : découpe exacte, plus lente
            c = geom.intersection(box(*r))
        split_tiles(c, a, out, zone)
    return out


def tid(bb):
    return int(round((bb[0] - ZONE[0]) / TILE)), int(round((bb[1] - ZONE[1]) / TILE))


def add_flat(m, q, mat, hf, off, rgba, r, push=0):
    v, i = tri(q)
    if len(i) == 0:
        return
    x, y = v[:, 0], v[:, 1]
    m.add(g3(x, y, hf(x, y) + off), normal(x, y), np.stack([x, -y], -1), rgba, (G[mat], push, int(r * 255), 0), i)


def tile_ground(bb):
    """Maillage visible du sol d'une dalle. Le maillage de collision est le même."""
    m = Mesh()
    tb = box(*bb)
    xs = np.arange(bb[0], bb[2], CELL); ys = np.arange(bb[1], bb[3], CELL)
    cells = shapely.box(*np.array([(x, y, x + CELL, y + CELL) for x in xs for y in ys]).T)
    ct = STRtree(cells)
    for mat, geom, off in LAY:
        hf = beach_h if mat == "sand" else height
        for q in polys(LAYT[mat].get(tid(bb))):
            if q.area < 0.01:
                continue
            k = ct.query(q, predicate="intersects")
            for pc in shapely.intersection(cells[k], q):
                for pp in polys(pc):
                    if pp.area > 0.004:
                        add_flat(m, pp, mat, hf, off, (255, 255, 255, 255), 0)
    # marquage au sol, poussé vers la caméra par le shader
    for k in paint_t.query(tb, predicate="intersects"):
        q, col = paint[k]
        for pc in polys(q.intersection(tb)):
            for kk in ct.query(pc, predicate="intersects"):
                for pp in polys(cells[kk].intersection(pc)):
                    if pp.area > 0.002:
                        add_flat(m, pp, "paint", height, 0.004, (*col, 255), 0, push=255)
    # nez de bordure : faces verticales vers la chaussée
    low = LOWT.get(tid(bb), Polygon()).buffer(0.01)
    shapely.prepare(low)
    ed = EDGT.get(tid(bb), LineString())
    for ln in ([ed] if ed.geom_type == "LineString" else [g for g in getattr(ed, "geoms", []) if g.geom_type == "LineString"]):
        ln = shapely.segmentize(ln, CELL)
        c = np.array(ln.coords)
        for p, q in zip(c[:-1], c[1:]):
            if np.hypot(*(q - p)) < 0.03:
                continue
            t = (q - p) / np.hypot(*(q - p)); n = np.array([t[1], -t[0]])
            mid = (p + q) / 2
            if low.contains(Point(mid - n * 0.06)) and not low.contains(Point(mid + n * 0.06)):
                n = -n; p, q = q, p
            # n pointe vers la chaussée ; vu de la chaussée, p est à gauche si le repère (t, n) l'indique
            left, right = (q, p) if np.cross(np.append(q - p, 0), np.append(n, 0))[2] > 0 else (p, q)
            h = height([left[0], right[0]], [left[1], right[1]])
            a, b = g3(left[0], left[1], h[0] - 0.03), g3(right[0], right[1], h[1] - 0.03)
            cc, d = g3(right[0], right[1], h[1] + SIDEWALK_H), g3(left[0], left[1], h[0] + SIDEWALK_H)
            w = float(np.hypot(*(q - p)))
            N = np.array([n[0], 0, -n[1]])
            nn = np.cross(b - a, d - a)
            if np.dot(nn, N) < 0:
                a, b, cc, d = b, a, d, cc
            s0 = float(p[0] + p[1])
            m.quad(a, b, cc, d, N, [[s0, .18], [s0 + w, .18], [s0 + w, 0], [s0, 0]], (225, 225, 225, 255), (G["curb"], 0, 0, 0))
    return m


LAYT = {mat: split_tiles(g) for mat, g, _ in LAY}
LOWT = split_tiles(unary_union([road, serv]))
EDGT = split_tiles(raised_edge)
PORT3 = quay.buffer(3)
SHOT = split_tiles(shore.simplify(0.3))
BEACH_T = STRtree(polys(beach))


def tile_shore(bb, m):
    """Rivage : mur de quai vertical au port, talus de rochers ou plage ailleurs."""
    tb = box(*bb)
    port = PORT3
    lines = SHOT.get(tid(bb), LineString())
    for ln in ([lines] if lines.geom_type == "LineString" else [g for g in getattr(lines, "geoms", []) if g.geom_type == "LineString"]):
        ln = shapely.segmentize(ln, 5.0)
        c = np.array(ln.coords)
        for p, q in zip(c[:-1], c[1:]):
            w = np.hypot(*(q - p))
            if w < 0.05:
                continue
            t = (q - p) / w; n = np.array([t[1], -t[0]]); mid = (p + q) / 2
            if land.contains(Point(mid + n * 0.4)):
                n = -n
            onb = beach.distance(Point(mid)) < 2.0
            h = beach_h(np.array([p[0], q[0]]), np.array([p[1], q[1]])) if onb else height([p[0], q[0]], [p[1], q[1]]) + 0.05
            quayside = port.contains(Point(mid)) and not onb
            if quayside:
                mat, out, bot, col = "quay", 0.0, -3.0, (190, 188, 180, 255)
            elif onb:
                mat, out, bot, col = "sand", 14.0, -1.3, (255, 255, 255, 255)
            else:
                mat, out, bot, col = "rock", 1.2 + 0.55 * float(h.mean()), -1.6, (255, 255, 255, 255)
            j = [0 if quayside else 0.35 * out * (rng("s", round(k[0]), round(k[1])).random() - 0.5) for k in (p, q)]
            a, b = g3(*(p + n * (out + j[0])), bot), g3(*(q + n * (out + j[1])), bot)
            cc, d = g3(*q, h[1]), g3(*p, h[0])
            N = np.array([n[0] * abs(h.mean() - bot), out + 0.001, -n[1] * abs(h.mean() - bot)]); N /= np.linalg.norm(N)
            if np.dot(np.cross(b - a, d - a), N) < 0:
                a, b, cc, d = b, a, d, cc
            s0 = float(p[0] * t[0] + p[1] * t[1]); hh = float(h.mean() - bot)
            m.quad(a, b, cc, d, N, [[s0, hh], [s0 + w, hh], [s0 + w, 0], [s0, 0]], col, (G[mat], 0, 0, 1))


def _job(a):
    i, j, bb = a
    m = tile_ground(bb); tile_shore(bb, m)
    return i, j, m.tris, m.count


if __name__ == "__main__":
    import time
    from multiprocessing import Pool
    t = time.time()
    with Pool(4) as p:
        r = p.map(_job, list(tiles()), chunksize=4)
    n = np.array([x[2] for x in r])
    print("triangles par dalle : médian", int(np.median(n)), "max", n.max(), "total", n.sum(), "|", round(time.time() - t, 1), "s")
