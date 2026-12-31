"""Textures des personnages : visage (peau, lèvres, barbe, sourcils) et tissus (wax, bazin, jean, dentelle...)."""
import sys, os
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
from scipy.interpolate import LinearNDInterpolator
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from human import Human, base, region
from outfit import Dresser, sm, lerp, nrm

OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True); rng = np.random.default_rng(5)


def noise(n, s, seed):
    """Bruit lisse répétable, moyenne 0, écart-type 1."""
    r = np.random.default_rng(seed).standard_normal((n, n)); r = nd.gaussian_filter(r, s, mode="wrap"); return (r - r.mean()) / r.std()


def face(N=1024):
    h = Human(); d = Dresser(h); V, T, F, G = base(); q = F[G["body"]][:, :, 0]; v = h.v; uv = Dresser.head_uv(); n = d.gn("body"); f = -d.neck_plane(.13); side = (d.sides(d.arm) + d.sides(d.leg)) > 0
    # creux du modelé : écart à la moyenne des voisins
    acc = np.zeros_like(v); cnt = np.zeros(len(v))
    for i in range(4): np.add.at(acc, q[:, i], v[q[:, (i + 1) % 4]] + v[q[:, (i - 1) % 4]]); np.add.at(cnt, q[:, i], 2)
    conc = ((acc / np.maximum(cnt, 1)[:, None] - v) * n).sum(1)
    for _ in range(2):
        a = np.zeros(len(v))
        for i in range(4): np.add.at(a, q[:, i], conc[q[:, (i + 1) % 4]] + conc[q[:, (i - 1) % 4]])
        conc = .5 * conc + .5 * a / np.maximum(cnt, 1)
    up, lo = region("mouth/mouth-upperlip-volume-incr"), region("mouth/mouth-lowerlip-volume-incr"); c = d.J["head"]; rad = np.hypot(v[:, 0], v[:, 2] - c[2] - .015); out = (n[:, 0] * v[:, 0] + n[:, 2] * (v[:, 2] - c[2] - .015)) / np.maximum(rad, 1e-4)
    i = np.unique(q[(f[q] > -.01).all(1)]); i = i[~side[i] & (out[i] > -.25)]
    cell = np.round(uv[i] * 330).astype(int); key = cell[:, 0] * 1000 + cell[:, 1]; o = np.lexsort((-rad[i], key)); k = np.unique(key[o], return_index=True)[1]; i = i[o][k]
    P = uv[i]; A = np.column_stack([v[i], conc[i], up[i], lo[i], out[i]]); P3 = np.concatenate([P, P - [1, 0], P + [1, 0]]); A3 = np.concatenate([A] * 3); gx, gy = np.meshgrid((np.arange(N) + .5) / N, (np.arange(N) + .5) / N); M = LinearNDInterpolator(P3, A3)(gx, gy); bad = np.isnan(M[..., 0]); ix = nd.distance_transform_edt(bad, return_distances=False, return_indices=True); M = M[ix[0], ix[1]]; X, Y, Z, C, U, L, _ = np.moveaxis(M, 2, 0); X, Y, Z = (nd.gaussian_filter(nd.median_filter(k, 9), 2.5, mode=("nearest", "wrap")) for k in (X, Y, Z)); ax = np.abs(X)
    eye = (d.eye["l"].min(0) + d.eye["l"].max(0)) / 2; ex, ey = abs(eye[0]), eye[1]; ym = v[up + lo > .3][:, 1].mean() if (up + lo > .3).any() else ey - .065; front = (Z > c[2] + .02).astype(float); print("oeil", ex, ey, "bouche", ym, "nez", v[np.argmax(v[:, 2] * (v[:, 1] > ym) * (v[:, 1] < ey))])
    ns = lambda s, k: noise(N, s, k); alb = 1 + .022 * ns(1.0, 1) + .012 * ns(5, 2) + .014 * ns(28, 3)
    crease = nd.gaussian_filter(np.clip(C / np.percentile(C[front > 0], 98.5), 0, 1.4), 1.6); fold = np.exp(-(((ax - .012) / .009) ** 2 + ((Y - ym - .032) / .008) ** 2)); alb *= 1 - nd.gaussian_filter(crease, 5) * (.10 + .25 * fold); ridge = nd.gaussian_filter(np.clip(-C / np.percentile(-C[front > 0], 98), 0, 1), 5); alb *= 1 + .10 * ridge
    de = np.hypot((ax - ex) / .0165, (Y - ey) / .0088); alb *= 1 - .16 * np.exp(-((de - 1.5) / .9) ** 2) * front; lash = np.exp(-((de - 1.02) / .13) ** 2) * front * sm(ey - .009, ey + .001, Y); alb *= 1 - .62 * lash          # contour de l'oeil
    alb *= 1 + .07 * np.exp(-((ax / .035) ** 2 + ((Y - ey - .045) / .025) ** 2)) * front + .06 * np.exp(-((ax / .009) ** 2 + ((Y - ey + .022) / .02) ** 2)) * front + .05 * np.exp(-(((ax - .043) / .016) ** 2 + ((Y - ey + .030) / .013) ** 2)) * front
    lips = nd.gaussian_filter(sm(.16, .42, np.maximum(U, L)), 1.2) * front * sm(.030, .024, ax); line = nd.gaussian_filter(np.minimum(sm(.15, .5, U), sm(.15, .5, L)), 1.0) * front; alb *= 1 - .45 * line * sm(.030, .02, ax); alb = lerp(alb, alb * (1 + .05 * ns(1.2, 9)), lips)
    t = (ax - .011) / (ex + .020 - .011); yb = ey + .0205 + .0075 * np.sin(np.clip(t, 0, 1) * np.pi * .72) - .003 * np.clip(t - .75, 0, 1) * 4; w = lerp(.0052, .0026, np.clip(t, 0, 1) ** 1.5); hair = .55 + .45 * np.sin((X * 900 * np.sign(X) + (Y - yb) * 700) + 1.3 * ns(3, 12)); brow = np.exp(-((Y - yb) / w) ** 2) * sm(-.10, .08, t) * sm(1.06, .90, t) * front * (.62 + .38 * hair); brow = np.clip(brow * 1.15, 0, 1)
    spk = np.clip(.55 + .5 * ns(.8, 20) + .15 * ns(4, 21), 0, 1); a = np.arctan2(ax, Z - c[2] - .015); chin = sm(ym - .010, ym - .022, Y) * sm(ym - .085, ym - .060, Y); jaw = sm(ym + .035, ym - .012, Y + .012 * sm(.055, .035, ax)) * sm(ym - .075, ym - .055, Y) * sm(.030, .045, ax) * sm(1.95, 1.65, a); mous = np.exp(-((Y - (ym + .0155 - .10 * np.clip(ax - .012, 0, 1))) / .0052) ** 2) * sm(.034, .024, ax); beard = np.clip(np.maximum(np.maximum(chin * sm(.040, .028, ax) * .95, jaw), mous) * front + jaw * (1 - front), 0, 1) * (1 - lips) * spk
    img = np.stack([np.clip(alb * .5, 0, 1), lips, beard, brow], 2); y0 = int(N * .985); img[y0:] = [.5, 0, 0, 0]; Image.fromarray((np.clip(img, 0, 1) * 255 + .5).astype("u1"), "RGBA").save(f"{OUT}/face.png"); return img


