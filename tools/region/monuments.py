"""Bâtiments repères de la région : volumes simplifiés, interprétés, posés sur les emprises réelles. Aucun n'est un relevé d'architecte.
Écrit reperes.dkl (maillages), reperes.json (bâtiments à retirer) et game/assets/data/reperes.json (enseignes, positions)."""
import sys, os
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "bake"))
from base import *
from meshkit import Mesh, g3, write_meshes
import landmarks as LM
from landmarks import K, arch, cut, ring, sbox, Polygon, unary_union, rect_front, plaster
WHITE, CREAM, STONE, GOLD, GREEN, DARK = (246, 244, 236), (240, 230, 206), (206, 198, 182), (214, 170, 62), (54, 124, 92), (70, 72, 78)
OUT, SIGNS, ERASE = {}, [], []


def metal(m, o, col=GOLD):
    """Parties dorées ou métalliques : matière lisse."""
    v, n, uv, c, k, i = o.arrays(); m.add(v, n, [0, 0], (*col, 90), (6, 0, 0, 0), i)


def spin(D, prof, at, col=GOLD, sides=20): o = Mesh(); o.lathe(prof, (*col, 255), sides=sides, at=at); metal(D, o, col)


def put(name, k, D, c, rot, z=None, r=None, texts=(), erase=(), sink=0.0):
    """c : centre (est, nord) ; rot : la façade (z local) regarde vers la droite du vecteur tourné."""
    if z is None: a = np.linspace(0, 2 * np.pi, 12); z = float(np.max(height(c[0] + np.cos(a) * (r or 10) * .6, c[1] + np.sin(a) * (r or 10) * .6))) + .1 - sink
    for s, m in (("M", k), ("D", D)):
        if m.count: o = Mesh(); o.merge(m, rot, (0, 0, 0)); OUT[f"{name}:{s}"] = (o, (float(c[0]), z, -float(c[1])))
    ca, sa = np.cos(rot), np.sin(rot)
    for t, x, y, zz, size, col in texts: SIGNS.append([t, round(c[0] + ca * x + sa * zz, 2), round(z + y, 2), round(-c[1] - sa * x + ca * zz, 2), round(rot, 4), size, col])
    ERASE.extend(erase); print("%-12s z %.1f  %d triangles" % (name, z, k.tris + D.tris))


def rect(c, w, d, ang, to):
    """Angle de façade : le grand ou le petit côté qui regarde le plus vers « to »."""
    best = None
    for q in range(4):
        r = ang + q * np.pi / 2; n = np.array([np.sin(r), -np.cos(r)]); v = np.asarray(to, float) - c; s = n @ v / np.hypot(*v)
        if best is None or s > best[0]: best = (s, r, (w, d) if q % 2 == 0 else (d, w))
    return best[1], *best[2]


def minaret(k, D, x, z, h, w=4.6, col=WHITE, gold=GOLD, balconies=3, square=True):
    n = 4 if square else 12; r = w / 2 * (1.414 if square else 1); y = 0
    for i in range(balconies):
        y1 = h * .80 * (i + 1) / balconies; rr = r * (1 - .10 * i); k.spin([(rr, y), (rr, y1 - 1.2)], col, n if not square else 8, (x, 0, z), "claustra_diamond" if i else "blank")
        k.spin([(rr, y1 - 1.3), (rr * 1.3, y1 - .4), (rr * 1.3, y1 + .7), (rr * 1.2, y1 + .7), (rr * 1.2, y1)], col, 8, (x, 0, z)); y = y1
    rr = r * .62; k.spin([(rr, y), (rr, h * .90), (rr * 1.25, h * .905), (rr * 1.25, h * .915)], col, 8, (x, 0, z), "claustra_grid")
    spin(D, [(rr * 1.05, h * .915), (rr * 1.15, h * .935), (rr * .8, h * .965), (.12, h * .99), (.1, h * 1.02), (.28, h * 1.027), (0, h * 1.035)], (x, 0, z), gold, 12)


