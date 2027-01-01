"""Garde-robe : vêtements dakarois drapés sur le corps, en maillages légers. Chaque pièce porte ses poids d'os."""
import functools
import numpy as np
from scipy import ndimage as nd
from scipy.spatial import cKDTree, ConvexHull
from human import Human, base, region, target

# matières lues par le shader des personnages
SKIN, TOP, BOT, SHOE, HAIR, HEADW, EYE, TRIM, SOLE, PHONE, BASIN, BRAID = range(12)
FING = [f"{f}_0{i}_{s}" for s in "lr" for f in ("index", "middle", "pinky", "ring", "thumb") for i in (1, 2, 3)]
BONES = ["Root", "pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head"] + [f"{b}_{s}" for s in "lr" for b in ("clavicle", "upperarm", "lowerarm", "hand", "thigh", "calf", "foot", "ball")] + FING


def nrm(v): return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-12)
def lerp(a, b, t): return a + (b - a) * t
def sm(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


class Part:
    def __init__(s, v, tri, uv, mat, W, ao=None, n=None):
        s.v = np.asarray(v, float); s.tri = np.asarray(tri, int).reshape(-1, 3); s.uv = np.asarray(uv, float); k = len(s.v)
        s.mat = np.broadcast_to(np.asarray(mat), (k,)).copy(); s.W = W; s.ao = np.ones(k) if ao is None else np.broadcast_to(np.asarray(ao, float), (k,)).copy(); s.n = n if n is not None else s.normals(); s.src = None; s.D = None

    def normals(s):
        c = np.cross(s.v[s.tri[:, 1]] - s.v[s.tri[:, 0]], s.v[s.tri[:, 2]] - s.v[s.tri[:, 0]]); key = np.unique(np.round(s.v, 5), axis=0, return_inverse=True)[1].ravel(); a = np.zeros((key.max() + 1, 3))
        for i in range(3): np.add.at(a, key[s.tri[:, i]], c)
        return nrm(a[key])


def clip(p, f):
    """Coupe net une pièce le long de f = 0 (garde f >= 0) : ourlets, encolures, naissance des cheveux."""
    t = p.tri; sg = f[t] >= 0; n = sg.sum(1); out = [t[n == 3]]; add = []; base_n = len(p.v); memo = {}

    def cut(i, j):
        u = f[i] / (f[i] - f[j])
        if u < .06: return i
        if u > .94: return j
        k = (i, j) if i < j else (j, i)
        if k not in memo: memo[k] = base_n + len(add); add.append((i, j, u))
        return memo[k]
    for a, b in zip(t[(n == 1) | (n == 2)], sg[(n == 1) | (n == 2)]):
        if b.sum() == 1:
            r = int(np.argmax(b)); i, j, k = a[r], a[(r + 1) % 3], a[(r + 2) % 3]; q = [[i, cut(i, j), cut(i, k)]]
        else:
            r = int(np.argmin(b)); k, i, j = a[r], a[(r + 1) % 3], a[(r + 2) % 3]; x, y = cut(j, k), cut(i, k); q = [[i, j, x], [i, x, y]]
        out += [[z] for z in q if len(set(z)) == 3]
    T = np.concatenate([np.asarray(o, int).reshape(-1, 3) for o in out]); g = lambda a: a
    if add:
        i, j, u = (np.array(x) for x in zip(*add)); g = lambda a: np.concatenate([a, a[i] + (a[j] - a[i]) * u.reshape((-1,) + (1,) * (a.ndim - 1))])
    m = np.concatenate([p.mat, p.mat[i]]) if add else p.mat; use, inv = np.unique(T, return_inverse=True)
    r = Part(g(p.v)[use], inv.reshape(-1, 3), g(p.uv)[use], m[use], g(p.W)[use], g(p.ao)[use], nrm(g(p.n)[use]))
    r.src = None if p.src is None else [(p.src[a] if a < base_n else None) for a in use]; r.D = None if p.D is None else g(p.D)[use]; r.G = None if getattr(p, "G", None) is None else g(p.G)[use]; return r


def cat(L):
    """Réunit des morceaux d'une même matière sans toucher aux normales."""
    L = [p for p in L if len(p.tri)]; o = np.cumsum([0] + [len(p.v) for p in L]); c = lambda k: np.concatenate([getattr(p, k) for p in L]); return Part(c("v"), np.concatenate([p.tri + a for p, a in zip(L, o)]), c("uv"), c("mat"), c("W"), c("ao"), c("n"))


class Dresser:
    """Prépare les repères utiles d'un corps donné."""

    def __init__(s, h):
        s.h = h; V, T, F, G = base(); s.F = F; s.G = G; s.T = T; w = h.weights
        s.W = np.stack([w[b] for b in BONES], 1); s.W /= s.W.sum(1, keepdims=True) + 1e-9
        ix = {b: i for i, b in enumerate(BONES)}; s.ix = ix; g = lambda *n: s.W[:, [ix[i] for i in n]].sum(1)
        s.arm = {q: g(f"upperarm_{q}", f"lowerarm_{q}", f"hand_{q}", *[b for b in FING if b.endswith("_" + q)]) for q in "lr"}
        s.leg = {q: g(f"thigh_{q}", f"calf_{q}", f"foot_{q}", f"ball_{q}") for q in "lr"}; s.headw = g("head", "neck_01"); J = h.bones
        s.J = {k: v[0] for k, v in J.items()}; s.top_y = h.v[np.unique(F[G["body"]][:, :, 0]), 1].max(); s.t_arm = {q: s.along([s.J[f"{b}_{q}"] for b in ("upperarm", "lowerarm", "hand")]) for q in "lr"}; s.t_leg = {q: s.along([s.J[f"{b}_{q}"] for b in ("thigh", "calf", "foot")]) for q in "lr"}
        s.eye = {q: h.v[np.unique(F[G[f"helper-{q}-eye"]][:, :, 0])] for q in "lr"}; s.torso_r()

    def along(s, P):
        """Abscisse le long d'une chaîne articulée (0 épaule, 1 coude, 2 poignet) et point de l'axe."""
        v = s.h.v; best = None
        for i in range(len(P) - 1):
            a, b = P[i], P[i + 1]; d = b - a; t = ((v - a) @ d) / (d @ d); tc = np.clip(t, -9 if i == 0 else 0, 9 if i == len(P) - 2 else 1); q = a + tc[:, None] * d; r = np.linalg.norm(v - q, axis=1)
            if best is None: best = [tc + i, q, r]
            else: m = r < best[2]; best = [np.where(m, tc + i, best[0]), np.where(m[:, None], q, best[1]), np.where(m, r, best[2])]
        return best

    def hull(s, i, ys, cz, nt=72, h=.024):
        """Rayon de l'enveloppe convexe des sommets i, par hauteur et par direction : un tissu tendu autour."""
        p = s.h.v[i]; R = np.zeros((len(ys), nt)); th = np.arange(nt) / nt * 2 * np.pi; d = np.stack([np.sin(th), np.cos(th)], 1)
        for k, y in enumerate(ys):
            q = p[np.abs(p[:, 1] - y) < h][:, [0, 2]] - [0, cz[k]]
            if len(q) < 4: R[k] = R[k - 1]; continue
            hq = q[ConvexHull(q).vertices]; hq = hq[np.argsort(np.arctan2(hq[:, 0], hq[:, 1]))]; e0, e1 = hq, np.roll(hq, -1, 0); g = e1 - e0
            for j in range(nt):
                den = d[j, 0] * g[:, 1] - d[j, 1] * g[:, 0]; den = np.where(np.abs(den) < 1e-9, 1e9, den); t = (e0[:, 0] * g[:, 1] - e0[:, 1] * g[:, 0]) / den; u = (e0[:, 0] * d[j, 1] - e0[:, 1] * d[j, 0]) / den; ok = (t > 0) & (u >= -1e-6) & (u <= 1 + 1e-6); R[k, j] = t[ok].max() if ok.any() else R[k, j - 1]
        return R

    def torso_r(s):
        """Rayon du buste par direction et par hauteur, puis enveloppe tendue autour des jambes."""
        s.ti0 = np.unique(s.F[s.G["helper-tights"]][:, :, 0]); i = s.ti0[(s.arm["l"][s.ti0] + s.arm["r"][s.ti0]) < .35]; s.ti = i; s.nt = 72; s.ys = np.arange(.02, s.J["neck_01"][1] + .03, .02); s.cz = np.interp(s.ys, [.0, s.J["pelvis"][1], s.J["spine_03"][1], s.J["neck_01"][1]], [s.J["foot_l"][2] + .03, s.J["pelvis"][2], s.J["spine_03"][2] + .02, s.J["neck_01"][2]]); s.R = nd.gaussian_filter(s.hull(i, s.ys, s.cz), (.8, 1.0), mode=("nearest", "wrap"))

    def sheet(s, ys, cz, R, mat, src, uvk=.20, f=None, ao=None):
        """Nappe de révolution libre : une ligne par hauteur ys, rayon R[ligne, angle]."""
        nt = R.shape[1]; w = nt + 1; th = np.arange(w) / nt * 2 * np.pi; E = np.concatenate([R, R[:, :1]], 1); V = np.stack([np.sin(th) * E, np.repeat(ys[:, None], w, 1), cz[:, None] + np.cos(th) * E], 2).reshape(-1, 3); q = np.array([[k * w + i, k * w + i + 1, (k + 1) * w + i + 1, (k + 1) * w + i] for k in range(len(ys) - 1) for i in range(nt)]); t = np.concatenate([q[:, [0, 2, 1]], q[:, [0, 3, 2]]]); W = nd.gaussian_filter(s.near_w(V, src).reshape(len(ys), w, -1), (1.0, 1.2, 0), mode=("nearest", "wrap", "nearest")); W[:, -1] = W[:, 0]; W = W.reshape(len(V), -1); W /= W.sum(1, keepdims=True); U = np.stack([np.tile(th * uvk, len(ys)), -V[:, 1]], 1); P = Part(V, t, U, mat, W, ao); return P if f is None else clip(P, f(V))

    def rad(s, R, th, y):
        th, y = np.broadcast_arrays(np.asarray(th, float), np.asarray(y, float)); k = np.clip(np.interp(y, s.ys, np.arange(len(s.ys))), 0, len(s.ys) - 1.001)
        E = np.concatenate([R, R[:, :1]], 1); return nd.map_coordinates(E, [k, (th % (2 * np.pi)) / (2 * np.pi) * s.nt], order=1, mode="nearest")

    def drape(s, y0, off, flare, y1=0.0, xw=1.0):
        """Tissu pendant depuis y0 : ne rentre jamais, s'évase de « flare » mètre par mètre."""
        R = s.R + off; k0 = min(int(np.searchsorted(s.ys, y0)), len(s.ys) - 1)
        for k in range(k0 - 1, -1, -1): R[k] = np.maximum(R[k], R[k + 1] + flare * .02)
        return R

    # ---------- pièces ----------
    def piece(s, grp, P, mat, f, uvs, cls=None, ao=None, morph=None, seams=None):
        """Morceau du maillage de référence, coupé à f >= 0. uvs : [(uv, période)], cls : jeu d'uv par sommet.
        seams : un champ par jeu d'uv (couture nette entre le tronc et les membres)."""
        q = s.F[s.G[grp]][:, :, 0]; q = q[(f[q] > 0).any(1)]; t = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]); t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]; t = t[(f[t] > 0).any(1)]
        if seams is not None:
            N = Part(P, t, np.zeros((len(P), 2)), mat, s.W).n; L = []
            for (u, per), g in zip(uvs, seams):
                tk = t[(g[t] > 0).any(1)]; x = u[tk, 0]; sh = (x < x.max(1, keepdims=True) - per / 2) & (per > 0); k, inv = np.unique((tk * 2 + sh).ravel(), return_inverse=True); i = k // 2; uv = u[i].copy(); uv[:, 0] += (k % 2) * per
                r = Part(P[i], inv.reshape(-1, 3), uv, mat, s.W[i], None if ao is None else ao[i], N[i]); r.G = g[i][:, None]; r = clip(r, f[i]); L.append(clip(r, r.G[:, 0]))
            return cat(L)
        c = np.zeros(len(t), int) if cls is None else np.median(cls[t], 1).astype(int); U = np.stack([u for u, _ in uvs]); per = np.array([k for _, k in uvs]); u = U[c[:, None], t, 0]; sh = (per[c] > 0)[:, None] & (u < u.max(1, keepdims=True) - np.maximum(per[c], 1e-9)[:, None] / 2)
        key = (t * 8 + c[:, None] * 2 + sh).ravel(); k, inv = np.unique(key, return_inverse=True); i, cc, ss = k // 8, (k % 8) // 2, k % 2; uv = U[cc, i].copy(); uv[:, 0] += ss * per[cc]
        r = Part(P[i], inv.reshape(-1, 3), uv, mat, s.W[i], None if ao is None else ao[i]); r.D = None if morph is None else morph[:, i].transpose(1, 0, 2); return clip(r, f[i])

    def cyl_uv(s):
        v = s.h.v; cz = np.interp(v[:, 1], s.ys, s.cz); return np.stack([np.arctan2(v[:, 0], v[:, 2] - cz) * .17, -v[:, 1]], 1), 2 * np.pi * .17

    def limb_uv(s, t, L=.30, r=.05):
        c = s.h.v - t[1]; return np.stack([np.arctan2(c[:, 0], c[:, 2]) * r, t[0] * L], 1), 2 * np.pi * r

    def sides(s, w):
        """0 tronc, 1 gauche, 2 droite."""
        return np.where(w["l"] > .5, 1, np.where(w["r"] > .5, 2, 0))

    def neck_plane(s, drop=0.0, k=.62):
        """Encolure : plan incliné autour du cou (positif en dessous)."""
        c = s.J["neck_01"]; return (c[1] + .012 - drop) - k * (s.h.v[:, 2] - c[2]) - s.h.v[:, 1]

    def top(s, sleeve=.75, hem=.0, off=.012, flare=-.12, sk=1.25, neck=.0, mat=TOP, vee=0.0, sdrop=0.0):
        """Haut : t-shirt (sleeve .75), chemise (1.85), avec un corps qui tombe droit."""
        v = s.h.v; n = s.gn("helper-tights"); y_arm = s.J["upperarm_l"][1] - .13; hem_y = s.J["pelvis"][1] - .02 + hem; am = np.maximum(s.arm["l"], s.arm["r"]); low = sm(s.J["spine_01"][1] + .04, s.J["pelvis"][1] - .02, v[:, 1]); P = v + n * (off + .012 * low)[:, None]; R = s.drape(y_arm + .05, off, flare); cz = np.interp(v[:, 1], s.ys, s.cz); th = np.arctan2(v[:, 0], v[:, 2] - cz); r = np.hypot(v[:, 0], v[:, 2] - cz); rr = np.maximum(s.rad(R, th, v[:, 1]), r + off * .6) + .012 * low; hang = sm(y_arm + .06, y_arm - .02, v[:, 1]) * (am < .3); P[:, 0] = lerp(P[:, 0], np.sin(th) * rr, hang); P[:, 2] = lerp(P[:, 2], cz + np.cos(th) * rr, hang); uvs = [s.cyl_uv()]
        for q in "lr":
            t, ax, rd = s.t_arm[q]; m = s.arm[q] * sm(.05, .45, t); d = nrm(v - ax); R2 = np.maximum(rd * sk, rd + off); P = P * (1 - m[:, None]) + (ax + d * R2[:, None]) * m[:, None]; P[:, 1] -= m * sdrop * np.clip(t, 0, 2) / 2 * np.clip(-d[:, 1] + .3, 0, 1); uvs.append(s.limb_uv(s.t_arm[q]))
        c = s.sides(s.arm); tt = np.where(c == 1, s.t_arm["l"][0], np.where(c == 2, s.t_arm["r"][0], -9)); f = np.minimum(np.minimum(P[:, 1] - hem_y, (sleeve - tt) * .27), s.neck_plane(-neck))
        if vee: f = np.minimum(f, np.where(v[:, 2] > s.J["neck_01"][2], np.abs(v[:, 0]) - (P[:, 1] - (s.J["neck_01"][1] - .045 - vee)) * .45, 1))
        ao = lerp(1, .74, sm(.10, -.02, np.abs(v[:, 1] - y_arm)) * (am > .1) * (np.abs(v[:, 0]) > .1)); return s.piece("helper-tights", P, mat, np.where(s.leg["l"] + s.leg["r"] > .999, np.minimum(f, P[:, 1] - hem_y), f), uvs, c, ao, None, [.5 - am, s.arm["l"] - .5, s.arm["r"] - .5])

    def gn(s, g):
        if not hasattr(s, "_gn"): s._gn = {}
        if g not in s._gn:
            f = s.F[s.G[g]][:, :, 0]; v = s.h.v; c = np.cross(v[f[:, 2]] - v[f[:, 0]], v[f[:, 3]] - v[f[:, 1]]); a = np.zeros_like(v)
            for i in range(4): np.add.at(a, f[:, i], c)
            s._gn[g] = nrm(a)
        return s._gn[g]

    def trousers(s, length=1.9, off=.012, wide=1.0, waist=.05, mat=BOT):
        v = s.h.v; n = s.gn("helper-tights"); P = v + n * off; uvs = [s.cyl_uv()]
        for q in "lr":
            t, ax, rd = s.t_leg[q]; m = sm(.45, .95, s.leg[q]) * sm(.12, .42, t); d = nrm(v - ax); ref = np.percentile(rd[(s.leg[q] > .9) & (np.abs(t - .55) < .06) & np.isin(np.arange(len(v)), s.ti)], 60); R2 = np.maximum(rd + off, (ref + off) * np.interp(t, [0, .5, 1, 2], [1, 1, .84, .74]) * wide); P = P * (1 - m[:, None]) + (ax + d * R2[:, None]) * m[:, None]; uvs.append(s.limb_uv(s.t_leg[q], .45, .08))
        c = s.sides(s.leg); lt = np.where(c == 1, s.t_leg["l"][0], np.where(c == 2, s.t_leg["r"][0], -9)); f = np.minimum(np.minimum(s.J["pelvis"][1] + waist - v[:, 1], (length - lt) * .42), np.where(s.arm["l"] + s.arm["r"] < .3, 1, -1)); ao = lerp(1, .7, sm(.10, 0, np.abs(v[:, 0])) * (s.leg["l"] + s.leg["r"] > .4) * (v[:, 1] < s.J["pelvis"][1] - .05)); return s.piece("helper-tights", P, mat, f, uvs, c, ao, None, [.5 - np.maximum(s.leg["l"], s.leg["r"]), s.leg["l"] - .5, s.leg["r"] - .5])

    def robe(s, y0, y1, off=.02, flare=.12, folds=9, amp=.10, nt=40, rows=14, mat=TOP, seed=1, start=None):
        """Longue pièce drapée autour du corps (boubou, robe, pagne), avec plis qui se creusent vers le bas."""
        R = s.drape(start or y0, off, flare); r = np.random.default_rng(seed); th = np.arange(nt + 1) / nt * 2 * np.pi; ys = np.linspace(y0, y1, rows); ph = r.random(3) * 6.28; V, U, A = [], [], []
        for k, y in enumerate(ys):
            g = (k / (rows - 1)); a = amp * g ** .7; f = np.cos(folds * th + ph[0] + .5 * np.sin(2 * th + ph[1])) * .7 + np.cos((folds + 4) * th + ph[2]) * .3; rr = s.rad(R, th, y) * (1 + a * f); rr[-1] = rr[0]; cz = np.interp(y, s.ys, s.cz); yy = y - (.012 * f * g); V.append(np.stack([np.sin(th) * rr, yy, cz + np.cos(th) * rr], 1)); U.append(np.stack([th * .20, np.full(nt + 1, -y)], 1)); A.append(1 - .34 * g ** .5 * np.clip(.5 - .5 * f, 0, 1) * (amp > 0))
        V = np.concatenate(V); w = nt + 1; q = np.array([[k * w + i, k * w + i + 1, (k + 1) * w + i + 1, (k + 1) * w + i] for k in range(rows - 1) for i in range(nt)]); t = np.concatenate([q[:, [0, 2, 1]], q[:, [0, 3, 2]]])
        sk = np.unique(s.F[s.G["helper-skirt"]][:, :, 0]); src = np.concatenate([sk, s.ti[s.h.v[s.ti, 1] > s.J["pelvis"][1] - .02]]); W = s.near_w(V, src); G = W.reshape(rows, w, -1); G = nd.gaussian_filter(G, (1.2, 1.6, 0), mode=("nearest", "wrap", "nearest")); G[:, -1] = G[:, 0]; W = G.reshape(-1, W.shape[1]); W /= W.sum(1, keepdims=True); return Part(V, t, np.concatenate(U), mat, W, np.concatenate(A))

    def near_w(s, V, src, k=6):
        d, i = cKDTree(s.h.v[src]).query(V, k=k); w = 1 / (d + .01) ** 2; w /= w.sum(1, keepdims=True); return (s.W[src][i] * w[..., None]).sum(1)

    def wide_sleeve(s, q, t1=1.7, r0=.085, r1=.17, drop=.16, mat=TOP, nt=14, rows=8):
        """Manche large de boubou : tube qui s'ouvre et pend sous le bras."""
        a, b, c = (s.J[f"{x}_{q}"] for x in ("upperarm", "lowerarm", "hand")); V, U, A, W = [], [], [], []; th = np.arange(nt + 1) / nt * 2 * np.pi; ts = np.linspace(-.12, t1, rows); lo, up, cl = s.ix[f"lowerarm_{q}"], s.ix[f"upperarm_{q}"], s.ix[f"clavicle_{q}"]
        for k, t in enumerate(ts):
            p = a + (b - a) * t if t < 1 else b + (c - b) * (t - 1); d = nrm(b - a if t < .9 else (c - b if t > 1.1 else c - a)); e1 = nrm(np.cross(d, [0, 0, 1.0])); e1 = -e1 if e1[1] < 0 else e1; e2 = np.cross(d, e1); g = k / (rows - 1); r = lerp(r0, r1, g ** 1.2); f = np.cos(th); rr_u = np.where(f > 0, lerp(r0 * .92, .062, g), r + drop * g); V.append(p + e1 * (f * rr_u)[:, None] + e2 * (np.sin(th) * lerp(r0, .075 + .03 * g, g))[:, None]); U.append(np.stack([th * .12, np.full(nt + 1, t * .3)], 1)); A.append(1 - .22 * np.clip(-f, 0, 1) * g); w = np.zeros((nt + 1, len(BONES))); m = sm(.75, 1.25, t); k2 = sm(.25, -.12, t); w[:, lo] = m; w[:, up] = (1 - m) * (1 - k2); w[:, cl] = (1 - m) * k2; W.append(w)
        V = np.concatenate(V); w = nt + 1; q2 = np.array([[k * w + i, k * w + i + 1, (k + 1) * w + i + 1, (k + 1) * w + i] for k in range(rows - 1) for i in range(nt)]); t = np.concatenate([q2[:, [0, 1, 2]], q2[:, [0, 2, 3]]]); P = Part(V, t, np.concatenate(U), mat, np.concatenate(W), np.concatenate(A)); c0 = V.reshape(rows, w, 3).mean(1)[rows // 2]; m = np.linalg.norm(P.v - c0, axis=1) < .3
        if ((P.v - np.repeat(V.reshape(rows, w, 3).mean(1), w, 0)) * P.n)[m].sum() < 0: P.tri = P.tri[:, ::-1]; P.n = P.normals()
        return P

    # ---------- peau ----------
    def skin(s, arms_from=.7, legs_from=None, neck_v=.035):
        """Peau visible, d'un seul tenant : tête et cou, bras à partir de arms_from, jambes à partir de legs_from."""
        v = s.h.v; ca, cl = s.sides(s.arm), s.sides(s.leg); ta = np.where(ca == 1, s.t_arm["l"][0], s.t_arm["r"][0]); tl = np.where(cl == 1, s.t_leg["l"][0], s.t_leg["r"][0]); f = np.where(ca > 0, (ta - arms_from + .10) * .27, np.where(cl > 0, -1.0 if legs_from is None else (tl - (legs_from or 0)) * .42, -s.neck_plane(neck_v)))
        return [s.piece("body", v, SKIN, f, [(s.head_uv(), 1.0), (np.tile([.5, .992], (len(v), 1)), 0.0)], ((ca + cl) > 0).astype(int), s.palm(), s.morphs())]

    def morphs(s):
        """Clignement, bouche ouverte, sourire : déplacements pour animer le visage."""
        D = np.zeros((3, len(s.h.v), 3)); e = "expression/units/african/"
        for k, l in enumerate(((("eye-left-closure", 1), ("eye-right-closure", 1)), (("mouth-open", .55), ("mouth-parling", .5)), (("mouth-corner-puller", .75), ("mouth-elevation", .15)))):
            for n, w in l: i, d = target(e + n); np.add.at(D[k], i, d * w / 10)
        return D

    def palm(s):
        """Paumes et plantes plus claires, codées par une valeur > 1 (le shader les éclaircit)."""
        n = s.gn("body"); p = np.ones(len(s.h.v))
        for q in "lr":
            hd = s.W[:, [s.ix[f"hand_{q}"]] + [s.ix[b] for b in FING if b.endswith("_" + q)]].sum(1); ax = nrm(s.J[f"hand_{q}"] - s.J[f"lowerarm_{q}"]); k = n @ nrm(np.cross(ax, [0, 0, 1.0]) * (1 if q == "l" else -1)); p = np.where((hd > .5) & (k < -.15), 1.25, p); ft = s.W[:, [s.ix[f"foot_{q}"], s.ix[f"ball_{q}"]]].sum(1); p = np.where((ft > .5) & (n[:, 1] < -.6), 1.25, p)
        return p

    @staticmethod
    @functools.lru_cache(None)
    def head_uv():
        """Projection cylindrique resserrée sur le visage, calculée une fois : la même texture va à tous."""
        h = Human(); v = h.v; c = h.bones["head"][0]; top = v[np.unique(base()[2][base()[3]["body"]][:, :, 0]), 1].max(); a = np.arctan2(v[:, 0], v[:, 2] - c[2] - .015) / np.pi; y0 = h.bones["neck_01"][0][1] - .09; return np.stack([.5 + .5 * np.sign(a) * np.abs(a) ** .62, 1 - np.clip((v[:, 1] - y0) / (top + .004 - y0), 0, 1) * .97], 1)

    def eyes(s):
        L = []
        for q in "lr":
            c = (s.eye[q].min(0) + s.eye[q].max(0)) / 2; R = np.ptp(s.eye[q][:, 1]) / 2; v = s.h.v; d = nrm(v - c); g = np.array([-.03 if q == "l" else .03, -.02, 1.0]); g /= np.linalg.norm(g); e = np.cross([0, 1, 0], g); uv = np.stack([d @ nrm(e), d[:, 1] - g[1]], 1); L.append(s.piece(f"helper-{q}-eye", v, EYE, d[:, 2] - .05, [(uv, 0.0)]))
        return L

    def hairline(s, a):
        a = np.degrees(np.abs(a)); y = s.top_y; k = (s.top_y - s.J["head"][1]) / .175; return y - k * np.interp(a, [0, 25, 48, 62, 78, 100, 125, 150, 180], [.040, .041, .048, .070, .096, .100, .135, .160, .168])

    @staticmethod
    @functools.lru_cache(None)
    def ears():
        e = np.zeros(len(base()[0]))
        for q in "lr": e = np.maximum(e, region(f"ears/{q}-ear-scale-incr"))
        return e

    def scalp(s, off, mat=HAIR, down=0.0, puff=None, over_ears=False):
        """Coiffe obtenue en soulevant le cuir chevelu : cheveux courts, foulard, bonnet."""
        v = s.h.v; c = s.J["head"]; a = np.arctan2(v[:, 0], v[:, 2] - c[2] - .015); f = v[:, 1] - (s.hairline(a) - down); n = s.gn("body"); o = np.full(len(v), off) if puff is None else off + puff(v - c, a); P = v + n * (o * lerp(.30, 1, sm(0, .02, f)))[:, None]; f = np.where(s.headw > .5, f, -1.0)
        if not over_ears: f = np.minimum(f, (.66 - s.ears()) * .10)
        return s.piece("body", P, mat, f, [(np.stack([a * .1, -v[:, 1]], 1), 2 * np.pi * .1)], None, lerp(.75, 1, sm(0, .02, f)))

    # ---------- chaussures ----------
    def shoes(s, off=.009, high=.0, mat=SHOE):
        """Baskets : tige moulée sur le pied et semelle épaisse."""
        v = s.h.v; n = s.gn("helper-tights"); P = v + n * off; P[:, 1] = np.maximum(P[:, 1], .004); f = np.full(len(v), -1.0)
        for q in "lr": f = np.where(s.leg[q] > .6, s.J[f"foot_{q}"][1] + .014 + high - v[:, 1] + .25 * (s.J[f"foot_{q}"][2] - v[:, 2]) * (v[:, 2] < s.J[f"foot_{q}"][2]), f)
        L = [s.piece("helper-tights", P, mat, f, [(v[:, [0, 2]].copy(), 0.0)])]; s.lift = .020
        for q in "lr":
            i = s.ti0[(s.leg[q][s.ti0] > .6) & (v[s.ti0, 1] < .05)]; L.append(s.slab(q, P[i][:, [0, 2]], 1.03, .012, -.020, SOLE))
        return L

    def slab(s, q, p, k, y1, y0, mat):
        """Semelle : contour du pied extrudé."""
        hl = p[ConvexHull(p).vertices]; n = 26; c = hl.mean(0); a = np.arctan2(hl[:, 0] - c[0], hl[:, 1] - c[1]); o = np.argsort(a); th = np.arange(n) / n * 2 * np.pi - np.pi; r = np.interp(th, a[o], np.hypot(*(hl - c).T)[o], period=2 * np.pi); r = nd.gaussian_filter1d(r, .8, mode="wrap") * k; ring = c + np.stack([np.sin(th) * r, np.cos(th) * r], 1); lay = lambda y, e=1.0: np.column_stack([c[0] + (ring[:, 0] - c[0]) * e, np.full(n, y), c[1] + (ring[:, 1] - c[1]) * e]); V = np.concatenate([lay(y1), lay(y1), lay(lerp(y0, y1, .25), 1.02), lay(y0), [[c[0], y1, c[1]]]]); j = np.arange(n); j1 = (j + 1) % n; t = np.concatenate([np.column_stack([j, j1, np.full(n, 4 * n)]), np.column_stack([n + j, 2 * n + j, n + j1]), np.column_stack([n + j1, 2 * n + j, 2 * n + j1]), np.column_stack([2 * n + j, 3 * n + j, 2 * n + j1]), np.column_stack([2 * n + j1, 3 * n + j, 3 * n + j1])]); W = np.zeros((len(V), len(BONES))); zb = s.J[f"ball_{q}"][2]; m = sm(zb - .03, zb + .02, V[:, 2]); W[:, s.ix[f"ball_{q}"]] = m; W[:, s.ix[f"foot_{q}"]] = 1 - m; P = Part(V, t, V[:, [0, 2]], mat, W)
        if P.n[:n, 1].mean() < 0: P.tri = P.tri[:, ::-1]; P.n = P.normals()
        return P

    def sandals(s, mat=SHOE):
        L = []; v = s.h.v; bi = np.unique(s.F[s.G["body"]][:, :, 0]); s.lift = .018
        for q in "lr":
            i = bi[(s.leg[q][bi] > .6) & (v[bi, 1] < .05)]; p = v[i][:, [0, 2]]; L.append(s.slab(q, p, 1.05, .004, -.018, mat)); a = s.J[f"foot_{q}"]; b = s.J[f"ball_{q}"]; mid = lerp(a, b, .78); near = np.abs(v[i][:, 2] - mid[2]) < .02; r = np.linspace(0, np.pi, 9); cx = (p[near, 0].min() + p[near, 0].max()) / 2; hw = np.ptp(p[near, 0]) / 2 + .006; ht = v[i][near][:, 1].max() + .008          # bride
            V = np.concatenate([np.stack([cx + np.cos(r) * hw, np.sin(r) ** .7 * ht, np.full(9, mid[2] + dz)], 1) for dz in (-.024, .024)]); t = [[j, j + 9, j + 1] for j in range(8)] + [[j + 1, j + 9, j + 10] for j in range(8)]; W = np.zeros((18, len(BONES))); W[:, s.ix[f"foot_{q}"]] = 1; P = Part(V, t, V[:, [0, 2]], mat, W)
            if P.n[4, 1] < 0: P.tri = P.tri[:, ::-1]; P.n = P.normals()
            L.append(P)
        return L

    def lathe_head(s, prof, mat, at, tilt=0.0, sx=1.0, sz=1.0, nt=18, bone="head", dome=False):
        """Solide de révolution attaché à la tête (bonnet, chignon, noeud)."""
        th = np.arange(nt + 1) / nt * 2 * np.pi; pr = np.asarray(prof, float); V = np.concatenate([np.stack([np.sin(th) * r * sx, np.full(nt + 1, y), np.cos(th) * r * sz], 1) for r, y in pr]); c, k = np.cos(tilt), np.sin(tilt); V = V @ np.array([[1, 0, 0], [0, c, k], [0, -k, c]]) + at; w = nt + 1; q = np.array([[j * w + i, j * w + i + 1, (j + 1) * w + i + 1, (j + 1) * w + i] for j in range(len(pr) - 1) for i in range(nt)]); t = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]); W = np.zeros((len(V), len(BONES))); W[:, s.ix[bone]] = 1; P = Part(V, t, np.column_stack([np.tile(th * .09, len(pr)), np.repeat(-pr[:, 1], w)]), mat, W); m = np.repeat(pr[:, 0] > .5 * pr[:, 0].max(), w); cc = V.mean(0)
        if ((P.v - cc) * P.n)[m].sum() < 0: P.tri = P.tri[:, ::-1]; P.n = P.normals()
        return P

    def phone(s):
        """Téléphone dans la main droite, affiché seulement pendant les gestes qui l'utilisent."""
        a, b = s.J["hand_r"], s.J["middle_01_r"]; f = nrm(b - a); n = nrm(np.cross(s.J["index_01_r"] - a, s.J["pinky_01_r"] - a)); pal = s.gn("body")[np.unique(s.F[s.G["body"]][:, :, 0])]; c = lerp(a, b, .85); i = np.unique(s.F[s.G["body"]][:, :, 0]); near = i[np.linalg.norm(s.h.v[i] - c, axis=1) < .05]; n = n * np.sign(((s.h.v[near] - c) @ n).mean() + 1e-9) * -1; w = np.cross(f, n); c = c + n * .024 + f * .02; X, Y, Z = f * .072, w * .036, n * .0045; V, T = [], []
        for k, (u, v, q) in enumerate(((X, Y, Z), (Y, X, -Z), (Y, Z, X), (Z, Y, -X), (Z, X, Y), (X, Z, -Y))): V += [c + q - u - v, c + q + u - v, c + q + u + v, c + q - u + v]; T += [[4 * k, 4 * k + 1, 4 * k + 2], [4 * k, 4 * k + 2, 4 * k + 3]]
        V = np.array(V); T = np.array(T); g = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]]); m = ((V[T].mean(1) - c) * g).sum(1) < 0; T[m] = T[m][:, ::-1]; W = np.zeros((24, len(BONES))); W[:, s.ix["hand_r"]] = 1; g = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]]); return Part(V, T, np.zeros((24, 2)), PHONE, W, 1.0, nrm(np.repeat(g[::2], 4, 0)))

    def cap(s, mat=HEADW):
        """Casquette : calotte et visière."""
        a = s.scalp(.010, mat, -.010); c = s.J["head"]; zf = s.h.v[(s.headw > .8)][:, 2].max(); y = s.hairline(0.0) + .014; th = np.linspace(-1.2, 1.2, 9); zc = zf - .093; sn, cs = np.sin(th), np.cos(th); V = np.concatenate([np.stack([sn * (.074 + .006 * e), y - .016 * e * cs - .016 * sn ** 2 + dy, zc + cs * .078 + .068 * e * cs ** .55], 1) for e, dy in ((0, 0), (1, 0), (0, -.005), (1, -.005))]); t = [[i, i + 9, i + 1] for i in range(8)] + [[i + 1, i + 9, i + 10] for i in range(8)] + [[18 + i, 18 + i + 1, 27 + i] for i in range(8)] + [[18 + i + 1, 27 + i + 1, 27 + i] for i in range(8)]; W = np.zeros((36, len(BONES))); W[:, s.ix["head"]] = 1; P = Part(V, t, V[:, [0, 2]], mat, W)
        if P.n[13, 1] < 0: P.tri = P.tri[:, ::-1]; P.n = P.normals()
        return [a, P]


def merge(parts, lift=0.0):
    k = 0; T = []
    for p in parts: T.append(p.tri + k); k += len(p.v)
    cat = lambda n: np.concatenate([getattr(p, n) for p in parts]); r = Part(cat("v") + [0, lift, 0], np.concatenate(T), cat("uv"), 0, cat("W"), cat("ao"), cat("n")); r.mat = cat("mat"); r.D = np.concatenate([p.D if p.D is not None else np.zeros((len(p.v), 3, 3)) for p in parts]); return r


def flat(L):
    o = []
    for x in L: o += flat(x) if isinstance(x, (list, tuple)) else [x]
    return o
