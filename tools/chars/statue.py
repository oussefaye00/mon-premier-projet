"""Monument « Demba et Dupont » (place du Tirailleur, devant la gare) : évocation, pas un relevé.
L'original est de Paul Ducuing (1867-1949), 1923. Nos deux soldats viennent des corps libres MakeHuman, habillés, posés et coulés dans le bronze."""
import os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from human import Human
from outfit import *
from cast import d_, kopati
from anim import Rig, standing, swing, unit, PAR, ORDER
from export_chars import CLIPS, lod
from scipy.spatial.transform import Rotation as Ro

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data", "monument.npz")


def casque(d):
    """Casque à cimier, bord court."""
    c = d.J["head"]; y = d.hairline(0.0) - .022; at = np.array([0, y, c[2] + .012])
    dome = d.lathe_head([(.128, -.012), (.130, -.004), (.108, .010), (.103, .045), (.085, .088), (.050, .114), (0, .124)], HEADW, at, .10, .90, 1.10, 20)
    crest = d.lathe_head([(0, -.115), (.020, -.10), (.026, .0), (.020, .10), (0, .115)], HEADW, at + [0, .100, -.012], 1.5708, .45, 1.0, 8)
    return [dome, crest]


def chechia(d):
    c = d.J["head"]; y = d.hairline(0.0) - .012; return [d.lathe_head([(.090, -.010), (.091, .0), (.078, .118), (.070, .126), (0, .130)], HEADW, np.array([0, y, c[2] + .004]), .14, .92, 1.10, 20)]


def cintre(d, parts, y, off, h=.075):
    """Serre le tissu à la taille, sous le ceinturon."""
    for p in flat(parts):
        arm = p.W[:, [d.ix[f"{b}_{q}"] for q in "lr" for b in ("upperarm", "lowerarm", "hand")]].sum(1); cz = np.interp(p.v[:, 1], d.ys, d.cz); x, z = p.v[:, 0], p.v[:, 2] - cz; a = np.hypot(x, z) + 1e-9
        k = np.exp(-((p.v[:, 1] - y) / h) ** 2) * (arm < .4); g = lerp(1, np.minimum(1, (d.rad(d.R, np.arctan2(x, z), p.v[:, 1]) + off) / a), k); p.v[:, 0] = x * g; p.v[:, 2] = z * g + cz; p.n = p.normals()
    return parts


def bandouliere(d, sens, y0, y1, off=.030, w=.024):
    """Sangle croisée : passe sur une épaule et sous le bras opposé."""
    n = 44; th = np.arange(n + 1) / n * 2 * np.pi; a = np.cos(th - sens * np.pi * .5); y = lerp(y0, y1, .5 + .5 * a); V, N = [], []
    for e, o in ((w, off - .010), (w, off), (-w, off), (-w, off - .010)):
        yy = np.clip(y + e, d.ys[0], d.ys[-1]); rr = d.rad(d.R, th, yy) + o; V.append(np.stack([np.sin(th) * rr, yy, np.interp(yy, d.ys, d.cz) + np.cos(th) * rr], 1))
    V = np.concatenate(V); q = np.array([[k * (n + 1) + i, k * (n + 1) + i + 1, (k + 1) * (n + 1) + i + 1, (k + 1) * (n + 1) + i] for k in range(3) for i in range(n)]); t = np.concatenate([q[:, [0, 2, 1]], q[:, [0, 3, 2]]])
    p = Part(V, t, np.zeros((len(V), 2)), TRIM, d.near_w(V, d.ti)); c = np.array([0, 0, np.interp((y0 + y1) / 2, d.ys, d.cz)])
    if ((p.v - [0, 0, c[2]])[:, [0, 2]] * p.n[:, [0, 2]]).sum() < 0: p.tri = p.tri[:, ::-1]; p.n = p.normals()
    return p


def capote(d):
    """Capote d'infanterie : manches longues, jupe jusqu'aux genoux, col relevé, ceinturon."""
    y = d.J["pelvis"][1]; kn = d.J["calf_l"][1]
    w = y + .125; ep = d.J["neck_01"][1] - .005
    return [d.skin(1.90, None, .02), cintre(d, [d.top(1.93, .02, .018, -.05, 1.42, .03), d.robe(y + .12, kn - .02, .024, .15, 6, .10, 40, 11)], w, .020), d.trousers(1.95, .010, .90), d.shoes(.014, .12), ceinture(d, w, .030), bandouliere(d, 1, y + .02, ep, .034), bandouliere(d, -1, y + .06, ep, .040)]