def dome(k, D, x, y, z, r, col=GREEN, drum=None, gold=True, lay=None, tall=1.0):
    drum = r * .45 if drum is None else drum; k.spin([(r, y), (r, y + drum), (r * 1.05, y + drum), (r * 1.05, y + drum + .4)], WHITE, 24, (x, 0, z), "claustra_circle")
    a = np.linspace(0, np.pi / 2, 9); p = [(r * (np.cos(t) + .05 * np.sin(2 * t)), y + drum + .4 + r * tall * np.sin(t)) for t in a]; p[-1] = (0.02, p[-1][1])
    spin(D, p, (x, 0, z), col, 28)
    if gold: t = y + drum + .4 + r * tall; spin(D, [(.25, t - .2), (.12, t + r * .15), (.4, t + r * .2), (.1, t + r * .28), (0, t + r * .36)], (x, 0, z), GOLD, 8)


def arcade(k, w, h, z, n, aw, spring, col=WHITE, kind="brise", lay="claustra_diamond", back=3.0):
    st = w / n; k.plate(cut(sbox(-w / 2, 0, w / 2, h), [arch((i + .5) * st - w / 2, aw, spring, kind=kind) for i in range(n)]), z, .7, col); k.wall((-w / 2, z - back), (w / 2, z - back), 0, h, lay, (n, 2), col)


