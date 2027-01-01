"""Trajets des trains du TER et des bus du BRT, avec leurs arrêts."""
from base import *
from scipy.spatial import cKDTree
TER = [("Dakar", -177, 731), ("Colobane", -1025, 3437), ("Hann", 34, 5833), ("Dalifort", 1456, 7163), ("Baux Maraîchers", 3121, 7750), ("Pikine", 4416, 8860), ("Thiaroye", 5654, 9833), ("Yeumbeul", 8224, 10486),
       ("Keur Mbaye Fall - Mbao", 12789, 8132), ("PNR", 15992, 5785), ("Rufisque", 17486, 4972), ("Bargny", 21861, 2960), ("Diamniadio", 25193, 4907)]
BRT = ["Petersen - Papa Guèye Fall", "Grande Mosquée", "Place de la Nation", "Dial Diop", "Grand Dakar", "Liberté 1", "Sacré Cœur", "Liberté 5", "Liberté 6", "Khar Yalla 1", "Khar Yalla 2", "Scat Urbam", "Cardinal Hyacinthe Thiandoum", "Grand Médine",
       "Police des Parcelles", "Croisement 22", "Parcelles", "Ndingala", "Golf Sud", "Dalal Jamm", "Fith Mith", "Golf Nord", "Gueule Tapée", "Préfecture de Guédiawaye"]          # noms relevés dans les données


def resample(p, d=8.0):
    s = np.r_[0, np.cumsum(np.hypot(*np.diff(p[:, :2], axis=0).T))]; q = np.arange(0, s[-1], d); return np.stack([np.interp(q, s, p[:, k]) for k in range(p.shape[1])], 1)


def rails(R):
    E, P, up, base = R["E"], R["P"], R["up"], R["base"]; adj = {}
    for i, (a, b, k, f, w, n, l, lv) in enumerate(E):
        if k == 12: L = float(np.hypot(*np.diff(l, axis=0).T).sum()); adj.setdefault(a, []).append((b, L, i, 1)); adj.setdefault(b, []).append((a, L, i, -1))
    ids = np.array(sorted(adj)); pos = P[ids]; tn = {v for k, v in R["names"].items() if "TER" in k}
    # petits trous entre deux tronçons : on les relie
    T = cKDTree(pos)
    for a, b in T.query_pairs(120.0):
        d = float(np.hypot(*(pos[a] - pos[b]))) * 2.5 + 6.0; adj[ids[a]].append((ids[b], d, -1, 1)); adj[ids[b]].append((ids[a], d, -1, 1))
    cost = lambda L, i: L * (1.0 if i < 0 or E[i][5] in tn else 1.8)
    way = [int(ids[T.query(p[1:])[1]]) for p in TER]; pts = []; short = 0
    for s, e in zip(way, way[1:]):
        D = {s: 0}; pv = {}; q = [(0, s)]
        while q:
            d, x = heapq.heappop(q)
            if x == e: break
            if d > D[x]: continue
            for o, L, i, sg in adj[x]:
                v = d + cost(L, i)
                if v < D.get(o, 1e18): D[o] = v; pv[o] = (x, i, sg); heapq.heappush(q, (v, o))
        if e not in D: print("pas de chemin", s, e); pts += [(*P[s], up[s]), (*P[e], up[e])]; continue
        r = []; x = e
        while x != s: p, i, sg = pv[x]; r.append((i, sg, p, x)); x = p
        for i, sg, p, x in r[::-1]:
            if i < 0: continue
            l = E[i][6][::sg]; z = np.linspace(up[E[i][0]], up[E[i][1]], len(l))[::sg]; pts += [(*a, b) for a, b in zip(l, z)]
    p = resample(np.array(pts)); p = nd.gaussian_filter1d(p, 2.0, axis=0, mode="nearest"); return p


def stops(path, pos):
    return [int(np.argmin(np.hypot(*(path[:, :2] - p).T))) for p in pos]


def normal(p):
    t = np.gradient(p[:, :2], axis=0); t /= np.hypot(*t.T)[:, None] + 1e-9; return np.stack([t[:, 1], -t[:, 0]], 1)          # à droite du sens de marche


def middle(p, R):
    """Ramène le tracé entre les deux voies parallèles relevées."""
    S = []
    for a, b, k, f, w, n, l, lv in R["E"]:
        if k == 12:
            for u, v in zip(l, l[1:]): m = max(1, int(np.hypot(*(v - u)) / 3)); S.append(u + (v - u) * np.arange(m)[:, None] / m)
    S = np.concatenate(S); T = cKDTree(S); n = normal(p); o = np.zeros(len(p))
    for i, q in enumerate(p[:, :2]): d = (S[T.query_ball_point(q, 7.0)] - q) @ n[i]; o[i] = (d.min() + d.max()) / 2 if len(d) else 0
    o = nd.gaussian_filter1d(nd.median_filter(o, 41, mode="nearest"), 14, mode="nearest"); p = p.copy(); p[:, :2] += n * o[:, None]; return p


def crossings(p, R):
    """Morceaux de la ligne où passe une rue : pas de bordure à ces endroits."""
    L = shapely.LineString(p[:, :2]); bad = np.zeros(len(p), bool); g = []
    for a, b, k, f, w, n, l, lv in R["E"]:
        if k > 8 or (len(l) > 1 and not L.intersects(shapely.LineString(l))): continue
        q = L.intersection(shapely.LineString(l)); u = l[-1] - l[0]
        for z in shapely.get_parts(q):
            if z.geom_type == "Point": g.append((L.project(z), w))
    for s, w in g: bad |= np.abs(np.arange(len(p)) * 8.0 - s) < w / 2 + 6
    return bad


def main():
    R = pickle.load(open(f"{SRC}/routes.pkl", "rb")); t = middle(rails(R), R); b = resample(R["brt"]); o = []
    for p, pos, nm in ((t, [s[1:] for s in TER], [s[0] for s in TER]), (b, R["stations"], BRT)):
        k = stops(p, pos); n = normal(p); z = np.max([height(*(p[:, :2] + n * g).T) for g in ((-4, 0, 4) if p is t else (-3, 0, 3))], 0)
        if p is t: z = np.maximum(nd.gaussian_filter1d(z, 9, mode="nearest"), nd.gaussian_filter1d(z, 2, mode="nearest") - .2)
        else: z = nd.gaussian_filter1d(z, 2, mode="nearest")
        y = z + p[:, 2]; y = nd.gaussian_filter1d(y, 5 if p is t else 1.5, mode="nearest") if p is t else y; bad = crossings(p, R) if p is b else np.zeros(len(p), bool)
        o.append(dict(p=np.column_stack([p[:, 0], p[:, 1], y]), up=p[:, 2], stop=k, names=nm, trous=np.flatnonzero(bad).tolist())); print(round(len(p) * 8 / 1000, 1), "km ; écart max d'un arrêt", max(round(float(np.hypot(*(p[i, :2] - q)))) for i, q in zip(k, pos)), "pente max", round(np.abs(np.diff(y)).max() / 8, 3), "trous", bad.sum())
    pickle.dump(o, open(f"{SRC}/lignes.pkl", "wb")); return o


if __name__ == "__main__": main()
