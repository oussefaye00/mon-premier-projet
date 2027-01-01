"""Assemble les portraits du carnet et tire la photo de Sokhna (images sorties de game/tools/portraits.gd).
python portraits.py <dossier des prises> <dossier des textures du jeu>"""
import sys, os
import numpy as np
from PIL import Image, ImageFilter

src, out = sys.argv[1:3]
WHO = ["coumba", "sarr", "pape", "sokhna", "maimouna", "ibou"]


def portraits():
    w = 256; sheet = Image.new("RGB", (w * 6, w)); g = np.mgrid[0:512, 0:512] / 511.0; d = np.hypot(g[1] - .5, g[0] - .42)
    for k, n in enumerate(WHO):
        a = np.asarray(Image.open(f"{src}/{n}.png").convert("RGB")).astype(float); bg = a[4, 4]; m = np.clip((np.abs(a - bg).sum(2) - 6) / 30, 0, 1)[..., None]
        fond = bg * (1.28 - .75 * d)[..., None] + 18 * np.clip(1 - d * 2.2, 0, 1)[..., None]                    # halo derrière la tête
        sheet.paste(Image.fromarray(np.clip(a * m + fond * (1 - m), 0, 255).astype("u1")).resize((w, w), Image.LANCZOS), (k * w, 0))
    sheet.save(f"{out}/portraits.png", optimize=True)


def photo():
    a, b = (Image.open(f"{src}/photo_{k}.png").convert("RGB") for k in "ab"); A, B = np.asarray(a).astype(float), np.asarray(b).astype(float)
    from scipy import ndimage as nd
    d = nd.binary_closing(np.abs(A - B).sum(2) > 24, iterations=2); q, n = nd.label(d); t = nd.sum(d, q, range(1, n + 1)); d = np.isin(q, 1 + np.flatnonzero(t > 1500))          # ne garde que les silhouettes
    d = nd.binary_fill_holes(d).astype("u1") * 255; h = d.shape[0]
    m = Image.fromarray(d).filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(5)).filter(ImageFilter.MedianFilter(5)).filter(ImageFilter.GaussianBlur(1.0)); m = np.asarray(m).astype(float)[..., None] / 255
    y = np.arange(h)[:, None, None] / h; flou = np.asarray(b.filter(ImageFilter.GaussianBlur(3.2))).astype(float); mi = np.asarray(b.filter(ImageFilter.GaussianBlur(1.2))).astype(float)
    k = np.clip((y - .68) / .2, 0, 1); fond = flou * (1 - k) + mi * k; c = (A * m + fond * (1 - m)) / 255                    # net sur eux, flou derrière
    c = c ** .94; c = c * [1.05, 1.0, .90] + [.015, .010, .0]; g = np.mgrid[0:c.shape[0], 0:c.shape[1]]; r = np.hypot((g[0] / c.shape[0] - .5) * .9, (g[1] / c.shape[1] - .5)) ; c *= (1 - .55 * np.clip(r - .28, 0, 1))[..., None]
    c += np.random.default_rng(3).normal(0, .012, c.shape[:2])[..., None]
    Image.fromarray((np.clip(c, 0, 1) * 255).astype("u1")).save(f"{out}/photo_ibou.jpg", quality=88, optimize=True)


if all(os.path.exists(f"{src}/{n}.png") for n in WHO): portraits()
if os.path.exists(f"{src}/photo_a.png"): photo()
