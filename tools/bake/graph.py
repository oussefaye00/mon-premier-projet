"""Étape 7 : files de circulation, carrefours, trottoirs praticables, noms de rues. Une seule source : les mêmes axes que la chaussée."""
import json, pickle
import numpy as np, shapely
from shapely.geometry import LineString, Point, box
from shapely.ops import substring
from scipy import ndimage as nd
from common import *
from relief import height
import buildings as Bd
import halle as HA
from buildings import look, PUB, BID, MX0, MY0, MX1, MY1, MW, MH, RES, PL, Z

S = pickle.load(open(f"{OUT}/street.pkl", "rb"))
ZB = box(*ZONE).buffer(30)
E = [e for e in Z["edges"] if e["cls"] != "service" and e["level"] == 0 and e["line"].intersects(ZB)]
node_e = {}
for i, e in enumerate(E):
    node_e.setdefault(e["a"], []).append(i); node_e.setdefault(e["b"], []).append(i)
PK = np.array([(p[1], p[2]) for p in S["parked"]])
SPEED = dict(primary=11.5, secondary=11, tertiary=10, residential=7.5, unclassified=7.5, living_street=4)


def xyz(p, off=0.0):
    p = np.asarray(p, float).reshape(-1, 2)
    return np.stack([p[:, 0], height(p[:, 0], p[:, 1]) + off, -p[:, 1]], -1)


def radius(n, i):
    o = [E[k]["width"] for k in node_e[n] if k != i]
    return (max(o) / 2 + 1.2) if len(o) >= 2 else (0.6 if o else 0.0)


def offset(ln, d):
    """Décalage à droite de d mètres, échantillonné tous les 4 m."""
    s = np.linspace(0, ln.length, max(2, int(np.ceil(ln.length / 4)) + 1))
    p = np.array([ln.interpolate(x).coords[0] for x in s]); t = np.gradient(p, axis=0); t /= np.linalg.norm(t, axis=1, keepdims=True) + 1e-9
    return p + np.stack([t[:, 1], -t[:, 0]], -1) * d


lanes = []          # pts, longueur, suivantes, vitesse, noeud d'arrivée, arête, type
ends, starts = {}, {}
for i, e in enumerate(E):
    ra, rb = radius(e["a"], i), radius(e["b"], i); L = e["line"].length
    if L - ra - rb < 2.0:
        k = max(0.0, (L - 1.2) / (ra + rb + 1e-9)); ra *= min(1, k); rb *= min(1, k)
    core = substring(e["line"], ra, L - rb)
    if core.geom_type != "LineString" or core.length < .5: core = e["line"]
    w = e["width"]
    # voitures garées : quel côté est occupé ?
    side = [0, 0]
    if len(PK):
        near = PK[np.hypot(PK[:, 0] - core.centroid.x, PK[:, 1] - core.centroid.y) < L / 2 + 6]
        for q in near:
            if core.distance(Point(q)) < w / 2 + .2:
                s = core.project(Point(q)); a = np.array(core.interpolate(max(0, s - 1)).coords[0]); b = np.array(core.interpolate(min(core.length, s + 1)).coords[0]); t = b - a
                side[0 if t[0] * (q[1] - a[1]) - t[1] * (q[0] - a[0]) < 0 else 1] += 1          # 0 droite, 1 gauche
    r0, l0 = (2.05 if side[0] else .25), (2.05 if side[1] else .25)
    lo, hi = -w / 2 + l0, w / 2 - r0          # bande libre, de gauche (-) à droite (+)
    av = hi - lo
    e["lanes"] = []
    dirs = []
    if e["oneway"]:
        n = 2 if av >= 5.6 else 1
        dirs = [(1, lo + av * (k + .5) / n) for k in range(n)]
    else:
        n = 2 if av >= 11.5 else 1
        mid = (lo + hi) / 2
        dirs = [(1, mid + (hi - mid) * (k + .5) / n) for k in range(n)] + [(-1, mid - (mid - lo) * (k + .5) / n) for k in range(n)]
    for dr, off in dirs:
        p = offset(core, off)
        if dr < 0: p = p[::-1]
        q = len(lanes); lanes.append(dict(p=p, next=[], v=SPEED.get(e["cls"], 7.5), node=e["b"] if dr > 0 else e["a"], frm=e["a"] if dr > 0 else e["b"], edge=i, kind=0, w=av / max(1, len(dirs))))
        e["lanes"].append(q); ends.setdefault(e["b"] if dr > 0 else e["a"], []).append(q); starts.setdefault(e["a"] if dr > 0 else e["b"], []).append(q)