# ---------- tissus : R motif vers couleur 2, G filet clair, B lumière (0,5 = neutre), A brillance ----------
S = 512
yy, xx = np.mgrid[0:S, 0:S] / S
def rep(k): return (xx * k) % 1 - .5, (yy * k) % 1 - .5
def aa(d, w=.008): return np.clip(.5 - d / w, 0, 1)


def drawn(fn, seed, k=2):
    """Dessine un motif raccordable : chaque forme est répétée sur les bords."""
    W = S * k; im = Image.new("RGB", (W, W)); D = ImageDraw.Draw(im); r = np.random.default_rng(seed)
    def poly(p, c):
        p = np.asarray(p)
        for ox in (-W, 0, W):
            for oy in (-W, 0, W): D.polygon([tuple(z) for z in p * W + [ox, oy]], fill=c)
    fn(poly, r); return np.asarray(im.resize((S, S), Image.LANCZOS), float) / 255


def cloth():
    n = lambda s, k: noise(S, s, k); L = []; weave = .5 + .035 * np.sin(xx * 2 * np.pi * 128) * np.sin(yy * 2 * np.pi * 128); z = np.zeros((S, S)); add = lambda r, g, b, a: L.append(np.clip(np.stack([r, g, b, np.broadcast_to(a, (S, S))], 2), 0, 1))
    add(z, z, .5 + .02 * np.sin(yy * 2 * np.pi * 170) + .020 * n(.8, 1) + .03 * n(22, 2), .12)                                             # 0 jersey
    tw = np.sin((xx + yy) * 2 * np.pi * 96); fade = np.clip(.5 + .16 * n(40, 4) + .10 * n(1.6, 5), 0, 1); add(z, fade * .13, .47 + .055 * tw + .035 * n(.8, 6), .10)      # 1 jean délavé
    r_, g_ = z.copy(), z.copy()                                                                                                          # 2 wax « disques »
    for cx, cy, R in ((.25, .25, .215), (.75, .75, .215), (.75, .25, .10), (.25, .75, .10)):
        X, Y = ((xx - cx + .5) % 1) - .5, ((yy - cy + .5) % 1) - .5; d = np.hypot(X, Y); a = np.arctan2(Y, X); m = d < R; ring = np.sin(d * 2 * np.pi * (24 if R > .15 else 30)) > .15; ray = np.sin(a * 24 + d * 40) > .1; r_ = np.where(m, np.where(d < R * .38, ray, ring), r_); g_ = np.where((np.abs(d - R) < .010) | (d < R * .10), 1, g_)
    crk = np.abs(n(3, 8)) < .035; add(nd.gaussian_filter(r_.astype(float), .7), nd.gaussian_filter(np.maximum(g_, crk * .5), .7), weave + .02 * n(18, 9), .28)
    def leaves(p, r):                                                                                                                    # 3 wax « feuillage »
        for _ in range(26):
            c = r.random(2); t = r.random() * 6.28; l = r.uniform(.07, .13); u = np.array([np.cos(t), np.sin(t)]); w = np.array([-u[1], u[0]]); s = np.linspace(0, 1, 16); f = np.sin(s * np.pi) ** .8 * l * .30; L_ = c + u * (s * l)[:, None]; p(np.concatenate([L_ + w * (f * 1.22)[:, None], (L_ - w * (f * 1.22)[:, None])[::-1]]), (0, 255, 0)); p(np.concatenate([L_ + w * f[:, None], (L_ - w * f[:, None])[::-1]]), (255, 0, 0))
            for e in np.linspace(.2, .8, 5): a = c + u * l * e; q = np.sin(e * np.pi) ** .8 * l * .24; [p([a, a + w * sg * q + u * .012, a + u * .006], (0, 255, 0)) for sg in (1, -1)]
    im = drawn(leaves, 3); add(im[..., 0], im[..., 1], weave + .02 * n(18, 10), .28)
    X, Y = rep(4); dl = np.abs(X) + np.abs(Y); r_ = ((dl < .42) & (dl > .30)) | (dl < .16); g_ = (np.abs(dl - .47) < .022) | (np.abs(dl - .23) < .02); X2, Y2 = rep(16); r_ = r_ | ((np.hypot(X2, Y2) < .17) & (dl > .52)); add(nd.gaussian_filter(r_.astype(float), .7), nd.gaussian_filter(g_.astype(float), .7), weave, .28)      # 4 losanges
    X, Y = rep(3); a = np.arctan2(Y, X); d = np.hypot(X, Y); fl = d < .30 + .12 * np.cos(a * 8); X3, Y3 = (xx * 3 + .5) % 1 - .5, (yy * 3 + .5) % 1 - .5; a3 = np.arctan2(Y3, X3); d3 = np.hypot(X3, Y3); fl = fl ^ (d < .12) | (d3 < .17 + .07 * np.cos(a3 * 4)); fl = nd.gaussian_filter(fl.astype(float), 1); add(z, z, .47 + .10 * fl + .012 * np.sin(yy * 2 * np.pi * 128), .45 + .35 * fl)        # 5 bazin damassé
    st = np.sin(xx * 2 * np.pi * 16) > .55; st2 = np.abs((xx * 16) % 1 - .75) < .035; add(nd.gaussian_filter(st.astype(float), .6), nd.gaussian_filter(st2.astype(float), .6), weave, .16)                 # 6 rayures
    ch = .5 * (np.sin(xx * 2 * np.pi * 14) > 0) + .5 * (np.sin(yy * 2 * np.pi * 14) > 0); add(ch * .8, z, weave, .14)                    # 7 petits carreaux
    def brod(p, r):                                                                                                                     # 8 plastron brodé, placé (u 0..1 en largeur, v 0..1 vers le bas)
        for k, c in ((1.0, 255), (.84, 0), (.70, 255), (.60, 0)):
            w = .175 * k; h = .80 * k; t = np.linspace(0, 1, 24); pts = np.concatenate([np.stack([.5 - w - .15 * k * (1 - t) ** 3, t * h], 1), np.stack([.5 - w * (1 - t), h + .13 * k * np.sin(t * np.pi / 2)], 1), np.stack([.5 + w * t, h + .13 * k * np.cos(t * np.pi / 2)], 1), np.stack([.5 + w + .15 * k * (t) ** 3, (1 - t) * h], 1)]); p(np.clip(pts, .001, .999), (c, 0, 0))
        for i in range(11):
            y = .10 + i * .066
            for sg in (-1, 1): a = np.linspace(0, 6.28, 14); p(np.stack([.5 + sg * .052 + .020 * np.cos(a), y + .024 * np.sin(a)], 1), (255, 0, 0)); p(np.stack([.5 + sg * .052 + .009 * np.cos(a), y + .011 * np.sin(a)], 1), (0, 255, 0))
        for i in range(26):
            y = .03 + i * .031
            for sg in (-1, 1): x = .5 + sg * (.200 + .15 * max(0, 1 - y / .80) ** 3); a = np.linspace(0, 6.28, 10); p(np.clip(np.stack([x + .012 * np.cos(a), y + .013 * np.sin(a)], 1), .001, .999), (255, 0, 0))
    im = drawn(brod, 4); th = .5 + .10 * np.sin((xx * 1.0 + yy * .35) * 2 * np.pi * 110); m = np.maximum(im[..., 0], im[..., 1]); add(im[..., 0], im[..., 1], np.where(m > .3, th, .5), .12 + .35 * m)
    X, Y = rep(6); d = np.hypot(X, Y); a = np.arctan2(Y, X); hole = (d < .12) | (np.abs(d - .27) < .055) & (np.cos(a * 8) > .1); net = (np.sin(xx * 2 * np.pi * 60) * np.sin(yy * 2 * np.pi * 60) > .35) & (d > .38); h_ = nd.gaussian_filter((hole | net).astype(float), .7); add(z, z, .52 - .20 * h_ + .02 * n(20, 11), .22)          # 9 dentelle
    A = np.concatenate(L); Image.fromarray((A * 255 + .5).astype("u1"), "RGBA").save(f"{OUT}/cloth.png"); return L


