"""Petits objets de rue, construits directement en triangles. Couleur par sommet, atlas seulement si nécessaire."""
import json
import numpy as np
from common import OUT
from meshkit import Mesh, g3

_A = json.load(open(f"{OUT}/props_atlas.json"))
CELL_PX, SIGNS = _A["cells"], _A["signs"]
TX = (1, 0, 0, 0)          # custom.x = 1 : lit l'atlas
S = 2048.0


def cell(n):
    x, y, w, h = CELL_PX[n]
    e = .75
    return ((x + e) / S, (y + e) / S, (x + w - e) / S, (y + h - e) / S)


W3 = (255, 255, 255)
METAL, DARK, CONC, WOOD = (120, 122, 124), (52, 54, 58), (178, 174, 166), (128, 92, 58)


def rot_of(t):
    return float(np.arctan2(t[1], t[0]))


def signboard(D, m, a, b, z, lay, r):
    names = SIGNS.get(lay) or SIGNS["g_boutique"]
    w = min(b - a - .15, 3.2)
    if w < 1.8:
        return
    c = m["p"] + m["t"] * ((a + b) / 2) + m["n"] * .12
    rot = rot_of(m["t"]); h = w * 112 / 512
    D.box(g3(c[0], c[1], z + .28), (w, h, .16), (90, 90, 92), rot=rot, faces="xXyY")
    q = c + m["n"] * .085
    D.box(g3(q[0], q[1], z + .28), (w, h, .01), W3, TX, rot=rot, faces="Z", uv=cell(str(r.choice(names))))


def awning(D, m, a, b, z, r):
    """Store de boutique, incliné, avec lambrequin."""
    w = b - a; dep = float(r.uniform(1.1, 1.7)); n = m["n"]; t = m["t"]
    p = m["p"] + t * (a + .05); q = m["p"] + t * (b - .05)
    A, B = g3(*(p + n * dep), z - .38), g3(*(q + n * dep), z - .38)
    C, E = g3(*(q + n * .05), z + .18), g3(*(p + n * .05), z + .18)
    u = cell(f"store{int(r.integers(6))}")
    uv = [[u[0], u[3]], [u[2], u[3]], [u[2], u[1]], [u[0], u[1]]]
    N = np.array([n[0] * .45, .9, -n[1] * .45]); N /= np.linalg.norm(N)
    D.quad(A, B, C, E, N, uv, (*W3, 255), TX)
    D.quad(B, A, E, C, -N, uv, (120, 116, 110, 255), TX)
    A2, B2 = A - [0, .24, 0], B - [0, .24, 0]
    v = u[1] + (u[3] - u[1]) * .28
    uv2 = [[u[0], v], [u[2], v], [u[2], u[1]], [u[0], u[1]]]
    D.quad(A2, B2, B, A, (n[0], 0, -n[1]), uv2, (*W3, 255), TX); D.quad(B2, A2, A, B, (-n[0], 0, n[1]), uv2, (150, 146, 140, 255), TX)
    for s in (p, q):
        D.tube(g3(*(s + n * dep), z - .4), g3(*(s + n * .05), z - .75), .018, .018, METAL, sides=4, caps=False)


# ---------- mobilier ----------
def lamp(side=1):
    m = Mesh()
    m.tube((0, 0, 0), (0, .35, 0), .16, .15, (96, 100, 98), sides=8)
    m.tube((0, .35, 0), (0, 7.6, 0), .085, .055, (126, 132, 130), sides=6, caps=False)
    m.tube((0, 7.55, 0), (1.55, 8.0, 0), .045, .035, (126, 132, 130), sides=5, caps=False)
    m.box((1.75, 8.02, 0), (.75, .11, .26), (150, 154, 152), faces="xXYzZ")
    m.box((1.78, 7.955, 0), (.6, .02, .2), (255, 240, 205), (2, 0, 0, 0), faces="y")       # custom.x = 2 : éclaire la nuit
    return m