# ---------- chaque voie se cale dans la chaussée réellement libre ----------
# (emprises de bâtiments qui débordent sur la rue, rétrécissements, voitures garées, poteaux)
clearw = np.isin(PUB, (1, 7)) & (BID == 0); hardw = BID == 0; _yy, _xx = np.mgrid[0:MH, 0:MW]
for x, y, r, h in S["solids"]:
    c, w = int((x - MX0) / RES), int((MY1 - y) / RES); k = int(np.ceil(r / RES)) + 1
    if k < c < MW - k and k < w < MH - k:
        yy, xx = np.ogrid[-k:k + 1, -k:k + 1]; m_ = xx * xx + yy * yy > (r / RES + .1) ** 2; clearw[w - k:w + k + 1, c - k:c + k + 1] &= m_; hardw[w - k:w + k + 1, c - k:c + k + 1] &= m_
for kd, x, y, z, rot, col in S["parked"]:
    c, w = int((x - MX0) / RES), int((MY1 - y) / RES); k = 6
    if k < c < MW - k and k < w < MH - k:
        s_ = np.s_[w - k:w + k + 1, c - k:c + k + 1]; dx, dy = MX0 + (_xx[s_] + .5) * RES - x, MY1 - (_yy[s_] + .5) * RES - y; u, v = dx * np.cos(rot) + dy * np.sin(rot), -dx * np.sin(rot) + dy * np.cos(rot); m_ = (np.abs(u) > 2.2) | (np.abs(v) > .85); clearw[s_] &= m_; hardw[s_] &= m_
DC = nd.distance_transform_edt(clearw) * RES; DH = nd.distance_transform_edt(hardw) * RES          # tout obstacle ; obstacles durs seulement (un trottoir se monte)
OFF = np.arange(-3.25, 3.26, .25); mm = lambda c, x, y: nd.map_coordinates(DC, [(MY1 - np.asarray(y)) / RES - .5, (np.asarray(x) - MX0) / RES - .5], order=1, mode="nearest")


def seat(p, others, step=1.0, fixed=False):
    """Décalage latéral le plus sage qui laisse passer une voiture, sans toucher les voies voisines."""
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]); m = max(3, int(s[-1] / step) + 1); u = np.linspace(0, s[-1], m); q = np.stack([np.interp(u, s, p[:, 0]), np.interp(u, s, p[:, 1])], 1)
    t = np.gradient(q, axis=0); t /= np.linalg.norm(t, axis=1, keepdims=True) + 1e-9; nr = np.stack([t[:, 1], -t[:, 0]], -1); G = q[:, None] + nr[:, None] * OFF[None, :, None]
    c = mm(DC, G[..., 0], G[..., 1]); h = mm(DH, G[..., 0], G[..., 1]); cost = 1.2 * np.maximum(0, 1.15 - c) + 9 * np.maximum(0, .9 - c) + 5 * (c < .7) + 30 * np.maximum(0, 1.12 - h) + 60 * (h < .95) + .2 * np.abs(OFF)
    if fixed: cost[0] = cost[-1] = np.where(np.abs(OFF) < .01, 0, 1e6)
    if len(others): d = np.linalg.norm(G[:, :, None] - others[None, None], axis=3).min(2) if len(others) < 400 else cKDTree(others).query(G)[0]; cost = cost + 14 * np.maximum(0, 2.4 - d)
    st = s[-1] / (m - 1); D = np.abs(OFF[:, None] - OFF[None, :]); tr = np.where(D > (.55 if fixed else .3 * max(st, .8)) + 1e-6, 1e6, 2.2 * D)
    best = cost[0].copy(); back = np.zeros((m, len(OFF)), int)
    for k in range(1, m): e = best[:, None] + tr; back[k] = e.argmin(0); best = e.min(0) + cost[k]
    j = int(best.argmin()); path = [j]
    for k in range(m - 1, 0, -1): j = back[k][j]; path.append(j)
    o = OFF[path[::-1]]
    if np.abs(o).max() < .3 and mm(DC, q[:, 0], q[:, 1]).min() > .95: return p, 0.0, float(mm(DC, q[:, 0], q[:, 1]).min())
    o = nd.gaussian_filter1d(o, 1.0 if fixed else 2.2, mode="constant" if fixed else "nearest"); r = q + nr * o[:, None]; keep = np.unique(np.concatenate([np.arange(0, m, 2), [m - 1]])); return r[keep], float(np.abs(o).max()), float(mm(DC, r[:, 0], r[:, 1]).min())