if __name__ == "__main__":
    f = face(); L = cloth(); print("tissus", len(L))
    v = np.concatenate([f[..., :1]] * 3, 2); v = v * (1 - f[..., 1:2] * [0.1, .45, .4]); v *= 1 - f[..., 2:3] * .7; v *= 1 - f[..., 3:4] * .85; Image.fromarray((np.clip(v, 0, 1) * 255).astype("u1")).save(f"{OUT}/voir_face.png"); c1, c2, c3 = np.array([.75, .45, .10]), np.array([.10, .15, .35]), np.array([.95, .92, .85]); t = [np.clip((c1 * (1 - a[..., :1]) + c2 * a[..., :1]) * (1 - a[..., 1:2]) + c3 * a[..., 1:2], 0, 1) * a[..., 2:3] * 2 for a in L]; Image.fromarray((np.clip(np.concatenate([np.concatenate(t[:5], 1), np.concatenate(t[5:], 1)]), 0, 1) * 255).astype("u1")).save(f"{OUT}/voir_cloth.png")
    # nuancier : tissus (2 rangées), puis peaux 0-7, chaussures 8-15, pantalons 16-23, cheveux 24-31
    hx = lambda t: [[int(c[i:i + 2], 16) for i in (0, 2, 4)] for c in t.split()]
    a = hx("f2efe6 e8e2d0 9cc3df 5f93c4 2f5f9e 22386b 1c7a86 2ba39a 1f7a52 5b9a45 a9b83c e3b52b d9952a c96a2a b8452f 9c2532 7a1f3d b23a6e d9739a 7b4a8f 4c2f63 3b2a24 6d4a32 a57b52 cbb08a 8c8c8a 55585c 26282c d8472f f0d9a0 b9d7c2 d7c3dd"); b = hx("1c2340 d9a62e f2efe6 b8452f 1c7a86 e3b52b 26282c 9c2532 f0d9a0 2f5f9e 1f7a52 d9739a 6d4a32 f2efe6 d9a62e 22386b c96a2a 2ba39a f2efe6 e3b52b d8472f cbb08a f0d9a0 9c2532 1c2340 f2efe6 d9a62e e3b52b 1f7a52 22386b b23a6e 1c7a86")
    c = hx("8a5f45 7a5139 6b4631 5d3b29 4f3122 42281c 362017 2b1a13 e6e3dc 2a2a2c 5a3b26 8c8c8a 9c2532 22386b c9a36a 3b3b3b 3d5578 2b3f60 55708f 1f2a3d 3a3a3c 8a7a5e 5b5548 23231f 0d0b0a 100d0b 140f0c 0b0a0a 6e6a66 a8a49e 17110d 0d0b0a"); Image.fromarray(np.array([a, b, c], "u1")).save(f"{OUT}/palette.png")
