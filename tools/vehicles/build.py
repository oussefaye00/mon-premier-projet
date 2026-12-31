"""Fabrique des véhicules de DAKAR LIFE : formes originales, inspirées de ce qui roule à Dakar, sans marque ni logo.
Usage : DAKAR_FONTS=… python build.py <dossier de sortie>"""
import json, struct, sys, os
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from loft import Model, Part, clip, cut_convex, smooth, loft, lerp, sm, nrm
from outfit import cat
from paint import Atlas, MAT, PAINT, PLASTIC, CHROME, GLASS, font

OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True); AT = Atlas(); rng = np.random.default_rng(3)
BLACK, GUM, GREY, VERRE = (26, 26, 28), (34, 34, 36), (120, 122, 126), (20, 27, 33); Kp, Kg, Kc, Kb = (0, PLASTIC, 0, 0), (0, GLASS, 0, 0), (0, CHROME, 0, 0), (255, PAINT, 0, 0)
FIX = (0, PAINT, 0, 0); HEAD, TAIL = (0, 235, 255, 0), (0, 210, 0, 255); JAUNE, BLEU, BLANC, ROUGE = (244, 184, 24), (22, 66, 150), (240, 238, 230), (196, 38, 34)
for n, c, k in (("noir", BLACK, Kp), ("mat", (14, 14, 15), (0, MAT, 0, 0)), ("gris", GREY, Kc), ("chrome", (205, 208, 212), (0, 230, 0, 0)), ("peinture", (255, 255, 255), Kb), ("jaune", JAUNE, FIX), ("bleu", BLEU, FIX), ("blanc", BLANC, FIX), ("rouge", ROUGE, FIX), ("noirlaq", (20, 20, 22), FIX), ("siege", (96, 92, 96), (0, MAT, 0, 0)), ("siege2", (134, 104, 76), (0, MAT, 0, 0)), ("tableau", (82, 79, 77), (0, 40, 0, 0)), ("volant", (50, 48, 47), (0, 50, 0, 0)), ("garniture", (128, 120, 110), (0, MAT, 0, 0)), ("moquette", (62, 58, 56), (0, MAT, 0, 0)), ("ciel", (196, 190, 178), (0, MAT, 0, 0)), ("phare", (235, 238, 240), HEAD), ("feu", (170, 20, 18), TAIL), ("peau", (84, 54, 38), (0, 50, 0, 0)), ("chemise", (225, 222, 214), (0, 30, 0, 0)), ("jean", (52, 72, 108), (0, MAT, 0, 0)), ("bois", (120, 84, 52), (0, MAT, 0, 0)), ("verre", VERRE, Kg), ("casque", (190, 40, 34), (0, 200, 0, 0)), ("caisse", (170, 168, 160), (0, MAT, 0, 0))): AT.dab(n, c, k)
at = AT.at


def glass(s, p, seats=None):
    """Vitre teintée : cadre noir, reflet clair vers le bas, silhouettes derrière."""
    p = np.asarray(p, float); c = p.mean(0); q = c + (p - c) * (1 + .030 / np.maximum(np.linalg.norm(p - c, axis=1, keepdims=True), .05)); s.poly(q, (18, 18, 20), Kp); s.poly(p, VERRE, Kg); y0, y1 = p[:, 1].min(), p[:, 1].max(); x0, x1 = p[:, 0].min(), p[:, 0].max()
    from PIL import Image, ImageDraw
    m = Image.new("L", s.A.size, 0); ImageDraw.Draw(m).polygon(s.P(p), fill=255); L = Image.new("RGB", s.A.size, VERRE); D = ImageDraw.Draw(L); [D.rectangle([s.P([(x0, y)])[0][0], s.P([(0, y + (y1 - y0) / 14)])[0][1], s.P([(x1, y)])[0][0], s.P([(0, y)])[0][1]], fill=tuple(int(a + b * (1 - (y - y0) / (y1 - y0)) ** 2) for a, b in zip(VERRE, (30, 36, 40)))) for y in np.linspace(y0, y1, 15)[:-1]]
    for x, y, w, h, col in seats or []: a, b = s.P([(x - w, y + h), (x + w, y - h)]); D.rounded_rectangle([a[0], a[1], b[0], b[1]], w * s.px, fill=col)
    s.A.paste(L, (0, 0), m)


def plate(s, x, y): s.rect(x - .26, y - .055, x + .26, y + .055, (236, 236, 230), (0, 90, 0, 0), .008); s.rect(x - .26, y - .055, x - .20, y + .055, (30, 70, 150), (0, 90, 0, 0)); s.text(x + .03, y, "DK %04d %s" % (rng.integers(1000, 9999), "".join(rng.choice(list("ABEHKM"), 2))), "BarlowSC-SemiBold", .085, (24, 24, 26), (0, 90, 0, 0))


def figure(z, y, w=.17): return [(z, y + .13, .085, .105, (52, 38, 32)), (z, y - .16, w, .17, (66, 62, 66))]


SPEC = {}
SPEC["berline"] = dict(L=4.42, H=1.47, px=132, R=.31, ww=.20, tx=.80, zf=1.34, zr=-1.28, ws=(1.02, .34), rw=(-1.66, -1.02),
    top=[(2.21, .70), (2.10, .765), (1.75, .845), (1.30, .905), (1.02, .955), (.34, 1.375), (0, 1.425), (-.40, 1.44), (-.85, 1.405), (-1.02, 1.365), (-1.66, 1.035), (-1.95, 1.02), (-2.14, .985), (-2.21, .90)],
    belt=[(2.21, .62), (2.0, .69), (1.3, .80), (.9, .86), (0, .895), (-1.2, .925), (-1.9, .93), (-2.21, .84)], half=[(2.21, .60), (2.17, .70), (2.05, .785), (1.75, .835), (1.2, .855), (-1.2, .86), (-1.8, .835), (-2.08, .785), (-2.17, .71), (-2.21, .62)],
    roof=[(2.21, .50), (2.0, .60), (1.3, .68), (1.02, .70), (.34, .575), (0, .585), (-.6, .58), (-1.02, .565), (-1.66, .68), (-2.1, .66), (-2.21, .52)], bot=[(2.21, .36), (2.12, .26), (1.9, .21), (-1.7, .22), (-2.0, .28), (-2.21, .40)],
    win=[[(.84, .925), (.33, 1.315), (-.12, 1.355), (-.12, .935)], [(-.22, .94), (-.22, 1.357), (-.78, 1.33), (-1.03, 1.17), (-1.10, .955)], [(-1.17, .965), (-1.12, 1.15), (-1.42, 1.0), (-1.44, .97)]], wsp=[(-.66, .985), (.66, .985), (.52, 1.345), (-.52, 1.345)], rwp=[(-.62, 1.075), (.62, 1.075), (.50, 1.335), (-.50, 1.335)],
    doors=[[(.86, .92), (.90, .70), (.86, .30)], [(-.17, .93), (-.17, .28)], [(-1.12, .95), (-1.08, .74), (-.90, .50), (-.86, .29)]], sill=[(.86, .29), (-.86, .29)], handles=[(-.02, .81), (-.90, .825)], strip=(.50, .55), seat=.36, dash=.72, driver=(.05, 1.13))
SPEC["compacte"] = dict(L=3.80, H=1.49, px=132, R=.29, ww=.19, tx=.77, zf=1.17, zr=-1.20, ws=(.92, .30), rw=(-1.80, -1.42),
    top=[(1.90, .74), (1.80, .81), (1.5, .885), (1.12, .955), (.92, 1.0), (.30, 1.405), (0, 1.45), (-.5, 1.465), (-1.15, 1.425), (-1.42, 1.36), (-1.80, .985), (-1.87, .93), (-1.90, .84)], belt=[(1.90, .64), (1.7, .72), (1.1, .83), (.6, .885), (-.2, .92), (-1.2, .965), (-1.75, .95), (-1.90, .80)],
    half=[(1.90, .58), (1.86, .68), (1.74, .765), (1.45, .81), (.9, .83), (-1.2, .83), (-1.6, .81), (-1.80, .76), (-1.87, .69), (-1.90, .60)], roof=[(1.90, .48), (1.7, .58), (1.1, .67), (.92, .69), (.30, .575), (0, .585), (-1.42, .555), (-1.80, .66), (-1.90, .54)], bot=[(1.90, .36), (1.82, .26), (1.6, .20), (-1.5, .21), (-1.75, .28), (-1.90, .40)],
    win=[[(.74, .96), (.28, 1.335), (-.18, 1.375), (-.18, .965)], [(-.28, .965), (-.28, 1.38), (-.92, 1.355), (-1.04, 1.0)], [(-1.13, 1.005), (-1.03, 1.345), (-1.32, 1.28), (-1.50, 1.06)]], wsp=[(-.64, 1.025), (.64, 1.025), (.52, 1.375), (-.52, 1.375)], rwp=[(-.56, 1.03), (.56, 1.03), (.48, 1.335), (-.48, 1.335)],
    doors=[[(.76, .95), (.80, .72), (.76, .28)], [(-.23, .96), (-.23, .27)], [(-1.08, 1.0), (-1.02, .76), (-.84, .50), (-.80, .28)]], sill=[(.76, .28), (-.80, .28)], handles=[(-.08, .84), (-.90, .87)], strip=(.48, .52), seat=.30, dash=.64, driver=(.0, 1.16))