from scipy.spatial import cKDTree
base_p = [l["p"].copy() for l in lanes]; ds = lambda p: np.concatenate([np.linspace(a, b, max(1, int(np.linalg.norm(b - a))) , endpoint=False) for a, b in zip(p[:-1], p[1:])] + [p[-1:]]); moved = {}; tight = {}
for turn_ in range(3):
    for i, l in enumerate(lanes):
        o = [ds(lanes[j]["p"]) for j in E[l["edge"]]["lanes"] if j != i]
        l["p"], moved[i], tight[i] = seat(base_p[i], np.concatenate(o) if o else np.zeros((0, 2)))
print("voies recalées :", sum(v > .3 for v in moved.values()), "| passage de moins de 1,7 m :", sum(v < .85 for v in tight.values()), "| décalage max %.1f m" % max(moved.values()))


def tang(p, end):
    d = p[-1] - p[-2] if end else p[1] - p[0]
    return d / (np.linalg.norm(d) + 1e-9)


SIG = {s["node"] for s in S["signals"]}
turns = {}
for n, ins in ends.items():
    outs = starts.get(n, [])
    for a in ins:
        pa = lanes[a]["p"]; ta = tang(pa, True); sib = [q for q in ins if lanes[q]["edge"] == lanes[a]["edge"]]; ka = sib.index(a)
        cand = {}
        for b in outs: cand.setdefault(lanes[b]["edge"], []).append(b)
        for ed, bl in cand.items():
            if ed == lanes[a]["edge"] and len(cand) > 1: continue          # demi-tour seulement en impasse
            b = bl[min(ka, len(bl) - 1)] if len(sib) > 1 or len(bl) == 1 else bl[0]
            pb = lanes[b]["p"]; tb = tang(pb, False); d = np.linalg.norm(pb[0] - pa[-1])
            c = float(ta[0] * tb[1] - ta[1] * tb[0]); dot = float(ta @ tb)
            if dot < -.86 and ed != lanes[a]["edge"]: continue               # épingle impossible
            k = d * (.40 if abs(c) > .3 else .33) if ed != lanes[a]["edge"] else max(3.5, d)
            t = np.linspace(0, 1, 4 if d < 3 else 9)[:, None]; P0, P1, P2, P3 = pa[-1], pa[-1] + ta * k, pb[0] - tb * k, pb[0]
            pts = (1 - t) ** 3 * P0 + 3 * (1 - t) ** 2 * t * P1 + 3 * (1 - t) * t ** 2 * P2 + t ** 3 * P3
            q = len(lanes); v = lanes[a]["v"] * (1.0 if dot > .9 else .62 if dot > .5 else .42)
            lanes.append(dict(p=pts, next=[b], v=max(2.6, v), node=n, frm=n, edge=-1, kind=1, turn=0 if dot > .8 else (1 if c > 0 else 2), src=a)); lanes[a]["next"].append(q)
            turns.setdefault(n, []).append(q)
            if mm(DH, pts[:, 0], pts[:, 1]).min() < 1.0: lanes[q]["p"] = seat(pts, np.zeros((0, 2)), .5, True)[0]
