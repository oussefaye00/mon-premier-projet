"""Planche découpée 1024 x 1024 : feuillage, fleurs, palme, quatre garde-corps. Couleur neutre, teintée par sommet."""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
OUT = sys.argv[1]; Q = 2; S = 1024 * Q
r = np.random.default_rng(3)
im = Image.new("RGBA", (S, S), (150, 150, 150, 0)); d = ImageDraw.Draw(im)


def leaf(x, y, a, L, w, c):
    u = np.array([np.cos(a), np.sin(a)]); v = np.array([-u[1], u[0]]); p = np.array([x, y])
    t = np.array([0, .18, .45, .75, 1.0]); k = np.array([0, .8, 1, .6, 0]) * w
    pts = [tuple(p + u * L * a_ + v * b_) for a_, b_ in zip(t, k)] + [tuple(p + u * L * a_ - v * b_) for a_, b_ in zip(t[::-1], k[::-1])]
    d.polygon(pts, fill=c); m = p + u * L; d.line([tuple(p), tuple(m)], fill=tuple(int(q * .82) for q in c[:3]) + (255,), width=Q)


def cluster(x0, y0, s, n, L, w, flower=False):
    cx, cy = x0 + s / 2, y0 + s / 2; o = []
    for i in range(n):
        a = r.random() * 6.283; q = s * .40 * r.random() ** .55; o.append((q, a))
    for q, a in sorted(o, reverse=True):
        x, y = cx + q * np.cos(a), cy + q * np.sin(a) * .95; g = int(120 + 120 * r.random() * (1.05 - q / s) + 20 * (y < cy)); c = (min(255, g + 6), min(255, g + 8), g, 255); b = a + r.normal(0, .8); l = L * (.7 + .6 * r.random())
        if max(abs(x + np.cos(b) * l - cx), abs(y + np.sin(b) * l - cy)) < s * .49: leaf(x, y, b, l, w, c)
        if flower and r.random() < .75:
            R = L * .34
            for k in range(5):
                t = k * 1.257 + a; fx, fy = x + np.cos(t) * R * .8, y + np.sin(t) * R * .8
                if max(abs(fx - cx), abs(fy - cy)) < s * .47: d.ellipse([fx - R * .62, fy - R * .62, fx + R * .62, fy + R * .62], fill=(min(255, g + 70), min(255, g + 60), min(255, g + 60), 255))


H = S // 2
cluster(0, 0, H, 620, 74, 15)
cluster(H, 0, H, 520, 70, 17, True)
# palme : nervure horizontale, folioles inclinées
y0 = H + S // 8
for i in range(150):
    t = i / 150
    for sg in (-1, 1):
        x = 8 + t * (S - 60); L = (S // 8 - 14) * (1 - .55 * t ** 2.2) * (.45 + .55 * min(1, t * 6 + .2)) * (.88 + .16 * r.random()); a = sg * (1.15 - .55 * t + .06 * r.normal()); g = int(140 + 90 * r.random()); u = np.array([np.cos(a), np.sin(a)]); p = np.array([x, y0]); v = np.array([-u[1], u[0]]) * 7.4
        d.polygon([tuple(p - v), tuple(p + u * L * .55 - v * .8), tuple(p + u * L), tuple(p + u * L * .55 + v * .8), tuple(p + v)], fill=(g, g, int(g * .96), 255))
d.polygon([(0, y0 - 11), (S - 40, y0 - 3), (S - 40, y0 + 3), (0, y0 + 11)], fill=(214, 206, 180, 255))
# garde-corps (256 x 256 chacun : 3,2 m x 0,98 m)
P = 256 * Q; Y = 768 * Q; W = (235, 235, 235, 255); K = (200, 200, 200, 255)


def rail(k, f):
    """Dessine un motif dans sa propre case, sans déborder sur les voisines."""
    g = Image.new("RGBA", (P, P), (150, 150, 150, 0)); e = ImageDraw.Draw(g); f(e)
    e.rectangle([0, 0, P, 15 * Q], fill=W); e.rectangle([0, P - 22 * Q, P, P - 12 * Q], fill=K); im.paste(g, (k * P, Y))


def tubes(e):
    for f in (.27, .47, .67): e.rectangle([0, int(P * f), P, int(P * f) + 11 * Q], fill=K)
    for i in range(5): e.rectangle([int(P * i / 4) - 3 * Q, 0, int(P * i / 4) + 3 * Q, P - 12 * Q], fill=W)


def diamonds(e):
    for i in range(-1, 5):
        a = i * P / 4
        for u, v in ((.9, .05), (.05, .9)): e.line([(a, P * u), (a + P / 4, P * v)], fill=K, width=5 * Q)


def scrolls(e):
    for i in range(17): e.rectangle([int(P * i / 16) - int(1.8 * Q), 0, int(P * i / 16) + int(1.8 * Q), P - 12 * Q], fill=K)
    for i in range(8):
        a = P * (i + .5) / 8; R = P / 24
        for c in (.24, .66): e.ellipse([a - R, P * c - R * 2.6, a + R, P * c + R * 2.6], outline=W, width=3 * Q)


def bars(e):
    for i in range(14): e.rectangle([int(P * (i + .5) / 14) - 2 * Q, 0, int(P * (i + .5) / 14) + 2 * Q, P - 12 * Q], fill=K)


for k, f in enumerate((tubes, diamonds, scrolls, bars)): rail(k, f)
im = im.resize((1024, 1024), Image.LANCZOS)
a = np.asarray(im, "f4").copy()
# étale la couleur sous les zones transparentes, pour éviter les liserés
from scipy import ndimage as nd
al = a[..., 3] / 255; w = al.copy(); c = a[..., :3] * al[..., None]
for s in (2, 6, 20): c2 = np.dstack([nd.gaussian_filter(c[..., k], s) for k in range(3)]); w2 = nd.gaussian_filter(w, s); m = w < .02; c[m] = c2[m]; w[m] = np.maximum(w2[m], 1e-5)
a[..., :3] = np.clip(c / np.maximum(w, 1e-5)[..., None], 0, 255); Image.fromarray(a.astype("u1"), "RGBA").save(f"{OUT}/cut.png"); print("découpes ok", round(float((al > .5).mean()), 2))
