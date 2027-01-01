"""Arbres et objets de rue de la région -> objets.dkl. L'avant de chaque objet regarde +x (la rue)."""
import os, sys
import numpy as np
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "bake"))
from meshkit import Mesh, write_meshes
import trees as TR, props as P
STEEL, GALV, DARK = (126, 132, 130), (158, 162, 164), (52, 54, 58)


def baobab(r, low=False):
    m = Mesh(); bark = (150, 128, 112); k = 6 if low else 11
    m.lathe([(1.75, -.4), (1.55, .6), (1.35, 2.2), (1.3, 4.0), (1.05, 5.4), (.7, 6.1)], (*bark, 0), sides=k)
    for i in range(5 if low else 9):
        a = i * 2.399; e = np.array([0, 5.6, 0]); L = 2.6 + 1.3 * r.random(); t = e + [np.cos(a) * L, 1.5 + 1.3 * r.random(), np.sin(a) * L]; m.tube(e, t, .48, .17, (*bark, 0), sides=5, caps=False)
        for j in range(1 if low else 3):
            b = a + (j - 1) * .7; q = t + [np.cos(b) * 1.5, .7 + .5 * r.random(), np.sin(b) * 1.5]; m.tube(t, q, .16, .04, (*bark, 0), sides=4, caps=False)
            n = r.normal(size=3); n /= np.linalg.norm(n); TR.card(m, q, np.array([np.cos(b), 0, np.sin(b)]), np.array([-np.sin(b) * .5, .8, np.cos(b) * .5]), (2.6 if low else 1.9), (2.2 if low else 1.5), np.array((104, 132, 62)) * (.8 + .4 * r.random()), TR.LEAF, 60)
    return m


def lamp():
    m = Mesh(); m.tube((0, 0, 0), (0, .5, 0), .15, .13, (96, 100, 98), sides=7, caps=False); m.tube((0, .5, 0), (0, 8.6, 0), .09, .055, STEEL, sides=6, caps=False); m.tube((0, 8.5, 0), (1.9, 9.0, 0), .05, .035, STEEL, sides=4, caps=False)
    m.box((2.15, 9.02, 0), (.85, .1, .28), (150, 154, 152), faces="xXYzZ"); m.box((2.18, 8.96, 0), (.7, .02, .22), (255, 240, 205), (2, 0, 0, 0), faces="y"); return m


def pylon():
    m = Mesh(); H = 30.0; w = lambda h: 2.6 * (1 - h / H) ** 1.2 + .45
    c = [(-1, -1), (1, -1), (1, 1), (-1, 1)]; lv = [0, 5, 10, 14.5, 18.5, 22, 25, 28, 30]
    for a, b in zip(lv, lv[1:]):
        for i in range(4):
            p, q = c[i], c[(i + 1) % 4]; m.tube((p[0] * w(a), a, p[1] * w(a)), (p[0] * w(b), b, p[1] * w(b)), .09, .09, GALV, sides=3, caps=False); m.tube((p[0] * w(a), a, p[1] * w(a)), (q[0] * w(b), b, q[1] * w(b)), .05, .05, GALV, sides=3, caps=False)
    for h, l in ((20, 5.2), (23.5, 4.4), (27, 3.6)):
        for s in (-1, 1): m.tube((0, h + .9, s * w(h)), (0, h, s * l), .07, .05, GALV, sides=3, caps=False); m.tube((0, h, s * w(h)), (0, h, s * l), .07, .05, GALV, sides=3, caps=False); m.tube((0, h, s * l), (0, h - 1.5, s * l), .09, .09, (120, 88, 74), sides=5)
    return m


def stop():
    """Abribus simple, banc et panneau."""
    m = Mesh()
    for z in (-1.9, 1.9):
        for x in (-.7, .55): m.tube((x, 0, z), (x, 2.45, z), .045, .045, STEEL, sides=5, caps=False)
    m.box((0, 2.5, 0), (1.9, .1, 4.3), (226, 224, 216)); m.box((-.72, 1.35, 0), (.04, 1.5, 3.7), (150, 176, 186)); m.box((-.35, .48, 0), (.42, .06, 3.0), (128, 92, 58)); m.box((.9, 2.66, 0), (.05, .34, 3.2), (28, 90, 150)); return m


def caten():
    """Mât de caténaire du TER : le fil passe à 5,3 m au-dessus de la voie."""
    m = Mesh(); m.box((0, 3.9, 0), (.24, 7.8, .2), GALV, faces="xXzZY"); m.tube((.1, 6.9, 0), (3.4, 6.9, 0), .05, .04, GALV, sides=4, caps=False); m.tube((.1, 5.6, 0), (3.4, 6.85, 0), .035, .03, GALV, sides=4, caps=False); m.tube((3.4, 6.9, 0), (3.4, 5.3, 0), .025, .02, GALV, sides=3, caps=False)
    for h, r in ((5.3, .012), (6.7, .012)): m.tube((3.4, h, -24), (3.4, h, 24), r * 1.6, r * 1.6, DARK, sides=3, caps=False)
    return m


def turned(o):
    m = Mesh(); m.merge(o, rot=np.pi / 2)
    if o.cut is not None: m.cut = Mesh(); m.cut.merge(o.cut, rot=np.pi / 2)
    return m


def main(out):
    k = {**TR.kinds(), "baobab": (baobab(np.random.default_rng(9)), baobab(np.random.default_rng(9), True))}; o = {}
    for n, (a, b) in k.items(): o[f"{n}:0:cut"] = a; o[f"{n}:1:cut"] = b
    for n, f in dict(lamp=lamp, pylon=pylon, stop=stop, caten=caten).items(): o[f"{n}:0:det"] = f()
    for i, (f, s) in enumerate(((P.stall_fruit, 101), (P.stall_fruit, 104), (P.stall_cloth, 102), (P.cafe_cart, 100), (P.kiosk, 103), (P.cantine, 105), (P.stall_mat, 107))):
        t = turned(f(np.random.default_rng(s))); o[f"stall{i}:0:det"] = t
        if t.cut is not None: o[f"stall{i}:0:cut"] = t.cut
    write_meshes(out, o, dict(origins={n: [0, 0, 0] for n in o})); print({n: m.tris for n, m in o.items()})


if __name__ == "__main__": main(sys.argv[1])
