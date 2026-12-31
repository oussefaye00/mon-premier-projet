"""Modules de façade : modélisés en volume puis rendus de face (couleur, relief, occlusion, masques) avec Cycles.
Usage : python facades.py dossier_sortie [i/n]   (i/n : partage du travail entre processus)"""
import sys, os, time, math
import numpy as np, bpy, shapely, mapbox_earcut as earcut, OpenEXR
from shapely.geometry import box as B, Polygon, Point, LineString
from shapely.ops import unary_union
from shapely import affinity
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "bake"))
from facade_layers import NAMES

OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
part = sys.argv[2] if len(sys.argv) > 2 else "0/1"
only = sys.argv[3].split(",") if len(sys.argv) > 3 else None
W = 3.2; HU = 3.1; HG = 3.9; PX = 512

# nom : couleur, teinte (1 mur, .5 accent), lumière la nuit, rugosité
MAT = dict(wall=((.82, .82, .82), 1, 0, .92), accent=((.80, .80, .80), .5, 0, .6), accent_d=((.55, .55, .55), .5, 0, .6), white=((.84, .84, .82), 0, 0, .6), cream=((.80, .74, .62), 0, 0, .8), alu=((.60, .62, .64), 0, 0, .35), alud=((.16, .15, .14), 0, 0, .4),
           glass=((.055, .085, .105), 0, 1, .07), glassb=((.07, .16, .19), 0, 1, .06), glassd=((.05, .045, .04), 0, 1, .06), curtain=((.72, .66, .55), 0, .9, .9), curtain2=((.62, .30, .22), 0, .8, .9), dark=((.018, .018, .02), 0, .25, .9), room=((.20, .17, .14), 0, .8, .9),
           iron=((.06, .06, .065), 0, 0, .55), concrete=((.52, .50, .47), 0, 0, .95), stone=((.60, .54, .45), 0, 0, .85), wood=((.30, .17, .09), 0, 0, .65), woodl=((.50, .33, .18), 0, 0, .7), block=((.50, .49, .47), 0, 0, .97), mortar=((.62, .60, .57), 0, 0, .97),
           tile=((.60, .26, .16), 0, 0, .85), zinc=((.56, .57, .57), 0, 0, .45), shop=((.78, .76, .70), 0, .85, .8), shelf=((.42, .30, .20), 0, .7, .8), lamp=((1, .96, .85), 0, 1, .5), cable=((.05, .05, .05), 0, 0, .7),
           red=((.70, .10, .08), 0, .7, .6), yellow=((.90, .66, .10), 0, .7, .6), blue=((.08, .25, .58), 0, .7, .6), green=((.08, .42, .20), 0, .7, .6), orange=((.88, .36, .07), 0, .7, .6), pink=((.80, .30, .45), 0, .7, .6), purple=((.36, .14, .46), 0, .7, .6), teal=((.06, .45, .45), 0, .7, .6),
           ivory=((.86, .82, .70), 0, .7, .7), brown=((.28, .15, .08), 0, .7, .8), black=((.03, .03, .03), 0, .5, .6), skin=((.70, .55, .42), 0, .7, .7), pwhite=((.86, .86, .84), 0, .7, .6), pgreen=((.05, .55, .25), 0, 1, .5))
GOODS = ["red", "yellow", "blue", "green", "orange", "pink", "ivory", "pwhite", "teal", "purple", "brown"]
geo = {}


def put(mat, v, f):
    V, Fc = geo.setdefault(mat, ([], []))
    n = sum(len(a) for a in V)
    V.append(np.asarray(v, float)); Fc += [tuple(int(i) + n for i in q) for q in f]


def bx(x0, x1, z0, z1, y0, y1, mat):
    v = [(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
    put(mat, v, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)])


def ext(poly, y0, y1, mat):
    """Extrusion d'un polygone du plan de façade, de y0 (vers la rue) à y1."""
    for p in ([poly] if poly.geom_type == "Polygon" else [g for g in getattr(poly, "geoms", []) if g.geom_type == "Polygon"]):
        if p.area < 1e-5:
            continue
        rings = [np.array(p.exterior.coords)[:-1]] + [np.array(r.coords)[:-1] for r in p.interiors]
        v = np.concatenate(rings); e = np.cumsum([len(r) for r in rings]).astype("u4")
        t = earcut.triangulate_float64(v, e).reshape(-1, 3)
        n = len(v)
        V = np.concatenate([np.stack([v[:, 0], np.full(n, y0), v[:, 1]], -1), np.stack([v[:, 0], np.full(n, y1), v[:, 1]], -1)])
        f = [tuple(q) for q in t]
        s = 0
        for r in rings:
            k = len(r)
            for i in range(k):
                a, b = s + i, s + (i + 1) % k
                f.append((a, b, b + n, a + n))
            s += k
        put(mat, V, f)


def rod(a, b, r, mat, k=8):
    a, b = np.array(a, float), np.array(b, float); d = b - a; d /= np.linalg.norm(d)
    u = np.cross(d, (1, 0, 0) if abs(d[0]) < .8 else (0, 0, 1)); u /= np.linalg.norm(u); w = np.cross(d, u)
    t = np.linspace(0, 2 * np.pi, k, endpoint=False); c = np.outer(np.cos(t), u) + np.outer(np.sin(t), w)
    put(mat, np.concatenate([a + c * r, b + c * r]), [(i, (i + 1) % k, k + (i + 1) % k, k + i) for i in range(k)] + [tuple(range(k)), tuple(range(k, 2 * k))])


def wall(H, holes=(), mat="wall", depth=.3, y=0.0):
    ext(B(-.2, -.2, W + .2, H + .2).difference(unary_union(list(holes)) if holes else Polygon()), y, y + depth, mat)


def frame(h, t, y0, y1, mat):
    ext(h.difference(h.buffer(-t, join_style="mitre")), y0, y1, mat)


def slats(x0, x1, z0, z1, y, mat, pitch=.062, th=.012, dep=.042):
    n = int((z1 - z0) / pitch)
    for i in range(n):
        z = z0 + (i + .5) * (z1 - z0) / n
        a = .62
        dy, dz = math.cos(a) * dep / 2, math.sin(a) * dep / 2
        v = [(x, y + sy * dy + so * th * .3, z - sy * -dz * -1 + so * th / 2) for x in (x0, x1) for sy in (-1, 1) for so in (-1, 1)]
        put(mat, v, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)])


