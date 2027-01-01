"""Transfert des animations libres vers nos corps, puis verrouillage des appuis : un pied posé ne glisse pas."""
import os
import numpy as np
from scipy import ndimage as nd
from scipy.spatial.transform import Rotation as Ro
from glb import Glb
from outfit import BONES, FING

REF = os.environ.get("ANIM_SRC", "/tmp/claude-0/s/645757009633/scratchpad/ref")
UAL = f"{REF}/opencity/assets/characters/UAL1_Standard.glb"; M2M = f"{REF}/mesh2motion-app/static/assets/human/animations"
PAR = {"pelvis": "Root", "spine_01": "pelvis", "spine_02": "spine_01", "spine_03": "spine_02", "neck_01": "spine_03", "head": "neck_01"}
for q in "lr":
    PAR |= {f"clavicle_{q}": "spine_03", f"upperarm_{q}": f"clavicle_{q}", f"lowerarm_{q}": f"upperarm_{q}", f"hand_{q}": f"lowerarm_{q}", f"thigh_{q}": "pelvis", f"calf_{q}": f"thigh_{q}", f"foot_{q}": f"calf_{q}", f"ball_{q}": f"foot_{q}"}
    for f in ("index", "middle", "pinky", "ring", "thumb"): PAR |= {f"{f}_01_{q}": f"hand_{q}", f"{f}_02_{q}": f"{f}_01_{q}", f"{f}_03_{q}": f"{f}_02_{q}"}
ORDER = [b for b in BONES if b != "Root"]
unit = lambda v: v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-12)
_src = {}


def source(name):
    """« ual:Walk_Loop » ou « walk » (mesh2motion)."""
    if name not in _src:
        if name.startswith("ual:"):
            if "ual" not in _src: _src["ual"] = Glb(UAL)
            g, n = _src["ual"], name[4:]
        else: g, n = Glb(f"{M2M}/{name}.glb"), None
        c, T = g.clip(n); low = lambda d: {("head" if k == "Head" else k): v for k, v in d.items()}; _src[name] = (low(c), T, {k: v[:3, :3] / np.linalg.norm(v[:3, :3], axis=0) for k, v in low(g.bind).items()}, {k: v[:3, 3] for k, v in low(g.bind).items()})
    return _src[name]


def swing(a, b):
    """Plus petite rotation amenant a sur b (vectorisée)."""
    a, b = np.broadcast_arrays(unit(np.asarray(a, float)), unit(np.asarray(b, float))); c = np.cross(a, b); d = (a * b).sum(-1); K = np.zeros(a.shape[:-1] + (3, 3)); K[..., 0, 1], K[..., 0, 2], K[..., 1, 2] = -c[..., 2], c[..., 1], -c[..., 0]; K = K - np.swapaxes(K, -1, -2); return np.eye(3) + K + K @ K / (1 + d + 1e-9)[..., None, None]


def frame(d, n):
    x = unit(d); z = unit(np.cross(x, n)); return np.stack([x, np.cross(z, x), z], -1)


