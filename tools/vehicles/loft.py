"""Outils de carrosserie : volume tendu entre des profils, découpes nettes, pneus, normales adoucies."""
import os, sys
import numpy as np
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "chars"))
from outfit import Part, clip, nrm, lerp, sm


def smooth(v, tri, crease=30.0):
    """Normales adoucies sauf aux arêtes vives. Rend (sommets, triangles, indices d'origine, normales)."""
    fn = np.cross(v[tri[:, 1]] - v[tri[:, 0]], v[tri[:, 2]] - v[tri[:, 0]]); ar = np.linalg.norm(fn, axis=1); ok = ar > 1e-9; tri, fn, ar = tri[ok], fn[ok], ar[ok]; un = fn / ar[:, None]
    key = np.unique(np.round(v, 4), axis=0, return_inverse=True)[1].ravel(); c = key[tri].ravel(); f = np.repeat(np.arange(len(tri)), 3); o = np.argsort(c, kind="stable"); c2, f2 = c[o], f[o]; s = np.searchsorted(c2, np.arange(key.max() + 2)); N = np.zeros((len(tri) * 3, 3)); cs = np.cos(np.radians(crease))
    for k in range(key.max() + 1):
        i = np.arange(s[k], s[k + 1])
        if len(i) == 0: continue
        a = un[f2[i]]; m = (a @ a.T) > cs; N[o[i]] = m @ (a * ar[f2[i]][:, None])
    N = nrm(N); idx = tri.ravel(); q = np.unique(np.column_stack([idx, np.round(N * 200).astype(int)]), axis=0, return_index=True, return_inverse=True); first, inv = q[1], np.asarray(q[2]).ravel()
    return v[idx[first]], inv.reshape(-1, 3), idx[first], N[first]


def sdf(poly, P):
    """Distance signée à un polygone : négative à l'intérieur."""
    poly = np.asarray(poly, float); d = np.full(len(P), 1e9); ins = np.zeros(len(P), bool)
    for a, b in zip(poly, np.roll(poly, -1, 0)):
        e = b - a; w = P - a; t = np.clip((w @ e) / max(e @ e, 1e-12), 0, 1); d = np.minimum(d, np.linalg.norm(w - t[:, None] * e, axis=1)); c = ((a[1] <= P[:, 1]) != (b[1] <= P[:, 1])); x = a[0] + (P[:, 1] - a[1]) / np.where(abs(e[1]) < 1e-12, 1e-12, e[1]) * e[0]; ins ^= c & (P[:, 0] < x)
    return np.where(ins, -d, d)


def cut_convex(p, poly, C):
    """Découpe exacte d'un polygone convexe (C : coordonnées 2D des sommets). Rend (intérieur, extérieur)."""
    from outfit import cat
    poly = np.asarray(poly, float); q = np.roll(poly, -1, 0); area = (poly[:, 0] * q[:, 1] - q[:, 0] * poly[:, 1]).sum(); sg = 1 if area > 0 else -1; out = []; p.G = np.asarray(C, float)
    for a, b in zip(poly, q):
        n = np.array([-(b - a)[1], (b - a)[0]]) * sg / np.linalg.norm(b - a); d = (p.G - a) @ n
        if (d < 0).any() and (d[p.tri] < 0).any(): out.append(clip(p, -d))
        if not (d[p.tri] > 0).any(): return None, cat(out)
        p = clip(p, d)
    return p, cat(out) if out else None


