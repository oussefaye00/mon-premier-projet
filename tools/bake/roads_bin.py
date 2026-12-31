"""Réseau routier et piéton prêt pour le moteur : tableaux compacts, passages piétons reliés aux voies, arrêts, noms de rues.
Usage : python roads_bin.py <graph.json> <sortie.dkc>"""
import json, struct, sys
import numpy as np
from scipy.spatial import cKDTree

g = json.load(open(sys.argv[1])); L = g["lanes"]; n = len(L); P = [np.array(l["p"], float).reshape(-1, 3) for l in L]; A = {}


def trim(p, d, end):
    """Raccourcit une ligne de d mètres, au début ou à la fin."""
    q = p[::-1] if end else p; s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]); k = int(np.searchsorted(s, d, "right")); t = (d - s[k - 1]) / (s[k] - s[k - 1]); q = np.vstack([q[k - 1] + (q[k] - q[k - 1]) * t, q[k:]]); return q[::-1] if end else q


# continuité : là où la rue change de largeur, le raccord d'une voie à la suivante est un S doux, pas un pas de côté
came = {}
for i, l in enumerate(L):
    for j in l["n"]: came.setdefault(j, []).append(i)
size = lambda p: float(np.linalg.norm(np.diff(p, axis=0), axis=1).sum()); aim = lambda p, e: (lambda v: v / (np.linalg.norm(v) + 1e-9))((p[-1] - p[max(0, len(p) - 3)] if e else p[min(2, len(p) - 1)] - p[0]) * [1, 0, 1]); soft = 0
for t, l in enumerate(L):
    if l["k"] != 1 or len(l["n"]) != 1 or len(came.get(t, [])) != 1: continue
    a, b = came[t][0], l["n"][0]; da, db = aim(P[a], 1), aim(P[b], 0); v = P[b][0] - P[a][-1]; lat = abs(da[0] * v[2] - da[2] * v[0]); fw = float(da @ v)
    if da @ db < .7 or lat < .35 or fw > max(3.0, lat * 3) or fw < -1: continue
    need = max(4.0, lat * 4.5) - fw; ca = min(need * (.5 if len(came[b]) == 1 else 1), size(P[a]) * .45) if len(L[a]["n"]) == 1 else 0; cb = min(need - ca, size(P[b]) * .45) if len(came[b]) == 1 else 0
    if ca + cb < 1: continue
    if ca > .1: P[a] = trim(P[a], ca, True)
    if cb > .1: P[b] = trim(P[b], cb, False)
    p, q = P[a][-1], P[b][0]; m = np.linalg.norm(q - p) * .9; u = np.linspace(0, 1, 9)[:, None]; P[t] = (2 * u ** 3 - 3 * u ** 2 + 1) * p + (u ** 3 - 2 * u ** 2 + u) * m * da + (-2 * u ** 3 + 3 * u ** 2) * q + (u ** 3 - u ** 2) * m * db; P[t][:, 1] = p[1] + (q[1] - p[1]) * u[:, 0]; soft += 1
print("raccords adoucis :", soft)
csr = lambda ls: (np.concatenate([[0], np.cumsum([len(x) for x in ls])]).astype("i4"), np.array([y for x in ls for y in x], "i4"))


def lines(key, Q):
    ac = [np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]) for p in Q]; A[key + "_first"] = np.concatenate([[0], np.cumsum([len(p) for p in Q])]).astype("i4"); A[key + "_pts"] = np.concatenate(Q).astype("f4"); A[key + "_acc"] = np.concatenate(ac).astype("f4"); A[key + "_len"] = np.array([a[-1] for a in ac], "f4"); return ac


ac = lines("lane", P); A["speed"] = np.array([l["v"] for l in L], "f4"); A["kind"] = np.array([l["k"] for l in L], "i4"); A["turn"] = np.array([l["t"] for l in L], "i4"); A["rank"] = np.array([l["r"] for l in L], "i4"); A["node"] = np.array([l["nd"] for l in L], "i4"); A["phase"] = np.array([l["ph"] for l in L], "i4")
# deux mouvements venus de voies différentes et débouchant dans la même voie s'excluent toujours
src, dst = {}, {}
for i, l in enumerate(L):
    for j in l["n"]:
        if L[j]["k"] == 1: src.setdefault(j, set()).add(i)
        elif l["k"] == 1: dst.setdefault(j, []).append(i)