# conflits entre trajectoires d'un même carrefour
conf = {}
for n, ts in turns.items():
    if len(node_e[n]) < 3: continue
    G = [LineString(lanes[t]["p"]).buffer(1.05, cap_style="flat") for t in ts]
    for a in range(len(ts)):
        for b in range(a + 1, len(ts)):
            if lanes[ts[a]]["src"] != lanes[ts[b]]["src"] and G[a].intersects(G[b]): conf.setdefault(ts[a], []).append(ts[b]); conf.setdefault(ts[b], []).append(ts[a])
RANK = dict(primary=3, secondary=3, tertiary=2, residential=1, unclassified=1, living_street=0)
nodes = sorted({n for n in list(ends) + list(starts)}); nid = {n: i for i, n in enumerate(nodes)}
# phases de feux : deux groupes de branches par orientation
phase = {}
for n in SIG:
    base = None
    for i in node_e[n]:
        e = E[i]; c = np.array(e["line"].coords); d = (c[min(1, len(c) - 1)] - c[0]) if e["a"] == n else (c[-1] - c[-2]); a = np.arctan2(d[1], d[0]) % np.pi
        if base is None: base = a
        k = 0 if min(abs(a - base), np.pi - abs(a - base)) < np.pi / 4 else 1
        for q in e["lanes"]:
            if lanes[q]["node"] == n: phase[q] = k

# ---------- trottoirs ----------
blocked = (BID > 0) | ~np.isin(PUB, (2, 3))
sol = np.zeros_like(blocked)
for x, y, r, h in S["solids"]:
    c, w = int((x - MX0) / RES), int((MY1 - y) / RES); k = int(np.ceil(r / RES)) + 1
    if k < c < MW - k and k < w < MH - k:
        yy, xx = np.ogrid[-k:k + 1, -k:k + 1]; sol[w - k:w + k + 1, c - k:c + k + 1] |= xx * xx + yy * yy <= (r / RES + .2) ** 2
for kd, x, y, z, rot, sd in S["items"]:
    if kd in ("stall_mat", "stall_craft"):
        c, w = int((x - MX0) / RES), int((MY1 - y) / RES); sol[max(0, w - 2):w + 3, max(0, c - 2):c + 3] = True
DT = nd.distance_transform_edt(~(blocked | sol)) * RES
pn, plinks = [], []          # noeuds piétons, liaisons (a, b, points, type)
corner = {}


def pnode(p):
    pn.append(p); return len(pn) - 1


tot = ok = 0
for i, e in enumerate(E):
    ra, rb = radius(e["a"], i), radius(e["b"], i); L = e["line"].length; w = e["width"]
    core = substring(e["line"], min(ra + 1.2, L * .45), max(L - rb - 1.2, L * .55))
    if core.geom_type != "LineString" or core.length < 1: continue
    for sd in (1, -1):          # 1 droite, -1 gauche dans le sens de l'arête
        n = max(2, int(core.length / 2.5) + 1); s = np.linspace(0, core.length, n); base = np.array([core.interpolate(x).coords[0] for x in s]); t = np.gradient(base, axis=0); t /= np.linalg.norm(t, axis=1, keepdims=True) + 1e-9; nr = np.stack([t[:, 1], -t[:, 0]], -1) * sd
        D = np.arange(.7, 5.0, .3); cost = np.empty((n, len(D)))
        for k, d in enumerate(D):
            p = base + nr * (w / 2 + d); c = look(DT, p[:, 0], p[:, 1]); cost[:, k] = np.where(c < .32, 40, 3.2 * (1.3 - np.minimum(c, 1.3))) + .12 * abs(d - 1.6)
        # chemin le plus dégagé, sans zigzag
        best = cost[0].copy(); back = np.zeros((n, len(D)), int); tr = 1.6 * np.abs(D[:, None] - D[None, :])
        for k in range(1, n):
            m = best[:, None] + tr; back[k] = m.argmin(0); best = m.min(0) + cost[k]
        j = int(best.argmin()); path = [j]
        for k in range(n - 1, 0, -1): j = back[k][j]; path.append(j)
        path = path[::-1]; d = nd.gaussian_filter1d(D[path], .8, mode="nearest"); P = base + nr * (w / 2 + d[:, None]); cl = look(DT, P[:, 0], P[:, 1]); tot += core.length
        a, b = pnode(P[0]), pnode(P[-1]); corner[(e["a"], i, sd)] = a; corner[(e["b"], i, sd)] = b
        bad = (cost[np.arange(n), path] > 30).mean()
        if bad < .12: plinks.append((a, b, P, 0)); ok += core.length