class Model:
    """Accumule des morceaux : position, uv atlas, pièce mobile, pivot, occlusion."""

    def __init__(s): s.L, s.inside = [], 0

    def add(s, v, tri, uv, part=0, pivot=(0, 0), ao=1.0, r=0.0, crease=30.0, layer=0, inside=0):
        v = np.asarray(v, float); tri = np.asarray(tri, int).reshape(-1, 3)
        if len(tri) == 0: return
        V, T, i, N = smooth(v, tri, crease); k = len(v); g = lambda a, n: np.broadcast_to(np.asarray(a, float), (k, n) if n > 1 else (k,))[i]
        s.L.append(dict(v=V, t=T, n=N, uv=g(uv, 2), p=np.full(len(V), part), pv=np.broadcast_to(np.asarray(pivot, float), (len(V), 2)), ao=g(ao, 1), r=np.full(len(V), r), io=np.full(len(V), max(inside, s.inside)), layer=layer))

    def get(s, layer=0):
        L = [m for m in s.L if m["layer"] == layer]
        if not L: return None
        o = np.cumsum([0] + [len(m["v"]) for m in L]); c = lambda k: np.concatenate([m[k] for m in L]); return dict(v=c("v"), n=c("n"), uv=c("uv"), p=c("p"), pv=c("pv"), ao=c("ao"), r=c("r"), io=c("io"), t=np.concatenate([m["t"] + a for m, a in zip(L, o)]))

    # ---------- volumes simples ----------
    def box(s, c, d, uv, part=0, pivot=(0, 0), ao=1.0, taper=(1, 1), rot=None, r=0.0, layer=0):
        """Boîte centrée en c, de taille d ; taper réduit le dessus en x et z ; uv : point de l'atlas ou dict de faces."""
        x, y, z = np.array(d, float) / 2; tx, tz = taper; B = np.array([[-x, -y, -z], [x, -y, -z], [x, -y, z], [-x, -y, z], [-x * tx, y, -z * tz], [x * tx, y, -z * tz], [x * tx, y, z * tz], [-x * tx, y, z * tz]])
        if rot is not None: B = B @ np.asarray(rot).T
        B = B + np.asarray(c, float); F = {"z": [3, 2, 6, 7], "Z": [1, 0, 4, 5], "x": [2, 1, 5, 6], "X": [0, 3, 7, 4], "y": [7, 6, 5, 4], "Y": [0, 1, 2, 3]}
        for k, q in F.items():
            u = uv.get(k, uv.get("*")) if isinstance(uv, dict) else uv
            if u is None: continue
            u = np.asarray(u, float); u = np.broadcast_to(u, (4, 2)) if u.ndim == 1 else np.array([[u[0, 0], u[1, 1]], [u[1, 0], u[1, 1]], [u[1, 0], u[0, 1]], [u[0, 0], u[0, 1]]]); s.add(B[q], [[0, 1, 2], [0, 2, 3]], u, part, pivot, ao * (.6 if k == "Y" else 1), r, layer=layer)

    def tube(s, P, rad, uv, n=8, part=0, pivot=(0, 0), ao=1.0, closed=False, r=0.0, caps=True, layer=0):
        """Tube le long d'une ligne brisée."""
        P = np.asarray(P, float); m = len(P); rad = np.broadcast_to(np.asarray(rad, float), (m,)); T = nrm((np.roll(P, -1, 0) - np.roll(P, 1, 0)) if closed else np.gradient(P, axis=0)); a = np.array([0, 1.0, 0]) if abs(T[0][1]) < .9 else np.array([1.0, 0, 0]); V = []; u = nrm(np.cross(T[0], a)); th = np.arange(n) / n * 2 * np.pi
        for i in range(m): u = nrm(u - T[i] * (u @ T[i])); w = np.cross(T[i], u); V.append(P[i] + rad[i] * (np.cos(th)[:, None] * u + np.sin(th)[:, None] * w))
        V = np.concatenate(V); t = []; e = m if closed else m - 1
        for i in range(e):
            j = (i + 1) % m
            for k in range(n): a_, b_, c_, d_ = i * n + k, i * n + (k + 1) % n, j * n + (k + 1) % n, j * n + k; t += [[a_, b_, c_], [a_, c_, d_]]
        if caps and not closed: t += [[0, k + 1, k] for k in range(1, n - 1)] + [[(m - 1) * n, (m - 1) * n + k, (m - 1) * n + k + 1] for k in range(1, n - 1)]
        s.add(V, t, uv, part, pivot, ao, r, 50, layer)

    def wheel(s, x, z, R, w, uv, seg=16, part=1, detail=2, tread=None):
        """Roue vue du côté extérieur (signe de x). uv : (centre u, centre v, rayon u, rayon v)."""
        sg = np.sign(x); th = np.arange(seg) / seg * 2 * np.pi; cu, cv, ru, rv = uv; ring = [(R, -w), (R, -.012), (R * .95, 0)] + ([(R * .68, -.002), (R * .64, -.030), (R * .30, -.018)] if detail > 1 else []); V, U = [], []
        for q, (rr, dx) in enumerate(ring): V.append(np.stack([np.full(seg, x + sg * dx), R + rr * np.cos(th), z + rr * np.sin(th)], 1)); k = min(rr / R, .985) if q > 0 else .985; U.append(np.stack([cu + ru * k * np.sin(th), cv - rv * k * np.cos(th)], 1))
        V = np.concatenate(V + [[[x + sg * (-.012 if detail > 1 else -.006), R, z]]]); U = np.concatenate(U + [[[cu, cv]]]); t = []; m = len(ring)
        for i in range(m - 1):
            for k in range(seg): a, b, c, d = i * seg + k, i * seg + (k + 1) % seg, (i + 1) * seg + (k + 1) % seg, (i + 1) * seg + k; t += [[a, b, c], [a, c, d]]
        t += [[(m - 1) * seg + k, (m - 1) * seg + (k + 1) % seg, m * seg] for k in range(seg)]
        if detail > 1: t += [[0, (k + 1), k] for k in range(1, seg - 1)]
        t = np.array(t); c = np.cross(V[t[0, 1]] - V[t[0, 0]], V[t[0, 2]] - V[t[0, 0]]); out = V[t[0]].mean(0) - np.array([V[t[0]].mean(0)[0], R, z])
        if c @ out < 0: t = t[:, ::-1]
        ao = np.ones(len(V)); ao[:seg] = .45; s.add(V, t, U, part, (z, x - sg * w / 2), ao, R, 40)