class Rig:
    """Squelette cible : os orientés comme le monde au repos, donc une rotation = une matrice."""

    def __init__(s, d):
        s.J = {b: np.array(d.J[b]) for b in BONES}; s.J["Root"] = np.zeros(3); s.lift = d.lift; s.tip = {b: np.array(d.h.bones[b][1]) for b in BONES}; bb = source("ual:Walk_Loop")[3]; s.sb = bb; J = s.J; A = {b: np.eye(3) for b in BONES}
        for q in "lr":
            for a, b in ((f"upperarm_{q}", f"lowerarm_{q}"), (f"lowerarm_{q}", f"hand_{q}"), (f"thigh_{q}", f"calf_{q}"), (f"calf_{q}", f"foot_{q}")): A[a] = swing(J[b] - J[a], bb[b] - bb[a])
            pn = lambda P: np.cross(P[f"index_01_{q}"] - P[f"hand_{q}"], P[f"pinky_01_{q}"] - P[f"hand_{q}"]); H = frame(bb[f"middle_01_{q}"] - bb[f"hand_{q}"], pn(bb)) @ frame(J[f"middle_01_{q}"] - J[f"hand_{q}"], pn(J)).T; ax = unit(bb[f"hand_{q}"] - bb[f"lowerarm_{q}"]); r = Ro.from_matrix(H @ A[f"lowerarm_{q}"].T).as_rotvec(); tw = float(r @ ax); s.twist = getattr(s, "twist", {}); s.twist[q] = np.degrees(tw)
            A[f"hand_{q}"] = H; A[f"lowerarm_{q}"] = Ro.from_rotvec(ax * tw * .62).as_matrix() @ A[f"lowerarm_{q}"]; A[f"upperarm_{q}"] = Ro.from_rotvec(unit(bb[f"lowerarm_{q}"] - bb[f"upperarm_{q}"]) * tw * .25).as_matrix() @ A[f"upperarm_{q}"]
            for f in ("index", "middle", "pinky", "ring", "thumb"):
                for i in (1, 2, 3): a = f"{f}_0{i}_{q}"; dt = (J[f"{f}_0{i + 1}_{q}"] if i < 3 else s.tip[a]) - J[a]; ds = bb[f"{f}_0{i + 1}_{q}" if i < 3 else f"{f}_04_leaf_{q}"] - bb[a]; A[a] = swing(H @ dt, ds) @ H
            y = lambda P: P[f"ball_{q}"] - P[f"foot_{q}"]; a0, a1 = y(J), y(bb); A[f"foot_{q}"] = A[f"ball_{q}"] = Ro.from_euler("y", np.arctan2(a1[0], a1[2]) - np.arctan2(a0[0], a0[2])).as_matrix()
        s.A = A; s.leg = {q: (np.linalg.norm(J[f"calf_{q}"] - J[f"thigh_{q}"]), np.linalg.norm(J[f"foot_{q}"] - J[f"calf_{q}"])) for q in "lr"}; P = s.fk({b: A[b][None] for b in BONES}, np.zeros((1, 3))); s.py = -min(P[f"foot_{q}"][0, 1] - J[f"foot_{q}"][1] for q in "lr") + 0; s.k = (s.py - J["foot_l"][1]) / (bb["pelvis"][1] - bb["foot_l"][1])

    def fk(s, G, pel):
        """Positions des articulations à partir des rotations globales et du bassin."""
        P = {"Root": np.zeros_like(pel), "pelvis": pel}
        for b in ORDER[1:]: a = PAR[b]; P[b] = P[a] + np.einsum("tij,j->ti", G[a], s.J[b] - s.J[a])
        return P

    def retarget(s, name, n=None, still=None):
        c, T, bR, bP = source(name); G = {"Root": np.repeat(np.eye(3)[None], len(c["pelvis"][1]), 0)}
        for b in ORDER: G[b] = c[b][0] @ bR[b].T @ s.A[b]
        p = c["pelvis"][1]; pel = np.stack([p[:, 0] * s.k, s.J["foot_l"][1] + (p[:, 1] - bP["foot_l"][1]) * s.k, s.J["pelvis"][2] + (p[:, 2] - bP["pelvis"][2]) * s.k], 1); return G, pel, T, c

    def ik(s, G, pel, tgt):
        """Amène les chevilles sur tgt[q] (t, 3), sans changer l'orientation des pieds ; abaisse le bassin si la jambe est trop courte."""
        for _ in range(3):
            P = s.fk(G, pel); need = np.zeros(len(pel))
            for q in "lr":
                L = sum(s.leg[q]) * .9985; d = tgt[q] - P[f"thigh_{q}"]; h2 = (d[:, [0, 2]] ** 2).sum(1); need = np.maximum(need, -d[:, 1] - np.sqrt(np.clip(L * L - h2, 1e-6, None)))
            if need.max() < 1e-4: break
            m = nd.maximum_filter1d(np.concatenate([need[:-1]] * 3), 3); m = np.maximum(nd.gaussian_filter1d(m, 1.2), np.concatenate([need[:-1]] * 3)); k = len(need) - 1; pel = pel.copy(); pel[:, 1] -= np.append(m[k:2 * k], m[k])
        P = s.fk(G, pel); G = dict(G)
        for q in "lr":
            a, b = s.leg[q]; H = P[f"thigh_{q}"]; K = P[f"calf_{q}"]; F = P[f"foot_{q}"]; d = tgt[q] - H; r = np.linalg.norm(d, axis=1); r = np.minimum(r, (a + b) * .9995); u = unit(d); pole = K - H; pole = pole + np.array([0, 0, .05]); pole = unit(pole - (pole * u).sum(1, keepdims=True) * u); x = (a * a - b * b + r * r) / (2 * r); y = np.sqrt(np.clip(a * a - x * x, 0, None)); K2 = H + u * x[:, None] + pole * y[:, None]; G[f"thigh_{q}"] = swing(K - H, K2 - H) @ G[f"thigh_{q}"]; G[f"calf_{q}"] = swing(F - K, H + u * r[:, None] - K2) @ G[f"calf_{q}"]
        return G, pel