for v in dst.values():
    for a in v:
        for b in v:
            if a != b and src.get(a) != src.get(b) and b not in L[a]["c"]: L[a]["c"] = list(L[a]["c"]) + [b]
# deux mouvements partis côte à côte et qui se frôlent à moins d'une largeur de voiture s'excluent aussi
mv = [i for i, l in enumerate(L) if l["k"] == 1]; pts = {}
for i in mv:
    q = P[i][:, [0, 2]]; c = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]); u = np.linspace(0, c[-1], max(2, int(c[-1] / .6) + 1)); pts[i] = np.stack([np.interp(u, c, q[:, 0]), np.interp(u, c, q[:, 1])], 1)
KM = cKDTree(np.array([pts[i].mean(0) for i in mv])); more = 0
for x, i in enumerate(mv):
    for y in KM.query_ball_point(pts[i].mean(0), 22.0):
        j = mv[y]
        if j <= i or src.get(i, set()) & src.get(j, set()) or j in L[i]["c"]: continue
        if np.linalg.norm(pts[i][0] - pts[j][0]) < 4.6 and np.linalg.norm(pts[i][:, None] - pts[j][None], axis=2).min() < 1.72: L[i]["c"] = list(L[i]["c"]) + [j]; L[j]["c"] = list(L[j]["c"]) + [i]; more += 1
print("exclusions ajoutées pour virages trop proches :", more)
A["next_first"], A["next_id"] = csr([l["n"] for l in L]); A["conf_first"], A["conf_id"] = csr([l["c"] for l in L])
# rang d'un virage = rang de la voie d'où l'on vient (priorité)
prev = {}
for i, l in enumerate(L):
    for j in l["n"]: prev.setdefault(j, i)
for i, l in enumerate(L):
    if l["k"] == 1 and i in prev: A["rank"][i] = L[prev[i]]["r"]
# voies ouvertes à la circulation automatique : on retire celles où deux véhicules ne peuvent pas se croiser
lanes = [i for i, l in enumerate(L) if l["k"] == 0]; smp = {i: P[i][:, [0, 2]] for i in lanes}


def dense(q, st=1.0):
    d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]); t = np.linspace(0, d[-1], max(2, int(d[-1] / st) + 1)); return np.stack([np.interp(t, d, q[:, 0]), np.interp(t, d, q[:, 1])], 1)


dn = {i: dense(q) for i, q in smp.items()}; own = np.concatenate([np.full(len(dn[i]), i) for i in lanes]); T0 = cKDTree(np.concatenate([dn[i] for i in lanes])); pair = {}
for i in lanes:
    q = dn[i]; m = len(q); trim = q[2:-2] if m > 8 else q
    for hits in T0.query_ball_point(trim, 2.25):
        for j in {int(own[h]) for h in hits}:
            if j != i: pair[(i, j)] = pair.get((i, j), 0) + 1
bad = {}
for (i, j), c in pair.items():
    if c >= 4: bad.setdefault(i, set()).add(j); bad.setdefault(j, set()).add(i)
closed = {i for i in lanes if L[i].get("x")}; wide = lambda i: (L[i]["r"], sum(1 for j in lanes if j != i and L[j]["e"] == L[i]["e"] and L[j]["e"] >= 0 and j not in closed) > 0, len(dn[i]))
while True:
    c = {i: [j for j in v if j not in closed] for i, v in bad.items() if i not in closed}; c = {i: v for i, v in c.items() if v}
    if not c: break
    closed.add(max(c, key=lambda i: (len(c[i]) > 1, -L[i]["r"], wide(i)[1], -len(dn[i]))))
