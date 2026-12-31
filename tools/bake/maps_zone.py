"""Étape 8 : cartes de zone. (1) lumière : ciel visible, lampadaires, sable ; (2) mini-carte ; (3) sol lointain."""
import pickle
import numpy as np, shapely
from scipy import ndimage as nd
from PIL import Image, ImageDraw
from rasterio.features import rasterize
from rasterio.transform import from_origin
from common import *
from relief import height, T
import buildings as Bd

S = pickle.load(open(f"{OUT}/street.pkl", "rb")); PL = Bd.PL; Z = Bd.Z
N = 2048; EXT = 1536.0; LX, LY = ZONE[0] - 64, ZONE[3] + 64; PX = EXT / N; TR = from_origin(LX, LY, PX, PX)
near = [k for k in Bd.near_i]
H = rasterize(((Bd.ALL[k]["poly"], Bd.get(k).ztop - Bd.get(k).z0) for k in near), out_shape=(N, N), transform=TR, fill=0, dtype="float32")
P = rasterize([(PL[k], v) for k, v in (("yard", 5), ("quay", 6), ("walk", 2), ("plaza", 3), ("lawn", 4), ("curb", 2), ("road", 1), ("serv", 7)) if not PL[k].is_empty], out_shape=(N, N), transform=TR, fill=0, dtype="uint8")
# ciel visible : horizon dans 12 directions, calcul à demi-résolution
h = H[::2, ::2]; px = PX * 2; svf = np.zeros_like(h)
for a in np.arange(12) * np.pi / 6:
    t = np.zeros_like(h)
    for d in (1.6, 3.2, 5, 8, 12, 18, 27):
        dx, dy = int(round(np.cos(a) * d / px)), int(round(np.sin(a) * d / px)); t = np.maximum(t, (np.roll(np.roll(h, dy, 0), dx, 1) - 1.0) / d)
    t = np.maximum(t, 0); svf += 1 - (t * t / (1 + t * t)) ** .75
svf /= 12
ao = np.asarray(Image.fromarray((nd.gaussian_filter(svf, .7) * 255).astype("u1")).resize((N, N), Image.BICUBIC), "f4") / 255
# les arbres et stands assombrissent le sol sous eux
sh = np.zeros((N, N), "f4")


def splat(a, x, y, r, v, mode="max"):
    c, w = (x - LX) / PX, (LY - y) / PX; k = int(np.ceil(r / PX)); i, j = int(c), int(w)
    if not (k < i < N - k and k < j < N - k): return
    yy, xx = np.mgrid[-k:k + 1, -k:k + 1]; d = np.hypot(xx + i - c, yy + j - w) * PX / r; g = np.clip(1 - d * d, 0, 1) * v; s = a[j - k:j + k + 1, i - k:i + k + 1]
    np.maximum(s, g, out=s) if mode == "max" else np.add(s, g, out=s)


for k, x, y, z, rot, sc in S["trees"]: splat(sh, x, y, dict(cailcedrat=5.2, neem=3.6, flamboyant=4.6, cocotier=2.6, royal=2.6)[k] * sc, .42 if k in ("cailcedrat", "neem", "flamboyant") else .24)
for p in S["parked"]:
    for d in (-1.2, 0, 1.2): splat(sh, p[1] + np.cos(p[4]) * d, p[2] + np.sin(p[4]) * d, 1.55, .72)
for i in S["items"]:
    r = dict(kiosk=1.8, stall_fruit=1.7, stall_cloth=1.9, cafe_cart=1.1, bus_shelter=2.2, planter=.9, bench=1.0, parasol_table=1.6, cantine=2.4, stall_craft=1.6).get(i[0])
    if r: splat(sh, i[1], i[2], r, .5)
ao = np.clip(ao * (1 - sh), 0, 1)
lamp = np.zeros((N, N), "f4")
for x, y, z, p in S["lamps"]:
    c, w = (x - LX) / PX, (LY - y) / PX; R = 30 if p > .8 else 16; k = int(R / PX); i, j = int(c), int(w)
    if not (k < i < N - k and k < j < N - k): continue
    yy, xx = np.mgrid[-k:k + 1, -k:k + 1]; d = np.hypot(xx + i - c, yy + j - w) * PX; hh = 7.9 if p > .8 else 3.5; g = p * (hh * hh / (d * d + hh * hh)) ** 1.6 * np.clip(1 - (d / R) ** 2, 0, 1); lamp[j - k:j + k + 1, i - k:i + k + 1] += g