def contacts(c, T, bP):
    """Appuis d'une marche sur place : vitesse du tapis V et fenêtres de contact de chaque pied."""
    n = len(c["pelvis"][1]) - 1; dt = T / n; lo, z, vs = {}, {}, []
    for q in "lr":
        b = c[f"ball_{q}"][1][:n]; a = c[f"foot_{q}"][1][:n]; vb = (np.roll(b, -1, 0) - np.roll(b, 1, 0)) / (2 * dt); va = (np.roll(a, -1, 0) - np.roll(a, 1, 0)) / (2 * dt); lo[q] = (b, a, vb, va); m = b[:, 1] < np.percentile(b[:, 1], 5) + .010; vs += list(-vb[m & (vb[:, 2] < 0), 2])
    V = float(np.median(vs)); W = {}
    for q in "lr":
        b, a, vb, va = lo[q]; y0 = np.percentile(b[:, 1], 5); heel = (a[:, 1] < bP[f"foot_{q}"][1] + .030) & (np.abs(va[:, 2] + V) < .40 * V); ball = (b[:, 1] < y0 + .022) & (np.abs(vb[:, 2] + V) < .40 * V); W[q] = (heel | ball, ball & ~(heel & (b[:, 1] > y0 + .012)))
    return V, W


def runs(m):
    """Fenêtres vraies d'un signal cyclique : [(début, longueur)]."""
    n = len(m); m = nd.binary_closing(np.tile(m, 3), np.ones(3))[n:2 * n]
    if m.all() or not m.any(): return [(0, n)] if m.all() else []
    s0 = [i for i in range(n) if m[i] and not m[i - 1]]; o = []
    for i in s0:
        k = 0
        while m[(i + k) % n]: k += 1
        o.append((i, k))
    return [r for r in o if r[1] >= 3]


def erect(G, deg):
    """Redresse le buste de deg degrés, réparti le long du dos ; la tête n'en prend que la moitié."""
    G = dict(G); rot = lambda k: Ro.from_euler("x", -deg * k, degrees=True).as_matrix(); f = lambda b: 0 if b in ("Root", "pelvis") or b.split("_")[0] in ("thigh", "calf", "foot", "ball") else {"spine_01": .35, "spine_02": .7, "neck_01": .8, "head": .5}.get(b, 1.0)
    for b in G:
        if f(b): G[b] = rot(f(b)) @ G[b]
    return G