had = {i: bool(L[i]["n"]) for i in lanes}; alive = lambda: {i for i in lanes if i not in closed}
nx = {i: list(l["n"]) for i, l in enumerate(L)}


def pin(i, t):
    """Virage plus serré que ce qu'une voiture peut faire : rayon moyen = longueur / angle."""
    if L[t]["k"] == 0 or not L[t]["n"]: return False
    u = P[i][-1, [0, 2]] - P[i][-2, [0, 2]]; v = P[L[t]["n"][0]][1, [0, 2]] - P[L[t]["n"][0]][0, [0, 2]]
    a = abs(np.arctan2(u[0] * v[1] - u[1] * v[0], u @ v)); r = np.linalg.norm(np.diff(P[t][:, [0, 2]], axis=0), axis=1).sum() / max(a, 1e-3)
    return (a > 1.75 and r < 3.6) or (a > .9 and r < 2.4)


cut = 0
for i in nx:                                                     # un virage qui accroche un mur, ou trop serré, n'est pas emprunté s'il y en a un autre
    for no in (lambda t: L[t]["k"] == 1 and L[t].get("x"), lambda t: pin(i, t)):
        k = [t for t in nx[i] if not no(t)]
        if k: cut += len(nx[i]) - len(k); nx[i] = k
print("virages retirés (mur ou épingle) :", cut)
while True:                                                     # referme les impasses ainsi créées
    n0 = len(closed), sum(map(len, nx.values()))
    for i, l in enumerate(L):
        nx[i] = [t for t in nx[i] if (t not in closed) and (L[t]["k"] == 0 or nx[t])]
    for i in alive():
        if had[i] and not nx[i]: closed.add(i)
    if (len(closed), sum(map(len, nx.values()))) == n0: break
for i, l in enumerate(L):
    if i in closed: nx[i] = []
km = lambda s: sum(len(dn[i]) for i in s) / 1000
A["open"] = np.array([0 if (l["k"] == 0 and i in closed) else 1 for i, l in enumerate(L)], "i4"); A["next_first"], A["next_id"] = csr([nx[i] for i in range(n)]); print("voies fermées à la circulation automatique :", len(closed), "soit %.1f km sur %.1f" % (km(closed), km(lanes)))
# passages piétons : où chaque voie les croise
K = g["ped"]["links"]; Q = [np.array(k["p"], float).reshape(-1, 3) for k in K]; lines("ped", Q); A["ped_room"] = np.concatenate([np.array(k["f"], "f4") for k in K]).astype("f4"); A["ped_a"] = np.array([k["a"] for k in K], "i4"); A["ped_b"] = np.array([k["b"] for k in K], "i4"); A["ped_kind"] = np.array([k["k"] for k in K], "i4"); A["ped_pos"] = np.array(g["ped"]["nodes"], "f4"); adj = [[] for _ in g["ped"]["nodes"]]
for i, k in enumerate(K): adj[k["a"]].append(i); adj[k["b"]].append(i)
A["adj_first"], A["adj_id"] = csr(adj); hit = [[] for _ in L]
sx = [(i, j, p[j, [0, 2]], p[j + 1, [0, 2]]) for i, p in enumerate(P) for j in range(len(p) - 1)]; si = np.array([(a, b) for a, b, _, _ in sx]); s0 = np.array([c for *_, c, _ in sx]); s1 = np.array([d for *_, d in sx]); T = cKDTree((s0 + s1) / 2); hl = np.linalg.norm(s1 - s0, axis=1).max() / 2
for c, q in enumerate(Q):
    if K[c]["k"] == 0: continue
    for a, b in zip(q[:-1, [0, 2]], q[1:, [0, 2]]):
        d = b - a
        for t in T.query_ball_point((a + b) / 2, hl + np.linalg.norm(d) / 2 + .1):
            e = s1[t] - s0[t]; D = d[0] * e[1] - d[1] * e[0]
            if abs(D) < 1e-9: continue
            w = s0[t] - a; u = (w[0] * e[1] - w[1] * e[0]) / D; v = (w[0] * d[1] - w[1] * d[0]) / D
            if -.02 <= u <= 1.02 and 0 <= v <= 1: i, j = si[t]; hit[i].append((float(ac[i][j] + v * np.linalg.norm(e)), c))