SPEC["suv"] = dict(L=4.55, H=1.77, px=128, R=.365, ww=.23, tx=.86, zf=1.38, zr=-1.32, ws=(1.05, .50), rw=(-2.22, -1.95),
    top=[(2.275, .92), (2.18, 1.0), (1.8, 1.075), (1.2, 1.13), (1.05, 1.165), (.50, 1.63), (.15, 1.70), (-.6, 1.735), (-1.6, 1.69), (-1.95, 1.64), (-2.22, 1.13), (-2.25, 1.06), (-2.275, .95)], belt=[(2.275, .80), (2.0, .90), (1.2, 1.0), (.5, 1.06), (-1.2, 1.10), (-2.0, 1.10), (-2.275, .90)],
    half=[(2.275, .68), (2.23, .78), (2.10, .87), (1.8, .915), (1.2, .93), (-1.6, .93), (-2.05, .90), (-2.2, .83), (-2.275, .70)], roof=[(2.275, .58), (2.0, .72), (1.2, .78), (1.05, .79), (.50, .66), (0, .675), (-1.95, .64), (-2.22, .76), (-2.275, .62)], bot=[(2.275, .46), (2.1, .34), (1.9, .30), (-1.8, .30), (-2.1, .38), (-2.275, .50)],
    win=[[(.90, 1.13), (.48, 1.565), (-.05, 1.62), (-.05, 1.14)], [(-.15, 1.14), (-.15, 1.625), (-.98, 1.62), (-1.02, 1.155)], [(-1.12, 1.16), (-1.08, 1.615), (-1.72, 1.56), (-1.90, 1.17)]], wsp=[(-.74, 1.195), (.74, 1.195), (.60, 1.59), (-.60, 1.59)], rwp=[(-.66, 1.18), (.66, 1.18), (.56, 1.60), (-.56, 1.60)],
    doors=[[(.92, 1.12), (.96, .86), (.92, .38)], [(-.10, 1.14), (-.10, .36)], [(-1.07, 1.15), (-1.00, .85), (-.88, .60), (-.86, .37)]], sill=[(.92, .37), (-.86, .37)], handles=[(.05, 1.02), (-.88, 1.04)], strip=(.40, .52), seat=.42, dash=.86, driver=(.12, 1.38), rails=True, clad=.44)
SPEC["pickup"] = dict(L=5.20, H=1.80, px=124, R=.37, ww=.23, tx=.85, zf=1.62, zr=-1.52, ws=(1.22, .66), rw=(-1.02, -.86), bed=(-1.06, -2.52),
    top=[(2.60, .94), (2.50, 1.02), (2.1, 1.09), (1.4, 1.14), (1.22, 1.17), (.66, 1.64), (.3, 1.71), (-.2, 1.735), (-.75, 1.715), (-.86, 1.69), (-1.02, 1.13), (-1.06, 1.10), (-2.55, 1.10), (-2.60, 1.06)], belt=[(2.60, .82), (2.3, .92), (1.4, 1.01), (.6, 1.055), (-1.0, 1.07), (-2.55, 1.07), (-2.60, 1.0)],
    half=[(2.60, .68), (2.55, .78), (2.42, .86), (2.1, .905), (1.5, .92), (-2.45, .92), (-2.56, .90), (-2.60, .87)], roof=[(2.60, .58), (2.3, .72), (1.4, .77), (1.22, .78), (.66, .65), (.2, .665), (-.86, .64), (-1.02, .82), (-1.06, .86), (-2.60, .85)], bot=[(2.60, .48), (2.45, .38), (2.2, .33), (-2.0, .34), (-2.4, .44), (-2.60, .52)],
    win=[[(1.06, 1.12), (.62, 1.575), (.16, 1.62), (.16, 1.125)], [(.06, 1.125), (.06, 1.625), (-.68, 1.60), (-.76, 1.13)]], wsp=[(-.73, 1.205), (.73, 1.205), (.60, 1.60), (-.60, 1.60)], rwp=[(-.56, 1.24), (.56, 1.24), (.52, 1.60), (-.52, 1.60)], doors=[[(1.08, 1.11), (1.12, .86), (1.08, .40)], [(.11, 1.12), (.11, .38)], [(-.80, 1.12), (-.80, .38)], [(-1.03, 1.10), (-1.03, .38)]], sill=[(1.08, .39), (-.80, .39)], handles=[(.26, 1.0), (-.66, 1.0)], strip=None, seat=.5, dash=1.0, driver=(.3, 1.37))
SPEC["van"] = dict(L=5.35, H=2.33, px=112, R=.35, ww=.22, tx=.90, zf=1.78, zr=-1.55, ws=(1.98, 1.30), rw=(-2.675, -2.674), shoulder=.985, rail=.10, bulge=.02,
    top=[(2.675, .92), (2.60, 1.02), (2.3, 1.17), (1.98, 1.30), (1.30, 2.10), (.95, 2.24), (0, 2.28), (-2.4, 2.27), (-2.62, 2.22), (-2.675, 2.16)], belt=[(2.675, .80), (2.4, .98), (1.98, 1.12), (1.2, 1.17), (-2.675, 1.17)], half=[(2.675, .72), (2.62, .84), (2.48, .93), (2.2, .98), (1.6, 1.0), (-2.5, 1.0), (-2.65, .98), (-2.675, .95)],
    roof=[(2.675, .62), (2.4, .78), (1.98, .86), (1.30, .80), (.8, .84), (-2.6, .84), (-2.675, .80)], bot=[(2.675, .42), (2.5, .30), (2.2, .27), (-2.3, .28), (-2.675, .38)], win=[[(1.86, 1.24), (1.42, 1.80), (.86, 1.86), (.86, 1.22)]], wsp=[(-.80, 1.35), (.80, 1.35), (.70, 2.06), (-.70, 2.06)], rwp=[],
    doors=[[(1.90, 1.2), (1.94, .9), (1.40, .55), (1.36, .36)], [(.80, 2.0), (.80, .34)], [(-.55, 2.0), (-.55, .34)]], sill=[(1.36, .35), (.80, .35)], handles=[(.96, 1.05), (.70, 1.05)], strip=(.60, .66), seat=.7, dash=1.5, driver=(1.05, 1.55))
SPEC["minibus"] = dict(L=7.0, H=2.80, px=104, R=.39, ww=.26, tx=.97, zf=2.28, zr=-1.92, ws=(3.44, 3.16), rw=(-3.5, -3.42), shoulder=.99, rail=.12, bulge=.02,
    top=[(3.50, 1.22), (3.44, 1.36), (3.16, 2.52), (2.8, 2.68), (0, 2.74), (-3.1, 2.72), (-3.42, 2.60), (-3.50, 1.5)], belt=[(3.50, 1.10), (3.3, 1.18), (-3.3, 1.20), (-3.50, 1.15)], half=[(3.50, .86), (3.46, .96), (3.30, 1.045), (2.9, 1.075), (-3.2, 1.075), (-3.44, 1.03), (-3.50, .94)], roof=[(3.50, .80), (3.44, .88), (3.16, .90), (2.7, .94), (-3.2, .94), (-3.42, .88), (-3.50, .86)], bot=[(3.50, .46), (3.3, .36), (2.9, .33), (-3.0, .36), (-3.50, .52)],
    win=[[(3.18, 1.42), (3.02, 2.26), (2.72, 2.26), (2.72, 1.30)]] + [[(z, 1.42), (z, 2.26), (z - .94, 2.26), (z - .94, 1.42)] for z in (1.72, .72, -.28, -1.28, -2.28)], wsp=[(-.88, 1.42), (.88, 1.42), (.84, 2.40), (-.84, 2.40)], rwp=[(-.78, 1.55), (.78, 1.55), (.76, 2.36), (-.76, 2.36)],
    doors=[[(2.68, 2.34), (2.68, .42)], [(1.80, 2.34), (1.80, .42)]], sill=[(2.68, .42), (1.80, .42)], handles=[], strip=None, seat=2.2, dash=2.9, driver=(2.85, 1.72))