def leaf(x0, x1, z0, z1, y, mat="accent"):
    """Volet persienné : cadre, traverse et lames."""
    t = .07
    ext(B(x0, z0, x1, z1).difference(B(x0 + t, z0 + t, x1 - t, z1 - t)), y - .02, y + .025, mat)
    zm = z0 + (z1 - z0) * .42
    bx(x0 + t, x1 - t, zm - .035, zm + .035, y - .02, y + .025, mat)
    bx(x0 + t, x1 - t, z0 + t, z1 - t, y + .02, y + .03, "accent_d")
    slats(x0 + t, x1 - t, z0 + t, zm - .035, y, mat); slats(x0 + t, x1 - t, zm + .035, z1 - t, y, mat)


def sill(x0, x1, z, mat="wall", d=.09):
    bx(x0 - .08, x1 + .08, z - .09, z, -d, .12, mat)


def glazing(x0, x1, z0, z1, y, mat="white", n=2, trans=None, g="glass", curt=True, seed=0):
    r = np.random.default_rng(seed)
    bx(x0, x1, z0, z1, y + .03, y + .04, g)
    if curt:
        c = "curtain" if seed % 3 else "curtain2"
        w = (x1 - x0) * r.uniform(.18, .32)
        for a, b in ((x0, x0 + w), (x1 - w, x1)):
            for k in np.arange(a, b, .045):
                rod((k, y + .034, z0), (k, y + .034, z1), .022, c, 6)
    t = .05
    frame(B(x0, z0, x1, z1), t, y - .02, y + .05, mat)
    for i in range(1, n):
        x = x0 + (x1 - x0) * i / n; bx(x - t / 2, x + t / 2, z0, z1, y - .02, y + .05, mat)
    if trans:
        bx(x0, x1, z0 + trans - t / 2, z0 + trans + t / 2, y - .02, y + .05, mat)


def bars(x0, x1, z0, z1, y, mat="iron", n=9, r=.011):
    for i in range(n + 1):
        x = x0 + (x1 - x0) * i / n; rod((x, y, z0), (x, y, z1), r, mat, 6)
    for z in (z0 + .06, (z0 + z1) / 2, z1 - .06):
        bx(x0 - .02, x1 + .02, z - .012, z + .012, y - .006, y + .006, mat)


def shelf_goods(x0, x1, z0, z1, y0, y1, rows, seed, hmin=.5, wr=(.05, .13)):
    r = np.random.default_rng(seed)
    dz = (z1 - z0) / rows
    for k in range(rows):
        z = z0 + k * dz
        bx(x0, x1, z - .015, z + .015, y0, y1, "shelf")
        x = x0 + .02
        while x < x1 - .05:
            m = GOODS[int(r.integers(len(GOODS)))]; w = r.uniform(*wr); h = dz * r.uniform(hmin, .85)
            for _ in range(int(r.integers(1, 4))):
                if x + w > x1 - .01: break
                bx(x, x + w * .92, z + .015, z + .015 + h, y0 + .03, y1 - .03, m)
                if r.random() < .5: bx(x + w * .1, x + w * .8, z + .015 + h * .35, z + .015 + h * .65, y0 + .02, y0 + .04, GOODS[int(r.integers(len(GOODS)))])
                x += w
            x += r.uniform(0, .03)


def shop_box(x0, x1, z0, z1, d, mat="shop"):
    """Pièce ouverte sur la rue."""
    bx(x0, x1, z0, z1, d, d + .05, mat); bx(x0 - .05, x0, z0, z1, .28, d, mat); bx(x1, x1 + .05, z0, z1, .28, d, mat)
    bx(x0, x1, z0 - .04, z0, .1, d, "concrete"); bx(x0, x1, z1, z1 + .05, .28, d, mat)
    bx((x0 + x1) / 2 - .35, (x0 + x1) / 2 + .35, z1 - .06, z1 - .02, .6, .68, "lamp")


def arch(x0, x1, z0, z1):
    w = (x1 - x0) / 2; c = (x0 + x1) / 2
    return unary_union([B(x0, z0, x1, z1 - w * .55), affinity.scale(Point(c, z1 - w * .55).buffer(w, 24), 1, .55)])


def moulding(h, w=.14, d=.05, mat="white"):
    ext(h.buffer(w, join_style="mitre").difference(h), -d, .05, mat)
    ext(h.buffer(w, join_style="mitre").difference(h.buffer(w - .035, join_style="mitre")), -d - .03, .05, mat)


# ------------------------------------------------------------------ étages
def m_blank(): wall(HU)
def m_stain(): wall(HU); rod((2.75, -.05, -.2), (2.75, -.05, HU + .2), .045, "white"); [bx(2.68, 2.82, z, z + .04, -.11, .02, "white") for z in (.7, 2.3)]


def win(x0=.95, x1=2.25, z0=.95, z1=2.45): return B(x0, z0, x1, z1)


def m_shut_closed():
    h = win(); wall(HU, [h]); sill(.95, 2.25, .95); leaf(.97, 1.6, .97, 2.43, .07); leaf(1.6, 2.23, .97, 2.43, .07)
    bx(.85, 2.35, 2.45, 2.56, -.05, .1, "wall")


def m_shut_open():
    h = win(); wall(HU, [h]); sill(.95, 2.25, .95); glazing(.95, 2.25, .95, 2.45, .17, "white", 2, 1.05, seed=1)
    leaf(.29, .92, .97, 2.43, -.05); leaf(2.28, 2.91, .97, 2.43, -.05); bx(.85, 2.35, 2.45, 2.56, -.05, .1, "wall")


def m_shut_mix():
    h = win(); wall(HU, [h]); sill(.95, 2.25, .95); glazing(.95, 2.25, .95, 2.45, .17, "white", 2, 1.05, seed=3)
    leaf(1.6, 2.23, .97, 2.43, .07); leaf(.29, .92, .97, 2.43, -.05); bx(.85, 2.35, 2.45, 2.56, -.05, .1, "wall")
    for i, c in enumerate(["red", "ivory", "blue"]): bx(1.0 + i * .19, 1.16 + i * .19, .55 - .1 * (i % 2), .96, -.1, -.085, c)