def lamp_old():
    """Lanterne basse pour la Place et les jardins."""
    m = Mesh()
    g = (36, 58, 50)
    m.lathe([(.17, 0), (.17, .25), (.1, .4), (.06, .6), (.05, 3.0), (.09, 3.1), (.05, 3.2)], g, sides=8)
    m.lathe([(.05, 3.2), (.2, 3.25), (.24, 3.7), (.05, 3.72)], (255, 236, 196), (2, 0, 0, 0), sides=8)
    m.lathe([(.27, 3.7), (.2, 3.85), (.03, 4.0), (0, 4.05)], g, sides=8)
    return m


def pole():
    m = Mesh(); c = (142, 134, 122)
    m.tube((0, 0, 0), (0, 8.2, 0), .14, .10, c, sides=6)
    m.box((0, 7.75, 0), (1.5, .1, .1), (110, 100, 88)); m.box((0, 7.2, 0), (1.1, .09, .09), (110, 100, 88))
    for x in (-.65, 0, .65): m.tube((x, 7.8, 0), (x, 7.98, 0), .035, .03, (206, 214, 214), sides=5)
    m.box((.2, 5.9, 0), (.3, .45, .22), (150, 152, 150))
    return m


def wires(D, a, b, r):
    """Câbles entre deux poteaux (positions Godot du haut), légèrement tendus."""
    a, b = np.asarray(a, "f4"), np.asarray(b, "f4"); d = b - a; L = np.linalg.norm(d)
    s = np.array([d[2], 0, -d[0]]) / max(L, 1e-3)
    for k, (o, y) in enumerate(((-.65, 0), (0, 0), (.65, 0), (.45, -.62), (-.45, -.62), (.1, -1.6))):
        if r.random() < .15: continue
        sag = L * float(r.uniform(.014, .034)); t = np.linspace(0, 1, 7)
        P = a + np.outer(t, d) + s * o; P[:, 1] += y - 4 * sag * t * (1 - t)
        w = .022 if k < 5 else .04
        for i in range(6):
            p, q = P[i], P[i + 1]
            D.add([p - [0, w, 0], q - [0, w, 0], q + [0, w, 0], p + [0, w, 0]], s, [.5, .5], (30, 30, 32, 255), (3, 0, 0, 0), [0, 2, 1, 0, 3, 2, 0, 1, 2, 0, 2, 3])


def bench():
    m = Mesh()
    for x in (-.7, .7): m.box((x, .22, 0), (.1, .44, .42), CONC)
    for z in (-.15, 0, .15): m.box((0, .47, z), (1.7, .05, .12), WOOD, ao=.1)
    for y in (.66, .82): m.box((0, y, -.23), (1.7, .11, .04), WOOD)
    for x in (-.7, .7): m.box((x, .65, -.24), (.06, .5, .05), CONC)
    return m


def bin_():
    m = Mesh(); m.lathe([(.2, 0), (.26, .05), (.29, .8), (.31, .82), (.31, .88), (.26, .88), (.0, .7)], (34, 112, 74), sides=9)
    m.lathe([(.3, .55), (.3, .66)], (240, 196, 60), sides=9); return m


def bollard(c=(236, 190, 50)):
    m = Mesh(); m.lathe([(.1, 0), (.1, .75), (.07, .84), (0, .86)], (60, 60, 62), sides=7); m.lathe([(.106, .5), (.106, .66)], c, sides=7); return m


def planter(r):
    m = Mesh(); m.lathe([(.42, 0), (.5, .1), (.55, .55), (.6, .58), (.6, .64), (.5, .64), (.0, .56)], (196, 188, 172), sides=10)
    for i in range(9):
        a = i * .7 + r.random(); q = .32 * r.random() ** .5; c = np.array([q * np.cos(a), .85, q * np.sin(a)]); g = (46 + int(30 * r.random()), 110 + int(40 * r.random()), 46)
        leaf_blob(m, c, .3, g, r)
        if i % 3 == 0: m.box(c + [0, .26, 0], (.08, .08, .08), (222, 60, 110), rot=a)
    return m


