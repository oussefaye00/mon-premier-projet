"""Rues, rails et BRT : arêtes entre carrefours, largeurs, ponts et rampes."""
from base import *
from scipy.spatial import cKDTree

# classe : (numéro, largeur à double sens, largeur à sens unique)
CLS = dict(motorway=(0, 14, 11), trunk=(1, 13, 9), primary=(2, 11, 8), secondary=(3, 9.5, 7.5), tertiary=(4, 8, 6.5), unclassified=(5, 6.5, 5), residential=(6, 5.6, 4.6), living_street=(6, 5, 4.5),
           service=(7, 4.2, 3.6), track=(8, 3, 3), footway=(9, 2, 2), path=(9, 1.6, 1.6), pedestrian=(10, 6, 6), steps=(11, 2.4, 2.4), cycleway=(9, 2, 2), unknown=(7, 4, 4), rail=(12, 3.4, 3.4))
ONEWAY, BRIDGE, PAVED, TUNNEL, LINK, BUILD = 1, 2, 4, 8, 16, 32


def rules(v): return [] if v is None else list(v)


def span(r):
    b = r.get("between"); return (0.0, 1.0) if b is None else (float(b[0]), float(b[1]))


def make():
    t, g = load("transportation_segment"); E = []; nodes = {}; npos = []; names = {"": 0}

    def node(key, p):
        if key not in nodes: nodes[key] = len(npos); npos.append(p)
        return nodes[key]
    for i in range(len(t)):
        ln = g[i]; st, cl = t.subtype.iat[i], t["class"].iat[i]
        if st == "water" or ln.geom_type != "LineString" or ln.length < 1.5: continue
        if st == "rail":
            if cl == "monorail": continue                     # portiques du port, pas un train
            cl = "rail"
        if cl not in CLS: cl = "unknown"
        if t.subclass.iat[i] in ("crosswalk", "parking_aisle", "sidewalk"): continue
        k, w2, w1 = CLS[cl]; fl = 0
        for r in rules(t.access_restrictions.iat[i]):
            if r["access_type"] == "denied" and r.get("when") and r["when"].get("heading") == "backward" and r["when"].get("mode") is None: fl |= ONEWAY
        su = [r["value"] for r in rules(t.road_surface.iat[i])]; su = su[0] if su else None
        if su in ("paved", "paving_stones") or (su is None and k <= 4) or k in (10, 11): fl |= PAVED
        wr = [r["value"] for r in rules(t.width_rules.iat[i])]
        w = float(np.clip(wr[0], 2, 24)) if wr else (w1 if fl & ONEWAY else w2)
        br, tn = [], []
        for r in rules(t.road_flags.iat[i]) + rules(t.rail_flags.iat[i]):
            f = list(r["values"])
            if "is_bridge" in f: br.append((*span(r), 1))
            if "is_tunnel" in f: tn.append(span(r))
            if "is_link" in f: fl |= LINK; w = min(w, 6.0)
            if "is_under_construction" in f: fl |= BUILD
        for r in rules(t.level_rules.iat[i]):
            if r["value"] > 0: br.append((*span(r), int(r["value"])))
        nm = t.nom.iat[i] or ""; ni = names.setdefault(nm, len(names))
        L = ln.length; cs = sorted({round(float(c["at"]), 9): c["connector_id"] for c in t.connectors.iat[i]}.items()) if t.connectors.iat[i] is not None else []
        if not cs or cs[0][0] > 1e-6: cs.insert(0, (0.0, f"s{i}a"))
        if cs[-1][0] < 1 - 1e-6: cs.append((1.0, f"s{i}b"))
        cuts = {c[0]: c[1] for c in cs}
        for a, b, *_ in br + [(x, y) for x, y in tn]:
            for q in (a, b):
                if all(abs(q - c) * L > 6 for c in cuts): cuts[q] = f"s{i}_{q:.6f}"
        ks = sorted(cuts); full = []
        for a, b in zip(ks, ks[1:]):                          # un secteur se dessine seul : pas d'arête interminable
            n = max(1, int(np.ceil((b - a) * L / 190))); full += [(a + (b - a) * q / n, a + (b - a) * (q + 1) / n) for q in range(n)]
        for a, b in full:
            s = shapely.ops.substring(ln, a * L, b * L) if (a, b) != (0.0, 1.0) else ln
            if s.geom_type != "LineString" or s.length < .4: continue
            c = np.array(s.coords); na = node(cuts.get(a, f"m{i}_{a:.6f}"), c[0]); nb = node(cuts.get(b, f"m{i}_{b:.6f}"), c[-1]); m = (a + b) / 2
            f = fl; lv = max([x[2] for x in br if x[0] - 1e-6 <= m <= x[1] + 1e-6], default=0)
            if lv: f |= BRIDGE
            if any(x[0] <= m <= x[1] for x in tn): f |= TUNNEL
            E.append([na, nb, k, f, w, ni, c, lv])
    return E, np.array(npos), names