SPEC["car_rapide"] = dict(L=5.75, H=2.50, px=132, R=.37, ww=.24, tx=.90, zf=1.86, zr=-1.50, ws=(2.52, 2.30), rw=(-2.875, -2.84), nez=True, shoulder=.985, rail=.13, bulge=.02,
    top=[(2.875, .96), (2.84, 1.06), (2.70, 1.17), (2.52, 1.24), (2.30, 2.16), (2.0, 2.36), (.5, 2.42), (-2.4, 2.40), (-2.76, 2.32), (-2.84, 2.22), (-2.875, 1.5)], belt=[(2.875, .86), (2.6, 1.02), (2.2, 1.14), (-2.6, 1.16), (-2.875, 1.12)], half=[(2.875, .72), (2.84, .84), (2.70, .94), (2.4, 1.0), (1.8, 1.01), (-2.6, 1.01), (-2.82, .97), (-2.875, .90)],
    roof=[(2.875, .62), (2.6, .80), (2.52, .86), (2.30, .84), (1.8, .88), (-2.6, .88), (-2.84, .82), (-2.875, .80)], bot=[(2.875, .48), (2.7, .38), (2.4, .34), (-2.4, .38), (-2.875, .50)],
    win=[[(2.30, 1.30), (2.16, 1.96), (1.62, 1.96), (1.62, 1.26)]] + [[(z, 1.38), (z, 1.94), (z - .66, 1.94), (z - .66, 1.38)] for z in (1.46, .72, -.02, -.76, -1.50, -2.10)][:-1] + [[(-2.24, 1.38), (-2.24, 1.94), (-2.66, 1.94), (-2.66, 1.38)]], wsp=[(-.82, 1.32), (.82, 1.32), (.76, 2.06), (-.76, 2.06)], rwp=[(-.42, 1.35), (.42, 1.35), (.42, 2.02), (-.42, 2.02)],
    doors=[[(2.42, 1.2), (2.30, .82), (2.26, .46)], [(1.54, 2.02), (1.54, .44)]], sill=[(2.26, .45), (1.54, .45)], handles=[(1.70, 1.10)], strip=None, seat=1.3, dash=2.22, driver=(1.60, 1.60))
SPEC["bus"] = dict(L=11.5, H=3.05, px=78, R=.48, ww=.30, tx=1.17, zf=3.15, zr=-2.75, ws=(5.70, 5.52), rw=(-5.75, -5.70), shoulder=.995, rail=.12, bulge=.01,
    top=[(5.75, 1.05), (5.70, 1.18), (5.52, 2.78), (5.2, 2.93), (0, 2.98), (-5.4, 2.96), (-5.70, 2.80), (-5.75, 1.6)], belt=[(5.75, .95), (5.5, 1.05), (-5.5, 1.08), (-5.75, 1.05)], half=[(5.75, 1.04), (5.70, 1.14), (5.52, 1.225), (5.1, 1.25), (-5.4, 1.25), (-5.70, 1.20), (-5.75, 1.10)], roof=[(5.75, .98), (5.70, 1.06), (5.52, 1.08), (5.0, 1.12), (-5.4, 1.12), (-5.70, 1.06), (-5.75, 1.0)], bot=[(5.75, .38), (5.5, .30), (-5.2, .32), (-5.75, .46)],
    win=[[(5.42, 1.28), (5.38, 2.50), (4.96, 2.50), (4.96, 1.20)]] + [[(z, 1.28), (z, 2.48), (z - 1.32, 2.48), (z - 1.32, 1.28)] for z in (3.60, 2.20, -.86, -2.26, -3.66)] + [[(-5.06, 1.45), (-5.06, 2.48), (-5.44, 2.48), (-5.44, 1.45)]], wsp=[(-1.06, 1.24), (1.06, 1.24), (1.02, 2.66), (-1.02, 2.66)], rwp=[(-.92, 1.75), (.92, 1.75), (.90, 2.62), (-.90, 2.62)],
    doors=[], sill=None, handles=[], strip=None, seat=4.4, dash=5.2, driver=(5.0, 1.75))
SPEC["taxi"] = dict(SPEC["berline"], px=140)
WHEELS = {}


def wheel_sheet(kind):
    s = AT.sheet(-.5, .5, 1.0, 150); s.rect(-.5, 0, .5, 1, GUM, (0, MAT, 0, 0)); s.oval(0, .5, .5, .5, (30, 30, 32), (0, 30, 0, 0)); s.oval(0, .5, .44, .44, (40, 40, 42), (0, 34, 0, 0)); s.oval(0, .5, .335, .335, (18, 18, 20), Kp)
    P = lambda r, a: (r * np.cos(a), .5 + r * np.sin(a))
    if kind == "alu":
        s.oval(0, .5, .325, .325, (168, 171, 176), Kc)
        for i in range(5): a = i * 1.2566 + .3; s.poly([P(.10, a + .30), P(.285, a + .20), P(.30, a + .628), P(.285, a + 1.05), P(.10, a + .95)], (30, 30, 33), Kp)
        s.oval(0, .5, .075, .075, (120, 122, 126), Kc)
    elif kind == "tole":
        s.oval(0, .5, .325, .325, (176, 178, 180), Kc); s.oval(0, .5, .27, .27, (150, 152, 155), Kc)
        for i in range(12): s.oval(*P(.225, i * .5236), .030, .024, (52, 52, 56), Kp)
        s.oval(0, .5, .13, .13, (190, 192, 195), (0, 220, 0, 0)); s.oval(0, .5, .06, .06, (120, 122, 126), Kc)
    else:                                                                                   # jante de car peinte
        s.oval(0, .5, .33, .33, (222, 220, 212), FIX); s.oval(0, .5, .22, .22, (150, 32, 28) if kind == "car" else (120, 124, 130), FIX)
        for i in range(6): s.oval(*P(.275, i * 1.0472), .032, .032, (60, 60, 62), Kp)
        s.oval(0, .5, .10, .10, JAUNE if kind == "car" else (90, 92, 96), FIX)
        for i in range(8): s.oval(*P(.155, i * .785), .014, .014, (220, 220, 215), Kc)
    WHEELS[kind] = s


for k in ("alu", "tole", "car", "bus"): wheel_sheet(k)
KIND = dict(berline="alu", compacte="tole", suv="alu", pickup="alu", van="tole", taxi="tole", minibus="bus", car_rapide="car", bus="bus")