rd = np.isin(P, (1, 7)); de = nd.distance_transform_edt(rd) * PX; dust = np.where(rd, np.exp(-de / .9) * .8, 0); r = np.random.default_rng(4)
n1 = nd.zoom(r.random((66, 66)), 32, order=3)[:N, :N]; n2 = nd.zoom(r.random((258, 258)), 8, order=1)[:N, :N]
dust = np.where(np.isin(P, (2, 3)), np.clip(n1 * 1.3 - .45, 0, 1) * .75, dust); dust = np.where(P == 5, .8, dust); dust = np.clip(dust * (.45 + .9 * n1) + np.where(rd, np.clip(n1 * n2 * 2 - .75, 0, 1) * .45, 0), 0, 1)
wet = np.clip(nd.gaussian_filter(np.where(rd, n1 * .7 + n2 * .3, .2), 1.2) * 1.9 - .55, 0, 1)
Image.fromarray(np.stack([(ao * 255), np.clip(lamp * 200, 0, 255), dust * 255, wet * 255], -1).astype("u1"), "RGBA").save(f"{OUT}/zone_light.png")
print("lumière : ciel médian rue %.2f" % np.median(ao[P == 1]), "| lampes max %.2f" % lamp.max())


def flat(g): return [] if g.is_empty else [g] if g.geom_type == "Polygon" else [q for q in getattr(g, "geoms", []) if q.geom_type == "Polygon"]


def draw(size, x0, y1, ext, layers, bg):
    q = 2; im = Image.new("RGB", (size * q, size * q), bg); d = ImageDraw.Draw(im); s = size * q / ext
    for g, c in layers:
        for p in sorted(flat(g), key=lambda a: -a.area):
            f = lambda R: [((x - x0) * s, (y1 - y) * s) for x, y in np.asarray(R.coords)[:, :2]]
            d.polygon(f(p.exterior), fill=c); [d.polygon(f(h_), fill=d._holes) if False else None for h_ in ()]
    return im.resize((size, size), Image.LANCZOS)


def raster(size, x0, y1, ext, layers, bg):
    """Dessin exact, trous compris, suréchantillonné deux fois."""
    q = size * 2; tr = from_origin(x0, y1, ext / q, ext / q); pal = [bg] + [c for _, c in layers]
    a = rasterize([(g, i + 1) for i, (g, _) in enumerate(layers) if not g.is_empty], out_shape=(q, q), transform=tr, fill=0, dtype="uint8"); return Image.fromarray(np.array(pal, "u1")[a]).resize((size, size), Image.LANCZOS)


ground = pickle.load(open(f"{OUT}/ground.pkl", "rb")); bl = ground["blds"]
# mini-carte : couleurs de l'interface
mm = raster(2048, LX, LY, EXT, [(ground["land"], (233, 218, 188)), (PL["quay"], (206, 200, 188)), (PL["beach"], (246, 226, 170)), (PL["walk"], (218, 202, 172)), (PL["plaza"], (246, 238, 220)), (PL["lawn"], (134, 176, 98)), (bl, (190, 150, 112)), (PL["serv"], (244, 238, 226)), (PL["road"], (255, 252, 244))], (38, 104, 146)); mm.save(f"{OUT}/minimap.png")
# sol lointain : tout l'anneau visible
O = OUTER; ob = shapely.box(*O); land = Z["land"].intersection(ob); rd = shapely.union_all([e["line"].buffer(max(e["width"], 5) / 2) for e in Z["edges"]]).intersection(land); wk = rd.buffer(2.2).intersection(land)
pk = shapely.union_all([a["poly"] for a in Z["areas"] if a["cls"] in ("park", "garden", "grass", "pitch", "forest", "recreation_ground", "golf_course")] or [shapely.Point(0, 0)]); ba = shapely.union_all(Z["beach"] or [shapely.Point(0, 0)])
og = raster(2048, O[0], O[3], O[2] - O[0], [(land, (168, 146, 112)), (ba, (214, 190, 142)), (wk, (150, 138, 118)), (pk, (92, 112, 66)), (rd, (84, 82, 82))], (120, 108, 84))
a = np.asarray(og, "f4"); r = np.random.default_rng(6); n = nd.zoom(r.random((130, 130)), 16, order=3)[:2048, :2048]; Image.fromarray(np.clip(a * (.86 + .28 * n[..., None]), 0, 255).astype("u1")).save(f"{OUT}/outer_ground.jpg", quality=88)
print("cartes écrites")
