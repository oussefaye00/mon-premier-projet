"""Étape 9 : assemble chaque dalle (sol, bâtiments proches et moyens, détails de rue, collisions) et écrit les fichiers lus par Godot."""
import pickle, sys, time, os, json
import numpy as np, shapely
from common import *
from relief import height
import mesh_ground as MG
import buildings as Bd
import props as P, trees as TR
from meshkit import Mesh, g3, write_meshes

S = pickle.load(open(f"{OUT}/street.pkl", "rb"))
DST = os.path.join(OUT, "tiles"); os.makedirs(DST, exist_ok=True)
try:
    import landmarks as LM
except ImportError:
    LM = None


def tof(x, y): return Bd.tile_of(x, y)


if LM:                               # place nette autour des monuments
    far = lambda x, y: all((x - a) ** 2 + (y - b) ** 2 > r * r for a, b, r in LM.CLEAR)
    S["trees"] = [t for t in S["trees"] if far(t[1], t[2])]; S["items"] = [t for t in S["items"] if far(t[1], t[2])]; S["solids"] = [t for t in S["solids"] if far(t[0], t[1])]


def group(l, ix=1):
    d = {}
    for a in l:
        d.setdefault(tof(a[ix], a[ix + 1]), []).append(a)
    return d


ITEMS, TREES, PARK, ROCK, CONT, CRANE = group(S["items"]), group(S["trees"]), group(S["parked"]), group([("r",) + r for r in S["rocks"]]), group([("c",) + c for c in S["containers"]]), group([("g",) + c for c in S["cranes"]])
SOL = group([("s",) + s for s in S["solids"]])
WIRE = {}
for a, b, sd in S["wires"]:
    WIRE.setdefault(tof((a[0] + b[0]) / 2, (a[1] + b[1]) / 2), []).append((a, b, sd))
_cache = {}
TK = TR.kinds()


def model(kind, seed):
    """Modèle d'objet, avec quelques variantes par type pour limiter la répétition."""
    var = dict(stall_fruit=8, stall_cloth=8, stall_mat=9, cafe_cart=3, kiosk=8, billboard=6, bus_shelter=5, planter=4, parasol_table=6, rock=8, bollard=2, cantine=10, stall_craft=5).get(kind, 1)
    k = (kind, int(seed) % var)
    if k not in _cache:
        f = dict(bin=P.bin_, crane=P.crane).get(kind) or getattr(P, kind)
        if kind == "bollard": _cache[k] = P.bollard([(236, 190, 50), (206, 44, 38)][k[1]])
        elif kind in ("lamp", "lamp_old", "pole", "bench", "bin"): _cache[k] = f()
        else: _cache[k] = f(np.random.default_rng(100 + k[1]))
    return _cache[k]


BOXC = [(168, 60, 44), (34, 92, 146), (214, 140, 40), (54, 118, 84), (196, 196, 190), (92, 52, 40), (28, 60, 96)]


def container(D, c):
    _, x, y, z, rot, n, sd = c
    r = np.random.default_rng(sd)
    for i in range(n):
        col = BOXC[int(r.integers(len(BOXC)))]
        o = float(r.normal(0, .08))
        D.box(g3(x + o, y, z + 1.3 + i * 2.6), (12.19, 2.56, 2.44), col, (5, 0, 0, 0), rot=rot, faces="xXzZY", ao=.12)


def prism(C, x, y, z, r, h):
    """Obstacle simple : boîte sans fond."""
    q = [(x - r, y - r), (x + r, y - r), (x + r, y + r), (x - r, y + r)]
    for i in range(4):
        a, b = q[i], q[(i + 1) % 4]
        C.append([g3(*a, z - .3), g3(*b, z + h), g3(*b, z - .3)]); C.append([g3(*a, z - .3), g3(*a, z + h), g3(*b, z + h)])
    t = [g3(*p, z + h) for p in q]
    C.append([t[0], t[2], t[1]]); C.append([t[0], t[3], t[2]])


def ramps(bb, C):
    """Collision seulement : petit plan incliné au pied des bordures, pour monter sur le trottoir sans accrocher."""
    from shapely.geometry import LineString, Point, Polygon
    low = MG.LOWT.get(MG.tid(bb), Polygon()).buffer(.01); shapely.prepare(low)
    ed = MG.EDGT.get(MG.tid(bb), LineString())
    for ln in ([ed] if ed.geom_type == "LineString" else [g for g in getattr(ed, "geoms", []) if g.geom_type == "LineString"]):
        ln = shapely.segmentize(ln, CELL); c = np.array(ln.coords)
        for p, q in zip(c[:-1], c[1:]):
            L = np.hypot(*(q - p))
            if L < .05: continue
            t = (q - p) / L; n = np.array([t[1], -t[0]]); mid = (p + q) / 2
            if low.contains(Point(mid - n * .06)) and not low.contains(Point(mid + n * .06)): n = -n; p, q = q, p; t = -t
            a, b = p + n * .42 - t * .12, q + n * .42 + t * .12
            ha, hb = height([p[0], q[0]], [p[1], q[1]]); la, lb = height([a[0], b[0]], [a[1], b[1]])
            A, B, C2, D2 = g3(*a, la - .01), g3(*b, lb - .01), g3(*q, hb + SIDEWALK_H), g3(*p, ha + SIDEWALK_H)
            for tr in ([A, B, C2], [A, C2, D2]):
                if np.cross(tr[1] - tr[0], tr[2] - tr[0])[1] > 0: tr = [tr[0], tr[2], tr[1]]
                C.append(tr)