def sheets(nm):
    """Dessine profil, avant et arrière d'un modèle."""
    S = SPEC[nm]; L, H, px = S["L"], S["H"], S["px"]; W = 2 * max(w for _, w in S["half"]) + .10; c = AT.sheet(-L / 2 - .04, L / 2 + .04, H, px); f = AT.sheet(-W / 2, W / 2, H, px); b = AT.sheet(-W / 2, W / 2, H, px); lo, hi = -L / 2 - .04, L / 2 + .04; bt = lambda z, k="belt": np.interp(z, *np.array(S[k][::-1]).T); front, rear = L / 2, -L / 2
    if nm == "taxi":
        for s, w in ((c, hi), (f, W / 2), (b, W / 2)): s.rect(-w - .1, 0, w + .1, H, JAUNE, FIX)
        c.poly([(.90, .20), (.93, .70), (.885, 1.0), (.30, 1.50), (-.90, 1.50), (-1.13, 1.0), (-1.09, .74), (-.88, .50), (-.86, .20)], (24, 24, 26), FIX)
    if nm == "car_rapide":
        for s, w in ((c, hi), (f, W / 2), (b, W / 2)): s.rect(-w - .1, 0, w + .1, H, BLEU, FIX); s.rect(-w - .1, 1.24, w + .1, H, JAUNE, FIX); s.rect(-w - .1, 1.13, w + .1, 1.24, BLANC, FIX); s.rect(-w - .1, 1.09, w + .1, 1.13, ROUGE, FIX); s.rect(-w - .1, 2.02, w + .1, 2.06, ROUGE, FIX); s.rect(-w - .1, 2.06, w + .1, 2.10, BLANC, FIX)
        z = np.arange(lo, hi, .23)
        for i, x in enumerate(z): c.poly([(x, 1.145), (x + .115, 1.225), (x + .23, 1.145)], (BLEU, ROUGE, (30, 130, 70))[i % 3], FIX)
        for x, r in ((-.35, .24), (.62, .19), (-2.15, .20)):                                # fleurs et rosaces peintes à la main
            for i in range(8): a = i * .7854; c.oval(x + r * .62 * np.cos(a), .78 + r * .62 * np.sin(a), r * .34, r * .34, (BLANC, JAUNE)[i % 2], FIX)
            c.oval(x, .78, r * .40, r * .40, ROUGE, FIX); c.oval(x, .78, r * .18, r * .18, JAUNE, FIX)
        for x in (.14, -.86, 1.12, -2.55): c.poly([(x, .92), (x + .10, .78), (x, .64), (x - .10, .78)], JAUNE, FIX); c.poly([(x, .86), (x + .055, .78), (x, .70), (x - .055, .78)], (30, 130, 70), FIX)
    if nm == "minibus":
        for s, w in ((c, hi), (f, W / 2), (b, W / 2)): s.rect(-w - .1, 0, w + .1, H, (238, 238, 232), FIX)
        c.poly([(hi, .62), (1.2, .62), (-.6, 1.02), (lo, 1.02), (lo, .74), (-.9, .74), (.9, .36), (hi, .36)], (22, 128, 112), FIX); c.poly([(hi, .72), (1.25, .72), (-.55, 1.12), (lo, 1.12), (lo, 1.05), (-.58, 1.05), (1.22, .65), (hi, .65)], JAUNE, FIX); f.rect(-2, .36, 2, .62, (22, 128, 112), FIX); b.rect(-2, .74, 2, 1.02, (22, 128, 112), FIX)
    if nm == "bus":
        for s, w in ((c, hi), (f, W / 2), (b, W / 2)): s.rect(-w - .1, 0, w + .1, H, (238, 236, 228), FIX); s.rect(-w - .1, 0, w + .1, .98, (18, 78, 104), FIX); s.rect(-w - .1, .98, w + .1, 1.06, JAUNE, FIX); s.rect(-w - .1, 2.62, w + .1, H, (18, 78, 104), FIX)
        c.poly([(-1.6, .98), (-3.4, 2.62), (-4.3, 2.62), (-2.5, .98)], (226, 120, 32), FIX)
    # --- profil
    if S.get("clad"): c.rect(lo, 0, hi, S["clad"] + .06, (44, 45, 48), Kp)
    if S["strip"]: c.rect(lo + .25, S["strip"][0], hi - .25, S["strip"][1], (40, 40, 43), Kp)
    for z in (S["zf"], S["zr"]): c.oval(z, S["R"], S["R"] + .085, S["R"] + .085, (12, 12, 13), (0, MAT, 0, 0))
    c.rect(lo, 0, hi, bt(0, "bot") + .035, (30, 30, 32), Kp)
    Y = S["driver"][1]
    for i, p in enumerate(S["win"]): z = np.mean([q[0] for q in p]); glass(c, p, figure(S["driver"][0], Y) if i == 0 else ([(z + .22, Y - .10, .13, .22, (44, 40, 42)), (z - .24, Y - .10, .13, .22, (44, 40, 42))] if nm in ("minibus", "bus", "car_rapide") else [(z + .05, Y - .14, .15, .20, (42, 40, 42))]))
    dl = (150, 118, 20) if nm == "xx" else (62, 62, 64)
    for d in S["doors"] + ([S["sill"]] if S["sill"] else []): c.line(d, .011, dl)
    for z, y in S["handles"]: c.rect(z - .09, y - .020, z + .09, y + .020, (30, 30, 32) if nm != "taxi" else (90, 90, 94), Kp, .015)
    big = nm in ("minibus", "bus", "car_rapide", "van")
    if nm == "bus":
        for z in (4.30, .10):                                                                # portes doubles vitrées (côté droit du bus : même planche)
            for q in (z + .31, z - .31): c.rect(q - .29, .40, q + .29, 2.52, (30, 32, 34), Kp); glass(c, [(q - .24, .55), (q - .24, 2.42), (q + .24, 2.42), (q + .24, .55)])
    fr = front - .02; hy = np.interp(front - .12, *np.array(S["belt"][::-1]).T)
    if not big:
        c.poly([(front + .05, hy - .11), (front - .24, hy - .05), (front - .32, hy + .02), (front - .16, hy + .05), (front + .05, hy + .01)], (222, 228, 232), HEAD); c.poly([(rear - .05, hy + .02), (rear + .22, hy + .16), (rear + .20, hy + .02), (rear - .05, hy - .06)] if nm != "pickup" else [(rear - .05, .74), (rear + .12, .74), (rear + .12, 1.02), (rear - .05, 1.02)], (176, 22, 20), TAIL); c.line([(front + .05, S["bot"][1][1] + .24), (front - .42, S["bot"][1][1] + .24)], .012, dl); c.line([(rear - .05, S["bot"][-2][1] + .26), (rear + .40, S["bot"][-2][1] + .26)], .012, dl); c.rect(rear + .42, .74, rear + .56, .88, (200, 200, 200), Kb); c.line([(rear + .42, .74), (rear + .56, .74), (rear + .56, .88), (rear + .42, .88), (rear + .42, .74)], .008, (110, 110, 112))
    else:
        c.rect(front - .10, .74, front + .05, .92, (222, 228, 232), HEAD); c.rect(rear - .05, .74, rear + .07, 1.0, (176, 22, 20), TAIL)
        if nm == "van": c.line([(.80, 1.72), (-2.55, 1.72)], .02, (190, 190, 188)); c.rect(-2.55, 1.24, .74, 1.28, (205, 205, 203), Kb)
    if nm in ("minibus", "bus"): c.text(-1.0 if nm == "minibus" else -.2, 2.40 if nm == "minibus" else 2.82, "", "BarlowSC-SemiBold", .2, BLANC)
    # --- avant
    w = np.interp(front - .02, *np.array(S["half"][::-1]).T); bb = np.interp(front, *np.array(S["bot"][::-1]).T); bl = np.interp(front, *np.array(S["belt"][::-1]).T); wp = S["wsp"]; drv = S["driver"]; glass(f, wp, [(.36 * wp[1][0] / .66, lerp(wp[0][1], wp[2][1], .55), .09, .10, (52, 38, 32)), (.36 * wp[1][0] / .66, lerp(wp[0][1], wp[2][1], .12), .19, .12, (66, 62, 66)), (-.36 * wp[1][0] / .66, lerp(wp[0][1], wp[2][1], .20), .17, .16, (44, 42, 44))]); f.line([wp[0], wp[1]], .035, (24, 24, 26), Kp)
    for sg in (-1, 1): f.line([(sg * .06, wp[0][1] + .02), (sg * .06 + .42, wp[0][1] + .06)], .014, (12, 12, 13), Kp)
    if nm == "car_rapide":
        f.rect(-2, 0, 2, .60, (30, 30, 32), Kp); f.rect(-.40, .62, .40, .90, (28, 28, 30), Kp); [f.rect(-.38, y, .38, y + .022, (180, 182, 184), Kc) for y in np.arange(.64, .90, .055)]
        for sg in (-1, 1): f.oval(sg * .62, .80, .155, .155, (190, 192, 196), Kc); f.oval(sg * .62, .80, .125, .125, (226, 230, 232), HEAD); f.oval(sg * .62, .615, .05, .04, (230, 130, 20), (0, 200, 120, 0)); f.poly([(sg * .36, 1.085), (sg * .47, 1.150), (sg * .60, 1.165), (sg * .73, 1.140), (sg * .82, 1.075), (sg * .70, 1.025), (sg * .56, 1.012), (sg * .45, 1.035)], BLANC, FIX); f.oval(sg * .59, 1.088, .066, .066, (20, 60, 130), FIX); f.oval(sg * .59, 1.088, .034, .034, (8, 8, 10), FIX); f.oval(sg * .575, 1.108, .014, .014, (255, 255, 255), FIX); f.line([(sg * .34, 1.09), (sg * .47, 1.160), (sg * .60, 1.176), (sg * .73, 1.150), (sg * .84, 1.075)], .020, (12, 12, 14), FIX)
        plate(f, 0, .50)
    elif nm in ("bus", "minibus", "van"):
        f.rect(-2, 0, 2, .46 if nm != "bus" else .42, (36, 36, 39), Kp); k = w - .20
        for sg in (-1, 1): f.rect(sg * k - .16, .66, sg * k + .16, .86, (222, 228, 232), HEAD, .05); f.rect(sg * k - .16, .58, sg * k + .16, .64, (230, 130, 20), (0, 200, 90, 0), .02)
        f.rect(-k + .22, .62, k - .22, .84, (32, 32, 35), Kp, .04); [f.line([(-k + .24, y), (k - .24, y)], .010, (110, 112, 116), Kc) for y in (.67, .73, .79)]; plate(f, 0, .50)
        if nm == "bus": f.rect(-.80, 2.36, .80, 2.62, (12, 12, 14), Kp, .02); f.text(0, 2.485, "7  PLATEAU", "BarlowSC-SemiBold", .20, (255, 176, 40), (0, 120, 160, 0))
        if nm == "minibus": f.rect(-.62, 2.16, .62, 2.36, (250, 250, 245), FIX, .02); f.text(0, 2.255, "MÉDINA – PLATEAU", "BarlowSC-SemiBold", .15, (20, 40, 90), FIX)
    else:
        d = bl - bb; yl = bb + d * .80
        for sg in (-1, 1): f.poly([(sg * (w + .1), yl - .07), (sg * w * .50, yl - .065), (sg * w * .56, yl + .055), (sg * (w + .1), yl + .075)], (222, 228, 232), HEAD); f.oval(sg * w * .80, yl, .062, .055, (246, 248, 250), HEAD); f.oval(sg * w * .72, bb + d * .24, .055, .045, (210, 214, 218), Kc)
        f.poly([(-w * .46, yl - .06), (w * .46, yl - .06), (w * .52, yl + .055), (-w * .52, yl + .055)], (26, 26, 28), Kp); [f.line([(-w * .46, y), (w * .46, y)], .009, (150, 152, 156), Kc) for y in (yl - .025, yl + .015)]; f.rect(-w * .52, bb + d * .10, w * .52, bb + d * .34, (24, 24, 26), Kp, .03); f.line([(-w - .1, bb + d * .56), (w + .1, bb + d * .56)], .010, dl); plate(f, 0, bb + d * .46)
    # --- arrière
    w = np.interp(rear + .02, *np.array(S["half"][::-1]).T); bb = np.interp(rear, *np.array(S["bot"][::-1]).T); bl = np.interp(rear, *np.array(S["belt"][::-1]).T)
    if nm == "van":
        b.line([(0, .45), (0, 2.12)], .014, dl); [glass(b, [(sg * .12, 1.35), (sg * .66, 1.35), (sg * .64, 1.88), (sg * .12, 1.88)]) for sg in (-1, 1)]; b.rect(.05, 1.02, .20, 1.07, (30, 30, 32), Kp)
    elif S["rwp"] and nm != "pickup": glass(b, S["rwp"], None if big else [(-.30, S["rwp"][0][1] + .10, .14, .16, (44, 42, 44)), (.30, S["rwp"][0][1] + .10, .14, .16, (44, 42, 44))])
    elif nm == "pickup": glass(b, S["rwp"])
    if nm == "car_rapide":
        b.rect(-2, 0, 2, .52, (30, 30, 32), Kp); b.rect(-.50, .52, .50, 2.05, (26, 24, 24), (0, MAT, 0, 0)); b.rect(-.46, .60, .46, 1.30, (44, 40, 38), (0, MAT, 0, 0)); [b.rect(sg * .50 - .02, .52, sg * .50 + .02, 2.05, BLANC, FIX) for sg in (-1, 1)]
        for sg in (-1, 1): b.oval(sg * .74, .74, .075, .11, (176, 22, 20), TAIL); b.oval(sg * .74, .95, .07, .06, (230, 130, 20), (0, 200, 60, 0)); [b.oval(sg * .74 + .10 * np.cos(i * 1.0472), 1.62 + .10 * np.sin(i * 1.0472), .055, .055, (BLANC, ROUGE)[i % 2], FIX) for i in range(6)]; b.oval(sg * .74, 1.62, .06, .06, BLEU, FIX)
        plate(b, 0, .44)
    elif big:
        b.rect(-2, 0, 2, .50, (36, 36, 39), Kp); [b.rect(sg * (w - .14) - .09, .74, sg * (w - .14) + .09, 1.18, (176, 22, 20), TAIL, .03) for sg in (-1, 1)]; plate(b, 0, .62)
        if nm == "bus": [b.line([(-.8, y), (.8, y)], .02, (120, 122, 126), Kp) for y in np.arange(1.10, 1.55, .06)]; b.rect(-.3, 2.38, .3, 2.60, (12, 12, 14), Kp, .02); b.text(0, 2.485, "7", "BarlowSC-SemiBold", .18, (255, 176, 40), (0, 120, 160, 0))
    else:
        d = bl - bb; yl = bb + d * .84 if nm != "pickup" else .88
        for sg in (-1, 1):
            if nm == "pickup": b.rect(sg * (w - .09) - .09, .74, sg * (w - .09) + .09, 1.02, (176, 22, 20), TAIL, .02)
            else: b.poly([(sg * (w + .1), yl - .11), (sg * w * .58, yl - .07), (sg * w * .62, yl + .07), (sg * (w + .1), yl + .10)], (176, 22, 20), TAIL); b.poly([(sg * (w + .02), yl - .035), (sg * w * .60, yl - .02), (sg * w * .605, yl + .015), (sg * (w + .02), yl + .01)], (236, 224, 214), (0, 200, 0, 0))
        b.line([(-w - .1, bb + d * .52), (w + .1, bb + d * .52)], .012, dl); b.rect(-w * .62, bb + .01, w * .62, bb + d * .16, (30, 30, 32), Kp); plate(b, 0, yl - .02 if nm != "pickup" else .80); b.line([(-w * .95, bl - .005), (w * .95, bl - .005)], .010, dl)
        if nm == "pickup": b.rect(-.10, .93, .10, .98, (30, 30, 32), Kp, .01)
    for i, s in enumerate((c, f, b)): s.shade(.40 if nm != "bus" else .3, i + 1)
    return c, f, b