def vareuse(d):
    """Tenue du tirailleur : vareuse, large ceinture de tissu, pantalon ample serré sous le genou."""
    y = d.J["pelvis"][1]
    w = y + .115; ep = d.J["neck_01"][1] - .005
    return [d.skin(1.88, None, .02), cintre(d, [d.top(1.93, -.02, .015, -.05, 1.36, .02)], w, .020), d.trousers(1.10, .026, 1.30), d.trousers(1.95, .010, .92), d.shoes(.014, .12), ceinture(d, w, .030, .11), bandouliere(d, -1, y + .02, ep, .034)]


def ceinture(d, y, off, h=.045):
    ys = np.array([y + h / 2, y + h / 2 - .004, y - h / 2 + .004, y - h / 2]); th = np.arange(40) / 40 * 2 * np.pi; R = np.stack([d.rad(d.R, th, np.full(40, y)) + o for o in (off - .012, off, off, off - .012)])
    p = d.sheet(ys, np.interp(ys, d.ys, d.cz), R, TRIM, d.ti); return p


def bras(rig, G, P, q, cible, pole):
    """Amène le poignet q sur « cible », coude tiré vers « pole »."""
    J = rig.J; a, b, c = (f"{n}_{q}" for n in ("upperarm", "lowerarm", "hand")); la, lb = np.linalg.norm(J[b] - J[a]), np.linalg.norm(J[c] - J[b]); S = P[a]; d = cible - S; r = min(np.linalg.norm(d), (la + lb) * .995); u = unit(d)
    x = (la * la + r * r - lb * lb) / (2 * r); h = np.sqrt(max(la * la - x * x, 0)); pl = pole - S; pl = unit(pl - u * (pl @ u)); E = S + u * x + pl * h; W = S + u * r
    G[a] = swing(G[a] @ (J[b] - J[a]), E - S) @ G[a]; G[b] = swing(G[b] @ (J[c] - J[b]), W - E) @ G[b]
    return W


def soldat(corps, tenue, coiffe, pose, n):
    d = d_(**corps); L = flat([tenue(d), d.eyes(), coiffe(d)]); m = merge(L, d.lift); rig = Rig(d)
    A = standing(rig, CLIPS["idle"][1]); G = {b: A["G"][b][0].copy() for b in A["G"]}; pel = A["pel"][:1]; f = lambda: {b: v[0] for b, v in rig.fk({b: g[None] for b, g in G.items()}, pel).items()}
    pose(rig, G, f); P = f(); lift = np.array([0, d.lift, 0]); o = []
    for B in (dict(visage=int(1300 * n), peau=int(420 * n), tissu=int(2300 * n), pieds=int(300 * n), tete=int(330 * n), charge=int(420 * n), yeux=int(60 * n), tel=0), dict(visage=170, peau=60, tissu=420, pieds=70, tete=110, charge=60, yeux=0, tel=0)):
        use, tri = lod(m, B); v = m.v[use] - lift; nn = m.n[use]; W = m.W[use]; W = W / (W.sum(1, keepdims=True) + 1e-9); V = np.zeros_like(v); N = np.zeros_like(nn)
        for i, b in enumerate(BONES):
            w = W[:, i:i + 1]
            if w.max() < 1e-4: continue
            g = G.get(b, np.eye(3)); V += w * ((v - rig.J[b]) @ g.T + P[b]); N += w * (nn @ g.T)
        o.append([V + lift, nrm(N), tri, m.ao[use].copy(), m.mat[use]])
    return o, P


def pose_dupont(rig, G, f):
    P = f(); bras(rig, G, P, "l", P["upperarm_l"] + np.array([.50, .015, -.03]), P["upperarm_l"] + np.array([.2, -.6, -.5])); P = f()
    for b in ["hand_l"] + [x for x in FING if x.endswith("_l")]: G[b] = Ro.from_euler("z", -.30).as_matrix() @ G[b]
    bras(rig, G, P, "r", P["upperarm_r"] + np.array([-.02, -.40, .22]), P["upperarm_r"] + np.array([-.6, -.3, -.4]))
    for b in ("head", "neck_01"): G[b] = Ro.from_euler("yx", [.10 if b == "neck_01" else .18, -.04]).as_matrix() @ G[b]