def m_slide():
    h = win(.7, 2.5, .95, 2.3); wall(HU, [h]); sill(.7, 2.5, .95); glazing(.7, 2.5, .95, 2.3, .12, "alu", 2, seed=2)
    bx(.6, 2.6, 2.3, 2.38, -.12, .1, "wall")


def m_slide_grille():
    h = win(.7, 2.5, .95, 2.3); wall(HU, [h]); sill(.7, 2.5, .95); glazing(.7, 2.5, .95, 2.3, .16, "alu", 2, seed=4); bars(.72, 2.48, .97, 2.28, .03, "white", 13)


def m_grille():
    h = win(.95, 2.25, 1.0, 2.35); wall(HU, [h]); sill(.95, 2.25, 1.0); glazing(.95, 2.25, 1.0, 2.35, .17, "wood", 2, seed=5)
    for i in range(6):
        for s in (-1, 1):
            x = .95 + .26 * i
            p = LineString([(x, 1.0), (x + s * 1.35, 2.35)]).buffer(.011).intersection(h); ext(p, .02, .04, "iron")
    frame(h, .03, .01, .05, "iron")
    ext(Point(1.6, 1.67).buffer(.26).difference(Point(1.6, 1.67).buffer(.235)), .01, .05, "iron")


def naco(x0, x1, z0, z1, y=.12):
    bx(x0, x1, z0, z1, y + .16, y + .2, "dark"); n = int((z1 - z0) / .115)
    for i in range(n):
        z = z0 + (i + .5) * (z1 - z0) / n; dy, dz = .035, .058
        put("glass", [(x, y + s * dy, z + s * dz + o * .004) for x in (x0, x1) for s in (-1, 1) for o in (-1, 1)], [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)])
        bx(x0, x1, z + dz - .006, z + dz + .006, y + dy - .012, y + dy, "alu")
    frame(B(x0, z0, x1, z1), .045, y - .06, y + .08, "alu")


def m_naco():
    h = win(.85, 2.35, 1.05, 2.3); wall(HU, [h]); sill(.85, 2.35, 1.05); naco(.85, 1.58, 1.05, 2.3); naco(1.62, 2.35, 1.05, 2.3); bx(1.57, 1.63, 1.05, 2.3, .05, .2, "alu")


def m_bath():
    h = B(1.3, 1.65, 1.9, 2.2); wall(HU, [h]); sill(1.3, 1.9, 1.65, d=.05); naco(1.3, 1.9, 1.65, 2.2)
    rod((2.4, -.05, -.2), (2.4, -.05, 1.5), .04, "white"); rod((2.4, -.05, 1.5), (1.95, -.05, 1.5), .04, "white")


def m_door_wood():
    h = B(.85, 0, 2.35, 2.4); wall(HU, [h]); leaf(.88, 1.6, .03, 2.37, .1); leaf(1.6, 2.32, .03, 2.37, .1); bx(.75, 2.45, 2.4, 2.5, -.05, .1, "wall")


def m_door_alu():
    h = B(.6, 0, 2.6, 2.35); wall(HU, [h]); glazing(.6, 2.6, .02, 2.35, .12, "alu", 2, seed=7); bx(.5, 2.7, 2.35, 2.43, -.08, .1, "wall")


def claustra(fn, nx=8, nz=9, mat="wall"):
    x0, x1, z0, z1 = .3, 2.9, .25, 2.9
    wall(HU, [B(x0, z0, x1, z1)]); bx(x0, x1, z0, z1, .75, .8, "room")
    dx, dz = (x1 - x0) / nx, (z1 - z0) / nz; holes = []
    for i in range(nx):
        for k in range(nz): holes += fn(x0 + (i + .5) * dx, z0 + (k + .5) * dz, dx, dz, i, k)
    ext(B(x0, z0, x1, z1).difference(unary_union(holes)), .03, .16, mat)


def m_claustra_circle(): claustra(lambda x, z, a, b, i, k: [Point(x, z).buffer(min(a, b) * .40, 10)])
def m_claustra_diamond(): claustra(lambda x, z, a, b, i, k: [Polygon([(x - a * .43, z), (x, z - b * .43), (x + a * .43, z), (x, z + b * .43)])], 7, 7)
def m_claustra_grid(): claustra(lambda x, z, a, b, i, k: [B(x - a * .40, z - b * .36, x + a * .40, z - b * .05), B(x - a * .40, z + b * .05, x + a * .40, z + b * .36)] if (i + k) % 2 else [B(x - a * .36, z - b * .40, x - a * .05, z + b * .40), B(x + a * .05, z - b * .40, x + a * .36, z + b * .40)], 7, 8)


def m_brise_v():
    h = B(-.3, .9, W + .3, 2.55); wall(HU, [h]); glazing(-.2, W + .2, .9, 2.55, .2, "alud", 5, curt=False)
    for i in range(9): bx(i * .4 - .035, i * .4 + .035, .55, 2.95, -.34, .1, "white")
    bx(-.2, W + .2, 2.9, 3.0, -.36, .1, "white"); bx(-.2, W + .2, .5, .6, -.36, .1, "white")


def m_brise_h():
    h = B(.35, .85, 2.85, 2.6); wall(HU, [h]); glazing(.35, 2.85, .85, 2.6, .2, "alud", 3, curt=False)
    for i in range(6): bx(.25, 2.95, .98 + i * .3, 1.02 + i * .3, -.32, .05, "white")
    for x in (.25, 1.58, 2.89): bx(x, x + .06, .8, 2.7, -.33, .05, "white")


def m_brise_egg():
    wall(HU, [B(-.3, .2, W + .3, 2.95)]); bx(-.2, W + .2, .2, 1.0, .45, .5, "wall"); glazing(-.2, W + .2, 1.0, 2.95, .45, "white", 4, .95, curt=False)
    for i in range(4): bx(i * W / 3 - .05, i * W / 3 + .05, 0, HU, -.1, .5, "wall")
    for z in (.1, 1.52, 2.98): bx(-.2, W + .2, z - .05, z + .05, -.1, .5, "wall")


