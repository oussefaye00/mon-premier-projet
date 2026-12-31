"""Peinture des véhicules : planches en mètres (profil, avant, arrière), pastilles unies, roues, inscriptions."""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

N, SS = 2048, 2
FONTS = os.environ.get("DAKAR_FONTS", "")
font = lambda n, s: ImageFont.truetype(f"{FONTS}/{n}.ttf", s)
# calques : A = couleur (x peinture si masque), M = (masque peinture, brillance, phare, feu rouge)
MAT, PAINT, PLASTIC, CHROME, GLASS = 20, 130, 60, 190, 255


class Sheet:
    """Une planche : x de x0 à x1, y de 0 à h, en mètres."""

    def __init__(s, x0, x1, h, px):
        s.x0, s.x1, s.h, s.px = x0, x1, h, px; s.w_, s.h_ = int(np.ceil((x1 - x0) * px)), int(np.ceil(h * px)); z = (s.w_ * SS, s.h_ * SS); s.A = Image.new("RGB", z, (255, 255, 255)); s.M = Image.new("RGBA", z, (255, PAINT, 0, 0)); s.a, s.m = ImageDraw.Draw(s.A), ImageDraw.Draw(s.M); s.at = None

    def P(s, p): return [((x - s.x0) * s.px * SS, (s.h - y) * s.px * SS) for x, y in p]
    def poly(s, p, c, k=(0, PLASTIC, 0, 0)): q = s.P(p); s.a.polygon(q, fill=tuple(c)); s.m.polygon(q, fill=tuple(k))
    def rect(s, x0, y0, x1, y1, c, k=(0, PLASTIC, 0, 0), r=0.0):
        (a, b), (d, e) = s.P([(x0, y1), (x1, y0)]); R = r * s.px * SS
        for D, f in ((s.a, c), (s.m, k)): D.rounded_rectangle([min(a, d), b, max(a, d), e], R, fill=tuple(f)) if r else D.rectangle([min(a, d), b, max(a, d), e], fill=tuple(f))
    def oval(s, x, y, rx, ry, c, k=(0, PLASTIC, 0, 0)):
        (a, b), (d, e) = s.P([(x - rx, y + ry), (x + rx, y - ry)])
        for D, f in ((s.a, c), (s.m, k)): D.ellipse([a, b, d, e], fill=tuple(f))
    def line(s, p, w, c=(70, 70, 72), k=None):
        q = s.P(p); W = max(1, int(round(w * s.px * SS))); s.a.line(q, fill=tuple(c), width=W, joint="curve")
        if k is not None: s.m.line(q, fill=tuple(k), width=W, joint="curve")
    def text(s, x, y, t, f, size, c, k=(0, PAINT, 0, 0), anchor="mm"):
        F = font(f, int(size * s.px * SS)); q = s.P([(x, y)])[0]; s.a.text(q, t, font=F, fill=tuple(c), anchor=anchor); s.m.text(q, t, font=F, fill=tuple(k), anchor=anchor)
    def tint(s, x0, y0, x1, y1, c): s.rect(x0, y0, x1, y1, c, (255, PAINT, 0, 0))

    def shade(s, dirt=.35, seed=1):
        """Salissure vers le bas, variations douces : multiplie seulement."""
        a = np.asarray(s.A, float); H, W = a.shape[:2]; r = np.random.default_rng(seed); n = np.asarray(Image.fromarray((r.random((max(3, H // 40), max(3, W // 40))) * 255).astype("u1")).resize((W, H), Image.BICUBIC), float) / 255; y = np.linspace(s.h, 0, H)[:, None]; d = np.clip(1 - (y - .15) / .55, 0, 1) ** 1.5 * dirt * (.55 + .9 * n); a = a * (1 - d[..., None] * np.array([.55, .62, .72])); a *= (.965 + .05 * n)[..., None]; s.A = Image.fromarray(np.clip(a, 0, 255).astype("u1"))

    def uv(s, x, y): return np.stack([(s.at[0] + np.clip((np.asarray(x) - s.x0) * s.px, .6, s.w_ - .6)) / N, (s.at[1] + np.clip((s.h - np.asarray(y)) * s.px, .6, s.h_ - .6)) / N], -1)


class Atlas:
    def __init__(s): s.sheets, s.pat, s.dabs = [], {}, []

    def sheet(s, *a): q = Sheet(*a); s.sheets.append(q); return q

    def dab(s, name, c, k=(0, PLASTIC, 0, 0)):
        if name not in s.pat: s.pat[name] = len(s.dabs); s.dabs.append((c, k))
        return s.at(name)

    def at(s, name): i = s.pat[name]; return np.array([(8 + 16 * (i % 128)) / N, (N - 8 - 16 * (i // 128)) / N])

    def pack(s, out):
        o = sorted(s.sheets, key=lambda q: -q.h_); sky = np.zeros(N, int)               # rangement par ligne d'horizon
        for q in o:
            best = None
            for x in range(0, N - q.w_ - 3, 8):
                y = sky[x:x + q.w_ + 4].max()
                if best is None or y < best[1]: best = (x, y)
            q.at = (best[0] + 2, best[1] + 2); sky[best[0]:best[0] + q.w_ + 4] = best[1] + q.h_ + 4
        print("atlas véhicules : hauteur utilisée", sky.max(), "/", N - 32); assert sky.max() <= N - 32
        A = Image.new("RGB", (N, N), (120, 120, 120)); M = Image.new("RGBA", (N, N), (0, PLASTIC, 0, 0))
        for q in s.sheets:
            for im, dst in ((q.A, A), (q.M, M)): t = Image.merge(im.mode, [ch.resize((q.w_, q.h_), Image.LANCZOS if im.mode == "RGB" else Image.BOX) for ch in im.split()]); e = Image.new(im.mode, (q.w_ + 4, q.h_ + 4)); e = Image.merge(im.mode, [ch.resize((q.w_ + 4, q.h_ + 4)) for ch in t.split()]); e.paste(t, (2, 2)); dst.paste(e, (q.at[0] - 2, q.at[1] - 2))
        da, dm = ImageDraw.Draw(A), ImageDraw.Draw(M)
        for i, (c, k) in enumerate(s.dabs): x, y = 16 * (i % 128), N - 16 - 16 * (i // 128); da.rectangle([x, y, x + 15, y + 15], fill=tuple(c)); dm.rectangle([x, y, x + 15, y + 15], fill=tuple(k))
        A.putalpha(M.getchannel("R")); A.save(f"{out}/veh_a.png"); g = M.getchannel("G"); Image.merge("RGB", (g, M.getchannel("B"), M.getchannel("A"))).save(f"{out}/veh_b.png"); return A