import shapely.ops


def lift(E, P):
    """Élévation des ponts et des rampes, propagée le long des rues jusqu'à revenir au sol."""
    adj = [[] for _ in P]; up = np.zeros(len(P)); base = height(P[:, 0], P[:, 1])
    for i, (a, b, k, f, w, n, c, lv) in enumerate(E):
        L = float(np.hypot(*np.diff(c, axis=0).T).sum()); da = (c[1] - c[0]) / (np.hypot(*(c[1] - c[0])) + 1e-9); db = (c[-2] - c[-1]) / (np.hypot(*(c[-2] - c[-1])) + 1e-9)
        adj[a].append((b, L, k, i, da)); adj[b].append((a, L, k, i, db))
    SL = {12: .022, 0: .045, 1: .05, 2: .055, 3: .06, 4: .07}; q = []
    top = np.zeros(len(P)); deck = np.zeros(len(P), bool)
    for a, b, k, f, w, n, c, lv in E:
        if f & BRIDGE:
            z = (6.2 if k <= 8 or k == 12 else 6.0) * max(lv, 1)
            L = float(np.hypot(*np.diff(c, axis=0).T).sum())
            if k != 12 and lv <= 1 and L < 14 and k > 1: z = 0.0                 # ponceau au-dessus d'un canal
            for x in (a, b): top[x] = max(top[x], z); deck[x] = True
    up[:] = top
    for x in np.flatnonzero(up > 0): heapq.heappush(q, (-up[x], x, -1, None))
    while q:
        h, x, _, _ = heapq.heappop(q); h = -h
        if h < up[x] - 1e-6: continue
        arr = [d for (o, L, k, i, d) in adj[x] if up[o] > up[x] + .01]
        for o, L, k, i, d in adj[x]:
            s = SL.get(k, .35 if k >= 9 else .10); v = h - s * L
            if arr and max(-float(np.dot(d, e)) for e in arr) < .5 and k > 4: s = .2; v = h - s * L
            if v > up[o] + .02 and v > 0: up[o] = v; heapq.heappush(q, (-v, o, k, d))
    return up, base