def locomotion(rig, name, lam=1.0, arms=1.0, up=0.0, dos=0.0):
    """Cycle de marche ou de course : appuis fixes au sol quand le corps avance de S mètres par cycle."""
    G, pel, T, c = rig.retarget(name); bP = source(name)[3]; V, W = contacts(c, T, bP); n = len(pel) - 1; ph = np.arange(n + 1) / n; k = rig.k; S = V * T * k * lam; P = rig.fk(G, pel); tgt = {}; info = {}
    for q in "lr":                      # foulée raccourcie ou allongée autour de la hanche
        dz = (lam - 1) * (P[f"foot_{q}"][:, 2] - P[f"thigh_{q}"][:, 2]); P[f"foot_{q}"][:, 2] += dz; P[f"ball_{q}"][:, 2] += dz
    for q in "lr":
        a = P[f"foot_{q}"]; b = P[f"ball_{q}"]; cor = np.zeros((n, 3)); w = np.zeros(n, bool); aw = a[:n] + np.outer(ph[:n], [0, 0, S]); bw = b[:n] + np.outer(ph[:n], [0, 0, S]); con, onball = W[q]; R = runs(con); info[q] = R; ra, rb = rig.J[f"foot_{q}"][1], rig.J[f"ball_{q}"][1]
        for i, L in R:
            ii = (i + np.arange(L)); wrap = (ii >= n)[:, None] * np.array([0, 0, S]); A_, B_ = aw[ii % n] + wrap, bw[ii % n] + wrap; e = np.zeros(3); anc = None; mode = None; C = np.zeros((L, 3))
            for j in range(L):          # point d'appui : talon puis avant-pied, le décalage acquis est conservé
                md = "b" if onball[ii[j] % n] else (mode or "a"); X = A_ if md == "a" else B_
                if md != mode: anc = X[j] + (C[j - 1] if j else 0); mode = md
                C[j] = anc - X[j]
            C[:, 1] = [max(ra - A_[j, 1], rb - B_[j, 1]) if min(A_[j, 1] - ra, B_[j, 1] - rb) > 0 or (A_[j, 1] < ra or B_[j, 1] < rb) else 0 for j in range(L)]; C[:, 1] = nd.gaussian_filter1d(C[:, 1], .8); mid = C[L // 2, [0, 2]].copy(); C[:, 0] -= mid[0]; C[:, 2] -= mid[1]; cor[ii % n] = C; w[ii % n] = True
        idx = np.where(w)[0]
        if len(idx):                    # entre deux appuis : raccord doux
            x = np.concatenate([idx - n, idx, idx + n]); y = np.concatenate([cor[idx]] * 3); f = np.arange(n); j = np.searchsorted(x, f, "right") - 1; x0, x1 = x[j], x[np.minimum(j + 1, len(x) - 1)]; u = np.clip((f - x0) / np.maximum(x1 - x0, 1), 0, 1)[:, None]; u = u * u * (3 - 2 * u); cor = y[j] + (y[np.minimum(j + 1, len(x) - 1)] - y[j]) * u
        t = a[:n] + cor; t[:, 1] = np.maximum(t[:, 1], ra - .004); tgt[q] = np.concatenate([t, t[:1]])
    pel = pel + [0, up, 0]; G = erect(G, dos) if dos else G              # jambes plus tendues, buste droit
    G, pel = rig.ik(G, pel, tgt); s0 = info["l"][0][0] if info["l"] else 0; roll = lambda x: np.concatenate([np.roll(x[:n], -s0, 0), np.roll(x[:n], -s0, 0)[:1]]); G = {b: roll(m) for b, m in G.items()}; pel = roll(pel); W2 = {q: [((i - s0) % n, L) for i, L in info[q]] for q in "lr"}; bl = {q: np.roll(W[q][1], -s0) for q in "lr"}; return dict(G=G, pel=pel, T=T, S=S, contact=W2, ball=bl, loop=True)


def standing(rig, name, loop=True, fix=True, a=0.0, b=1.0, narrow=.55):
    """Geste sur place : pieds immobiles s'ils le sont à peu près dans la source."""
    G, pel, T, c = rig.retarget(name); n = len(pel) - 1; i0, i1 = int(round(a * n)), int(round(b * n)); G = {k: v[i0:i1 + 1] for k, v in G.items()}; pel = pel[i0:i1 + 1]; T = T * (i1 - i0) / n; P = rig.fk(G, pel); tgt = {}
    for q in "lr":
        f = P[f"foot_{q}"].copy(); y = rig.J[f"foot_{q}"][1]
        if fix and np.ptp(f, 0).max() < .06: f[:] = np.median(f, 0); f[:, 0] = np.sign(f[:, 0]) * np.maximum(np.abs(f[:, 0]) * narrow, .075)
        f[:, 1] = np.maximum(f[:, 1], y) if not (fix and np.ptp(f[:, 1]) < .03 and abs(f[:, 1].mean() - y) < .05) else y; tgt[q] = f
    if fix: G, pel = rig.ik(G, pel, tgt)
    return dict(G=G, pel=pel, T=T, S=0.0, contact={}, ball={}, loop=loop)


def slip(rig, A, speed=None):
    """Mesure du glissement (cm) : déplacement au sol du point d'appui pendant chaque appui, corps avançant à vitesse constante."""
    n = len(A["pel"]) - 1; P = rig.fk(A["G"], A["pel"]); o = []
    for q in "lr":
        for i, L in A["contact"].get(q, []):
            ii = i + np.arange(L); f = (ii / n * A["S"]); a = P[f"foot_{q}"][ii % n][:, [0, 2]] + np.stack([f * 0, f], 1); b = P[f"ball_{q}"][ii % n][:, [0, 2]] + np.stack([f * 0, f], 1); bm = A["ball"][q][ii % n]; st = np.where(bm[1:, None], np.diff(b, axis=0), np.diff(a, axis=0)); o.append(100 * np.linalg.norm(np.cumsum(st, 0), axis=1).max() if len(st) else 0)
    return o