def colonial(open_):
    h = arch(1.0, 2.2, .35, 2.75); wall(3.7 * HU / 3.7, [h]); moulding(h, .13, .04)
    ext(Polygon([(1.5, 2.72), (1.7, 2.72), (1.75, 2.98), (1.45, 2.98)]), -.1, .05, "white"); sill(1.0, 2.2, .35, "white", .12)
    bx(-.2, W + .2, 3.0, 3.3, -.07, .05, "white"); bx(-.2, W + .2, -.2, .06, -.04, .05, "white")
    ext(h.difference(B(0, 0, W, 2.32)), .12, .16, "glass"); frame(h.intersection(B(0, 2.3, W, 4)), .05, .08, .18, "accent"); [ext(LineString([(1.6, 2.32), (1.6 + dx, 2.9)]).buffer(.018).intersection(h), .08, .16, "accent") for dx in (-.4, 0, .4)]
    if open_:
        glazing(1.0, 2.2, .35, 2.32, .17, "white", 2, .9, seed=1); leaf(.38, .97, .37, 2.3, -.05); leaf(2.23, 2.82, .37, 2.3, -.05); bars(1.02, 2.18, .37, 1.15, .0, "iron", 9)
    else:
        leaf(1.02, 1.6, .37, 2.3, .08); leaf(1.6, 2.18, .37, 2.3, .08)


def m_col_closed(): colonial(False)
def m_col_open(): colonial(True)


def m_glass_a():
    bx(-.2, W + .2, -.2, HU + .2, .06, .1, "glassb"); bx(-.2, W + .2, -.2, .75, .04, .08, "teal2" if "teal2" in MAT else "glassd")
    for x in (0, 1.6, W): bx(x - .04, x + .04, -.2, HU + .2, -.06, .08, "alu")
    for z in (.02, .78): bx(-.2, W + .2, z - .03, z + .03, -.03, .08, "alu")


def m_glass_b():
    bx(-.2, W + .2, -.2, HU + .2, .06, .1, "glassd")
    for x in np.linspace(0, W, 5): bx(x - .025, x + .025, -.2, HU + .2, -.09, .08, "alud")
    for z in (.02, 1.1): bx(-.2, W + .2, z - .05, z + .05, -.02, .08, "alud")


def m_ribbon():
    h = B(-.3, .95, W + .3, 2.55); wall(HU, [h]); glazing(-.2, W + .2, .95, 2.55, .12, "alud", 4, curt=False, seed=2)
    for x in (0, 1.6, W): bx(x - .008, x + .008, -.2, .95, -.002, .01, "dark"); bx(x - .008, x + .008, 2.55, 3.3, -.002, .01, "dark")
    bx(-.2, W + .2, 2.55, 2.63, -.1, .1, "wall"); bx(-.2, W + .2, .87, .95, -.06, .1, "wall")


def m_acp():
    hs = [B(.25, .8, 1.35, 2.5), B(1.85, .8, 2.95, 2.5)]; wall(HU, hs); [glazing(x, x + 1.1, .8, 2.5, .1, "alud", 1, .6, curt=(x > 1), seed=4) for x in (.25, 1.85)]
    for x in (0, 1.6, W): bx(x - .01, x + .01, -.2, 3.3, -.003, .01, "dark")
    for z in (.02, .62, 2.68): bx(-.2, W + .2, z - .01, z + .01, -.003, .01, "dark")


def blocks(H, hole=None, seed=0):
    r = np.random.default_rng(seed); bx(-.2, W + .2, -.2, H + .2, .015, .3, "mortar")
    if hole is not None: geo.clear(); ext(B(-.2, -.2, W + .2, H + .2).difference(hole), .015, .3, "mortar")
    for k in range(int(H / .2) + 1):
        for i in range(-1, 9):
            x = i * .4 + (.2 if k % 2 else 0); p = B(x + .008, k * .2 + .008, x + .392, k * .2 + .192)
            if hole is not None: p = p.difference(hole.buffer(.01))
            if not p.is_empty: ext(p, float(r.uniform(-.004, .006)), .1, "block")


def m_block_open():
    h = B(.95, .95, 2.25, 2.35); blocks(HU, h); bx(.75, 2.45, 2.35, 2.55, -.01, .2, "concrete"); bx(.95, 2.25, .95, 2.35, .6, .7, "dark"); bx(-.2, .12, -.2, 3.3, -.02, .2, "concrete"); bx(-.2, W + .2, 2.92, 3.3, -.02, .2, "concrete")
def m_block_blank(): blocks(HU, None, 3); bx(-.2, .12, -.2, 3.3, -.02, .2, "concrete"); bx(-.2, W + .2, 2.92, 3.3, -.02, .2, "concrete")


def m_loggia():
    h = B(.3, .12, 2.9, 2.75); wall(HU, [h]); bx(.3, 2.9, .12, 2.75, 1.3, 1.35, "wall"); bx(.25, .3, 0, 3, .28, 1.35, "wall"); bx(2.9, 2.95, 0, 3, .28, 1.35, "wall"); bx(.3, 2.9, 2.75, 2.8, .28, 1.35, "wall")
    bx(1.7, 2.6, .12, 2.3, 1.26, 1.31, "glass"); frame(B(1.7, .12, 2.6, 2.3), .07, 1.22, 1.32, "wood"); bx(.55, 1.4, 1.1, 2.2, 1.26, 1.31, "glass"); frame(B(.55, 1.1, 1.4, 2.2), .06, 1.22, 1.32, "white")
    for x in np.arange(.34, 2.9, .13): rod((x, .06, .12), (x, .06, 1.1), .012, "iron", 6)
    bx(.3, 2.9, 1.08, 1.14, .03, .09, "iron"); rod((.3, .5, 2.4), (2.9, .5, 2.4), .008, "cable", 5)
    for i, c in enumerate(["ivory", "blue", "red", "yellow", "pwhite"]): bx(.5 + i * .46, .86 + i * .46, 1.55 + .12 * (i % 2), 2.4, .5, .51, c)