def brt(E, P, up):
    """Couloir du BRT : chemin par les grandes rues entre les vraies stations, ramené entre les deux chaussées."""
    q, g = load("base_infrastructure"); st = []
    for i in range(len(q)):
        tg = dict(q.source_tags.iat[i] or [])
        if tg.get("network") == "SunuBRT" and q["class"].iat[i] == "platform" and g[i].geom_type == "LineString": st.append(np.array(g[i].coords))
    c = np.array([s.mean(0) for s in st]); grp = []; used = set()
    for i in range(len(c)):
        if i in used: continue
        m = [j for j in range(len(c)) if j not in used and np.hypot(*(c[j] - c[i])) < 125]; used |= set(m); grp.append(c[m].mean(0))
    G = np.array(grp); order = [int(np.argmin(np.hypot(*(G - (-980, 800)).T)))]; left = set(range(len(G))) - set(order)
    while left:
        j = min(left, key=lambda k: np.hypot(*(G[k] - G[order[-1]]))); order.append(j); left.discard(j)
    G = G[order]; print("stations BRT dans les données :", len(G), G.round().astype(int).tolist())
    adj = {}
    for i, (a, b, k, f, w, n, l, lv) in enumerate(E):
        if k > 7: continue
        L = np.hypot(*np.diff(l, axis=0).T).sum() * {0: 1.6, 1: 1, 2: 1, 3: 1, 4: 1.25, 5: 2, 6: 3, 7: 2}[k]; adj.setdefault(a, []).append((b, L, i, 1)); adj.setdefault(b, []).append((a, L * (1.05 if f & ONEWAY else 1), i, -1))
    ids = np.array(sorted(x for x in adj if any(E[e[2]][2] <= 4 or E[e[2]][3] & BRIDGE for e in adj[x]))); tree = cKDTree(P[ids]); way = [int(ids[tree.query(p)[1]]) for p in G]
    path = []
    for s, e in zip(way, way[1:]):
        D = {s: 0}; pv = {}; q = [(0, s)]
        while q:
            d, x = heapq.heappop(q)
            if x == e: break
            if d > D[x]: continue
            for o, L, i, sg in adj.get(x, []):
                if d + L < D.get(o, 1e18): D[o] = d + L; pv[o] = (x, i, sg); heapq.heappush(q, (d + L, o))
        r = []; x = e
        while x != s: p, i, sg = pv[x]; r.append((i, sg)); x = p
        path += r[::-1]
    pts = [];
    for i, sg in path:
        l = E[i][6][::sg]; zz = np.linspace(up[E[i][0]], up[E[i][1]], len(l))[::sg]; pts += [(*p, z) for p, z in zip(l, zz)]
    pts = np.array(pts); i = 0; keep = []                    # coupe les boucles d'échangeur et les allers-retours
    while i < len(pts):
        keep.append(i); far = np.cumsum(np.r_[0, np.hypot(*np.diff(pts[i:i + 400, :2], axis=0).T)]); near = np.hypot(*(pts[i:i + 400, :2] - pts[i, :2]).T)
        j = np.flatnonzero((near < 32) & (far > 32 * 1.6 + near) & (far < 1600)); i = i + int(j[-1]) if len(j) else i + 1
    pts = pts[keep]; d = np.r_[0, np.cumsum(np.hypot(*np.diff(pts[:, :2], axis=0).T))]; s = np.arange(0, d[-1], 10.0); Q = np.stack([np.interp(s, d, pts[:, k]) for k in range(3)], 1)
    # autre chaussée de la même avenue : on vise le milieu
    S = np.concatenate([np.column_stack([np.linspace(l[a], l[a + 1], max(2, int(np.hypot(*(l[a + 1] - l[a])) / 5))), np.full((max(2, int(np.hypot(*(l[a + 1] - l[a])) / 5)), 2), (l[a + 1] - l[a]) / (np.hypot(*(l[a + 1] - l[a])) + 1e-9))]) for (_, _, k, f, w, _, l, _) in E if f & ONEWAY and k <= 4 for a in range(len(l) - 1)])
    T2 = cKDTree(S[:, :2]); tg = np.gradient(Q[:, :2], axis=0); tg /= np.hypot(*tg.T)[:, None] + 1e-9; off = np.zeros(len(Q)); nr = np.stack([tg[:, 1], -tg[:, 0]], 1)
    for i in range(len(Q)):
        js = T2.query_ball_point(Q[i, :2], 30); best = 99
        for j in js:
            v = S[j, :2] - Q[i, :2]; o = float(v @ nr[i])
            if 5 < abs(o) < 30 and abs(float(S[j, 2:] @ tg[i])) > .9 and abs(float(v @ tg[i])) < 5 and abs(o) < abs(best): best = o
        if best != 99: off[i] = best / 2
    off = nd.gaussian_filter1d(nd.median_filter(off, 9), 4); Q[:, :2] += nr * off[:, None]; Q = nd.gaussian_filter1d(Q, 1.6, axis=0, mode="nearest")
    return Q, G


if __name__ == "__main__":
    E, P, names = make(); up, base = lift(E, P); Q, G = brt(E, P, up)
    pickle.dump(dict(E=E, P=P, names=names, up=up, base=base, brt=Q, stations=G), open(f"{SRC}/routes.pkl", "wb"), 4)
    L = np.zeros(13)
    for e in E: L[e[2]] += np.hypot(*np.diff(e[6], axis=0).T).sum()
    print("arêtes", len(E), "carrefours", len(P), "km par classe", (L / 1000).round().tolist(), "| noms", len(names), "| noeuds surélevés", int((up > .3).sum()), "| BRT km", round(len(Q) * .01, 1))