def leaf_blob(m, c, s, col, r, flat=.8):
    """Touffe de feuillage : octaèdre irrégulier."""
    v = np.array([[1, 0, 0], [0, 0, 1], [-1, 0, 0], [0, 0, -1], [0, 1, 0], [0, -1, 0]], float) * s * (1 + .3 * (r.random((6, 1)) - .5)); v[:, 1] *= flat
    for a, b, c2 in ((0, 4, 1), (1, 4, 2), (2, 4, 3), (3, 4, 0), (0, 1, 5), (1, 2, 5), (2, 3, 5), (3, 0, 5)):
        P = v[[a, b, c2]]; n = np.cross(P[1] - P[0], P[2] - P[0]); n = n / np.linalg.norm(n)
        k = [0, 1, 2]
        if np.dot(n, P.mean(0)) < 0: n = -n
        if np.dot(np.cross(P[1] - P[0], P[2] - P[0]), n) > 0: k = [0, 2, 1]
        cc = np.array(col) * (1.12 if n[1] > 0 else .62); m.add(P + c, n * .5 + np.array([0, .5, 0]), [.5, .5], (*np.clip(cc, 0, 255).astype(int), 255), (4, 0, 0, 0), k)


def umbrella(m, x, z, h, rad, c1, c2, n=8):
    m.tube((x, 0, z), (x, h + .3, z), .022, .022, (190, 190, 186), sides=5, caps=False)
    t = np.linspace(0, 2 * np.pi, n + 1); top = np.array([x, h + .32, z])
    for i in range(n):
        a = np.array([x + rad * np.cos(t[i]), h - .12, z + rad * np.sin(t[i])]); b = np.array([x + rad * np.cos(t[i + 1]), h - .12, z + rad * np.sin(t[i + 1])]); c = c1 if i % 2 else c2
        nn = np.cross(b - a, top - a); nn /= np.linalg.norm(nn)
        if nn[1] < 0: nn = -nn
        k = [0, 1, 2] if np.dot(np.cross(b - a, top - a), nn) < 0 else [0, 2, 1]
        m.add([a, b, top], nn, [.5, .5], (*c, 255), (0, 0, 0, 0), k); m.add([a, b, top], -nn, [.5, .5], (*[int(v * .6) for v in c], 255), (0, 0, 0, 0), k[::-1])
        a2, b2 = a - [0, .13, 0], b - [0, .13, 0]; o = (a + b) / 2 - [x, h - .12, z]; o /= np.linalg.norm(o)
        q = [0, 2, 1, 0, 3, 2] if np.dot(np.cross(b2 - a2, a - a2), o) > 0 else [0, 1, 2, 0, 2, 3]
        m.add([a2, b2, b, a], o, [.5, .5], (*c, 255), (0, 0, 0, 0), q); m.add([a2, b2, b, a], -o, [.5, .5], (*[int(v * .6) for v in c], 255), (0, 0, 0, 0), q[::-1])


PAIR = [((206, 44, 38), (246, 240, 226)), ((24, 84, 158), (247, 196, 48)), ((28, 128, 78), (246, 240, 226)), ((236, 120, 36), (246, 240, 226)), ((24, 84, 158), (246, 240, 226)), ((214, 84, 120), (247, 196, 48))]