def pose_demba(rig, G, f):
    P = f(); bras(rig, G, P, "l", P["upperarm_l"] + np.array([.16, -.30, .30]), P["upperarm_l"] + np.array([.5, -.6, -.1]))
    P = f(); bras(rig, G, P, "r", P["upperarm_r"] + np.array([-.06, -.52, .04]), P["upperarm_r"] + np.array([-.3, -.3, -.6]))
    for b in ("head", "neck_01"): G[b] = Ro.from_euler("yx", [-.06 if b == "neck_01" else -.10, -.05]).as_matrix() @ G[b]


def tube(p0, p1, r, k=8):
    p0, p1 = np.asarray(p0, float), np.asarray(p1, float); d = unit(p1 - p0); u = unit(np.cross(d, [0, 0, 1.0])); w = np.cross(d, u); t = np.arange(k) / k * 2 * np.pi; n = np.outer(np.cos(t), u) + np.outer(np.sin(t), w)
    v = np.concatenate([p0 + n * r, p1 + n * r, [p1]]); nn = np.concatenate([n, n, [d]]); tri = []
    for i in range(k): j = (i + 1) % k; tri += [[i, j, k + j], [i, k + j, k + i], [k + i, k + j, 2 * k]]
    c = np.cross(v[tri[0][1]] - v[tri[0][0]], v[tri[0][2]] - v[tri[0][0]]); tri = np.array(tri); tri = tri if c @ n[0] > 0 else tri[:, ::-1]
    return [v, nn, tri, np.ones(len(v)), np.full(len(v), TRIM)]


H1 = dict(male=1, age=.50, muscle=.62, weight=.50, height=.53, prop=.75, extra=(("head/head-oval", .3), ("nose/nose-scale-horiz-decr", .9)))
H2 = dict(male=1, age=.46, muscle=.66, weight=.46, height=.55, prop=.8, extra=(("chin/chin-width-decr", .1),))


def build():
    D, PD = soldat(H1, capote, casque, pose_dupont, 1.0); T, PT = soldat(H2, vareuse, chechia, pose_demba, 1.0); r = []
    for k in (0, 1):
        L = []
        for (v, n, t, ao, mat), dx, yaw in ((D[k], -.30, .10), (T[k], .29, -.06)):
            c, s = np.cos(yaw), np.sin(yaw); R = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]]); L.append([v @ R.T + [dx, 0, 0], n @ R.T, t, ao, mat])
        c, s = np.cos(-.06), np.sin(-.06); h = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]]) @ PT["middle_01_l"] + [.29, 0, 0]
        L += [tube(h + [.03, -h[1] + .02, .06], h + [-.012, .46, -.028], .017, 8 if k == 0 else 4), tube(h + [.03, -h[1] + .02, .06], h + [.004, -.12, .008], .032, 6 if k == 0 else 4)]     # fusil, crosse au sol
        o = np.cumsum([0] + [len(p[0]) for p in L]); r.append([np.concatenate([p[i] for p in L]) if i != 2 else np.concatenate([p[2] + a for p, a in zip(L, o)]) for i in range(5)])
    return r


if __name__ == "__main__":
    near, far = build(); np.savez_compressed(OUT, **{f"{a}{k}": v.astype("f4" if k in "vno" else "i4") for a, L in (("n", near), ("f", far)) for k, v in zip("vntom", L)})
    print("triangles", len(near[2]), len(far[2]), "fichier", os.path.getsize(OUT) // 1024, "Ko")
    if len(sys.argv) > 1:
        from look import shade
        from PIL import Image
        im = []
        for y in (0, -35, 40, 180):
            v, n, t, ao, mat = near; col = np.array([.50, .47, .36]) * (.45 + .55 * np.clip(ao, 0, 1))[:, None]; im.append(shade(v, t, col, y, 760, 560, 0, .98, 370))
        W = Image.new("RGB", (560 * 4, 760)); [W.paste(a, (560 * i, 0)) for i, a in enumerate(im)]; W.save(sys.argv[1])
