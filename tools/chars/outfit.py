"""Garde-robe : vêtements dakarois drapés sur le corps, en maillages légers. Chaque pièce porte ses poids d'os."""
import numpy as np
from scipy import ndimage as nd
from scipy.spatial import cKDTree, ConvexHull
from human import Human, base, region

# matières lues par le shader des personnages
SKIN, TOP, BOT, SHOE, HAIR, HEADW, EYE, TRIM, SOLE = range(9)
FING = [f"{f}_0{i}_{s}" for s in "lr" for f in ("index", "middle", "pinky", "ring", "thumb") for i in (1, 2, 3)]
BONES = ["Root", "pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head"] + [f"{b}_{s}" for s in "lr" for b in ("clavicle", "upperarm", "lowerarm", "hand", "thigh", "calf", "foot", "ball")] + FING


def nrm(v): return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-12)
def lerp(a, b, t): return a + (b - a) * t
def sm(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


class Part:
    def __init__(s, v, tri, uv, mat, W, ao=None, n=None):
        s.v = np.asarray(v, float); s.tri = np.asarray(tri, int).reshape(-1, 3); s.uv = np.asarray(uv, float); k = len(s.v)
        s.mat = np.broadcast_to(np.asarray(mat), (k,)).copy(); s.W = W; s.ao = np.ones(k) if ao is None else np.broadcast_to(np.asarray(ao, float), (k,)).copy(); s.n = n if n is not None else s.normals()

    def normals(s):
        c = np.cross(s.v[s.tri[:, 1]] - s.v[s.tri[:, 0]], s.v[s.tri[:, 2]] - s.v[s.tri[:, 0]]); key = np.unique(np.round(s.v, 5), axis=0, return_inverse=True)[1].ravel(); a = np.zeros((key.max() + 1, 3))
        for i in range(3): np.add.at(a, key[s.tri[:, i]], c)
        return nrm(a[key])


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

    def torso_r(s):
        """Rayon du buste par direction et par hauteur, puis enveloppe tendue autour des jambes."""
        i = np.unique(s.F[s.G["helper-tights"]][:, :, 0]); i = i[(s.arm["l"][i] + s.arm["r"][i]) < .35]; s.ti = i; p = s.h.v[i]; s.ys = np.arange(.02, s.J["neck_01"][1] + .03, .02); s.nt = 72; s.cz = np.interp(s.ys, [.0, s.J["pelvis"][1], s.J["spine_03"][1], s.J["neck_01"][1]], [s.J["foot_l"][2] + .03, s.J["pelvis"][2], s.J["spine_03"][2] + .02, s.J["neck_01"][2]]); R = np.zeros((len(s.ys), s.nt)); th = np.arange(s.nt) / s.nt * 2 * np.pi
        for k, y in enumerate(s.ys):
            q = p[np.abs(p[:, 1] - y) < .024][:, [0, 2]] - [0, s.cz[k]]
            if len(q) < 4: R[k] = R[k - 1]; continue
            hq = q[ConvexHull(q).vertices]; a = np.arctan2(hq[:, 0], hq[:, 1]); o = np.argsort(a); hq = hq[o]; d = np.stack([np.sin(th), np.cos(th)], 1)
            for j in range(s.nt):          # intersection rayon / polygone convexe
                e0, e1 = hq, np.roll(hq, -1, 0); den = d[j, 0] * (e1 - e0)[:, 1] - d[j, 1] * (e1 - e0)[:, 0]; t = (e0[:, 0] * (e1 - e0)[:, 1] - e0[:, 1] * (e1 - e0)[:, 0]) / np.where(np.abs(den) < 1e-9, 1e9, den); u = (e0[:, 0] * d[j, 1] - e0[:, 1] * d[j, 0]) / np.where(np.abs(den) < 1e-9, 1e9, den); ok = (t > 0) & (u >= -1e-6) & (u <= 1 + 1e-6); R[k, j] = t[ok].max() if ok.any() else R[k, j - 1]
        s.R = nd.gaussian_filter(R, (.8, 1.0), mode=("nearest", "wrap"))

    def rad(s, R, th, y):
        th, y = np.broadcast_arrays(np.asarray(th, float), np.asarray(y, float)); k = np.clip(np.interp(y, s.ys, np.arange(len(s.ys))), 0, len(s.ys) - 1.001)
        E = np.concatenate([R, R[:, :1]], 1); return nd.map_coordinates(E, [k, (th % (2 * np.pi)) / (2 * np.pi) * s.nt], order=1, mode="nearest")

    def drape(s, y0, off, flare, y1=0.0, xw=1.0):
        """Tissu pendant depuis y0 : ne rentre jamais, s'évase de « flare » mètre par mètre."""
        R = s.R + off; k0 = min(int(np.searchsorted(s.ys, y0)), len(s.ys) - 1)
        for k in range(k0 - 1, -1, -1): R[k] = np.maximum(R[k], R[k + 1] + flare * .02)
        return R

    # ---------- pièces ----------
    def pick(s, g, keep):
        """Quadrilatères du groupe g dont tous les sommets vérifient keep."""
        f = s.F[s.G[g]]; return f[keep[f[:, :, 0]].all(1)]

    def piece(s, f, P, mat, uv=None, ao=None):
        i, inv = np.unique(f[:, :, 0], return_inverse=True); q = inv.reshape(-1, 4); t = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]); t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]
        return Part(P[i], t, uv[i] if uv is not None else np.zeros((len(i), 2)), mat, s.W[i], None if ao is None else ao[i])

    def cyl_uv(s, axis_y=True):
        v = s.h.v; return np.stack([np.arctan2(v[:, 0], v[:, 2]) * .17, -v[:, 1]], 1)

    def limb_uv(s, t, L=.30, r=.05):
        q, c = t[1], s.h.v - t[1]; return np.stack([np.arctan2(c[:, 0], c[:, 2]) * r, t[0] * L], 1)

    def top(s, sleeve=.75, hem=.0, off=.012, flare=-.12, sk=1.25, neck=.0, mat=TOP, collar=False, sdrop=0.0):
        """Haut : t-shirt (sleeve .75), chemise (1.85), avec corps qui tombe droit."""
        v = s.h.v; P = v.copy(); n = s.gn("helper-tights"); y_arm = s.J["upperarm_l"][1] - .13; hem_y = s.J["pelvis"][1] - .02 + hem; ny = s.J["neck_01"][1] + .012 + neck
        am = np.maximum(s.arm["l"], s.arm["r"]); P = v + n * off; R = s.drape(y_arm + .05, off, flare); cz = np.interp(v[:, 1], s.ys, s.cz); th = np.arctan2(v[:, 0], v[:, 2] - cz); r = np.hypot(v[:, 0], v[:, 2] - cz); rr = np.maximum(s.rad(R, th, v[:, 1]), r + off * .6); hang = sm(y_arm + .06, y_arm - .02, v[:, 1]) * (am < .3); P[:, 0] = lerp(P[:, 0], np.sin(th) * rr, hang); P[:, 2] = lerp(P[:, 2], cz + np.cos(th) * rr, hang); uv = s.cyl_uv()
        for q in "lr":
            t, ax, rd = s.t_arm[q]; m = s.arm[q] * sm(.05, .45, t); d = nrm(v - ax); R2 = np.maximum(rd * sk, rd + off); P = P * (1 - m[:, None]) + (ax + d * R2[:, None]) * m[:, None]; P[:, 1] -= m * sdrop * np.clip(t, 0, 2) / 2 * np.clip(-d[:, 1] + .3, 0, 1); u = s.limb_uv(s.t_arm[q]); uv = np.where((s.arm[q] > .5)[:, None], u, uv)
        keep = (s.leg["l"] + s.leg["r"] < .999) & (v[:, 1] > hem_y) & (v[:, 1] < ny + .03 * np.abs(v[:, 0]) / .1) & (np.where(s.arm["l"] > .5, s.t_arm["l"][0], np.where(s.arm["r"] > .5, s.t_arm["r"][0], 0)) < sleeve)
        ao = lerp(1, .74, sm(.10, -.02, np.abs(v[:, 1] - y_arm)) * (am > .1) * (np.abs(v[:, 0]) > .1)); return s.piece(s.pick("helper-tights", keep), P, mat, uv, ao)

    def gn(s, g):
        if not hasattr(s, "_gn"): s._gn = {}
        if g not in s._gn:
            f = s.F[s.G[g]][:, :, 0]; v = s.h.v; c = np.cross(v[f[:, 2]] - v[f[:, 0]], v[f[:, 3]] - v[f[:, 1]]); a = np.zeros_like(v)
            for i in range(4): np.add.at(a, f[:, i], c)
            s._gn[g] = nrm(a)
        return s._gn[g]

    def trousers(s, length=1.9, off=.012, wide=1.0, waist=.06, mat=BOT):
        v = s.h.v; n = s.gn("helper-tights"); P = v + n * off; uv = s.cyl_uv()
        for q in "lr":
            t, ax, rd = s.t_leg[q]; m = sm(.45, .95, s.leg[q]) * sm(.12, .42, t); d = nrm(v - ax); ref = np.percentile(rd[(s.leg[q] > .9) & (np.abs(t - .55) < .06) & np.isin(np.arange(len(v)), s.ti)], 60) if True else .08; R2 = np.maximum(rd + off, (ref + off) * np.interp(t, [0, .5, 1, 2], [1, 1, .84, .74]) * wide); P = P * (1 - m[:, None]) + (ax + d * R2[:, None]) * m[:, None]; u = s.limb_uv(s.t_leg[q], .45, .08); uv = np.where((s.leg[q] > .5)[:, None], u, uv)
        lt = np.where(s.leg["l"] > s.leg["r"], s.t_leg["l"][0], s.t_leg["r"][0]); keep = (v[:, 1] < s.J["pelvis"][1] + waist) & (np.where(s.leg["l"] + s.leg["r"] > .5, lt, 0) < length) & (s.arm["l"] + s.arm["r"] < .3); ao = lerp(1, .7, sm(.10, 0, np.abs(v[:, 0])) * (s.leg["l"] + s.leg["r"] > .4) * (v[:, 1] < s.J["pelvis"][1] - .05)); return s.piece(s.pick("helper-tights", keep), P, mat, uv, ao)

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
    def skin(s, arms_from=.7, legs_from=None, neck_v=.07):
        v = s.h.v; ta = np.where(s.arm["l"] > .5, s.t_arm["l"][0], np.where(s.arm["r"] > .5, s.t_arm["r"][0], -1)); tl = np.where(s.leg["l"] > .5, s.t_leg["l"][0], np.where(s.leg["r"] > .5, s.t_leg["r"][0], -1)); ny = s.J["neck_01"][1] - neck_v
        a = (s.headw > .4) | ((v[:, 1] > ny) & (np.abs(v[:, 0]) < .13)); b = ta > arms_from - .12; c = (tl > legs_from) if legs_from is not None else np.zeros(len(v), bool)
        hd = s.piece(s.pick("body", a), v, SKIN, s.head_uv(v)); L = [hd]
        for m in (b, c):
            if m.any(): L.append(s.piece(s.pick("body", m), v, SKIN, np.tile([.5, .985], (len(v), 1)), s.palm(m)))
        return L

    def palm(s, m):
        """Paumes et plantes plus claires, codées par une valeur > 1 (le shader les éclaircit)."""
        n = s.gn("body"); p = np.ones(len(s.h.v))
        for q in "lr":
            hd = s.W[:, [s.ix[f"hand_{q}"]] + [s.ix[b] for b in FING if b.endswith("_" + q)]].sum(1); ax = nrm(s.J[f"hand_{q}"] - s.J[f"lowerarm_{q}"]); k = n @ nrm(np.cross(ax, [0, 0, 1.0]) * (1 if q == "l" else -1)); p = np.where((hd > .5) & (k < -.15), 1.25, p); ft = s.W[:, [s.ix[f"foot_{q}"], s.ix[f"ball_{q}"]]].sum(1); p = np.where((ft > .5) & (n[:, 1] < -.6), 1.25, p)
        return p

    def head_uv(s, v):
        """Projection cylindrique resserrée sur le visage."""
        c = s.J["head"]; x, z = v[:, 0], v[:, 2] - (c[2] + .015); a = np.arctan2(x, z) / np.pi; u = .5 + .5 * np.sign(a) * np.abs(a) ** .62; y0 = s.J["neck_01"][1] - .09; return np.stack([u, 1 - np.clip((v[:, 1] - y0) / (s.top_y + .004 - y0), 0, 1) * .97], 1)

    def eyes(s):
        L = []
        for q in "lr":
            f = s.F[s.G[f"helper-{q}-eye"]]; c = (s.eye[q].min(0) + s.eye[q].max(0)) / 2; R = np.ptp(s.eye[q][:, 1]) / 2; v = s.h.v; d = nrm(v - c); f = f[(d[f[:, :, 0], 2] > .05).all(1)]; g = np.array([-.03 if q == "l" else .03, -.02, 1.0]); g /= np.linalg.norm(g); e = np.cross([0, 1, 0], g); uv = np.stack([d @ nrm(e), d[:, 1] - g[1]], 1); L.append(s.piece(f, v, EYE, uv))
        return L

    def hairline(s, a):
        a = np.degrees(np.abs(a)); y = s.top_y; k = (s.top_y - s.J["head"][1]) / .175; return y - k * np.interp(a, [0, 25, 48, 62, 78, 100, 125, 150, 180], [.040, .041, .048, .070, .096, .100, .135, .160, .168])

    def scalp(s, off, mat=HAIR, down=0.0, puff=None, inner=0.0):
        """Coiffe obtenue en soulevant le cuir chevelu : cheveux courts, foulard, bonnet."""
        v = s.h.v; c = s.J["head"]; a = np.arctan2(v[:, 0], v[:, 2] - c[2] - .015); ear = np.zeros(len(v)); [np.maximum(ear, region(f"ears/{q}-ear-scale-incr"), out=ear) for q in "lr"]; keep = (s.headw > .5) & (v[:, 1] > s.hairline(a) - down) & (ear < .02 if off < .012 else ear < 2); n = s.gn("body"); o = np.full(len(v), off) if puff is None else off + puff(v - c, a); edge = sm(0, .02, v[:, 1] - (s.hairline(a) - down)); P = v + n * (o * lerp(.35, 1, edge))[:, None]; return s.piece(s.pick("body", keep), P, mat, np.stack([a * .1, -v[:, 1]], 1), lerp(.75, 1, edge))

    # ---------- chaussures ----------
    def shoes(s, off=.008, high=.0, mat=SHOE):
        v = s.h.v; n = s.gn("helper-tights"); m = np.zeros(len(v), bool)
        for q in "lr": m |= (s.leg[q] > .6) & (v[:, 1] < s.J[f"foot_{q}"][1] + .012 + high)
        P = v + n * off; y = P[:, 1]; P[:, 1] = np.where(y < .03, np.maximum(-.004, np.minimum(y, .004)), y); f = s.pick("helper-tights", m); return s.piece(f, P, mat, np.stack([v[:, 0], v[:, 2]], 1) * 1.0, np.where(v[:, 1] < .028, .45, 1.0))

    def sandals(s, mat=SHOE):
        L = []; v = s.h.v; bi = np.unique(s.F[s.G["body"]][:, :, 0])
        for q in "lr":
            i = bi[(s.leg[q][bi] > .6) & (v[bi, 1] < .05)]; p = v[i][:, [0, 2]]; hl = p[ConvexHull(p).vertices]; c = hl.mean(0); hl = c + (hl - c) * 1.05; k = len(hl); top = np.column_stack([hl[:, 0], np.full(k, .006), hl[:, 1]]); bot = top - [0, .018, 0]; V = np.concatenate([top, bot, top, bot, [[c[0], .006, c[1]]]]); t = [[j, (j + 1) % k, 4 * k] for j in range(k)] + [[2 * k + j, 3 * k + j, 2 * k + (j + 1) % k] for j in range(k)] + [[2 * k + (j + 1) % k, 3 * k + j, 3 * k + (j + 1) % k] for j in range(k)]; W = np.zeros((len(V), len(BONES))); zb = s.J[f"ball_{q}"][2]; m = sm(zb - .03, zb + .02, V[:, 2]); W[:, s.ix[f"ball_{q}"]] = m; W[:, s.ix[f"foot_{q}"]] = 1 - m; P = Part(V, t, V[:, [0, 2]], mat, W); 
            if P.n[:k, 1].mean() < 0: P.tri = P.tri[:, ::-1]; P.n = P.normals()
            L.append(P); a = s.J[f"foot_{q}"]; b = s.J[f"ball_{q}"]; mid = lerp(a, b, .78)          # bride
            r = np.linspace(0, np.pi, 9); hw = np.ptp(hl[:, 0]) / 2 * .92; ht = max(.03, v[i][np.abs(v[i][:, 2] - mid[2]) < .02][:, 1].max() if (np.abs(v[i][:, 2] - mid[2]) < .02).any() else .045) + .012; cx = c[0]; ring = [np.stack([cx + np.cos(r) * hw, .0 + np.sin(r) * ht, np.full(9, mid[2] + dz)], 1) for dz in (-.022, .022)]; V = np.concatenate(ring); t = [[j, j + 9, j + 1] for j in range(8)] + [[j + 1, j + 9, j + 10] for j in range(8)]; W = np.zeros((18, len(BONES))); W[:, s.ix[f"foot_{q}"]] = 1; P = Part(V, t, V[:, [0, 2]], mat, W)
            if P.n[4, 1] < 0: P.tri = P.tri[:, ::-1]; P.n = P.normals()
            L.append(P)
        return L

    def lathe_head(s, prof, mat, at, tilt=0.0, sx=1.0, sz=1.0, nt=18, bone="head", dome=False):
        """Solide de révolution attaché à la tête (bonnet, chignon, noeud)."""
        th = np.arange(nt + 1) / nt * 2 * np.pi; pr = np.asarray(prof, float); V = np.concatenate([np.stack([np.sin(th) * r * sx, np.full(nt + 1, y), np.cos(th) * r * sz], 1) for r, y in pr]); c, k = np.cos(tilt), np.sin(tilt); V = V @ np.array([[1, 0, 0], [0, c, k], [0, -k, c]]) + at; w = nt + 1; q = np.array([[j * w + i, j * w + i + 1, (j + 1) * w + i + 1, (j + 1) * w + i] for j in range(len(pr) - 1) for i in range(nt)]); t = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]); W = np.zeros((len(V), len(BONES))); W[:, s.ix[bone]] = 1; P = Part(V, t, np.column_stack([np.tile(th * .09, len(pr)), np.repeat(-pr[:, 1], w)]), mat, W); m = np.repeat(pr[:, 0] > .5 * pr[:, 0].max(), w); cc = V.mean(0)
        if ((P.v - cc) * P.n)[m].sum() < 0: P.tri = P.tri[:, ::-1]; P.n = P.normals()
        return P

    def cap(s, mat=HEADW):
        """Casquette : calotte et visière."""
        a = s.scalp(.010, mat, -.012); c = s.J["head"]; zf = s.h.v[(s.headw > .8)][:, 2].max(); y = s.hairline(0.0) + .014; th = np.linspace(-1.05, 1.05, 9); r0, r1 = .078, .165; zc = zf - .085; V = np.concatenate([np.stack([np.sin(th) * r * .98, y - .02 * (r > .1) - .025 * np.abs(np.sin(th)) ** 2 * 1.2 + dy, zc + np.cos(th) * r * 1.02], 1) for r, dy in ((r0, 0), (r1, 0), (r0, -.006), (r1, -.006))]); t = [[i, i + 9, i + 1] for i in range(8)] + [[i + 1, i + 9, i + 10] for i in range(8)] + [[18 + i, 18 + i + 1, 27 + i] for i in range(8)] + [[18 + i + 1, 27 + i + 1, 27 + i] for i in range(8)]; W = np.zeros((36, len(BONES))); W[:, s.ix["head"]] = 1; P = Part(V, t, V[:, [0, 2]], mat, W)
        if P.n[13, 1] < 0: P.tri = P.tri[:, ::-1]; P.n = P.normals()
        return [a, P]


def merge(parts):
    k = 0; T = []
    for p in parts: T.append(p.tri + k); k += len(p.v)
    r = Part(np.concatenate([p.v for p in parts]), np.concatenate(T), np.concatenate([p.uv for p in parts]), 0, np.concatenate([p.W for p in parts]), np.concatenate([p.ao for p in parts]), np.concatenate([p.n for p in parts])); r.mat = np.concatenate([p.mat for p in parts]); return r