def m_loggia_arch():
    hs = [arch(.2, 1.5, .12, 2.7), arch(1.7, 3.0, .12, 2.7)]; wall(HU, hs); bx(-.1, W + .1, 0, 3, 1.2, 1.25, "wall"); [moulding(h, .08, .03, "wall") for h in hs]
    for x in (.5, 2.0): bx(x, x + .75, .12, 2.15, 1.15, 1.21, "accent")
    for h in hs:
        x0, _, x1, _ = h.bounds
        for x in np.arange(x0 + .08, x1, .14): rod((x, .08, .12), (x, .08, 1.0), .03, "white", 8)
        bx(x0, x1, .98, 1.07, .02, .16, "white")


# ------------------------------------------------------------------ rez-de-chaussée
def roller(x0, x1, z0, z1, mat, y=.1):
    n = int((z1 - z0) / .095); t = np.linspace(0, 1, n * 4 + 1)
    for i in range(n):
        z = z0 + (i + .5) * (z1 - z0) / n; rod((x0, y + .012, z), (x1, y + .012, z), .046, mat, 10)
    bx(x0, x1, z0, z0 + .1, y - .05, y + .05, "alu"); bx(x0 - .06, x0 + .03, z0, z1, y - .07, y + .06, "alu"); bx(x1 - .03, x1 + .06, z0, z1, y - .07, y + .06, "alu")
    bx((x0 + x1) / 2 - .06, (x0 + x1) / 2 + .06, z0 + .02, z0 + .09, y - .09, y, "iron")


def gwall(h): wall(HG, [h]); bx(-.2, W + .2, 3.72, 4.1, -.03, .05, "wall")


def m_g_roller(): h = B(.3, .05, 2.9, 2.95); gwall(h); roller(.3, 2.9, .05, 2.75, "accent"); bx(.25, 2.95, 2.72, 3.0, -.04, .2, "accent_d")


def m_g_roller2():
    h = unary_union([B(.2, .05, 2.05, 2.8), B(2.3, .05, 3.05, 2.35)]); gwall(h); roller(.2, 2.05, .05, 2.65, "zinc"); bx(.15, 2.1, 2.6, 2.85, -.04, .2, "zinc")
    bx(2.3, 3.05, .05, 2.35, .1, .14, "accent"); frame(B(2.3, .05, 3.05, 2.35), .06, .04, .16, "accent_d")
    for z in (.35, 1.1, 1.75): frame(B(2.42, z, 2.93, z + .5), .03, .07, .12, "accent_d")
    for i, c in enumerate(["ivory", "yellow", "blue"]): bx(.45 + i * .4, .78 + i * .4, 1.5, 1.95, .04, .05, c)


def m_g_boutique():
    h = B(.25, .05, 2.95, 2.95); gwall(h); shop_box(.25, 2.95, .05, 2.95, 1.7); shelf_goods(.3, 2.9, .9, 2.7, 1.35, 1.7, 5, 11)
    bx(.45, 2.75, .05, .95, .45, .95, "accent"); bx(.4, 2.8, .95, 1.0, .4, 1.0, "woodl"); shelf_goods(.5, 2.7, 1.0, 1.32, .55, .9, 1, 12, .6)
    r = np.random.default_rng(3)
    for x in np.arange(.4, 2.85, .11): bx(x, x + .085, 2.35 + r.uniform(-.12, .1), 2.8, .5, .53, GOODS[int(r.integers(len(GOODS)))])


def m_g_epicerie():
    h = B(.2, .05, 3.0, 3.0); gwall(h); shop_box(.2, 3.0, .05, 3.0, 1.7); shelf_goods(1.35, 2.95, .8, 2.75, 1.3, 1.7, 5, 21, .5, (.07, .16))
    bx(.25, 1.2, .05, 2.2, .9, 1.6, "red"); bx(.32, 1.13, .3, 1.8, .87, .9, "lamp"); shelf_goods(.34, 1.11, .34, 1.78, .80, .88, 5, 22, .6, (.05, .08)); bx(.3, 1.15, 1.88, 2.14, .86, .9, "pwhite")
    for i, c in enumerate(["orange", "yellow", "green", "red"]):
        x = 1.3 + i * .42; bx(x, x + .38, .05, .55 + .06 * i, .3, .75, "woodl")
        for a in range(4):
            for b in range(3): rod((x + .06 + a * .09, .28 + b * .15, .6 + .06 * i), (x + .06 + a * .09, .36 + b * .15, .6 + .06 * i), .05, c, 8)


def dress(x, z, c, c2, y=.75, s=1.0):
    p = Polygon([(-.13, 1.35), (.13, 1.35), (.42, 1.05), (.33, .92), (.2, 1.02), (.36, 0), (-.36, 0), (-.2, 1.02), (-.33, .92), (-.42, 1.05)])
    ext(affinity.translate(affinity.scale(p, s, s, origin=(0, 0)), x, z), y, y + .12, c); ext(affinity.translate(affinity.scale(Polygon([(-.05, 1.35), (.05, 1.35), (.03, .7), (-.03, .7)]), s, s, origin=(0, 0)), x, z), y - .01, y + .02, c2)
    ext(affinity.translate(affinity.scale(B(-.35, .03, .35, .12), s, s, origin=(0, 0)), x, z), y - .01, y + .02, c2)


def m_g_tissus():
    h = B(.2, .05, 3.0, 3.0); gwall(h); shop_box(.2, 3.0, .05, 3.0, 1.7); r = np.random.default_rng(5)
    for k in range(3):
        for i in range(18): rod((.35 + i * .148, 1.45, .5 + k * .8), (.35 + i * .148, 1.45, 1.2 + k * .8), .066, GOODS[int(r.integers(len(GOODS)))], 10)
    dress(.75, 1.15, "blue", "yellow"); dress(1.62, 1.2, "orange", "ivory"); dress(2.48, 1.15, "purple", "yellow"); rod((.25, .8, 2.55), (2.95, .8, 2.55), .015, "iron")
    bx(.3, 2.9, .05, .8, .5, 1.0, "woodl")
    for i in range(9): bx(.36 + i * .28, .60 + i * .28, .8, .98 + .05 * (i % 3), .55, .95, GOODS[(i * 5) % len(GOODS)])