SH = {nm: sheets(nm) for nm in SPEC}
SLOGANS = ["Alhamdoulilah", "Teranga", "Jërëjëf Yaay", "Ndànk ndànk", "Dakar Plateau", "La vie est belle"]; DEC = AT.sheet(0, 1.5, 1.5, 200)
for i, t in enumerate(SLOGANS): DEC.rect(0, 1.5 - .25 * (i + 1), 1.5, 1.5 - .25 * i, JAUNE, FIX); DEC.text(.757, 1.5 - .25 * i - .127, t, "Lobster", .185 if len(t) < 13 else .165, ROUGE, FIX); DEC.text(.75, 1.5 - .25 * i - .12, t, "Lobster", .185 if len(t) < 13 else .165, BLEU, FIX)
SIGN = AT.sheet(-.30, .30, .16, 260); SIGN.rect(-.4, 0, .4, .2, (250, 206, 40), (0, 120, 200, 0)); SIGN.text(0, .078, "TAXI", "ArchivoBlack", .125, (20, 20, 22), (0, 60, 0, 0))
GAUGE = AT.sheet(-.24, .24, .16, 300); GAUGE.rect(-.3, 0, .3, .2, (24, 24, 27), Kp)
for cx, n in ((-.10, 9), (.10, 7)):
    GAUGE.oval(cx, .078, .070, .070, (60, 62, 66), Kc); GAUGE.oval(cx, .078, .065, .065, (12, 12, 14), Kp)
    for i in range(n): a = np.radians(210 - 240 * i / (n - 1)); GAUGE.line([(cx + .048 * np.cos(a), .078 + .048 * np.sin(a)), (cx + .060 * np.cos(a), .078 + .060 * np.sin(a))], .004, (236, 236, 230), (0, 60, 90, 0))
AT.pack(OUT)


# ---------- maillages ----------
def stations(S, lod):
    z = {round(a, 3) for k in ("top", "half", "bot") for a, _ in S[k]}
    if lod == 0:
        for w in (S["zf"], S["zr"]): z |= {round(w + d * (S["R"] + .06), 3) for d in (-1, -.72, -.38, 0, .38, .72, 1)}
        z = sorted(z)[::-1]; o = [z[0]]
        for a in z[1:]:
            n = int(np.ceil((o[-1] - a) / .42)); o += list(np.linspace(o[-1], a, n + 1)[1:])
        z = np.array(o)
    else:
        z = sorted({round(a, 3) for a, _ in S["top"]} | {S["L"] / 2 - .14, -S["L"] / 2 + .14} if lod == 1 else {S["L"] / 2, S["L"] / 2 - .16, S["ws"][0], S["ws"][1], S["rw"][1], S["rw"][0], -S["L"] / 2 + .1, -S["L"] / 2})[::-1]; z = np.array(z)
    keep = np.concatenate([[True], -np.diff(z) > (.022 if lod == 0 else .05)]); keep[-1] = True; z = z[keep]
    return z[np.concatenate([-np.diff(z) > .004, [True]])]