def massalik():
    """Mosquée Massalikoul Djinane : cinq minarets d'environ 78 m, grande coupole dorée, marbre blanc."""
    c = (-1777, 3526); rot, w, d = rect(c, 129.7, 116.8, np.radians(9), (-1777, 3400)); k, D = K(), Mesh(); W = (248, 246, 240); w, d = 104, 92
    k.solid((0, -1, 0), (w + 22, 2.4, d + 22), (222, 216, 204), "xXzZY"); hs = [arch((i - 5.5) * 7.6, 4.6, 6.2, kind="brise") for i in range(12)]
    for g, (L, o) in enumerate(((w, d / 2), (d, w / 2), (w, d / 2), (d, w / 2))):
        q = K(); n = int(L // 7.6); st = L / n; q.plate(cut(sbox(-L / 2, 0, L / 2, 15), [arch((i + .5) * st - L / 2, 4.4, 6.0, kind="brise") for i in range(n)]), 0, .8, W); q.wall((-L / 2, -3.2), (L / 2, -3.2), 0, 15, "claustra_diamond", (n * 2, 3), W)
        for i in range(n): q.plate(ring((i + .5) * st - L / 2, 4.4, 6.0, .35, kind="brise"), .1, .15, GOLD)
        for i in range(n * 2): q.solid(((i + .5) * st / 2 - L / 2, 15.6, -.3), (st / 4, 1.3, .5), W)
        k.merge(q, g * np.pi / 2, (np.sin(g * np.pi / 2) * o, 1.2, np.cos(g * np.pi / 2) * o))
    k.solid((0, 15.9, 0), (w - 1, .4, d - 1), STONE, "Y"); k.solid((0, 19, 0), (52, 6.5, 52), W)
    dome(k, D, 0, 22, 0, 15, GOLD, 5, tall=.95)
    for x, z in ((-34, 30), (34, 30), (-34, -30), (34, -30)): dome(k, D, x, 16, z, 7, GOLD, 2.6)
    for x, z in ((-w / 2 - 3, d / 2 + 3), (w / 2 + 3, d / 2 + 3), (-w / 2 - 3, -d / 2 - 3), (w / 2 + 3, -d / 2 - 3), (0, d / 2 + 7)): minaret(k, D, x, z, 78, 6.2, W, balconies=4)
    for i in range(6): k.solid((0, 1.0 - i * .2, d / 2 + 11 + i * .5), (26, .24, 1.0), STONE, "xXZY")
    put("massalik", k, D, c, rot, r=50, texts=[("MOSQUÉE MASSALIKOUL DJINANE", 0, 12.4, d / 2 + .3, 1.5, "b8862a")], erase=[(*c, 30)])


def divinite():
    """Mosquée de la Divinité, Ouakam : deux minarets, sur la plage au pied de la falaise."""
    c = (-6264, 5200); rot, w, d = rect(c, 29.7, 18.7, np.radians(9), (-6264, 5300)); k, D = K(), Mesh(); W = (250, 248, 240); w, d = 30, 24
    k.solid((0, -1.5, 0), (w + 16, 3.2, d + 14), (214, 206, 190)); arcade(k, w, 12, d / 2, 5, 3.6, 5.4, W)
    for a, b in (((w / 2, d / 2), (w / 2, -d / 2)), ((w / 2, -d / 2), (-w / 2, -d / 2)), ((-w / 2, -d / 2), (-w / 2, d / 2))): k.wall(a, b, 0, 12, "claustra_diamond", (6, 3), W)
    k.solid((0, 12.2, 0), (w + .8, .6, d + .8), W); dome(k, D, 0, 12.5, 0, 7.5, (60, 138, 112), 3.0)
    for g in (-1, 1): minaret(k, D, g * (w / 2 + 1.5), d / 2, 45, 4.2, W, balconies=3)
    put("divinite", k, D, c, rot, r=12, erase=[(*c, 22)])


def grande():
    """Grande Mosquée de Dakar : minaret carré d'inspiration marocaine, environ 67 m."""
    c = (-1152, 978); rot, w, d = rect(c, 98, 72, np.radians(105), (-1152, 1100)); k, D = K(), Mesh(); W = (246, 240, 224); w, d = 84, 64
    for g, (L, o) in enumerate(((w, d / 2), (d, w / 2), (w, d / 2), (d, w / 2))):
        q = K(); n = int(L // 6.4); st = L / n; q.plate(cut(sbox(-L / 2, 0, L / 2, 11), [arch((i + .5) * st - L / 2, 3.6, 4.6, kind="fer") for i in range(n)]), 0, .8, W); q.wall((-L / 2, -3), (L / 2, -3), 0, 11, "claustra_circle", (n * 2, 3), W)
        q.solid((0, 11.4, .1), (L + .6, .8, 1.2), GREEN); k.merge(q, g * np.pi / 2, (np.sin(g * np.pi / 2) * o, 0, np.cos(g * np.pi / 2) * o))
    k.solid((0, 11.3, 0), (w - 1, .3, d - 1), STONE, "Y"); dome(k, D, 8, 11.4, -8, 9, (70, 132, 104), 3.5)
    x, z = -w / 2 + 8, d / 2 - 8; k.solid((x, 27, z), (9.5, 54, 9.5), W)
    for g in range(4):
        q = K()
        for y in (14, 26, 38): q.plate(ring(0, 3.4, y + 4, .5, y, "fer"), .2, .25, GREEN); q.wall((-1.6, .06), (1.6, .06), y, y + 4.4, "claustra_diamond", (1, 1), W)
        q.solid((0, 49, .1), (8.4, 5, .25), GREEN); k.merge(q, g * np.pi / 2, (x + np.sin(g * np.pi / 2) * 4.76, 0, z + np.cos(g * np.pi / 2) * 4.76))
    for i in range(4): k.solid((x + (3.9 if i % 2 else -3.9), 55, z + (3.9 if i < 2 else -3.9)), (1.4, 2.2, 1.4), W)
    k.solid((x, 59, z), (5.2, 9, 5.2), W); dome(k, D, x, 63.4, z, 2.2, (70, 132, 104), .4)
    put("grande", k, D, c, rot, r=40, erase=[(*c, 40)])


def omar():
    c = (-1827, 506); rot, w, d = rect(c, 45.9, 58.6, np.radians(-82), (-1880, 480)); k, D = K(), Mesh(); W = (246, 244, 234); arcade(k, 44, 10, 21, 7, 3.8, 4.8, W)
    for a, b in (((22, 21), (22, -21)), ((22, -21), (-22, -21)), ((-22, -21), (-22, 21))): k.wall(a, b, 0, 10, "claustra_grid", (9, 2), W)
    k.solid((0, 10.2, 0), (44.8, .6, 42.8), W); dome(k, D, 0, 10.4, -3, 9, (40, 122, 84), 3.2)
    for g in (-1, 1): minaret(k, D, g * 20, 19, 38, 4.2, W, balconies=3); dome(k, D, g * 14, 10.4, -14, 3.6, (40, 122, 84), 1.4)
    put("omar", k, D, c, rot, r=25, erase=[(*c, 24)])


def pathe():
    """Cinéma multiplexe de Dakar : grandes boîtes de salles, hall vitré, auvent. Façade interprétée, sans logo."""
    c = (-4801, 4277); rot, w, d = 0.17 + np.pi / 2, 38, 42; k, D = K(), Mesh(); N = (58, 58, 64); Y = (240, 184, 30)
    k.wall((-w / 2, d / 2), (w / 2, d / 2), 0, 11, "glass_a", (12, 3), (226, 230, 236)); k.solid((0, 15, -1), (w + 2, 8.5, d + 1), N, "xXzZYy"); k.solid((0, 5.5, -2), (w - .2, 11, d - 4), N, "xXz")
    for i in range(20): h = 8.3 + 2.4 * np.sin(i * .55); k.solid(((i - 9.5) * 2.0, 15 + (h - 8.3) / 2, d / 2 + .1), (.55, h, 1.1), Y if i % 3 else (232, 226, 214))
    k.solid((0, 4.6, d / 2 + 3), (26, .5, 6.5), Y, "xXzZYy")
    for x in (-11, 11): k.column(x, d / 2 + 5.4, 0, 4.4, .25, (230, 230, 230), 8)
    for i in range(6): k.wall((-15 + i * 6 + .6, d / 2 + .12), (-15 + i * 6 + 4.6 - .6, d / 2 + .12), 5.6, 10.2, "g_poster", (1, 1), (255, 255, 255))
    k.solid((0, .1, d / 2 + 5), (40, .3, 11), (190, 184, 172), "xXZY")
    for x in (-9, 9): k.solid((x, 20.5, -8), (6, 2.6, 5), (170, 172, 176))
    put("pathe", k, D, c, rot, r=16, texts=[("CINÉMA PATHÉ DAKAR", 0, 5.35, d / 2 + 6.4, 1.5, "fff3c4"), ("PATHÉ", 0, 17.4, d / 2 + .95, 3.4, "ffffff")], erase=[(-4801, 4277, 24), (-4782, 4316, 10), (-4776, 4300, 12)])


def theatre():
    """Grand Théâtre national : long volume, colonnade et toiture ondulante."""
    c = (-484, 1108); rot, w, d = rect(c, 109.7, 71.6, np.radians(-48), (-420, 1000)); k, D = K(), Mesh(); w, d = 104, 66; C = (236, 226, 204)
    k.solid((0, .6, 3), (w + 6, 1.4, d + 10), STONE); k.wall((-w / 2, d / 2 - 5), (w / 2, d / 2 - 5), 1, 15, "glass_b", (30, 4), (214, 224, 232))
    for a, b in (((w / 2, d / 2), (w / 2, -d / 2)), ((w / 2, -d / 2), (-w / 2, -d / 2)), ((-w / 2, -d / 2), (-w / 2, d / 2))): k.wall(a, b, 1, 17, "brise_v", (22, 3), C)
    for i in range(15): k.column((i - 7) * 7.1, d / 2 - .8, 1.2, 16, .62, (246, 240, 226), 10)
    n = 24; x = np.linspace(-w / 2 - 3, w / 2 + 3, n + 1); y = 17.5 + 3.2 * np.cos(x / (w / 2) * np.pi * 1.5) + 2.2 * (1 - (x / w * 2) ** 2)
    o = Mesh()
    for i in range(n):
        a, b = x[i], x[i + 1]; nn = np.array([-(y[i + 1] - y[i]), b - a, 0]); nn /= np.linalg.norm(nn); z0, z1 = d / 2 + 3, -d / 2 - 2
        o.add([[a, y[i], z0], [b, y[i + 1], z0], [b, y[i + 1], z1], [a, y[i], z1]], nn, [0, 0], (186, 120, 74, 255), (0, 0, 0, 0), [0, 2, 1, 0, 3, 2]); o.add([[a, y[i] - .8, z0], [b, y[i + 1] - .8, z0], [b, y[i + 1], z0], [a, y[i], z0]], (0, 0, 1), [0, 0], (150, 92, 56, 255), (0, 0, 0, 0), [0, 2, 1, 0, 3, 2]); o.add([[a, y[i] - .8, z0], [b, y[i + 1] - .8, z0], [b, 1, z1], [a, 1, z1]], -nn, [0, 0], (150, 120, 96, 255), (0, 0, 0, 0), [0, 1, 2, 0, 2, 3]) if False else None
    k.merge(plaster(o)); k.solid((0, 23, -14), (40, 13, 30), C)
    for i in range(7): k.solid((0, 1.2 - i * .18, d / 2 + 6 + i * .45), (70, .2, .9), STONE, "xXZY")
    put("theatre", k, D, c, rot, r=45, texts=[("GRAND THÉÂTRE NATIONAL", 0, 13.4, d / 2 + .4, 2.0, "7a4a26")], erase=[(*c, 40)])


def mcn():
    """Musée des Civilisations noires : plan rond inspiré des cases à impluvium."""
    c = (-402, 1008); k, D = K(), Mesh(); S = (198, 148, 102); R = 27; n = 24
    k.spin([(R + 2, -1), (R + 2, .5), (R, .5)], STONE, 36); k.spin([(R, .5), (R, 13.5)], S, 36, lay="claustra_diamond"); k.spin([(R + 1.2, 13.4), (R + 1.2, 14.6), (R, 14.7), (9, 17.5), (9, 15)], (176, 126, 84), 36)
    for i in range(n): a = i * 2 * np.pi / n; k.solid(((R + .6) * np.sin(a), 7, (R + .6) * np.cos(a)), (1.1, 13.2, 1.1), (226, 190, 146), rot=a)
    k.solid((0, 4.2, R + 2.2), (12, 8.4, 6), (226, 190, 146)); k.wall((-4.5, R + 5.25), (4.5, R + 5.25), .5, 6.5, "glass_a", (4, 2), (220, 226, 230))
    put("mcn", k, D, c, rect(c, 1, 1, 0, (-460, 940))[0], r=24, texts=[("MUSÉE DES CIVILISATIONS NOIRES", 0, 7.5, R + 5.35, .62, "4a2c16")], erase=[(*c, 27)])


def obelisque():
    """Obélisque de la place de la Nation : trois pans, 1960."""
    c = (-1447, 2794); k, D = K(), Mesh(); W = (238, 234, 222); k.solid((0, .3, 0), (18, 1.4, 18), STONE); k.solid((0, 1.3, 0), (12, .8, 12), (222, 214, 198)); k.solid((0, 2.4, 0), (7, 1.8, 7), W)
    o = Mesh(); o.lathe([(2.6, 3.2), (1.5, 30), (0, 33.5)], W, sides=4); k.merge(plaster(o), np.pi / 4)
    k.solid((0, 7, 2.0), (2.6, 1.0, .5), GOLD)
    for i in range(8): a = i * np.pi / 4; k.solid((8 * np.cos(a), 3, 8 * np.sin(a)), (.12, 6, .12), DARK)
    put("obelisque", k, D, c, 0.35, r=8, texts=[("1960", 0, 7, 2.35, 1.0, "3a2a12")], erase=[(*c, 12)])


def phare():
    """Phare des Mamelles : maison basse et tour blanche coiffée d'une lanterne."""
    c = (-7462, 6108); k, D = K(), Mesh(); W = (250, 248, 242); k.solid((0, 3, 0), (18, 6.4, 12), W); k.solid((0, 6.3, 0), (18.8, .5, 12.8), W); k.wall((-9, 6.03), (9, 6.03), 0, 6, "shut_closed", (5, 1), W)
    k.spin([(3.3, 6), (2.7, 16), (3.5, 16.4), (3.5, 17.5), (3.2, 17.5), (3.2, 16.9)], W, 16); spin(D, [(1.9, 16.8), (1.9, 19.2)], (0, 0, 0), (255, 236, 180), 12); spin(D, [(2.2, 19.2), (1.6, 20.2), (.2, 21.2), (0, 22.4)], (0, 0, 0), (60, 64, 70), 12)
    put("phare", k, D, c, .2, r=6, erase=[(-7462, 6102, 26)])


def renaissance():
    """Évocation très simplifiée du Monument de la Renaissance africaine : grand escalier, socle et trois silhouettes sans détail. Ce n'est pas une copie de l'œuvre."""
    c = (-6746, 5921); to = (-6560, 5850); rot = rect(c, 1, 1, np.arctan2(to[1] - c[1], to[0] - c[0]) + np.pi / 2, to)[0]; k, D = K(), Mesh(); S, B = (196, 186, 166), (122, 92, 58)
    k.solid((0, -2, 0), (70, 6, 60), S); k.solid((0, 4, -4), (46, 8, 38), (206, 196, 176)); k.spin([(17, 7.9), (11, 15), (7, 18), (0, 18.2)], (150, 132, 104), 7, (0, 0, -5))
    k.wall((-23, 15.05), (23, 15.05), .5, 7.5, "glass_b", (14, 2), (200, 196, 180)); n = 42
    for i in range(n): k.solid((0, .9 - i * .55, 30.5 + i * 1.05), (26, .7, 1.2), (214, 206, 188), "xXZY")
    k.solid((0, -n * .55 / 2 - 8, 30.5 + n * .5), (25.8, 16, n * 1.0), S, "xX")
    o = Mesh(); T = lambda a, b, r0, r1, s=9: o.tube(a, b, r0, r1, B, sides=s); H = lambda p, r: o.lathe([(0.02, p[1] - r * 1.2), (r * .8, p[1] - r * .7), (r, p[1]), (r * .8, p[1] + r * .8), (0.02, p[1] + r * 1.25)], B, sides=10, at=(p[0], 0, p[2]))
    y = 16      # homme, femme, enfant : des volumes seulement
    T((-2.2, y, 1), (-1.6, y + 12, 1.5), 1.7, 2.1); T((2.6, y, -3), (1.0, y + 12, .4), 1.6, 2.1); T((-.3, y + 11, 1), (.6, y + 23, 2.4), 2.8, 4.1, 11); T((.6, y + 22.8, 2.4), (.8, y + 25.5, 2.9), 1.5, 1.2); H((.9, y + 27.6, 3.2), 2.1)
    T((4.0, y + 22, 2.6), (6.6, y + 27, 4.2), 1.5, 1.2); T((6.6, y + 27, 4.2), (4.2, y + 31.5, 3.6), 1.15, .9); T((4.2, y + 30.8, 3.4), (4.6, y + 35.5, 4.0), 1.3, 1.1); H((4.7, y + 37.2, 4.3), 1.15); T((4.8, y + 34.6, 4.2), (10.5, y + 37.5, 8.0), .55, .35, 7)
    T((-3.0, y + 22, 2.0), (-7.4, y + 18, .2), 1.35, 1.0); T((-7.0, y + 1, -4), (-7.6, y + 10, -1.5), 1.9, 1.7); T((-7.6, y + 9.5, -1.5), (-8.6, y + 17.5, .6), 2.0, 2.1); H((-9.0, y + 20.6, 1.6), 1.6); T((-10.2, y + 16.5, .2), (-15.5, y + 15.5, -5.5), .9, .55); T((-7.2, y + 1, -4), (-12, y + 3, -9), 2.2, .6)
    metal(D, o, B)
    put("renaissance", k, D, c, rot, z=float(height(*c)) + 1.0, erase=[(*c, 45)])


def stade(name, c, a, b, ang, h, rows, roof=None, seat=((210, 60, 44), (236, 190, 50), (40, 130, 84)), pitch=True, erase=90, text=None):
    """Stade : pelouse, piste, gradins en couronne ; a, b : demi-axes extérieurs."""
    k, D = K(), Mesh(); n = 48; t = np.linspace(0, 2 * np.pi, n + 1); w = min(a, b) * .30; E = lambda f, y: np.stack([np.cos(t) * np.abs(np.cos(t)) ** -.18 * (a - f), np.full(n + 1, y), np.sin(t) * np.abs(np.sin(t) + 1e-9) ** -.18 * (b - f)], 1)
    def band(p, q, col, out=None, lay="blank", m=None):
        o = Mesh()
        for i in range(n):
            f = np.array([p[i], p[i + 1], q[i + 1], q[i]]); nn = np.cross(f[1] - f[0], f[3] - f[0]); nn /= np.linalg.norm(nn) + 1e-9; cc = (f.mean(0) * [1, 0, 1]); flip = (nn @ cc < 0) if out else (nn[1] < 0)
            o.add(f, -nn if flip else nn, [0, 0], (*(col[(i * len(col) // n) % len(col)] if isinstance(col[0], tuple) else col), 255), (0, 0, 0, 0), [0, 1, 2, 0, 2, 3] if flip else [0, 2, 1, 0, 3, 2])
        (m or k).merge(plaster(o, lay))
    band(E(0, 0), E(0, h), (214, 208, 196), True, "claustra_grid"); band(E(0, h), E(1.4, h), (226, 220, 208)); band(E(1.4, h), E(1.4, h - .9), (226, 220, 208)) 
    st = max(4, int(rows))
    for i in range(st):
        y0, y1 = h - .9 - (h - 2.2) * i / st, h - .9 - (h - 2.2) * (i + 1) / st; f0, f1 = 1.4 + (w - 1.4) * i / st, 1.4 + (w - 1.4) * (i + 1) / st; band(E(f0, y0), E(f1, y0), seat if i % 3 else (204, 198, 186)); band(E(f1, y1), E(f1, y0), (176, 170, 158))
    band(E(w, 1.3), E(w, .1), (190, 184, 172)); band(E(w, .12), E(w + 9, .12), (176, 84, 60)); o = Mesh(); q = E(w + 9, .13); o.add(np.vstack([[0, .13, 0], q]), (0, 1, 0), [0, 0], (86, 138, 62, 255), (0, 0, 0, 0), np.array([[0, i + 1, i + 2] for i in range(n)])); k.merge(plaster(o, "r_flat"))
    lx, lz = min((a - w - 9) * .86, 52.5), min((b - w - 9) * .80, 34); o = Mesh(); L = lambda x, z, sx, sz: o.box((x, .17, z), (sx, .02, sz), (240, 240, 232), faces="Y")
    [L(0, g * lz, lx * 2, .18) for g in (-1, 1)]; [L(g * lx, 0, .18, lz * 2) for g in (-1, 0, 1)]
    for g in (-1, 1): L(g * (lx - 16), 0, .18, 40); L(g * (lx - 8), 20, 16, .18); L(g * (lx - 8), -20, 16, .18); [o.tube((g * lx, 0, s * 3.66), (g * lx, 2.44, s * 3.66), .07, .07, (250, 250, 250), sides=5) for s in (-1, 1)]; o.tube((g * lx, 2.44, -3.66), (g * lx, 2.44, 3.66), .07, .07, (250, 250, 250), sides=5)
    k.merge(plaster(o))
    if roof:
        band(E(-1, h + roof), E(w * .8, h + roof + 2.4), (236, 236, 232)); band(E(w * .8, h + roof + 2.3), E(-1, h + roof - .1), (200, 200, 198)) if False else None; o = Mesh()
        for i in range(0, n, 2): p, q = E(-.6, 0)[i], E(w * .8, h + roof + 2.3)[i]; o.tube(p, p + [0, h + roof, 0], .35, .28, (232, 232, 230), sides=5); o.tube(p + [0, h + roof, 0], q, .22, .15, (232, 232, 230), sides=4)
        k.merge(plaster(o))
    else:
        o = Mesh()
        for sx in (-1, 1):
            for sz in (-1, 1): p = np.array([sx * a * .84, 0, sz * b * .84]); o.tube(p, p + [0, h + 24, 0], .55, .3, (190, 192, 194), sides=6); o.box(p + [0, h + 25, 0], (7, 4, .7), (232, 234, 236), rot=np.arctan2(-p[0], -p[2]))
        k.merge(plaster(o))
    put(name, k, D, c, ang, r=min(a, b), texts=[(text, 0, h * .6, b + .6, 2.4, "24314a")] if text else (), erase=[(*c, erase)])


def esclaves():
    """Maison des Esclaves, Gorée : cour et double escalier en fer à cheval, murs roses."""
    c = (3716, -234); rot, w, d = rect(c, 26.5, 18.2, np.radians(46), (3680, -215)); k, D = K(), Mesh(); P, W = (206, 128, 108), (238, 222, 200); w, d = 24, 17
    k.solid((0, 2, -d / 2 + 4), (w, 4, 8), P, "xXzZ"); k.wall((-w / 2, -d / 2 + 8.02), (w / 2, -d / 2 + 8.02), 0, 4, "col_door" if False else "g_wood", (7, 1), P); k.wall((-w / 2, -d / 2 + 6.5), (w / 2, -d / 2 + 6.5), 4, 8, "shut_closed", (7, 1), (222, 150, 122)); k.solid((0, 6, -d / 2 + 3.2), (w, 4, 6.4), P, "xXz"); k.solid((0, 4.05, -d / 2 + 4), (w, .2, 8.4), W)
    k.roof4(-w / 2, w / 2, -d / 2, -d / 2 + 8, 8, 2.2, (176, 92, 62))
    for i in range(8): k.column((i - 3.5) * 3.3, -d / 2 + 7.9, 4, 8, .16, W, 6)
    for g in (-1, 1):
        for i in range(14):
            t = i / 13; a = np.pi * (.5 - .42 * np.sin(t * np.pi / 2) * 1.0); x = g * (5.6 * np.cos(a * 1.0) * (1 - .25 * t) + .9); z = -d / 2 + 8 + 6.0 * (1 - t) + .3; y = 4.0 * t; k.solid((x, y / 2, z), (2.2, max(y, .2), 1.1), (224, 170, 146))
    for a, b in (((w / 2, d / 2 + 2), (w / 2, -d / 2)), ((-w / 2, -d / 2), (-w / 2, d / 2 + 2))): k.wall(a, b, 0, 3.4, "blank", None, P); k.wall(b, a, 0, 3.4, "blank", None, P)
    k.plate(cut(sbox(-w / 2, 0, w / 2, 3.6), [arch(0, 2.6, 2.0)]), d / 2 + 2, .5, P, back=True)
    put("esclaves", k, D, c, rot, r=11, texts=[("MAISON DES ESCLAVES", 0, 3.05, d / 2 + 2.05, .42, "4a1c12")], erase=[(*c, 13)])


def eglise():
    """Église Saint-Charles-Borromée, Gorée."""
    c = (3641, -310); rot, w, d = rect(c, 30.6, 16.3, np.radians(7), (3600, -312)); k, D = K(), Mesh(); W = (240, 222, 178); w, d = (15, 29) if d > w else (15, 29)
    k.plate(cut(unary_union([sbox(-7.5, 0, 7.5, 9), Polygon([(-7.5, 9), (0, 13.5), (7.5, 9)])]), [arch(0, 2.6, 3.6), arch(-4.6, 1.5, 3.2, 1.2), arch(4.6, 1.5, 3.2, 1.2)]), d / 2, .8, W); k.wall((-7, d / 2 - .8), (7, d / 2 - .8), 0, 8, "door_wood", (5, 2), (150, 112, 76))
    for a, b in (((7.5, d / 2), (7.5, -d / 2)), ((7.5, -d / 2), (-7.5, -d / 2)), ((-7.5, -d / 2), (-7.5, d / 2))): k.wall(a, b, 0, 9, "shut_closed", (6, 2), W)
    k.roof4(-7.5, 7.5, -d / 2, d / 2 - .6, 9, 4.2, (178, 92, 60)); k.solid((0, 15, d / 2 - 1.5), (2.6, 4, 2.6), W); k.spin([(2.0, 17), (.1, 19.6), (0, 19.7)], (178, 92, 60), 4, (0, 0, d / 2 - 1.5)); k.solid((0, 20.4, d / 2 - 1.5), (.12, 1.6, .12), DARK); k.solid((0, 20.7, d / 2 - 1.5), (.8, .12, .12), DARK)
    put("eglise", k, D, c, rot, r=10, erase=[(*c, 14)])


def main(out):
    massalik(); divinite(); grande(); omar(); pathe(); theatre(); mcn(); obelisque(); phare(); renaissance(); esclaves(); eglise()
    stade("lss", (-2074, 8589), 137, 100, 0.0, 15, 9, text="STADE LÉOPOLD SÉDAR SENGHOR"); stade("wade", (24930, 6712), 120, 105, np.radians(9), 22, 11, roof=12, erase=100, text="STADE ABDOULAYE WADE"); stade("demba", (-2788, 4630), 90, 67, np.radians(81), 11, 7, seat=((60, 110, 180), (232, 228, 216)), erase=62, text="STADE DEMBA DIOP")
    write_meshes(out, {k: m for k, (m, _) in OUT.items()}, dict(origins={k: [float(x) for x in o] for k, (_, o) in OUT.items()}))
    json.dump(dict(efface=ERASE), open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "reperes.json"), "w")); json.dump(SIGNS, open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../game/assets/data/reperes.json"), "w"), ensure_ascii=False)


if __name__ == "__main__": main(sys.argv[1])