def m_g_phone():
    h = B(.25, .05, 2.95, 2.95); gwall(h); shop_box(.25, 2.95, .05, 2.95, 1.4); bx(.35, 2.85, .05, .5, .4, .9, "accent"); bx(.35, 2.85, .5, 1.15, .42, .88, "glassb"); shelf_goods(.4, 2.8, .55, 1.12, .36, .42, 3, 31, .7, (.045, .06)); r = np.random.default_rng(8)
    for k in range(4):
        for i in range(8): x, z = .42 + i * .31, 1.35 + k * .38; bx(x, x + .25, z, z + .32, 1.3, 1.36, GOODS[int(r.integers(len(GOODS)))]); bx(x + .05, x + .2, z + .05, z + .26, 1.27, 1.31, "black" if (i + k) % 2 else "pwhite")


def m_g_vitrine():
    h = B(.12, .05, 3.08, 3.05); gwall(h); shop_box(.12, 3.08, .05, 3.05, 1.5); shelf_goods(.2, 1.9, .5, 2.6, 1.2, 1.5, 3, 41, .5, (.1, .22)); dress(.6, .55, "teal", "ivory", .5, 1.15); dress(1.4, .55, "pink", "yellow", .5, 1.15)
    frame(h, .07, .0, .12, "alu"); bx(1.95, 2.02, .05, 3.05, .0, .12, "alu"); bx(.12, 3.08, 2.45, 2.52, .0, .12, "alu"); bx(.12, 1.95, .05, .4, .02, .1, "alu"); bx(2.75, 2.79, .95, 1.45, -.06, .0, "alu"); bx(2.05, 3.0, 2.55, 2.98, .05, .07, "glassb")


def m_g_resto():
    h = B(.2, .05, 3.0, 2.95); gwall(h); shop_box(.2, 3.0, .05, 2.95, 2.2, "cream"); bx(.3, 2.9, 1.2, 2.3, 2.1, 2.2, "orange"); bx(.6, 2.6, 1.4, 2.1, 2.06, 2.12, "ivory")
    for x in (.45, 1.75): bx(x, x + 1.0, .78, .84, .7, 1.4, "blue"); [bx(x + a, x + a + .05, .05, .78, .75, .8, "iron") for a in (.05, .9)]; [rod((x + b, .95, .84), (x + b, .95, .92), .1, "pwhite", 12) for b in (.28, .72)]
    for i in range(20): rod((.24 + i * .145, .32, 2.5 if 4 < i < 15 else .7), (.24 + i * .145, .32, 2.95), .03, ["red", "yellow", "ivory"][i % 3], 6)
    bx(.25, .75, 1.0, 1.9, .05, .1, "black"); [bx(.3, .3 + w, 1.75 - i * .13, 1.79 - i * .13, .04, .06, "pwhite") for i, w in enumerate((.38, .3, .36, .25, .33, .2))]


def m_g_pharma():
    h = B(.12, .05, 3.08, 3.0); gwall(h); shop_box(.12, 3.08, .05, 3.0, 1.6, "pwhite"); shelf_goods(.2, 3.0, .9, 2.7, 1.3, 1.6, 6, 51, .4, (.05, .1)); bx(.4, 2.8, .05, 1.0, .8, 1.1, "pwhite"); frame(h, .07, 0, .12, "pwhite"); bx(1.57, 1.63, .05, 3.0, 0, .1, "pwhite")
    c = unary_union([B(2.15, 1.75, 2.75, 1.95), B(2.35, 1.55, 2.55, 2.15)]); ext(c, -.03, .03, "pgreen"); bx(.12, 3.08, 2.55, 2.62, 0, .1, "pgreen")


def m_g_door():
    h = B(.75, .05, 2.45, 3.0); gwall(h); bx(.6, 2.6, 2.98, 3.12, -.12, .1, "wall"); bx(.65, 2.55, .0, .12, -.25, .3, "stone"); bx(.75, 2.45, .05, 3.0, .16, .2, "glass"); frame(h, .07, .06, .2, "iron"); bx(1.57, 1.63, .05, 2.4, .05, .2, "iron"); bx(.75, 2.45, 2.36, 2.44, .05, .2, "iron"); bx(.8, 2.4, .1, .75, .09, .15, "accent")
    for x in np.arange(.86, 2.42, .115): rod((x, .11, .75), (x, .11, 2.36), .011, "iron", 6)
    for x in (1.17, 2.03): [ext(Point(x, z).buffer(r).difference(Point(x, z).buffer(r - .02)), .08, .13, "iron") for z, r in ((1.3, .22), (1.75, .22), (2.12, .13))]
    for a in np.linspace(0, math.pi, 7): ext(LineString([(1.6, 2.44), (1.6 + 1.0 * math.cos(a), 2.44 + 1.0 * math.sin(a))]).buffer(.01).intersection(h), .08, .12, "iron")
    bx(2.7, 2.85, 1.35, 1.65, -.03, .02, "alu")


def m_g_garage():
    h = B(.2, .05, 3.0, 2.8); gwall(h); bx(.2, 3.0, .05, 2.8, .14, .2, "accent"); frame(h, .06, .06, .2, "accent_d"); bx(1.57, 1.63, .05, 2.8, .08, .2, "accent_d")
    for x in (.35, 1.75):
        for z, zz in ((.25, 1.2), (1.35, 2.6)): ext(B(x, z, x + 1.1, zz).difference(B(x + .05, z + .05, x + 1.05, zz - .05)), .1, .15, "accent_d")
        for i in range(8): bx(x + .1 + i * .125, x + .13 + i * .125, 1.42, 2.52, .11, .15, "accent_d")
    rod((1.5, .04, 1.2), (1.5, .04, 1.42), .02, "iron")


def m_g_wood():
    h = unary_union([B(.45, .05, 1.45, 2.4), B(1.95, 1.2, 2.75, 2.2)]); gwall(h); bx(.45, 1.45, .05, 2.4, .1, .15, "accent"); [bx(.5 + i * .19, .505 + i * .19, .05, 2.4, .095, .11, "accent_d") for i in range(5)]; frame(B(.45, .05, 1.45, 2.4), .07, .02, .16, "white"); leaf(1.95, 2.35, 1.2, 2.2, .08); leaf(2.35, 2.75, 1.2, 2.2, .08); sill(1.95, 2.75, 1.2); bx(.4, 1.5, -.05, .08, -.2, .2, "stone")