def body(nm, lod, hero=False):
    S = SPEC[nm]; c, f, b = SH[nm]; m = Model(); zs = stations(S, lod); V, Q = loft(S, zs, lod < 2); R = S["R"]; half = max(w for _, w in S["half"]); ao = lerp(.62, 1, sm(.15, .60, V[:, 1])); fld = lambda P: np.minimum(*[np.hypot(P[:, 2] - z, P[:, 1] - R) - (R + .062) for z in (S["zf"], S["zr"])])
    UV = dict(cote=c.uv(V[:, 2], V[:, 1]), avant=f.uv(V[:, 0], V[:, 1]), arriere=b.uv(-V[:, 0], V[:, 1])); tc = {"taxi": "jaune", "car_rapide": "jaune", "minibus": "blanc", "bus": "bleu"}.get(nm, "peinture"); W0 = np.zeros((len(V), 1))
    for z, t in Q.items():
        if len(t) == 0: continue
        uv = UV.get(z, np.tile(at("mat" if z == "dessous" else tc), (len(V), 1)))
        if nm == "bus" and z == "dessus": uv = np.tile(at("blanc"), (len(V), 1))
        p = Part(V, t, uv, 0, W0, ao)
        if lod < 2 and z in ("cote", "dessous"):
            g = fld(V); p = clip(p, np.where(np.abs(V[:, 0]) > .45, g, 1.0) if z == "dessous" else g)
        if hero:                                                                            # vitres découpées à part
            polys = {"cote": S["win"], "avant": [S["wsp"]], "arriere": [S["rwp"]] if S["rwp"] else []}.get(z, [])
            for q in polys:
                C = np.stack([p.v[:, 2] if z == "cote" else p.v[:, 0] * (1 if z == "avant" else -1), p.v[:, 1]], 1); far = None
                if z != "cote":                                                             # ne coupe que la vitre, pas la calandre
                    lim = S["ws"][0] - .03 - p.v[:, 2] if z == "avant" else p.v[:, 2] - S["rw"][0] - .03; far = clip(p, -lim); keep = lim[p.tri]; C2 = C; p.G = C; p = clip(p, lim); C = p.G
                g, o = cut_convex(p, q, C)
                if g is not None: m.add(g.v, g.tri, at("verre"), ao=g.ao, layer=1, crease=60)
                p = cat([a for a in (o, far) if a is not None and len(a.tri)])
        m.add(p.v, p.tri, p.uv, ao=p.ao, crease=32)
        if hero and z in ("cote", "dessus", "dessous"): m.add(p.v, p.tri[:, ::-1], at("ciel" if z == "dessus" else "moquette" if z == "dessous" else "garniture"), ao=.9, crease=60, inside=1)
    seg = (18, 12, 8)[lod]; w = WHEELS[KIND[nm]]; cu, cv = w.uv(0, .5); ru, rv = w.uv(.497, .5)[0] - cu, w.uv(0, .003)[1] - cv
    for zz, part in ((S["zf"], 1), (S["zr"], 2)):
        for sg in (1, -1):
            m.wheel(sg * (S["tx"] + (.0 if lod < 2 else half - S["tx"] + .01)), zz, R, S["ww"] if lod < 2 else .05, (cu, cv, ru, rv), seg, part, (2, 1, 1)[lod])
            if lod < 2:                                                                     # passage de roue sombre
                a = np.linspace(-.35, np.pi + .35, (13, 8)[lod]); xo, xi = half * .985, .46; r = R + .064; y = np.maximum(R + r * np.sin(a), .16); A = np.stack([np.full(len(a), sg * xo), y, zz + r * np.cos(a)], 1); B = A * [xi / xo, 1, 1]; k = len(a); t = [[i, i + 1, k + i + 1] for i in range(k - 1)] + [[i, k + i + 1, k + i] for i in range(k - 1)]; t = np.array(t); t = t if sg > 0 else t[:, ::-1]; m.add(np.concatenate([A, B]), t[:, ::-1], at("mat"), ao=.5); m.add(np.concatenate([B, [[sg * xi, R, zz]]]), [[i, i + 1, k][::(-1 if sg > 0 else 1)] for i in range(k - 1)], at("mat"), ao=.35)
    if lod == 2: return m
    bk = lambda k: lambda z: np.interp(z, *np.array(S[k][::-1]).T); hf, bo, be = bk("half"), bk("bot"), bk("belt"); L2 = S["L"] / 2
    col = {"taxi": "noir", "car_rapide": "chrome", "minibus": "noir", "bus": "noir", "van": "noir", "pickup": "chrome", "suv": "noir"}.get(nm, "peinture")
    if lod == 0:                                                                            # pare-chocs enveloppants
        for e, y0 in ((1, bo(L2) + .02), (-1, bo(-L2) + .02)):
            zz = np.array([.46, .20, .07, .0]); X = np.array([hf(e * (L2 - d)) for d in zz]); X[-1] *= .92; path = np.concatenate([np.stack([X + .012, e * (L2 - zz + np.array([0, .01, .025, .045]))], 1), np.stack([-X + -.012, e * (L2 - zz + np.array([0, .01, .025, .045]))], 1)[::-1]]); n = len(path); pr = [(0, 0), (.02, .05), (.022, .13), (0, .17)]; V2 = np.concatenate([np.stack([path[:, 0] * (1 + dx / .8), np.full(n, y0 + dy), path[:, 1] + e * dx], 1) for dx, dy in pr] + [np.stack([path[:, 0] * .93, np.full(n, y0 + .17), path[:, 1] - e * .06], 1)]); t = np.array([[k * n + i, k * n + i + 1, (k + 1) * n + i + 1, (k + 1) * n + i] for k in range(4) for i in range(n - 1)]); t = np.concatenate([t[:, [0, 1, 2]], t[:, [0, 2, 3]]]); t = t if e < 0 else t[:, ::-1]; nn = np.cross(V2[t[n, 1]] - V2[t[n, 0]], V2[t[n, 2]] - V2[t[n, 0]]); t = t if nn[2] * e >= -1e-9 or abs(nn[2]) < 1e-9 else t[:, ::-1]; m.add(V2, t, at(col), ao=.92, crease=45)
        wz = S["ws"][0] - .10 if nm not in ("bus", "minibus") else L2 - .25; my = be(wz) + (.10 if nm not in ("bus", "minibus") else .85)
        for sg in (1, -1): x = hf(wz) + (.055 if nm not in ("bus", "minibus") else .10); m.box((sg * x, my, wz), (.18 if nm not in ("bus", "minibus") else .14, .125 if nm not in ("bus", "minibus") else .32, .075), {"*": at("noir"), "Z": at("gris"), "z": at("noir")}, taper=(.9, .7)); m.box((sg * (x - .10), my - .045, wz), (.12, .03, .04), at("noir"))
        if nm not in ("bus", "minibus", "van"): m.tube([(-.42, bo(-L2) - .02, -L2 + .10), (-.42, bo(-L2) - .02, -L2 - .035)], .028, at("chrome"), 8)
    if S.get("rails"):
        for sg in (1, -1): m.tube([(sg * .60, 1.70, .35), (sg * .61, 1.755, .15), (sg * .60, 1.785, -.7), (sg * .58, 1.745, -1.6), (sg * .57, 1.67, -1.8)], .016, at("noir"), 5 if lod == 0 else 4)
    if S.get("bed"):                                                                        # benne ouverte
        z0, z1 = S["bed"]; x = .86; y0, y1 = 1.10, .70; q = [((-x, y1, z0), (x, y1, z0), (x, y0, z0), (-x, y0, z0)), ((x, y1, z1), (-x, y1, z1), (-x, y0, z1), (x, y0, z1)), ((x, y1, z0), (x, y1, z1), (x, y0, z1), (x, y0, z0)), ((-x, y1, z1), (-x, y1, z0), (-x, y0, z0), (-x, y0, z1)), ((-x, y1, z1), (x, y1, z1), (x, y1, z0), (-x, y1, z0))]
        for k, p in enumerate(q):
            P = np.array(p); nn = np.cross(P[1] - P[0], P[2] - P[0]); want = np.array([0, y1 + .2, (z0 + z1) / 2]) - P.mean(0); t = [[0, 1, 2], [0, 2, 3]] if nn @ want > 0 else [[2, 1, 0], [3, 2, 0]]; m.add(P, t, at("mat" if k == 4 else "noir"), ao=.75)
        m.tube([(-.66, 1.08, -1.14), (-.60, 1.66, -1.10), (.60, 1.66, -1.10), (.66, 1.08, -1.14)], .028, at("chrome"), 6)
    if nm == "taxi": r = SIGN; u = np.array([r.uv(-.297, .157), r.uv(.297, .003)]); m.box((0, 1.515, -.05), (.52, .15, .15), {"Z": u, "z": u, "*": at("jaune")}, taper=(.94, .75)); m.box((0, 1.435, -.05), (.44, .02, .12), at("noir"))
    if nm == "car_rapide":
        y = 2.60; rr = 6 if lod == 0 else 4
        for x in (-.74, .74): m.tube([(x, y, 1.75), (x, y, -2.55)], .020, at("blanc"), rr)
        for z in ((1.75, .90, .05, -.80, -1.65, -2.55) if lod == 0 else (1.75, -.40, -2.55)): m.tube([(-.74, y, z), (.74, y, z)], .016, at("blanc"), rr); [m.tube([(x, 2.36, z), (x, y, z)], .014, at("blanc"), rr) for x in (-.74, .74)]
        m.box((.18, 2.72, -.6), (.70, .20, .55), at("bois")); m.box((-.32, 2.70, .35), (.42, .17, .60), at("caisse")); m.box((.30, 2.69, .55), (.36, .15, .36), at("bleu"))
        m.box((0, .40, -3.02), (1.10, .035, .28), at("gris")); [m.tube([(x, .42, -2.92), (x, 1.9, -2.93)], .016, at("chrome"), rr) for x in (-.55, .55)]
        for sg in (1, -1):                                                                  # inscriptions du haut, lisibles des deux côtés
            for z0, dz, hh, yy in ((.95, 1.5, .25, 2.065),):
                P = np.array([[0, yy, z0], [0, yy, z0 - dz], [0, yy + hh, z0 - dz], [0, yy + hh, z0]]); P[:, 0] = sg * np.array([1.012, 1.012, .915, .915]) * .985; u0, u1 = DEC.uv(.01, 1.49), DEC.uv(1.49, 1.26); a, b_ = (0, 1) if sg < 0 else (1, 0); U = np.array([[u0[0], u1[1]], [u1[0], u1[1]], [u1[0], u0[1]], [u0[0], u0[1]]]); U = U if sg > 0 else U[[1, 0, 3, 2]]; m.add(P, [[0, 1, 2], [0, 2, 3]] if sg > 0 else [[2, 1, 0], [3, 2, 0]], U, 3)
        P = np.array([[.60, 2.115, 2.36], [-.60, 2.115, 2.36], [-.56, 2.32, 2.12], [.56, 2.32, 2.12]]); u0, u1 = DEC.uv(.15, 1.49), DEC.uv(1.35, 1.26); m.add(P, [[0, 2, 1], [0, 3, 2]][::1], np.array([[u1[0], u1[1]], [u0[0], u1[1]], [u0[0], u0[1]], [u1[0], u0[1]]]), 3)
    if hero: m.inside = 1; cabin(nm, m); m.inside = 0
    return m


