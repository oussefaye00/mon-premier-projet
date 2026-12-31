"""Arbres : caïlcédrat, neem, flamboyant, cocotier, palmier royal. Troncs en tubes, feuillage en touffes de cartes orientées."""
import numpy as np
from meshkit import Mesh

BARK = (112, 92, 74)


def card(m, c, d, up, w, h, col, uv, sway):
    """Carte de feuillage centrée en c ; d : direction horizontale de la carte."""
    d = d / np.linalg.norm(d); a = c - d * w / 2; b = c + d * w / 2; u = up * h
    n = np.cross(d, up); n /= np.linalg.norm(n) + 1e-6
    v = np.array([a - u / 2, b - u / 2, b + u / 2, a + u / 2])
    m.add(v, (n + [0, 1.2, 0]) / np.linalg.norm(n + [0, 1.2, 0]), [[uv[0], uv[3]], [uv[2], uv[3]], [uv[2], uv[1]], [uv[0], uv[1]]], (*np.clip(col, 0, 255).astype(int), int(sway)), (1, 0, 0, 0), [0, 2, 1, 0, 3, 2])


def limb(m, a, b, r0, r1, sides=6):
    m.tube(a, b, r0, r1, (*BARK, 0), sides=sides, caps=False)


# même planche que les garde-corps : feuillage, fleurs, palme (voir cut_atlas.py)
LEAF, FLOWER, FROND = (.002, .002, .498, .498), (.502, .002, .998, .498), (0, .5, 1, .75)


def broad(r, h=9.0, crown=4.2, dens=46, col=(70, 116, 52), flower=0.0, low=False):
    m = Mesh(); th = h * .42; lean = (r.random(2) - .5) * .8
    top = np.array([lean[0], th, lean[1]]); k = 5 if low else 7
    limb(m, (0, -.3, 0), top * .55, .34, .24, k); limb(m, top * .55, top, .24, .2, k); tips = []
    nb = 3 if low else 5
    for i in range(nb):
        a = i * 2 * np.pi / nb + r.random() * .7; L = crown * (.55 + .25 * r.random()); e = top + np.array([np.cos(a) * L, h * .22 + h * .12 * r.random(), np.sin(a) * L]); mid = (top + e) / 2 + [0, .35, 0]
        limb(m, top, mid, .15, .1, 4); limb(m, mid, e, .1, .04, 4); tips += [e, mid]
    cc = np.array([lean[0], h * .74, lean[1]])
    for i in range(dens if not low else dens // 4):
        d = r.normal(size=3); d /= np.linalg.norm(d); d[1] = abs(d[1]) * .9 - .25
        p = cc + d * np.array([crown, h * .27, crown]) * (.62 + .36 * r.random())
        s = (1.5 + 1.1 * r.random()) * (crown / 4.2) * (1.9 if low else 1.0); nn = d + r.normal(size=3) * .42; nn /= np.linalg.norm(nn); q = np.cross([0, 1, 0], nn); q = q / (np.linalg.norm(q) + 1e-6) if abs(nn[1]) < .97 else np.array([1.0, 0, 0]); up = np.cross(nn, q)     # chaque touffe tourne sa face vers l'extérieur : jamais vue par la tranche de face
        t = (r.random() - .5) * 1.2; q, up = q * np.cos(t) + up * np.sin(t), up * np.cos(t) - q * np.sin(t)
        li = .62 + .5 * (p[1] - cc[1] + h * .27) / (h * .54) + .12 * r.random(); f = r.random() < flower and d[1] > -.05
        card(m, p, q, up, s, s * .82, np.array((226, 74, 40) if f else col) * li, FLOWER if f else LEAF, 90 + 120 * r.random())
    return m


def palm(r, h=10.0, royal=False, low=False):
    m = Mesh(); bend = 0.0 if royal else 1.4; n = 3 if low else 6; P = [np.array([bend * (t ** 2), h * t - (.3 if t == 0 else 0), 0]) for t in np.linspace(0, 1, n)]
    for i in range(n - 1):
        t = i / (n - 1); rad = (.30 + .10 * np.sin(np.pi * min(1, t * 1.3))) if royal else .2 - .06 * t; rad2 = (.30 + .10 * np.sin(np.pi * min(1, (t + 1 / (n - 1)) * 1.3))) * (1 if i < n - 2 else .75) if royal else .2 - .06 * (t + .2)
        m.tube(P[i], P[i + 1], rad, rad2, (176, 170, 156, 0) if royal else (138, 118, 94, 0), sides=5 if low else 8, caps=False)
    top = P[-1]
    if royal: m.tube(top, top + [0, 1.3, 0], .22, .12, (96, 138, 62, 0), sides=6, caps=False); top = top + [0, 1.25, 0]
    k = 8 if low else 15
    for i in range(k):
        a = i * 2.399 + .3 * r.random(); el = .95 - 1.25 * (i / k); L = (3.4 if royal else 3.1) * (.9 + .2 * r.random()); d = np.array([np.cos(a), 0, np.sin(a)]); side = np.array([-d[2], 0, d[0]]); seg = 2 if low else 4; p = top.copy(); ang = el; c = np.array((82, 126, 58)) * (.75 + .35 * (1 - i / k)); w = .72
        for s in range(seg):
            q = p + (d * np.cos(ang) + np.array([0, np.sin(ang), 0])) * L / seg; ww = w * (1.0 if s < seg - 1 else .75); v0, v1 = s / seg, (s + 1) / seg; nn = np.cross(q - p, side); nn /= np.linalg.norm(nn)
            if nn[1] < 0: nn = -nn
            for sg in (-1, 1):
                sa = side * sg * w - np.array([0, .30 * w, 0]); sb = side * sg * ww - np.array([0, .30 * ww, 0]); V = np.array([p, q, q + sb, p + sa]); idx = [0, 2, 1, 0, 3, 2] if np.dot(np.cross(V[1] - V[0], V[3] - V[0]), nn) > 0 else [0, 1, 2, 0, 2, 3]
                m.add(V, nn, [[v0, .625], [v1, .625], [v1, .625 + .123 * sg], [v0, .625 + .123 * sg]], (*np.clip(c, 0, 255).astype(int), int(40 + 200 * (s + .5) / seg)), (1, 0, 0, 0), idx)
            p, w = q, ww; ang -= .42 + .12 * r.random()
    return m


def kinds():
    """Nom -> (niveau proche, niveau lointain)."""
    out = {}
    def R(s): return np.random.default_rng(s)
    out["cailcedrat"] = (broad(R(1), 11.5, 5.0, 60, (64, 104, 50)), broad(R(1), 11.5, 5.0, 60, (64, 104, 50), low=True))
    out["neem"] = (broad(R(2), 7.6, 3.4, 44, (92, 134, 58)), broad(R(2), 7.6, 3.4, 44, (92, 134, 58), low=True))
    out["flamboyant"] = (broad(R(3), 6.8, 4.4, 48, (92, 132, 60), .42), broad(R(3), 6.8, 4.4, 48, (92, 132, 60), .42, low=True))
    out["cocotier"] = (palm(R(4), 9.5), palm(R(4), 9.5, low=True)); out["royal"] = (palm(R(5), 11.0, True), palm(R(5), 11.0, True, low=True))
    return out


if __name__ == "__main__":
    for k, (a, b) in kinds().items(): print(k, a.tris, b.tris)
