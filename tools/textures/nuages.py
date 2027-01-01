"""Nuages répétables : R cumulus (perlin gonflé de worley), G détail fin, B cirrus étirés, A altocumulus en écailles. -> game/assets/tex/nuages.png"""
import os, numpy as np
from PIL import Image
from scipy.spatial import cKDTree
from scipy.ndimage import map_coordinates
N = 1024; rg = np.random.default_rng(12); yy, xx = np.mgrid[0:N, 0:N] / N


def value(f, s):
    g = np.random.default_rng(s).random((f, f)); g = np.pad(g, ((3, 4), (3, 4)), mode="wrap"); return map_coordinates(g, [yy * f + 3, xx * f + 3], order=3, mode="wrap")


def fbm(f, o, s, k=.5): a = sum(value(f * 2 ** i, s + i) * k ** i for i in range(o)); return (a - a.min()) / (a.max() - a.min())


def worley(f, s):
    r = np.random.default_rng(s); i, j = np.mgrid[0:f, 0:f]; p = np.stack([(i + r.random((f, f))) / f, (j + r.random((f, f))) / f], -1).reshape(-1, 2); q = np.concatenate([p + [a, b] for a in (-1, 0, 1) for b in (-1, 0, 1)]); d, _ = cKDTree(q).query(np.stack([yy, xx], -1).reshape(-1, 2), workers=4); return 1 - np.clip(d.reshape(N, N) * f, 0, 1)


n = lambda a: (a - a.min()) / (a.max() - a.min())
bill = n(worley(9, 1) * .55 + worley(20, 2) * .28 + worley(44, 3) * .14 + worley(95, 4) * .07)
base = fbm(4, 7, 10, .52); cum = n(base * .62 + bill * .46)
det = n(worley(38, 21) * .5 + worley(80, 22) * .3 + fbm(40, 4, 23) * .5)
w1, w2 = fbm(3, 4, 30), fbm(3, 4, 40); f = fbm(6, 7, 50, .6); cir = map_coordinates(f, [((yy * 1.0 + (w1 - .5) * .22) % 1) * N, ((xx * 1.0 + (w2 - .5) * .10 + yy * 2.0) % 1) * N], order=1, mode="wrap")
st = np.stack([value(f_, 60 + i) for i, f_ in enumerate((5, 9))]).mean(0); cir = n(cir * .7 + st * .3)
alto = n(worley(26, 70) * .5 + worley(52, 71) * .3 + fbm(3, 4, 72) * .9)
u = np.stack([cum, det, cir, alto], -1); rk = lambda a: np.interp(a, np.quantile(a, np.linspace(0, 1, 512)), np.linspace(0, 1, 512))          # répartition uniforme : un seuil donne directement la part de ciel couverte
u = np.stack([rk(u[..., k]) for k in range(4)], -1); Image.fromarray((u * 255 + rg.random(u.shape) * .99).astype("u1")).save(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game", "assets", "tex", "nuages.png"))