def cabin(nm, m):
    """Habitacle visible depuis la caméra intérieure : planche de bord, volant, compteurs, sièges."""
    S = SPEC[nm]; d = S["dash"]; big = nm == "car_rapide"; y = 1.18 if big else .80; w = .80 if big else .68; x = .40 if big else .36; fl = .62 if big else .30; hx = .78
    m.box((0, y - .02, d + .12), (2 * w, .24, .42), {"*": at("tableau"), "Y": at("noir")}, taper=(.97, .72)); m.box((0, (y + fl) / 2 - .06, d + .10), (.30, y - fl, .30), at("noir")); u = np.array([GAUGE.uv(-.238, .158), GAUGE.uv(.238, .002)]); m.box((x, y + .125, d - .015), (.46, .15, .12), {"Z": u, "*": at("noir")}, taper=(.94, .5), rot=[[1, 0, 0], [0, np.cos(.25), -np.sin(.25)], [0, np.sin(.25), np.cos(.25)]])
    for k in (-.55, -.38, -.05, .10): m.box((k, y + .02, d - .085), (.11, .055, .02), at("mat"))
    m.box((-.22, y - .06, d - .095), (.20, .06, .02), at("noir")); m.tube([(x, y - .06, d + .02), (x, y + .02, d - .20)], .028, at("noir"), 7); c = np.array([x, y + .035, d - .235]); ti = np.radians(24 if not big else 48); ax = np.array([0, np.sin(ti), -np.cos(ti)]); e1 = np.array([1.0, 0, 0]); e2 = np.cross(ax, e1); th = np.arange(18) / 18 * 2 * np.pi; R = .185 if not big else .22; pv = (c[2], c[0])
    m.tube([c + R * (np.cos(t) * e1 + np.sin(t) * e2) for t in th], .0145, at("volant"), 6, 4, pv, closed=True, r=c[1]); [m.tube([c, c + (R - .005) * (np.cos(a) * e1 + np.sin(a) * e2)], .012, at("volant"), 5, 4, pv, r=c[1]) for a in (np.pi, 0, -np.pi / 2 if e2[1] > 0 else np.pi / 2)]; m.tube([c - ax * .012, c + ax * .016], .045, at("volant"), 10, 4, pv, r=c[1])
    rows = [S["seat"] - .36] if not big else [S["driver"][0] - .20]
    for z in rows:
        for sg in (1, -1): k = "siege" if nm != "car_rapide" else "siege2"; m.box((sg * x, fl + .22, z + .10), (.48, .16, .50), at(k), taper=(.94, .96)); m.box((sg * x, fl + .56, z - .18), (.46, .62, .14), at(k), taper=(.86, .7), rot=[[1, 0, 0], [0, np.cos(-.2), -np.sin(-.2)], [0, np.sin(-.2), np.cos(-.2)]]); m.box((sg * x, fl + .96, z - .27), (.24, .16, .09), at(k), taper=(.85, .8))
    if big:
        for z in (.9, .1, -.7, -1.5): m.box((-.52, fl + .30, z), (.70, .10, .36), at("siege2")); m.box((-.52, fl + .56, z - .20), (.70, .42, .07), at("siege2")); m.box((.62, fl + .30, z), (.42, .10, .36), at("siege2")); m.box((.62, fl + .56, z - .20), (.42, .42, .07), at("siege2"))
    else: z = S["seat"] - 1.22; m.box((0, fl + .20, z + .08), (1.24, .17, .50), at("siege"), taper=(.97, .95)); m.box((0, fl + .55, z - .20), (1.22, .58, .15), at("siege"), taper=(.92, .7), rot=[[1, 0, 0], [0, np.cos(-.24), -np.sin(-.24)], [0, np.sin(-.24), np.cos(-.24)]])
    m.box((0, fl + .10, d - .34), (.10, .16, .30), at("noir")); m.tube([(0, fl + .16, d - .32), (0, fl + .36, d - .36)], .010, at("chrome"), 5); m.box((0, fl + .37, d - .36), (.045, .05, .045), at("mat")); yy = np.interp(S["ws"][1], *np.array(S["top"][::-1]).T); m.box((0, yy - .10, S["ws"][1] + .02), (.24, .065, .03), {"Z": at("gris"), "*": at("noir")})


def moto(lod):
    """Petite moto de ville, avec son conducteur casqué (circulation) ou seule (couche 1)."""
    m = Model(); zf, zr, R = .63, -.60, .285; n = (8, 6, 4)[lod]; w = WHEELS["alu"]; cu, cv = w.uv(0, .5); ru, rv = w.uv(.497, .5)[0] - cu, w.uv(0, .003)[1] - cv
    for z, part in ((zf, 1), (zr, 2)):
        for sg in (1, -1): m.wheel(sg * .045, z, R, .045, (cu, cv, ru, rv), (16, 10, 6)[lod], part, 1)
    if lod == 2: m.box((0, .62, .0), (.22, .34, 1.05), at("peinture"), taper=(.8, .8)); m.box((0, .40, .02), (.26, .25, .45), at("noir")); return m
    st = np.array([0, .92, .36]); sp = (zf, 0.0)
    for sg in (1, -1): m.tube([(sg * .085, R, zf), (sg * .075, .66, zf - .14), (sg * .06, .90, zf - .24)], .020, at("chrome"), n, 6, sp, r=R); m.tube([(sg * .10, R, zr), (sg * .10, .46, zr + .10), (sg * .09, .70, zr + .20)], .018, at("chrome"), n)
    m.tube([(0, .88, .40), (0, .74, .18), (0, .60, -.16), (0, .66, -.45)], .030, at("noir"), n); m.tube([(0, .80, .36), (0, .46, .26), (0, .32, .02), (0, .36, -.22), (0, .42, -.36)], .026, at("noir"), n); m.box((0, .42, .06), (.24, .24, .32), at("gris"), taper=(.8, .8)); m.box((0, .55, .10), (.17, .14, .20), at("noir")); m.tube([(.12, .36, .16), (.16, .27, .02), (.17, .28, -.30), (.17, .36, -.78)], [.018, .020, .034, .038], at("chrome"), n)
    th = np.linspace(0, 1, 7); prof = [(.42, .02), (.36, .10), (.22, .135), (.05, .125), (-.08, .085), (-.14, .05)]; V = np.concatenate([[(x * a, .72 + .17 * b * (1 - .3 * (z < 0)), z) for a, b in ((-1, -.2), (-1.0, .45), (-.6, .95), (0, 1.08), (.6, .95), (1.0, .45), (1, -.2))] for z, x in prof]); t = np.array([[k * 7 + i, k * 7 + i + 1, (k + 1) * 7 + i + 1, (k + 1) * 7 + i] for k in range(5) for i in range(6)]); t = np.concatenate([t[:, [0, 1, 2]], t[:, [0, 2, 3]]]); nn = np.cross(V[t[10, 1]] - V[t[10, 0]], V[t[10, 2]] - V[t[10, 0]]); t = t if nn[1] > 0 else t[:, ::-1]; m.add(V, t, at("peinture"), crease=50)      # réservoir
    m.box((0, .795, -.40), (.24, .075, .62), at("siege"), taper=(.8, .95)); m.box((0, .74, -.52), (.18, .10, .46), at("peinture"), taper=(1.1, 1.05)); m.box((0, .80, -.80), (.13, .07, .06), at("feu")); m.box((0, .60, -.86), (.17, .15, .015), at("blanc")); a = np.linspace(.25, 2.4, 7); m.tube([(0, R + (R + .035) * np.sin(q), zr + (R + .035) * -np.cos(q) * -1 * -1) for q in a], .045, at("peinture"), 6); m.tube([(0, R + (R + .03) * np.sin(q), zf + (R + .03) * np.cos(q)) for q in np.linspace(.5, 2.6, 7)], .042, at("peinture"), 6, 6, sp, r=R)
    m.tube([(.33, 1.00, .22), (.16, 1.03, .32), (0, 1.0, .36), (-.16, 1.03, .32), (-.33, 1.00, .22)], .013, at("chrome"), n, 6, sp, r=R); [m.tube([(sg * .22, 1.02, .285), (sg * .34, .995, .215)], .019, at("mat"), n, 6, sp, r=R) for sg in (1, -1)]; m.tube([(0, .90, .42), (0, .90, .50)], [.095, .085], at("noir"), 10, 6, sp, r=R); m.tube([(0, .90, .495), (0, .90, .508)], [.083, .078], at("phare"), 10, 6, sp, r=R); m.box((0, 1.02, .36), (.17, .06, .09), at("noir"), 6, sp, r=R)
    for sg in (1, -1): m.tube([(sg * .20, 1.03, .30), (sg * .27, 1.18, .28)], .006, at("chrome"), 4, 6, sp, r=R); m.box((sg * .29, 1.21, .28), (.12, .08, .02), {"Z": at("gris"), "*": at("mat")}, 6, sp, r=R); m.box((sg * .16, .33, .02), (.12, .022, .05), at("mat"))
    return m