def m_g_col_door():
    h = arch(.8, 2.4, .1, 3.3); gwall(h); moulding(h, .16, .05); ext(Polygon([(1.48, 3.28), (1.72, 3.28), (1.78, 3.6), (1.42, 3.6)]), -.12, .05, "white"); bx(-.2, W + .2, 3.68, 4.1, -.08, .05, "white"); bx(-.2, W + .2, -.2, .5, -.04, .05, "stone")
    bx(.8, 2.4, .1, 2.6, .14, .2, "accent"); bx(1.585, 1.615, .1, 2.6, .1, .2, "accent_d"); [ext(B(x, z, x + .55, z + a).difference(B(x + .05, z + .05, x + .5, z + a - .05)), .1, .15, "accent_d") for x in (.92, 1.73) for z, a in ((.25, .6), (1.0, 1.45))]
    ext(h.difference(B(0, 0, W, 2.6)), .15, .2, "glass"); [ext(LineString([(1.6, 2.6), (1.6 + .9 * math.cos(a), 2.6 + .9 * math.sin(a))]).buffer(.018).intersection(h), .1, .16, "accent") for a in np.linspace(0, math.pi, 6)]; bx(.65, 2.55, -.05, .12, -.3, .3, "stone"); bx(.8, 2.4, 2.56, 2.64, .08, .2, "accent")


def m_g_arcade():
    h = arch(.4, 2.8, 0, 3.4); gwall(h); moulding(h, .12, .04, "wall"); bx(.0, W, -.1, 4, 2.6, 2.65, "wall"); bx(-.2, W + .2, 3.68, 4.1, -.08, .05, "white"); bx(-.5, W + .5, -.08, 0, .1, 2.6, "stone"); bx(-.5, W + .5, 3.6, 3.65, .3, 2.6, "wall")
    bx(1.0, 2.2, 0, 2.5, 2.52, 2.6, "accent"); [bx(x, x + .5, 0.1, 2.3, 2.5, 2.56, "accent_d") for x in (1.05, 1.65)]; bx(1.45, 1.75, 2.9, 3.1, 1.3, 1.5, "lamp"); [bx(x, x + .5, -.1, .35, -.05, .3, "stone") for x in (-.12, 2.82)]; [bx(x, x + .5, 2.0, 2.12, -.07, .3, "white") for x in (-.12, 2.82)]


def m_g_poster():
    wall(HG); bx(-.2, W + .2, 3.72, 4.1, -.03, .05, "wall"); r = np.random.default_rng(77)
    for i in range(9):
        x, z = r.uniform(.15, 2.5), r.uniform(.8, 2.1); w, h = r.uniform(.35, .55), r.uniform(.5, .75); y = -.004 - i * .002
        c = GOODS[int(r.integers(len(GOODS)))]; ext(affinity.rotate(B(x, z, x + w, z + h), r.uniform(-4, 4)), y, .0, c); ext(affinity.rotate(B(x + .05, z + h * .55, x + w - .05, z + h * .9), 0), y - .001, .0, GOODS[int(r.integers(len(GOODS)))]); [bx(x + .06, x + w * r.uniform(.5, .9), z + .08 + k * .07, z + .11 + k * .07, y - .001, 0, "black") for k in range(4)]
    for i in range(3): bx(2.55, 2.85, 1.2 + i * .42, 1.55 + i * .42, -.14, 0, "alu"); bx(2.61, 2.79, 1.36 + i * .42, 1.5 + i * .42, -.15, 0, "glass")
    rod((2.7, -.06, 2.4), (2.7, -.06, 4.1), .025, "iron")


def m_g_mural1(): wall(HG); bx(-.2, W + .2, 3.72, 4.1, -.03, .05, "wall")
def m_g_mural2(): m_g_mural1()


def m_g_office():
    h = B(.55, .05, 2.65, 2.95); wall(HG, [h], "stone"); [bx(-.2, W + .2, z - .006, z + .006, -.002, .01, "dark") for z in np.arange(.6, 3.9, .6)]; [bx(x - .006, x + .006, 0, HG, -.002, .01, "dark") for x in (0, W)]; glazing(.55, 2.65, .05, 2.95, .15, "alud", 2, 2.3, curt=False); [bx(x, x + .04, .9, 1.7, .04, .1, "alu") for x in (1.48, 1.68)]; bx(.35, 2.85, 3.0, 3.1, -.9, .1, "alud"); bx(2.75, 3.05, 1.4, 1.75, -.02, 0, "yellow"); bx(.5, 2.7, -.05, .06, -.3, .2, "stone")


def corr(H, mat, y=0.0, p=.2, a=.03, x0=-.2, x1=W + .2, z0=-.2):
    t = np.arange(x0, x1 + .001, p / 8); yy = y + a * np.sin(t / p * 2 * np.pi)
    n = len(t); v = np.concatenate([np.stack([t, yy, np.full(n, z0)], -1), np.stack([t, yy, np.full(n, H + .2)], -1)]); put(mat, v, [(i, i + 1, n + i + 1, n + i) for i in range(n - 1)])


def m_g_hangar(): corr(HG, "wall", .1); corr(3.1, "accent", -.02, .2, .02, .3, 2.9, .05); bx(.2, 3.0, 3.28, 3.38, -.08, .1, "iron"); bx(.28, .36, .05, 3.3, -.08, .02, "accent_d"); bx(2.84, 2.92, .05, 3.3, -.08, .02, "accent_d"); bx(.3, 2.9, 1.6, 1.7, -.08, .02, "accent_d"); bx(1.4, 1.8, 1.0, 1.3, -.08, 0, "iron"); bx(-.2, W + .2, -.2, .3, -.02, .2, "concrete")
def m_corrugated(): corr(HU, "wall", 0); bx(-.2, W + .2, 1.5, 1.52, -.034, .04, "wall")