def stall_fruit(r):
    """Étal de fruits et légumes sous parasol. L'avant est vers +Z."""
    m = Mesh(); f = ["mangues", "tomates", "oranges", "oignons", "legumes", "bananes"]
    for i in range(3):
        x = -.78 + i * .78
        m.box((x, .36, .1), (.72, .72, .8), WHI2, TX, uv=cell("planche"), faces="xXZz", ao=.25)
        a, b, c, d = (x - .36, .76, .55), (x + .36, .76, .55), (x + .36, .98, -.32), (x - .36, .98, -.32); u = cell(str(r.choice(f)))
        m.quad(a, b, c, d, (0, .97, .24), [[u[0], u[3]], [u[2], u[3]], [u[2], u[1]], [u[0], u[1]]], (*W3, 255), TX); m.box((x, .74, .57), (.74, .1, .04), WOOD, faces="YZxX"); m.box((x, .84, -.34), (.74, .32, .04), WOOD, faces="YzxX")
    for i in range(3): m.box((-1.4 + .1 * i, .2 + .36 * (i // 2), .5 - .55 * (i % 2)), (.36, .34, .46), WHI2, TX, uv=cell(f"casier{int(r.integers(4))}"), rot=.1 * i)
    a, b = PAIR[int(r.integers(6))]; umbrella(m, .15, -.55, 2.15, 1.55, a, b); return m


WHI2 = (232, 228, 220)


def stall_cloth(r):
    m = Mesh()
    for x in (-1.3, 1.3):
        for z in (-.6, .6): m.tube((x, 0, z), (x, 2.3, z), .03, .03, WOOD, sides=5, caps=False)
    m.box((0, .75, .05), (2.6, .08, 1.0), WHI2, TX, uv=cell("planche"))
    for i in range(7):
        u = cell(f"wax{int(r.integers(8))}"); h = .1 + .2 * r.random(); m.box((-1.12 + i * .37, .79 + h / 2, .1), (.34, h, .7), W3, TX, uv=u)
    for i in range(5):
        u = cell(f"wax{int(r.integers(8))}"); m.box((-1.05 + i * .52, 1.62, -.58), (.48, 1.2, .02), W3, TX, uv=u, faces="zZ")
    u = cell(f"store{int(r.integers(6))}"); m.quad((-1.5, 2.2, 1.0), (1.5, 2.2, 1.0), (1.5, 2.5, -.8), (-1.5, 2.5, -.8), (0, .98, .17), [[u[0], u[3]], [u[2], u[3]], [u[2], u[1]], [u[0], u[1]]], (*W3, 255), TX)
    m.quad((1.5, 2.19, 1.0), (-1.5, 2.19, 1.0), (-1.5, 2.49, -.8), (1.5, 2.49, -.8), (0, -.98, -.17), [[u[0], u[3]], [u[2], u[3]], [u[2], u[1]], [u[0], u[1]]], (130, 126, 120, 255), TX); return m


def stall_mat(r):
    """Natte au sol avec marchandises."""
    m = Mesh(); m.box((0, .015, 0), (2.0, .03, 1.4), W3, TX, uv=cell("natte"), faces="Y")
    k = int(r.integers(3))
    for i in range(6):
        for j in range(4):
            x, z = -.82 + i * .33, -.5 + j * .33
            c = PAIR[int(r.integers(6))][int(r.integers(2))]
            if k == 0: m.box((x, .08, z), (.12, .1, .27), c, rot=.1); m.box((x + .13, .08, z), (.1, .1, .27), c, rot=.06)      # chaussures
            elif k == 1: m.lathe([(.08, .03), (.12, .06), (.13, .2), (.11, .22), (.0, .2)], c, sides=7, at=(x, 0, z))               # bassines
            else: m.box((x, .06, z), (.24, .05, .24), W3, TX, uv=cell(f"wax{int(r.integers(8))}"))
    return m


def cafe_cart(r):
    """Petit chariot de café Touba."""
    m = Mesh(); y = (247, 196, 48)
    m.box((0, .72, 0), (1.1, .62, .62), y, ao=.2); m.box((0, 1.05, 0), (1.2, .05, .72), (90, 54, 30)); m.box((0, .74, .318), (.96, .38, .01), W3, TX, uv=cell("affiche3"), faces="Z")
    for x in (-.42, .42):
        for z in (-.33, .33): m.tube((x, .2, z - .03), (x, .2, z + .03), .2, .2, (34, 34, 36), sides=10)
    m.lathe([(.15, 1.07), (.17, 1.1), (.17, 1.42), (.1, 1.5), (.04, 1.55), (0, 1.56)], (190, 194, 198), sides=10, at=(-.25, 0, 0)); m.tube((-.25, 1.3, .16), (-.25, 1.4, .3), .02, .015, (190, 194, 198), sides=5)
    for i in range(3): m.lathe([(.04, 1.07), (.05, 1.25), (0, 1.25)], (246, 240, 226), sides=7, at=(.1 + i * .14, 0, .1 * (i % 2)))
    umbrella(m, .45, -.2, 2.1, 1.05, y, (24, 84, 158)); return m


def kiosk(r):
    m = Mesh(); c = [(24, 84, 158), (28, 128, 78), (206, 44, 38), (247, 196, 48)][int(r.integers(4))]
    m.box((0, 1.15, 0), (2.0, 2.3, 1.5), c, ao=.22, faces="xXzZY"); m.box((0, 2.36, .1), (2.3, .1, 1.9), (200, 200, 196)); m.box((0, 1.45, .755), (1.6, .8, .02), (34, 30, 28), faces="Z"); m.box((0, 1.02, .9), (1.75, .05, .36), WOOD)
    m.box((0, 2.12, .765), (1.9, .42, .01), W3, TX, uv=cell(str(r.choice(SIGNS["g_boutique"] + SIGNS["g_epicerie"]))), faces="Z")
    for i in range(6): m.box((-.7 + i * .28, 1.62 + .1 * (i % 2), .77), (.2, .26, .01), W3, TX, uv=cell("journal") if i % 2 else cell(f"wax{i}"), faces="Z")
    for i in range(4): m.box((-.6 + i * .4, 1.11, .92), (.3, .12, .2), W3, TX, uv=cell(["mangues", "carton", "oranges", "sac_riz"][i]))
    return m


def cantine(r):
    """Échoppe de marché en tôle peinte, ouverte devant (vers +Z), avec comptoir et marchandises suspendues."""
    m = Mesh(); u = cell("tole"); c = [(112, 156, 196), (120, 176, 140), (214, 170, 110), (206, 120, 96), (190, 194, 198), (232, 206, 120)][int(r.integers(6))]; w, d = 3.0, 2.3
    for x in (-w / 2, w / 2): m.box((x, 1.2, -.15), (.05, 2.4, d - .3), c, TX, uv=u, faces="xX", ao=.25)
    m.box((0, 1.2, -d / 2), (w, 2.4, .05), c, TX, uv=u, faces="zZ", ao=.25); m.box((0, .5, .82), (w - .1, 1.0, .06), tuple(int(v * .92) for v in c), TX, uv=u, faces="zZ", ao=.3); m.box((0, 1.02, .82), (w - .06, .05, .62), WOOD)
    a, b = 2.36, 2.72; z0, z1 = -d / 2 - .15, d / 2 + .75; q = [(-w / 2 - .18, a, z0), (w / 2 + .18, a, z0), (w / 2 + .18, b, z1), (-w / 2 - .18, b, z1)]; uv = [[u[0], u[1]], [u[2], u[1]], [u[2], u[3]], [u[0], u[3]]]; t = (196, 190, 182, 255)
    n = np.array([0, z1 - z0, -(b - a)]); n /= np.linalg.norm(n); m.quad(q[3], q[2], q[1], q[0], n, uv[::-1], t, TX); m.quad(q[0], q[1], q[2], q[3], -n, uv, (112, 106, 100, 255), TX)
    for x in (-w / 2, w / 2): m.tube((x, 0, z1 - .12), (x, b - .02, z1 - .12), .035, .035, WOOD, sides=5, caps=False)
    kind = int(r.integers(4)); col = lambda: PAIR[int(r.integers(6))][int(r.integers(2))]
    for i in range(6):                                   # ce qui pend au fond et sur les côtés
        g = cell(f"wax{int(r.integers(8))}"); m.box((-1.2 + i * .48, 1.55, -d / 2 + .07), (.44, 1.25, .03), W3, TX, uv=g, faces="Z")
    for i in range(7):                                   # marchandises du comptoir
        x = -1.2 + i * .4
        if kind == 0: m.box((x, 1.10, .80), (.13, .10, .28), col(), rot=.1); m.box((x + .15, 1.10, .80), (.13, .10, .28), col(), rot=.05)       # chaussures
        elif kind == 1: h = .10 + .18 * r.random(); m.box((x, 1.045 + h / 2, .80), (.34, h, .42), W3, TX, uv=cell(f"wax{int(r.integers(8))}"))   # tissus pliés
        elif kind == 2: m.lathe([(.10, 1.05), (.15, 1.10), (.16, 1.26), (.13, 1.27), (0, 1.24)], col(), sides=7, at=(x, 0, .8))                  # bassines
        else: m.box((x, 1.045 + .13, .80), (.30, .26, .30), W3, TX, uv=cell(["sac_riz", "carton", "epices", "oignons"][int(r.integers(4))]))     # épicerie
    for i in range(5):                                   # sacs et paniers accrochés sous l'auvent
        x = -1.15 + i * .57; h = b - .55 - .1 * r.random(); m.box((x, h, z1 - .3), (.26, .32, .12), col(), rot=.2 * (r.random() - .5)); m.tube((x, h + .16, z1 - .3), (x, b - .08, z1 - .3), .008, .008, DARK, sides=3, caps=False)
    if r.random() < .7: m.box((0, b + .16, z1 - .02), (2.3, .5, .03), W3, TX, uv=cell(str(r.choice(SIGNS["g_tissus"] + SIGNS["g_boutique"] + SIGNS["g_phone"]))), faces="zZ")
    return m


def stall_craft(r):
    """Vannerie tressée et djembés, sous un parasol."""
    m = Mesh(); m.box((0, .012, 0), (2.5, .024, 1.5), W3, TX, uv=cell("natte"), faces="Y"); CL = [(214, 170, 96), (206, 44, 38), (28, 128, 78), (24, 84, 158), (236, 120, 36), (120, 44, 96), (240, 232, 210)]
    for i, (x, z, R, h) in enumerate(((-.95, -.35, .27, .62), (-.42, -.42, .23, .50), (.08, -.40, .28, .70), (-.98, .30, .20, .30), (-.52, .34, .24, .22), (-.05, .32, .18, .34))):
        a, b = (CL[k] for k in r.choice(7, 2, replace=False)); n = 5
        for j in range(n):                               # bandes de couleur tressées
            y0, y1 = .03 + h * j / n, .03 + h * (j + 1) / n; f = lambda y: R * (.82 + .26 * np.sin(np.pi * min(1, (y - .03) / h) * .8)); m.lathe([(f(y0), y0), (f(y1), y1)], a if j % 2 else b, sides=9, at=(x, 0, z))
        if i < 3: m.lathe([(R * 1.02, h + .03), (R * .6, h + .15), (.04, h + .22), (0, h + .26)], a, sides=9, at=(x, 0, z))     # couvercle
        else: m.lathe([(R * .95, h + .02), (0, h * .55)], tuple(int(v * .5) for v in b), sides=9, at=(x, 0, z))
    for x, z, k in ((.62, -.30, 1.0), (1.02, -.12, .85), (.68, .26, .72)):
        m.lathe([(.13 * k, .02), (.10 * k, .20 * k), (.095 * k, .30 * k), (.18 * k, .46 * k), (.185 * k, .60 * k)], (112, 70, 40), sides=9, at=(x, 0, z)); m.lathe([(.187 * k, .52 * k), (.19 * k, .58 * k)], CL[int(r.integers(7))], sides=9, at=(x, 0, z)); m.lathe([(.185 * k, .60 * k), (0, .605 * k)], (240, 230, 208), sides=9, at=(x, 0, z))
    a, b = PAIR[int(r.integers(6))]; umbrella(m, .1, -.75, 2.25, 1.5, a, b); return m


def billboard(r):
    m = Mesh()
    for x in (-1.7, 1.7): m.box((x, 1.6, 0), (.16, 3.2, .16), METAL)
    m.box((0, 4.2, 0), (4.8, 2.5, .18), (90, 92, 94)); u, v = r.choice(4, 2, replace=False)
    m.box((0, 4.2, .1), (4.7, 2.36, .01), W3, TX, uv=cell(f"panneau{u}"), faces="Z"); m.box((0, 4.2, -.1), (4.7, 2.36, .01), W3, TX, uv=cell(f"panneau{v}"), faces="z"); return m


def bus_shelter(r):
    m = Mesh(); b = (24, 84, 158)
    for x in (-1.7, 1.7): m.box((x, 1.2, -.55), (.09, 2.4, .09), b)
    m.box((0, 2.45, -.1), (3.8, .09, 1.5), b); m.box((0, 1.35, -.58), (3.3, 1.7, .03), (150, 176, 188)); m.box((0, .46, -.32), (2.6, .06, .38), (190, 190, 186)); m.box((0, .22, -.36), (.1, .44, .2), DARK)
    m.box((1.72, 1.4, .1), (.05, 1.6, 1.05), W3, TX, uv=cell(f"affiche{int(r.integers(8))}"), faces="xX"); m.tube((2.3, 0, .3), (2.3, 2.7, .3), .035, .035, METAL, sides=6); m.box((2.3, 2.55, .34), (.55, .55, .03), W3, TX, uv=cell("plaque4"), faces="zZ"); return m


def parasol_table(r):
    m = Mesh(); m.lathe([(.25, 0), (.03, .05), (.03, .7), (.45, .72), (.45, .75), (0, .75)], (236, 232, 222), sides=10)
    for a in (0, 2.1, 4.2):
        c = np.array([np.cos(a), 0, np.sin(a)]) * .8; m.box(c + [0, .43, 0], (.42, .05, .42), (206, 44, 38), rot=-a); m.box(c * 1.22 + [0, .68, 0], (.05, .46, .42), (206, 44, 38), rot=-a)
        for d in ((-.17, -.17), (.17, -.17), (-.17, .17), (.17, .17)): m.box(c + [d[0], .2, d[1]], (.035, .4, .035), (206, 44, 38), faces="xXzZ")
    a, b = PAIR[int(r.integers(6))]; umbrella(m, 0, 0, 2.2, 1.4, a, b); return m


def rock(r):
    m = Mesh(); s = float(r.uniform(.6, 1.6)); g = r.uniform(.75, 1.1); leaf_blob(m, np.array([0, s * .2, 0]), s, (int(94 * g), int(84 * g), int(74 * g)), r, .62)
    v, n, uv, c, k, i = m.arrays(); k = np.zeros_like(k); m.k = [k]; return m


def crane(r):
    """Grue de quai, visible de loin."""
    m = Mesh(); c = (214, 150, 40)
    for x in (-4, 4):
        for z in (-5, 5): m.box((x, 9, z), (.8, 18, .8), c)
    m.box((0, 18.4, 0), (9, 1, 11.6), c); m.box((0, 21, -2), (4.4, 4.4, 5), (232, 228, 216)); m.box((0, 23.5, 12), (1.3, 1.5, 34), c); m.tube((0, 30, -3), (0, 24, 28), .12, .12, DARK, sides=4); m.tube((0, 30, -3), (0, 23, -5), .3, .3, c, sides=5); m.box((0, 5, 0), (8.8, .5, .5), c); return m