def rider(lod):
    """Conducteur assis, tiré du générateur de personnages (posé une fois pour toutes)."""
    from cast import cast
    from outfit import BONES, SKIN, TOP, BOT, SHOE, HEADW, HAIR, EYE, SOLE, PHONE, TRIM
    d, p = cast("f_jean"); J = d.J; ix = {b: i for i, b in enumerate(BONES)}; par = {"pelvis": "Root", "spine_01": "pelvis", "spine_02": "spine_01", "spine_03": "spine_02", "neck_01": "spine_03", "head": "neck_01"}
    for q in "lr": par |= {f"clavicle_{q}": "spine_03", f"upperarm_{q}": f"clavicle_{q}", f"lowerarm_{q}": f"upperarm_{q}", f"hand_{q}": f"lowerarm_{q}", f"thigh_{q}": "pelvis", f"calf_{q}": f"thigh_{q}", f"foot_{q}": f"calf_{q}", f"ball_{q}": f"foot_{q}"}
    def rot(a, b):
        a, b = nrm(np.asarray(a, float)), nrm(np.asarray(b, float)); v = np.cross(a, b); c = a @ b; K = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]]); return np.eye(3) + K + K @ K / (1 + c)
    G = {"Root": np.eye(3)}; lean = rot((0, 1, 0), (0, 1, .16)); hip = np.array([0, .90, -.30]); pos = {"Root": np.zeros(3), "pelvis": hip}; G["pelvis"] = np.eye(3)
    for b in ("spine_01", "spine_02", "spine_03"): G[b] = lean
    G["neck_01"] = rot((0, 1, 0), (0, 1, .10)); G["head"] = np.eye(3)
    def place(b): pos[b] = pos[par[b]] + G[par[b]] @ (np.asarray(J[b]) - np.asarray(J[par[b]])) if b != "pelvis" else hip
    for b in ("spine_01", "spine_02", "spine_03", "neck_01", "head"): place(b)
    def ik(a, L1, L2, t, pole):
        v = t - a; r = min(np.linalg.norm(v), (L1 + L2) * .995); u = nrm(v); pl = nrm(pole - u * (pole @ u)); x = (L1 ** 2 - L2 ** 2 + r * r) / (2 * r); return a + u * x + pl * np.sqrt(max(L1 ** 2 - x * x, 0)), a + u * r
    for q, sg in (("l", 1), ("r", -1)):
        G[f"clavicle_{q}"] = lean; place(f"clavicle_{q}"); place(f"upperarm_{q}")
        for r0, r1, r2, tgt, pole in ((f"upperarm_{q}", f"lowerarm_{q}", f"hand_{q}", np.array([sg * .29, 1.055, .20]), np.array([sg * .8, -.5, -.6])), (f"thigh_{q}", f"calf_{q}", f"foot_{q}", np.array([sg * .19, .42, -.04]), np.array([sg * .35, .4, 1.0]))):
            if r0.startswith("thigh"): place(r0)
            A, B, C = (np.asarray(J[k]) for k in (r0, r1, r2)); k, e = ik(pos[r0], np.linalg.norm(B - A), np.linalg.norm(C - B), tgt, pole); G[r0] = rot(B - A, k - pos[r0]); G[r1] = rot(C - B, e - k); pos[r1] = k; pos[r2] = e
        G[f"hand_{q}"] = G[f"lowerarm_{q}"]; G[f"foot_{q}"] = np.eye(3); place(f"ball_{q}"); G[f"ball_{q}"] = np.eye(3)
    v = np.zeros_like(p.v)
    for b, i in ix.items():
        k = b if b in G else (("hand_" + b[-1]) if b[-1] in "lr" else "Root"); c = np.asarray(J[k]) if k in J else np.zeros(3); w = p.W[:, i:i + 1]
        if w.max() > 0: v += w * ((p.v - c) @ G[k].T + pos[k])
    keep = np.isin(p.mat[p.tri[:, 0]], [SKIN, TOP, BOT, SHOE, SOLE]); m = Model(); tri = p.tri[keep]; mt = p.mat[tri[:, 0]]
    import meshoptimizer as mo, ctypes
    for k, dn, goal in ((SKIN, "peau", (420, 110, 0)), (TOP, "chemise", (420, 130, 26)), (BOT, "jean", (380, 120, 26)), (SHOE, "noir", (120, 40, 8)), (SOLE, "blanc", (60, 20, 0))):
        t = tri[mt == k]
        if len(t) == 0 or goal[lod] == 0: continue
        key, inv = np.unique(np.round(v, 4), axis=0, return_inverse=True); t = np.asarray(inv).ravel()[t]; t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])].astype("u4").ravel().copy(); vv = key.astype("f4").copy(); out = np.zeros_like(t); e = np.zeros(1, "f4"); nn = mo.simplify(out, t, vv, target_index_count=goal[lod] * 3, target_error=.25); T = out[:nn].reshape(-1, 3); m.add(vv, T, at(dn), crease=70)
    h = pos["head"] + np.array([0, .085, .02]); th = np.linspace(0, np.pi, (7, 5, 4)[lod]); s = (12, 8, 5)[lod]; V = np.concatenate([np.stack([.128 * np.sin(a) * np.cos(np.arange(s) / s * 6.2832), np.full(s, .138 * np.cos(a)), .150 * np.sin(a) * np.sin(np.arange(s) / s * 6.2832)], 1) for a in th]) + h; r = len(th); t = np.array([[i * s + j, i * s + (j + 1) % s, (i + 1) * s + (j + 1) % s, (i + 1) * s + j] for i in range(r - 1) for j in range(s)]); t = np.concatenate([t[:, [0, 1, 2]], t[:, [0, 2, 3]]]); c = V[t].mean(1); nn = np.cross(V[t[:, 1]] - V[t[:, 0]], V[t[:, 2]] - V[t[:, 0]]); fl = ((c - h) * nn).sum(1) < 0; t[fl] = t[fl][:, ::-1]; front = (c[:, 2] > h[2] + .055) & (np.abs(c[:, 1] - h[1]) < .062); m.add(V, t[~front], at("casque"), crease=60); m.add(V, t[front], at("verre"), crease=60)
    return m


# ---------- sortie ----------
def pack(mesh):
    n = len(mesh["v"]); k0 = np.zeros((n, 4), "u1"); k0[:, 0] = mesh["p"]; k0[:, 1] = np.clip(mesh["ao"], 0, 1) * 255; k0[:, 2] = np.round(np.clip(mesh["r"] / 2.0, 0, 1) * 255); k0[:, 3] = mesh["io"] * 255; return dict(v=mesh["v"].astype("f4"), nrm=mesh["n"].astype("f4"), uv=mesh["uv"].astype("f4"), uv2=mesh["pv"].astype("f4"), k0=k0, i=mesh["t"][:, ::-1].astype("i4"))


def write(path, meshes, extra):
    head, blob = {"meshes": {}, "extra": extra}, b""
    for k, m in meshes.items():
        head["meshes"][k] = dict(n=len(m["v"]))
        for a, x in m.items(): b = x.tobytes(); head["meshes"][k][a] = [len(blob), len(b)]; blob += b + b"\0" * (-len(b) % 4)
    h = json.dumps(head).encode(); h += b" " * (-len(h) % 4); open(path, "wb").write(b"DKC1" + struct.pack("<I", len(h)) + h + blob)


def main():
    M, X = {}, {}
    for nm, S in SPEC.items():
        for l in (0, 1, 2): M[f"{nm}_{l}"] = pack(body(nm, l).get())
        if nm in ("taxi", "compacte", "car_rapide"): h = body(nm, 0, True); M[f"{nm}_hero"] = pack(h.get(0)); M[f"{nm}_vitre"] = pack(h.get(1))
        X[nm] = dict(L=S["L"], W=2 * max(w for _, w in S["half"]), H=S["H"], R=S["R"], zf=S["zf"], zr=S["zr"], tx=S["tx"], eye=[.36 if nm != "car_rapide" else .40, S["driver"][1] + .07, S["driver"][0] - .02])
    for l in (0, 1, 2):
        a, r = moto(l), rider(l); M[f"moto_{l}"] = pack(a.get()); a.L += r.L; M[f"moto_pilote_{l}"] = pack(a.get())
    X["moto"] = X["moto_pilote"] = dict(L=1.95, W=.70, H=1.2, R=.285, zf=.63, zr=-.60, tx=.0, eye=[0, 1.60, -.12]); write(f"{OUT}/vehicules.dkc", M, X)
    print(" ".join(f"{k}:{len(m['i'])}" for k, m in M.items()))


if __name__ == "__main__": main()