hit = [sorted(h) for h in hit]; A["cross_first"] = np.concatenate([[0], np.cumsum([len(h) for h in hit])]).astype("i4"); A["cross_s"] = np.array([s for h in hit for s, _ in h], "f4"); A["cross_id"] = np.array([c for h in hit for _, c in h], "i4")
# arrêts : voie la plus proche dont le trottoir de droite porte l'arrêt
sl, ss, sp, sn = [], [], [], []
for s in g["stops"]:
    p = np.array(s["p"]); best = None
    for i, l in enumerate(L):
        if l["k"] or l["r"] < 2: continue
        q = P[i][:, [0, 2]]; e = np.diff(q, axis=0); m = np.maximum((e ** 2).sum(1), 1e-9); t = np.clip(((p[[0, 2]] - q[:-1]) * e).sum(1) / m, 0, 1); c = q[:-1] + t[:, None] * e; d = np.linalg.norm(p[[0, 2]] - c, axis=1); j = int(np.argmin(d)); o = p[[0, 2]] - c[j]; right = e[j][0] * o[1] - e[j][1] * o[0] > 0                       # x est, z sud : droite = produit positif
        if right and d[j] < 13 and (best is None or d[j] < best[0]): best = (d[j], i, float(ac[i][j] + t[j] * np.sqrt(m[j])))
    if best: m = A["lane_len"][best[1]]; sl.append(best[1]); ss.append(float(np.clip(best[2], min(13., m * .6), max(m - 3., m * .6)))); sp.append(s["p"]); sn.append(s["n"])
A["stop_lane"], A["stop_s"], A["stop_pos"] = np.array(sl, "i4"), np.array(ss, "f4"), np.array(sp, "f4")
# nom de rue de chaque voie
names = sorted({e["n"] for e in g["edges"] if e["n"]}); ix = {k: i for i, k in enumerate(names)}; pe, ne = [], []
for e in g["edges"]:
    q = np.array(e["p"]).reshape(-1, 2)
    for a, b in zip(q[:-1], q[1:]):
        for t in np.linspace(0, 1, max(2, int(np.linalg.norm(b - a) / 4))): pe.append(a + (b - a) * t); ne.append(ix.get(e["n"], -1))
KT = cKDTree(np.array(pe)); mid = np.array([p[len(p) // 2] for p in P]); d, j = KT.query(np.stack([mid[:, 0], -mid[:, 2]], 1)); A["name_id"] = np.where(d < 12, np.array(ne)[j], -1).astype("i4")
SP = g["spots"]; A["spot_kind"] = np.array([q[0] for q in SP], "i4"); A["spot_pos"] = np.array([q[1:4] for q in SP], "f4"); A["spot_rot"] = np.array([q[4] for q in SP], "f4")
S = g["signals"]; A["sig_pos"] = np.array([s["p"] for s in S], "f4"); A["sig_rot"] = np.array([s["r"] for s in S], "f4"); A["sig_node"] = np.array([s["nd"] for s in S], "i4"); A["sig_phase"] = np.array([s["ph"] for s in S], "i4"); A["node_pos"] = np.array([k["p"] for k in g["nodes"]], "f4")
head, blob = {"arrays": {}, "names": names, "stops": sn}, b""
for k, a in A.items(): b = np.ascontiguousarray(a).tobytes(); head["arrays"][k] = [len(blob), len(b), str(a.dtype), 3 if a.ndim > 1 else 1]; blob += b
h = json.dumps(head).encode(); h += b" " * (-len(h) % 4); open(sys.argv[2], "wb").write(b"DKC1" + struct.pack("<I", len(h)) + h + blob)
print("voies", n, "| passages croisés", len(A["cross_id"]), "| arrêts", len(sl), "/", len(g["stops"]), "| rues nommées", len(names), "| voies nommées", int((A["name_id"] >= 0).sum()))