# ------------------------------------------------------------------ divers
def m_r_tile():
    r = np.random.default_rng(1); n = 16; bx(-.2, W + .2, -.2, W + .2, .06, .1, "tile")
    for k in range(9):
        z1 = (k + 1) * W / 8
        for i in range(-1, n + 1):
            x = (i + .5) * W / n; o = r.uniform(-.004, .004); rod((x, -.01 + o, z1), (x, .035 + o, z1 - W / 8 - .02), W / n * .42, "tile", 10)


def m_r_metal(): corr(W, "zinc", 0, .16, .018); [bx(-.2, W + .2, z, z + .012, -.024, 0, "zinc") for z in (.8, 2.4)]
def m_flat(): wall(HU, mat="concrete")
def m_plinth(): wall(HU, mat="concrete")
def m_fence(): wall(2.4); bx(-.2, W + .2, 2.26, 2.7, -.05, .05, "wall"); bx(-.16, .16, -.2, 2.7, -.05, .05, "wall"); bx(W - .16, W + .2, -.2, 2.7, -.05, .05, "wall"); [ext(Point(x, 1.95).buffer(.1, 6), -.012, 0, "accent") for x in np.arange(.5, 3, .55)]; bx(.16, W - .16, 1.55, 1.6, -.02, 0, "wall")
def m_gate():
    h = B(.35, .02, 2.85, 2.25); wall(2.4, [h]); [bx(x, x + .4, -.2, 2.7, -.08, .3, "wall") for x in (-.05, 2.85)]; bx(.35, 2.85, .02, 2.25, .1, .14, "accent"); bx(1.58, 1.62, .02, 2.25, .06, .14, "accent_d")
    for x in (.42, 1.68): frame(B(x, .1, x + 1.1, 2.18), .05, .05, .12, "accent_d"); [bx(x + .15 + i * .2, x + .17 + i * .2, .15, 2.13, .07, .12, "accent_d") for i in range(5)]; ext(Point(x + .55, 1.35).buffer(.24).difference(Point(x + .55, 1.35).buffer(.2)), .04, .12, "yellow")
def m_parapet(): wall(.95); bx(-.2, W + .2, .82, 1.2, -.05, .05, "wall")
def m_party(): wall(HU, mat="concrete")


SPEC = {}
for n in NAMES:
    fn = {"r_flat": m_flat}.get(n) or globals()["m_" + n]
    SPEC[n] = (fn, HG if n.startswith("g_") else {"r_tile": W, "r_metal": W, "fence": 2.4, "gate": 2.4, "parapet": .95}.get(n, HU))

# ------------------------------------------------------------------ rendu
sc = bpy.context.scene
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 56; sc.cycles.use_denoising = False; sc.cycles.max_bounces = 0; sc.cycles.use_adaptive_sampling = False
sc.cycles.pixel_filter_type = "BLACKMAN_HARRIS"; sc.cycles.filter_width = 1.2
if sc.world is None: sc.world = bpy.data.worlds.new("w")
sc.world.light_settings.distance = 1.9
vl = sc.view_layers[0]; vl.use_pass_normal = True; vl.use_pass_diffuse_color = True; vl.use_pass_ambient_occlusion = True
for a in ("tint", "emit", "rough"):
    v = vl.aovs.add(); v.name = a; v.type = "VALUE"
mats = {}
for k, (c, t, e, r) in MAT.items():
    m = bpy.data.materials.new(k); m.use_nodes = True; nt = m.node_tree; b = [n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"][0]
    b.inputs["Base Color"].default_value = (*c, 1); b.inputs["Roughness"].default_value = r
    for s in b.inputs:
        if s.name.startswith("Specular IOR"): s.default_value = 0
    for a, val in (("tint", t), ("emit", e), ("rough", r)):
        o = nt.nodes.new("ShaderNodeOutputAOV"); o.aov_name = a; o.inputs["Value"].default_value = val
    mats[k] = m
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam; cam.data.type = "ORTHO"; cam.rotation_euler = (math.pi / 2, 0, 0); cam.data.clip_end = 50
sc.render.image_settings.media_type = "MULTI_LAYER_IMAGE"      # Blender 5 : choisir d'abord le type de média
sc.render.image_settings.file_format = "OPEN_EXR_MULTILAYER"
i0, n0 = map(int, part.split("/"))
for idx, name in enumerate(NAMES):
    if idx % n0 != i0 or (only and name not in only): continue
    t0 = time.time(); geo.clear(); fn, H = SPEC[name]; fn(); objs = []
    for mat, (V, Fc) in geo.items():
        me = bpy.data.meshes.new(mat); me.from_pydata(np.concatenate(V).tolist(), [], Fc); me.materials.append(mats[mat]); o = bpy.data.objects.new(mat, me); sc.collection.objects.link(o); objs.append(o)
    # image carrée : on étire verticalement la scène pour couvrir exactement le module
    for o in objs: o.scale = (1, 1, W / H)
    cam.location = (W / 2, -10, W / 2); cam.data.ortho_scale = W; sc.render.resolution_x = sc.render.resolution_y = PX; sc.render.resolution_percentage = 100
    p = os.path.join(OUT, name + ".exr"); sc.render.filepath = p; bpy.ops.render.render(write_still=True)
    ex = OpenEXR.File(p)

    def g(k):
        c = next(q for q in ex.parts if q.name().endswith("." + k)).channels
        return np.stack([v.pixels for v in c.values()], -1).astype("f4").reshape(PX, PX, -1)
    d = g("Diffuse Color"); nr = g("Normal"); ao = g("Ambient Occlusion")
    nz = nr[..., 2] * (W / H); nx, ny = nr[..., 0], nr[..., 1]; ln = np.sqrt(nx**2 + ny**2 + nz**2) + 1e-6
    np.savez_compressed(os.path.join(OUT, name + ".npz"), alb=d[..., :3].astype("f2"), nrm=np.stack([nx / ln, nz / ln, -ny / ln], -1).astype("f2"), ao=ao[..., 0].astype("f2"),
                        tint=g("tint")[..., 0].astype("f2"), emit=g("emit")[..., 0].astype("f2"), rough=g("rough")[..., 0].astype("f2"))
    del ex; os.remove(p)
    for o in objs: me = o.data; bpy.data.objects.remove(o); bpy.data.meshes.remove(me)
    print(name, round(time.time() - t0, 1), "s", flush=True)