print("trottoirs praticables %.0f %%" % (100 * ok / tot))
for n, es in node_e.items():
    if n not in Z["nodes"]: continue
    c = np.array(Z["nodes"][n]); arms = []
    for i in es:
        e = E[i]; p = np.array((e["line"].interpolate(min(8, e["line"].length * .5)) if e["a"] == n else e["line"].interpolate(max(e["line"].length - 8, e["line"].length * .5))).coords[0]); arms.append((np.arctan2(*(p - c)[::-1]), i, e["a"] == n))
    arms.sort(); k = len(arms)
    for q in range(k):
        a, i, out = arms[q]; _, j, out2 = arms[(q + 1) % k]
        # en tournant dans le sens direct : côté gauche de la branche i, puis côté droit de la branche suivante
        u = corner.get((n, i, -1 if out else 1)); v = corner.get((n, j, 1 if out2 else -1))
        if u is None or v is None or u == v: continue
        A, B = pn[u], pn[v]; d = np.linalg.norm(B - A)
        if d < 26:
            m = max(2, int(d / 1.2) + 1); P = A + (B - A) * np.linspace(0, 1, m)[:, None]; g = look(PUB, P[:, 0], P[:, 1]); bl = look(BID, P[:, 0], P[:, 1]) > 0
            if bl.any():          # contourne l'angle du bâtiment
                mid = (A + B) / 2; dr = c - mid; dr /= np.linalg.norm(dr) + 1e-9
                for h in np.arange(.5, 7, .5):
                    M = mid + dr * h; P = np.concatenate([A + (M - A) * np.linspace(0, 1, m)[:, None], M + (B - M) * np.linspace(0, 1, m)[1:, None]])
                    if not (look(BID, P[:, 0], P[:, 1]) > 0).any(): break
                else: continue
            plinks.append((u, v, P, 2 if (look(PUB, P[:, 0], P[:, 1]) == 1).mean() > .35 else 0))
    if k >= 3 or k == 1:
        for a, i, out in arms:          # traversées au droit du carrefour
            u, v = corner.get((n, i, 1)), corner.get((n, i, -1))
            if u is None or v is None: continue
            A, B = pn[u], pn[v]; d = np.linalg.norm(B - A)
            if d < 24 and (look(BID, *((A + (B - A) * np.linspace(0, 1, 20)[:, None]).T)) == 0).all(): m = max(3, int(d / .9) + 1); plinks.append((u, v, A + (B - A) * np.linspace(0, 1, m)[:, None], 1))
# places et jardins : maille de cheminements dégagés, reliée aux trottoirs
rp = rng("places"); open_ = np.argwhere((PUB == 3) & (DT > .8)); rp.shuffle(open_); keep = []
for w_, c_ in open_[:60000]:
    q = np.array([MX0 + (c_ + .5) * RES, MY1 - (w_ + .5) * RES])
    if keep and np.min(np.hypot(*(np.array(keep) - q).T)) < 7.5: continue
    keep.append(q)
clear = lambda A, B, m, k=.4: (lambda P: (look(DT, P[:, 0], P[:, 1]) > k).mean() >= m)(A + (B - A) * np.linspace(0, 1, max(3, int(np.linalg.norm(B - A) / .4)))[:, None])
seg_ = lambda A, B: A + (B - A) * np.linspace(0, 1, max(2, int(np.linalg.norm(B - A) / 2) + 1))[:, None]
side = np.array(pn); base_n = len(pn); ids = [pnode(q) for q in keep]; nb = 0
for a, q in zip(ids, keep):
    d = np.hypot(*(np.array(keep) - q).T); o = [j for j in np.argsort(d)[1:8] if d[j] < 13]; k = 0
    for j in o:
        if k >= 4: break
        if clear(q, keep[j], 1.0):
            k += 1
            if ids[j] > a: plinks.append((a, ids[j], seg_(q, keep[j]), 3)); nb += 1
    d = np.hypot(*(side - q).T)
    for j in np.argsort(d)[:3]:
        if d[j] < 14 and clear(q, side[j], .9, .3): plinks.append((a, int(j), seg_(q, side[j]), 3)); nb += 1; break