def job(a):
    i, j, bb = a
    o = np.array([(bb[0] + bb[2]) / 2, 0, -(bb[1] + bb[3]) / 2], "f4")        # origine locale : centre de la dalle
    G = MG.tile_ground(bb); MG.tile_shore(bb, G)
    M, D, L, X = Mesh(), Mesh(), Mesh(), Mesh(); D.cut = X; L.cut = Mesh(); C = []
    v, _, _, _, _, ix = G.arrays()
    if len(ix): C.append(v[ix].reshape(-1, 3, 3))
    T3 = []
    ramps(bb, T3)
    nb = 0
    for k in Bd.BY.get((i, j), []):
        s = Bd.get(k)
        if s.landmark and LM and s.landmark in LM.BUILD:
            LM.BUILD[s.landmark](s, M, D, L, T3)
        else:
            Bd.draw_near(s, M, D); Bd.draw_mid(s, L); Bd.draw_solid(s, T3)
        nb += 1
    for f in Bd.FY.get((i, j), []):
        Bd.fence(M, f); Bd.fence_solid(T3, f); Bd.fence(L, f)
    if LM:
        for f in LM.EXTRA.get((i, j), []): f(M, D, L, T3)
    for kd, x, y, z, rot, sd in ITEMS.get((i, j), []):
        # les modèles regardent vers +Z ; rot est l'angle (est->nord) de la direction regardée
        ang = rot if kd in ("lamp", "pole") else rot + np.pi / 2
        D.merge(model(kd, sd), ang, g3(x, y, z))
    for _, x, y, z, sd in ROCK.get((i, j), []):
        D.merge(model("rock", sd), (sd % 628) / 100, g3(x, y, z))
    for c in CONT.get((i, j), []):
        container(D, c); _, x, y, z, rot, n, sd = c
        u = np.array([np.cos(rot), np.sin(rot)]); w = np.array([-u[1], u[0]]); q = [np.array([x, y]) + u * sx * 6.1 + w * sy * 1.22 for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        for e in range(4):
            a_, b_ = q[e], q[(e + 1) % 4]; T3 += [[g3(*a_, z - .3), g3(*b_, z + 2.6 * n), g3(*b_, z - .3)], [g3(*a_, z - .3), g3(*a_, z + 2.6 * n), g3(*b_, z + 2.6 * n)]]
        container(L, c)
    for _, x, y, z, rot in CRANE.get((i, j), []):
        D.merge(model("crane", 0), rot, g3(x, y, z))
    for a_, b_, sd in WIRE.get((i, j), []):
        P.wires(D, g3(*a_), g3(*b_), np.random.default_rng(sd))
    for _, x, y, r, h in SOL.get((i, j), []):
        prism(T3, x, y, float(height(x, y)) + .1, max(r * .8, .1), h)
    for kd, x, y, z, rot, sc in TREES.get((i, j), []):          # arbres fondus dans la dalle : aucun appel de dessin en plus
        X.merge(TK[kd][0], rot, g3(x, y, z), sc); L.cut.merge(TK[kd][1], rot, g3(x, y, z), sc)
    if T3: C.append(np.array(T3, "f4").reshape(-1, 3, 3))
    C = np.concatenate(C) if C else np.zeros((0, 3, 3), "f4")
    for m in (G, M, D, L, X, L.cut):
        if m.count: m.v = [np.concatenate(m.v) - o]
    if G.count:          # uv relatives à la dalle : précision et compression
        G.uv = [np.concatenate(G.uv)]
        flat = np.concatenate(G.n)[:, 1] > .5
        G.uv[0][flat] -= np.array([o[0], o[2]], "f4"); G.uv[0][~flat] = np.mod(G.uv[0][~flat].min(0), 32) + G.uv[0][~flat] - G.uv[0][~flat].min(0) if (~flat).any() else G.uv[0][~flat]
    ex = dict(i=i, j=j, o=[float(x) for x in o], n=nb, col=(C - o).reshape(-1, 3),
              parked=[[t[0], *(round(float(q), 3) for q in (t[1] - o[0], t[3], -t[2] - o[2], t[4])), t[5]] for t in PARK.get((i, j), [])])
    write_meshes(f"{DST}/t_{i}_{j}.dkl", dict(ground=G, near=M, det=D, mid=L, cut=X, mcut=L.cut), ex)
    return i, j, G.tris, M.tris, D.tris, X.tris, L.tris, len(C), nb, len(TREES.get((i, j), []))


if __name__ == "__main__":
    from multiprocessing import Pool
    t = time.time(); want = None
    if len(sys.argv) > 1: want = {tuple(map(int, a.split(","))) for a in sys.argv[1:]}
    todo = [a for a in tiles() if want is None or (a[0], a[1]) in want]
    with Pool(4) as p:
        r = p.map(job, todo, chunksize=1)
    a = np.array(r)
    for n, c in zip(("sol", "proche", "détails", "ajourés", "moyen", "collisions", "bâtiments", "arbres"), a.T[2:]):
        print(f"{n:11s} médian {int(np.median(c)):6d}  p90 {int(np.percentile(c, 90)):6d}  max {c.max():6d}  total {c.sum():8d}")
    print("durée", round(time.time() - t, 1), "s |", round(sum(os.path.getsize(f"{DST}/{f}") for f in os.listdir(DST)) / 1e6, 1), "Mo")