def loft(spec, zs, full=True):
    """Volume principal. Rend des Part par zone : cote, avant, arriere, dessus, dessous."""
    g = lambda k: (lambda a: np.interp(zs, a[::-1, 0], a[::-1, 1]))(np.asarray(spec[k], float)); b, h, w, t, r = g("bot"), g("belt"), g("half"), g("top"), g("roof"); hh = np.maximum(t - h, .02); bx = spec.get("bulge", .012); o = np.zeros_like(w); ro = spec.get("rail", .055)
    sec = [(o, b), (w * .80, b), (w * .95, b + .04), (w * .995, b + .14), (w, lerp(b, h, .55)), (w * .99, h - .09), (w * spec.get("shoulder", .965), h - .012), (w * (spec.get("shoulder", .965) - .02), h), (lerp(w * (spec.get("shoulder", .965) - .02), r, .5) + bx * np.clip(hh / .3, 0, 1), h + hh * .5), (r, t - np.minimum(ro, hh * .35)), (r * .93, t - np.minimum(ro * .3, hh * .12)), (r * .55, t), (o, t + .006)]
    if not full: sec = [sec[i] for i in (0, 2, 4, 7, 9, 12)]
    X = np.stack([a for a, _ in sec], 1); Y = np.stack([c for _, c in sec], 1); K = X.shape[1]; n = len(zs); G = np.zeros((2, n, K), int); V = []; k = 0
    for sd in range(2):
        for i in range(n):
            for j in range(K):
                if sd and (j == 0 or j == K - 1): G[sd, i, j] = G[0, i, j]; continue
                G[sd, i, j] = k; V.append(((1, -1)[sd] * X[i, j], Y[i, j], zs[i])); k += 1
    V = np.array(V); Q = {q: [] for q in ("cote", "avant", "arriere", "dessus", "dessous")}; top0 = 9 if full else 4; ws, rw = spec["ws"], spec["rw"]; bed = spec.get("bed")
    for sd in range(2):
        for i in range(n - 1):
            m = (zs[i] + zs[i + 1]) / 2
            for j in range(K - 1):
                a, b_, c, d = G[sd, i, j], G[sd, i, j + 1], G[sd, i + 1, j + 1], G[sd, i + 1, j]; q = [[a, b_, c], [a, c, d]]; q = [x[::-1] for x in q] if sd == 0 else q
                if j < (2 if full else 1): z = "dessous"
                elif j < top0: z = "cote"
                elif ws[1] < m < ws[0]: z = "avant"
                elif rw[0] < m < rw[1]: z = "arriere"
                elif spec.get("nez") and m > ws[0]: z = "avant"
                elif bed and bed[1] < m < bed[0]: continue
                else: z = "dessus"
                Q[z] += q
    for i, z in ((0, "avant"), (n - 1, "arriere")):
        for j in range(K - 1):
            a, b_, c, d = G[0, i, j], G[0, i, j + 1], G[1, i, j + 1], G[1, i, j]; q = [[a, b_, c], [a, c, d]]; Q[z] += q if i == 0 else [x[::-1] for x in q]
    return V, {k: np.array(q, int).reshape(-1, 3) for k, q in Q.items()}