print("places :", len(keep), "points,", nb, "liaisons")
# halle du marché Kermel : deux allées circulaires, quatre portes, puis la cour jusqu'aux trottoirs
yy, xx = np.mgrid[0:MH, 0:MW]; QX, QY = MX0 + (xx + .5) * RES - HA.KC[0], MY1 - (yy + .5) * RES - HA.KC[1]; rr = np.hypot(QX, QY); hall = rr < HA.AP - .7
for i in HA.DOORS: d = HA.way(i); u, v = QX * d[0] + QY * d[1], np.abs(QX * d[1] - QY * d[0]); hall |= (u > HA.AP - 1) & (u < HA.EDGE + 4) & (v < 1.9)
DH2 = nd.distance_transform_edt((hall | (((BID == 0) & np.isin(PUB, (2, 3, 5))) & (rr > HA.AP + .5))) & ~sol) * RES; wide = lambda A, B, k: (look(DH2, *(A + (B - A) * np.linspace(0, 1, 60)[:, None]).T) > k).all(); H0 = len(plinks)
out_, in_ = [pnode(HA.KC + 15.4 * HA.way(i)) for i in range(16)], [pnode(HA.KC + 7.1 * HA.way(i)) for i in range(0, 16, 2)]
for i in range(16): plinks.append((out_[i], out_[(i + 1) % 16], seg_(pn[out_[i]], pn[out_[(i + 1) % 16]]), 3))
for i in range(8): plinks.append((in_[i], in_[(i + 1) % 8], seg_(pn[in_[i]], pn[in_[(i + 1) % 8]]), 3))
gates = 0
for i in HA.DOORS:
    plinks.append((out_[i], in_[i // 2], seg_(pn[out_[i]], pn[in_[i // 2]]), 3)); foot = HA.KC + HA.way(i) * (HA.EDGE + HA.stairs(i)[1] + .8); f = pnode(foot); m = 12; plinks.append((out_[i], f, pn[out_[i]] + (foot - pn[out_[i]]) * np.linspace(0, 1, m)[:, None], 3)); d = np.hypot(*(side - foot).T)
    for j in [j for j in np.argsort(d)[:40] if d[j] < 34 and wide(foot, side[j], .45)][:2]: plinks.append((f, int(j), seg_(foot, side[j]), 3)); gates += 1
inside = {id(l) for l in plinks[H0:]}
print("halle Kermel : dégagement mini %.2f m" % min(float(look(DH2, *np.array(l[2]).T).min()) for l in plinks[H0:]), "|", gates, "accès depuis les trottoirs")
# garde le réseau piéton connecté principal
par = list(range(len(pn)))


def find(a):
    while par[a] != a: par[a] = par[par[a]]; a = par[a]
    return a


for a, b, _, _ in plinks: par[find(a)] = find(b)
root = np.array([find(i) for i in range(len(pn))]); u, c = np.unique(root, return_counts=True); main = u[c.argmax()]
plinks = [l for l in plinks if root[l[0]] == main]; used = sorted({x for l in plinks for x in l[:2]}); re = {x: i for i, x in enumerate(used)}


def ph(P):
    g = look(PUB, P[:, 0], P[:, 1]); o = np.where(np.isin(g, (2, 3)), SIDEWALK_H, np.where(g == 4, .22, 0.0))
    for i in np.flatnonzero(np.hypot(*(P - HA.KC).T) < 34): h = float(height(*P[i])); o[i] = HA.level(*P[i], h + (.1 if g[i] == 5 else o[i])) - h
    return o


def room(P, k, dt=DT):
    """Place libre de chaque côté du cheminement (gauche, droite), en mètres."""
    if k in (1, 2): return [.9, .9] * len(P)
    t = np.gradient(P, axis=0); t /= np.linalg.norm(t, axis=1, keepdims=True) + 1e-9; o = []
    for sg in (-1, 1):
        n = np.stack([t[:, 1], -t[:, 0]], -1) * sg; f = np.zeros(len(P)); live = np.ones(len(P), bool)
        for d in np.arange(.15, 1.65, .15): q = P + n * d; live &= look(dt, q[:, 0], q[:, 1]) > .34; f[live] = d
        o.append(nd.minimum_filter1d(f, 3, mode="nearest"))
    return np.round(np.stack(o, 1), 2).ravel().tolist()


SPOT = ("bench", "stall_fruit", "stall_cloth", "stall_mat", "cafe_cart", "kiosk", "parasol_table", "bus_shelter")
KIND = {**{k: i for i, k in enumerate(SPOT)}, "stall_craft": 3, "cantine": 9}          # numéros de l'énumération de crowd.gd (8 : groupes)


def r2(a): return np.round(np.asarray(a, float), 2).ravel().tolist()


out = dict(
    lanes=[dict(p=r2(xyz(l["p"])), n=l["next"], v=round(l["v"], 1), k=l["kind"], nd=nid[l["node"]], e=l["edge"], t=l.get("turn", 0), c=conf.get(i, []), ph=phase.get(i, -1), r=RANK.get(E[l["edge"]]["cls"], 1) if l["edge"] >= 0 else 0, x=int(mm(DH, *ds(l["p"]).T).min() < .8)) for i, l in enumerate(lanes)],
    nodes=[dict(p=r2(xyz(Z["nodes"][n]))[:3], d=len(node_e[n]), s=int(n in SIG)) for n in nodes],
    edges=[dict(a=nid[e["a"]], b=nid[e["b"]], p=r2(np.array(e["line"].coords)), n=e["name"] or "", w=round(e["width"], 1), o=int(e["oneway"]), r=RANK.get(e["cls"], 1)) for e in E],
    ped=dict(nodes=[r2(np.append(xyz(pn[x])[0][:1], [xyz(pn[x])[0][1] + float(ph(np.array([pn[x]]))[0]), xyz(pn[x])[0][2]])) for x in used], links=[dict(a=re[l[0]], b=re[l[1]], p=r2(xyz(l[2], ph(l[2]))), k=l[3], f=room(l[2], l[3], DH2 if id(l) in inside else DT)) for l in plinks]),
    spots=[[KIND[kd], round(float(x), 2), round(float(z), 2), round(-float(y), 2), round(float(rot), 3)] for kd, x, y, z, rot, sd in S["items"] if kd in KIND],
    signals=[dict(p=[round(s["x"], 2), round(s["z"], 2), round(-s["y"], 2)], r=round(s["rot"], 3), nd=nid.get(s["node"], -1), ph=-1) for s in S["signals"]],
    stops=[dict(p=[round(s["x"], 2), round(s["z"], 2), round(-s["y"], 2)], n=s["name"]) for s in S["stops"]])
# phase de chaque poteau : celle de la file la plus proche qui arrive au même noeud
for s, o in zip(S["signals"], out["signals"]):
    c = [(np.hypot(*(lanes[q]["p"][-1] - (s["x"], s["y"]))), phase[q]) for q in ends.get(s["node"], []) if q in phase]; o["ph"] = min(c)[1] if c else 0
json.dump(out, open(f"{OUT}/graph.json", "w"), separators=(",", ":"))
dead = [i for i, l in enumerate(lanes) if not l["next"]]
print("voies où une voiture ne passe pas :", sum(l["x"] for l in out["lanes"]))
print("files", sum(l["kind"] == 0 for l in lanes), "virages", sum(l["kind"] == 1 for l in lanes), "sans suite", len(dead), "| noeuds", len(nodes), "| piétons : noeuds", len(used), "liaisons", len(plinks), "dont traversées", sum(l[3] == 1 for l in plinks))
import os; print("graph.json", os.path.getsize(f"{OUT}/graph.json") // 1024, "Ko")
