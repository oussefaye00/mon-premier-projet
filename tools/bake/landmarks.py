"""Lieux repères du Plateau : volumes interprétés, posés sur les emprises réelles. Ce ne sont pas des relevés d'architecte."""
import os, numpy as np, shapely, mapbox_earcut as earcut
from shapely.geometry import Polygon, Point, box as sbox
from shapely.ops import unary_union
from common import *
from relief import height
from meshkit import Mesh, g3
from facade_layers import F
import buildings as Bd
import halle as HA

CREAM, WHITE, OCHRE, BRICK, GREEN, STONE = (244, 232, 206), (250, 247, 238), (206, 142, 84), (184, 92, 58), (46, 112, 88), (206, 198, 182)


class K(Mesh):
    """Maillage dans le repère local d'une façade : x vers la droite, y vers le haut, z vers le visiteur."""

    def wall(s, a, b, y0, y1, lay="blank", rep=None, tint=CREAM, acc=0, seed=0):
        """Mur texturé de a=(x,z) à b=(x,z), vu de l'extérieur de gauche à droite."""
        a, b = np.asarray(a, float), np.asarray(b, float); L = np.hypot(*(b - a)); t = (b - a) / L
        n = np.array([-t[1], 0, t[0]])
        u, v = rep or (max(1, round(L / 3.2)), max(1, round((y1 - y0) / 3.2)))
        c = [(*tint, int(np.clip(y / 25, 0, 1) * 255)) for y in (y0, y0, y1, y1)]
        s.add([[a[0], y0, a[1]], [b[0], y0, b[1]], [b[0], y1, b[1]], [a[0], y1, a[1]]], n, [[0, v], [u, v], [u, 0], [0, 0]], c, (F[lay], acc, seed, 0), [0, 2, 1, 0, 3, 2])

    def plate(s, poly, z, depth, col, back=False, m=None):
        """Plaque découpée (polygone x,y avec trous), extrudée vers l'arrière : arcs, frontons, claustras."""
        o = Mesh()
        for p in ([poly] if poly.geom_type == "Polygon" else list(poly.geoms)):
            p = shapely.geometry.polygon.orient(p, 1)
            rg = [np.asarray(p.exterior.coords)[:-1]] + [np.asarray(r.coords)[:-1] for r in p.interiors]; v = np.concatenate(rg)[:, :2]
            i = earcut.triangulate_float64(v, np.cumsum([len(r) for r in rg]).astype("u4")).reshape(-1, 3); a, b, c = v[i[:, 0]], v[i[:, 1]], v[i[:, 2]]
            q = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0]); i = i[np.abs(q) > 1e-6]; q = q[np.abs(q) > 1e-6]; i[q > 0] = i[q > 0][:, ::-1]
            V = np.column_stack([v, np.full(len(v), z)]); o.add(V, (0, 0, 1), [0, 0], (*col, 255), (0, 0, 0, 0), i)
            if back: o.add(V - [0, 0, depth], (0, 0, -1), [0, 0], (*col, 255), (0, 0, 0, 0), i[:, ::-1])
            for r in rg:
                for k in range(len(r)):
                    a, b = r[k][:2], r[(k + 1) % len(r)][:2]; e = b - a; L = np.hypot(*e)
                    if L < 1e-4: continue
                    n = np.array([e[1], -e[0], 0]) / L
                    o.add([[*a, z - depth], [*a, z], [*b, z], [*b, z - depth]], n, [0, 0], (*col, 255), (0, 0, 0, 0), [0, 2, 1, 0, 3, 2] if np.dot(np.cross([0, 0, depth], [*(b - a), 0]), n) > 0 else [0, 1, 2, 0, 2, 3])
        s.merge(plaster(o), 0, (0, 0, 0)) if m is None else m.merge(plaster(o))

    def solid(s, c, size, col, faces="xXzZY", rot=0.0):
        o = Mesh(); o.box(c, size, col, faces=faces, rot=rot); s.merge(plaster(o))

    def column(s, x, z, y0, y1, r, col=WHITE, sides=10):
        o = Mesh(); h = y1 - y0; o.lathe([(r * 1.35, 0), (r * 1.35, .25), (r, .4), (r * .86, h - .55), (r * 1.25, h - .3), (r * 1.35, h - .28), (r * 1.35, h)], col, sides=sides, at=(x, y0, z)); s.merge(plaster(o))

    def spin(s, prof, col, sides=16, at=(0, 0, 0), lay=None):
        o = Mesh(); o.lathe(prof, col, sides=sides, at=at); s.merge(plaster(o, lay))

    def roof4(s, x0, x1, z0, z1, y, h, col=BRICK, lay="r_tile", over=.4):
        """Toit à quatre pans."""
        x0 -= over; x1 += over; z0 -= over; z1 += over; w, d = x1 - x0, z1 - z0; k = min(w, d) / 2
        a, b = (np.array([x0 + k, y + h, (z0 + z1) / 2]), np.array([x1 - k, y + h, (z0 + z1) / 2])) if w >= d else (np.array([(x0 + x1) / 2, y + h, z0 + k]), np.array([(x0 + x1) / 2, y + h, z1 - k]))
        P = [np.array(q, float) for q in ((x0, y, z1), (x1, y, z1), (x1, y, z0), (x0, y, z0))]
        F4 = ([P[0], P[1], b, a], [P[1], P[2], b], [P[2], P[3], a, b], [P[3], P[0], a]) if w >= d else ([P[0], P[1], b], [P[1], P[2], a, b], [P[2], P[3], a], [P[3], P[0], b, a])
        for f in F4:
            f = np.array(f); n = np.cross(f[1] - f[0], f[2] - f[0]); n = n / np.linalg.norm(n); L = np.linalg.norm(f[1] - f[0]); sl = np.hypot(h, k); u = (f[1] - f[0]) / L; uv = [[np.dot(p - f[0], u) / 3.2, (1 - (p[1] - y) / h) * sl / 3.2] for p in f]
            s.add(f, n if n[1] > 0 else -n, uv, (*col, 230), (F[lay], 0, 0, 0), [0, 2, 1, 0, 3, 2] if len(f) == 4 else [0, 2, 1])


def plaster(o, lay=None):
    """Donne à une géométrie unie la matière enduit des façades : uv d'après la position, hauteur dans l'alpha."""
    v, n, uv, c, k, i = o.arrays(); c = c.copy(); c[:, 3] = np.clip(v[:, 1] / 25, 0, 1) * 255
    h = np.abs(n[:, 0]) > np.abs(n[:, 2]); u = np.where(h, v[:, 2], v[:, 0]); t = np.where(np.abs(n[:, 1]) > .75, v[:, 2], -v[:, 1])
    r = Mesh(); r.add(v, n, np.stack([u, t], -1) / 3.2, c, (F[lay or "blank"], 0, 0, 0), i); return r


def arch(cx, w, spring, y0=0.0, kind="rond"):
    """Contour d'une ouverture : plein cintre, outrepassé (fer à cheval) ou brisé."""
    r = w / 2
    if kind == "fer":
        a = np.linspace(np.pi + .55, -.55, 17); R = r * 1.12; c = spring + R * np.sin(.55); arc = [(cx + R * np.cos(q), c + R * np.sin(q)) for q in a]; return Polygon([(cx - r * .93, y0), (cx - r * .93, spring), *arc, (cx + r * .93, spring), (cx + r * .93, y0)])
    if kind == "brise":
        a = np.linspace(0, 1, 7); L = [(cx - r + w * .5 * np.sin(q * np.pi / 2) ** 1.6, spring + w * .78 * q) for q in a]; return Polygon([(cx - r, y0), *L, *[(2 * cx - x, y) for x, y in L[::-1][1:]], (cx + r, y0)])
    a = np.linspace(np.pi, 0, 13); return Polygon([(cx - r, y0), *[(cx + r * np.cos(q), spring + r * np.sin(q)) for q in a], (cx + r, y0)])


def cut(p, holes):
    return p.difference(unary_union(holes)) if holes else p


def ring(cx, w, spring, e, y0=0.0, kind="rond"):
    """Bandeau autour d'un arc."""
    return arch(cx, w + 2 * e, spring, y0, kind).difference(arch(cx, w, spring, y0 - 1, kind)).intersection(sbox(-999, y0, 999, 999))


def sign(D, name, x, y, z, w, h, rot, pos):
    from props import cell
    o = Mesh(); o.box((x, y, z), (w, h, .02), (255, 255, 255), (1, 0, 0, 0), faces="Z", uv=cell(name)); D.merge(o, rot, pos)


def frame(pts, k):
    """Repère de la façade k d'un rectangle : milieu, angle, largeur, profondeur."""
    a, b = pts[k], pts[(k + 1) % 4]; t = (b - a) / np.hypot(*(b - a)); w = np.hypot(*(b - a)); d = np.hypot(*(pts[(k + 2) % 4] - b)); return (a + b) / 2, float(np.arctan2(t[1], t[0])), w, d


def rect_front(s, to):
    """Rectangle englobant dont la façade avant regarde vers le point « to »."""
    q = np.array(shapely.geometry.polygon.orient(s.poly.minimum_rotated_rectangle, 1).exterior.coords)[:4]; best = None
    for k in range(4):
        a, b = q[k], q[(k + 1) % 4]; m = (a + b) / 2; t = (b - a) / np.hypot(*(b - a)); n = np.array([t[1], -t[0]]); v = np.asarray(to, float) - m; c = float(n @ v / np.hypot(*v))
        if best is None or c > best[0]: best = (c, k)
    return frame(q, best[1])


def place(s, k, o, rot, M, L, C, z=None, solids=()):
    p = g3(o[0], o[1], s.z0 if z is None else z)
    M.merge(k, rot, p); L.merge(k, rot, p)
    ca, sa = np.cos(rot), np.sin(rot); R = np.array([[ca, 0, sa], [0, 1, 0], [-sa, 0, ca]])
    for c, sz in solids:          # collisions : boîtes simples
        m = Mesh(); m.box(c, sz, (0, 0, 0), faces="xXzZY"); v, _, _, _, _, i = m.arrays(); w = v @ R.T + p; C += list(w[i].reshape(-1, 3, 3))
    return p


def steps(k, w, d, n, h, z=0.0, col=STONE):
    for i in range(n): k.solid((0, h * (i + .5) / n - h * .0 - .3, z + d * (1 - (i + .5) / n) / 1.0 / 2 + 0), (w + (n - i) * .5, h / n + .6, d * (1 - i / n)), col, faces="xXZY")


def gare(s, M, D, L, C):
    o, rot, w, d = rect_front(s, (-120, 613)); k = K(); H = w / 2 - .1; hw, hc = 9.6, 14.2
    base = unary_union([sbox(-H, 0, H, hw), sbox(-9.4, 0, 9.4, hc - 1.2), Polygon([(x, hc - 1.2 + 2.4 * np.cos(x / 9.4 * np.pi / 2)) for x in np.linspace(-9.4, 9.4, 15)] + [(9.4, 0), (-9.4, 0)])])
    xs = [q * g for g in (-1, 1) for q in (13.0, 17.6, 22.1) if q + 1.7 < H]; big = arch(0, 11, 5.4); small = [arch(x, 3.3, 4.3) for x in xs]; up = [sbox(x - .8, 7.1, x + .8, 8.5) for x in xs]
    k.plate(cut(base, [big, *small, *up]), 0, .9, CREAM)
    k.plate(ring(0, 11, 5.4, .75), .12, .2, BRICK); [k.plate(ring(x, 3.3, 4.3, .38), .1, .15, BRICK) for x in xs]
    k.wall((-H, -.9), (H, -.9), 0, hc - 1, "glass_a", (round(w / 3.2), 4), WHITE)
    for x in (-2.75, 2.75): k.solid((x, 5.2, -.55), (.22, 10.4, .3), GREEN)
    for y in (3.2, 5.4, 8.1): k.solid((0, y, -.55), (11, .22, .3), GREEN)
    for g in (-1, 1):
        x = 10.2 * g; k.solid((x, 7.9, .25), (2.5, 15.8, 1.7), CREAM); k.solid((x, 12.6, .3), (2.9, .5, 2.1), BRICK); k.solid((x, 15.9, .25), (3.0, .35, 2.2), CREAM); k.spin([(1.75, 16.0), (1.1, 17.1), (.12, 18.6), (0, 18.7)], GREEN, 4, (x, 0, .25))
        k.solid((g * (H + 10.2 + 1.2) / 2, hw + .15, .1), (H - 11.4, .35, .7), BRICK); k.solid((g * (H + 11.4) / 2, 6.35, .05), (H - 11.4, .5, .25), (52, 132, 140))
        k.wall((-H, -d) if g < 0 else (H, -.4), (-H, -.4) if g < 0 else (H, -d), 0, hw, "col_closed", (round(d / 3.2), 2), CREAM, 1)
    k.wall((H, -d), (-H, -d), 0, hw, "col_closed", (round(w / 3.2), 2), CREAM, 1)
    k.roof4(-H + .8, H - .8, -d + .8, -.8, hw - .1, 3.6, (120, 150, 140), "r_metal", 0); k.solid((0, 1.2, 1.2), (12, .12, 2.6), GREEN); k.solid((0, 4.0, 1.4), (12.4, .18, 3.0), GREEN, "xXyYZ")
    p = place(s, k, o, rot, M, L, C, solids=[((0, 7, -d / 2), (w, 14, d))]); sign(D, "t_gare", 0, 12.35, .06, 10.5, 1.3, rot, p)


def mairie(s, M, D, L, C):
    q = np.array(shapely.geometry.polygon.orient(s.poly.minimum_rotated_rectangle, 1).exterior.coords)[:4]; o, rot, w, d = rect_front(s, (-28, 250)); k = K(); H = w / 2; h1, h2 = 5.2, 11.4
    for g in (0, 1, 2, 3):          # quatre façades : rez-de-chaussée à refends, étage noble
        a, b = [((-H, 0), (H, 0)), ((H, 0), (H, -d)), ((H, -d), (-H, -d)), ((-H, -d), (-H, 0))][g]; L_ = np.hypot(b[0] - a[0], b[1] - a[1]); n = round(L_ / 3.6)
        k.wall(a, b, -1, .2, "plinth", (n, 1), STONE); k.wall(a, b, .2, h1, "g_col_door" if g == 0 else "col_closed", (n, 1), WHITE, 8); k.wall(a, b, h1 + .3, h2, "col_open", (n, 1), WHITE, 8)
        m = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2); r = [0, np.pi / 2, 0, np.pi / 2][g]
        k.solid((m[0], h1 + .1, m[1]), (L_ + .7, .45, .7), WHITE, rot=r, faces="xXzZyY"); k.solid((m[0], h2 + .15, m[1]), (L_ + 1.1, .6, 1.1), WHITE, rot=r, faces="xXzZyY"); k.solid((m[0], h2 + .95, m[1]), (L_ + .1, 1.0, .3), WHITE, rot=r)
    k.solid((0, h2 + .2, -d / 2), (w - .4, .3, d - .4), STONE, "Y")
    pw = 13.0; k.solid((0, h1 - .1, 2.0), (pw, .5, 4.2), WHITE, "xXzZyY"); k.plate(cut(sbox(-pw / 2, 0, pw / 2, h1 - .3), [arch(x, 2.7, 2.6) for x in (-4.2, 0, 4.2)]), 4.0, .7, WHITE, True)
    for x in (-5.8, -2.1, 2.1, 5.8): k.column(x, 3.4, h1 + .1, h2 - .1, .42)
    k.solid((0, h2 + .35, 2.0), (pw + .8, .9, 4.6), WHITE, "xXzZyY"); T = Polygon([(-pw / 2 - .4, h2 + .8), (pw / 2 + .4, h2 + .8), (0, h2 + 3.9)]); k.plate(T, 4.0, 4.2, WHITE); k.plate(T.difference(T.buffer(-.42)), 4.3, .3, WHITE)
    y, e = h2 + 2.22, .85; c = Mesh(); c.tube((0, y, 4.0), (0, y, 4.10), e, e, (70, 62, 54), sides=20); c.tube((0, y, 4.0), (0, y, 4.13), .87 * e, .87 * e, (255, 253, 246), sides=20); k.merge(plaster(c))      # horloge : cercle de bronze, cadran clair
    clock = Mesh(); clock.tube((0, y, 4.1), (0, y, 4.15), .87 * e, .87 * e, (246, 243, 232), sides=20); ray = lambda a, r0, r1, t: clock.tube((e * r0 * np.sin(a), y + e * r0 * np.cos(a), 4.17), (e * r1 * np.sin(a), y + e * r1 * np.cos(a), 4.17), t, t * .8, (34, 32, 36), sides=4, caps=False)
    [ray(q * np.pi / 6, .60 if q % 3 == 0 else .68, .78, .035 if q % 3 == 0 else .022) for q in range(12)]; ray(-np.radians(55), -.08, .42, .05); ray(np.radians(60), -.1, .64, .034)
    for x in (-pw / 2 + .5, pw / 2 - .5): k.solid((x, h1 + .75, 4.0), (.3, 1.0, .3), WHITE)
    k.solid((0, h1 + .6, 4.05), (pw, 1.1, .16), WHITE); steps(k, pw + 1, 3.4, 5, .9, 4.0)
    p = place(s, k, o, rot, M, L, C, solids=[((0, 6, -d / 2), (w, 13, d)), ((-6.1, 3, 3.6), (.9, 6, .9)), ((6.1, 3, 3.6), (.9, 6, .9)), ((-2.1, 3, 3.6), (.8, 6, .8)), ((2.1, 3, 3.6), (.8, 6, .8))]); D.merge(clock, rot, p); flag(D, (0, h2 + 1.2, -2), 9.5, rot, p); sign(D, "t_mairie", 0, h2 + .42, 4.33, 8.6, .62, rot, p)


def flag(D, at, h, rot, pos):
    """Drapeau national : vert, or, rouge, étoile verte."""
    o = Mesh(); x, y, z = at; o.tube((x, y, z), (x, y + h, z), .07, .045, (214, 214, 210), sides=6, caps=False)
    for i, c in enumerate(((0, 133, 63), (253, 239, 66), (227, 27, 35))):
        a = x + .08 + i * .95
        for f in "zZ": o.box((a + .47, y + h - .95, z), (.95, 1.8, .015), c, (3, 0, 0, 0), faces=f)
    t = np.linspace(0, 2 * np.pi, 11)[:-1] + np.pi / 2; r = np.where(np.arange(10) % 2, .13, .34); P = np.array([[x + 1.5, y + h - .95, 0]] + [[x + 1.5 + a * np.cos(b), y + h - .95 + a * np.sin(b), 0] for a, b in zip(r, t)]); i = np.array([[0, j + 2 if j < 9 else 1, j + 1] for j in range(10)])
    for dz, ix in ((.02, i), (-.02, i[:, ::-1])): o.add(P + [0, 0, z + dz], (0, 0, np.sign(dz)), [0, 0], (0, 133, 63, 255), (3, 0, 0, 0), ix)
    D.merge(o, rot, pos)


def chambre(s, M, D, L, C):
    o, rot, w, d = rect_front(s, (-20, 105)); k = K(); H = w / 2; h1, h2 = 1.4, 11.8
    for a, b, f in (((-H, 0), (H, 0), 1), ((H, 0), (H, -d), 0), ((H, -d), (-H, -d), 0), ((-H, -d), (-H, 0), 0)):
        n = round(np.hypot(b[0] - a[0], b[1] - a[1]) / 3.5); k.wall(a, b, -1, h1, "plinth", (n, 1), STONE); k.wall(a, b, h1, h1 + 5.4, "col_closed", (n, 1), CREAM, 2); k.wall(a, b, h1 + 5.4, h2, "col_open", (n, 1), CREAM, 2); m = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2); r = np.arctan2(-(b[1] - a[1]), b[0] - a[0]); L_ = np.hypot(b[0] - a[0], b[1] - a[1]); k.solid((m[0], h2 + .25, m[1]), (L_ + 1.4, .8, 1.4), CREAM, "xXzZyY", r); k.solid((m[0], h2 + 1.2, m[1]), (L_, 1.2, .35), CREAM, rot=r)
    k.solid((0, h2 + .3, -d / 2), (w - .5, .3, d - .5), STONE, "Y"); pw = 19.0; k.solid((0, h1 / 2 - .3, 2.3), (pw, h1 + .6, 4.6), STONE, "xXZY")
    for x in np.linspace(-pw / 2 + 1, pw / 2 - 1, 6): k.column(x, 3.7, h1, h2 - .2, .62, CREAM, 12)
    k.solid((0, h2 + .5, 2.3), (pw + .6, 1.4, 4.9), CREAM, "xXzZyY"); T = Polygon([(-pw / 2 - .8, h2 + 1.2), (pw / 2 + .8, h2 + 1.2), (0, h2 + 5.2)]); k.plate(T, 4.5, 5.0, CREAM); k.plate(T.difference(T.buffer(-.5)), 4.85, .4, WHITE); steps(k, pw - 2, 3.6, 6, h1, 4.6)
    p = place(s, k, o, rot, M, L, C, solids=[((0, 6.5, -d / 2), (w, 14, d)), ((0, h1 / 2 - .5, 2.3), (pw, h1 + 1, 4.6))] + [((float(x), 6, 3.7), (1.1, 12, 1.1)) for x in np.linspace(-pw / 2 + 1, pw / 2 - 1, 6)] + [((0, h1 * (i + .5) / 6 - .5, 4.6 + 1.8 * (1 - i / 6)), (pw - 2, h1 / 6 + 1, 3.6 * (1 - i / 6))) for i in range(6)]); sign(D, "t_chambre", 0, h2 + .5, 4.78, 13.0, .85, rot, p); flag(D, (0, h2 + 5.0, 1.5), 5.5, rot, p)


def blocks(C, rot, p, *boxes, faces="xXzZ"):
    """Collisions en boîtes (centre, taille), dans le repère d'un pan."""
    for c, sz in boxes:
        m = Mesh(); m.box(c, sz, (0, 0, 0), faces=faces, rot=0); o = Mesh(); o.merge(m, rot, p); v, _, _, _, _, i = o.arrays(); C += list(v[i].reshape(-1, 3, 3))


def kermel(s, M, D, L, C):
    """Halle ronde, ouverte : quatre portes sur perron, deux allées circulaires. Intérieur : interprétation."""
    c = HA.KC; R, n, w, ap = HA.R, HA.N, HA.W, HA.AP; k, h = K(), K(); hw = 7.2; ang = HA.ANG; z = HA.FLOOR; p = g3(c[0], c[1], z); wi = 2 * (ap - .56) * np.tan(ang); IN = (216, 206, 180)
    for i in range(n):
        a = i * 2 * np.pi / n; o, q = K(), K(); door = i in HA.DOORS; at = (ap * np.sin(a), 0, ap * np.cos(a)); pw = p + np.array(at, "f4")
        o.solid((0, -1.2, -.12), (w + .12, 2.5, .5), (176, 166, 148))      # soubassement : le terrain descend sous la rotonde
        if door:
            o.solid((0, -1.2, .7), (w + 1.0, 2.44, 2.2), (176, 166, 148)); pl = cut(unary_union([sbox(-w / 2, 0, w / 2, 9.4), Polygon([(-w / 2, 9.4), (0, 11.6), (w / 2, 9.4)])]), [arch(0, 4.4, 4.0, kind="fer")]); o.plate(pl, 1.4, 1.4, CREAM); o.plate(ring(0, 4.4, 4.0, .55, kind="fer"), 1.55, .2, BRICK); o.solid((0, 9.4, 1.0), (w + .6, .4, 1.6), BRICK); q.plate(pl, 0, .02, IN, back=True)
            for g in (-1, 1): o.solid((g * (w / 2 - .1), 5.2, .6), (.9, 10.4, 2.4), CREAM); o.spin([(.62, 10.4), (.4, 11.0), (.08, 12.2), (0, 12.3)], GREEN, 6, (g * (w / 2 - .1), 0, .8))
            m, run, dz = HA.stairs(i); e = 1.8; W2 = HA.WIDE / 2; H = dz / m
            for j in range(m - 1): o.solid((0, -H * (j + 1) - .6, e + HA.TREAD * (j + .5)), (HA.WIDE, 1.2, HA.TREAD), (188, 180, 164), "xXZY")
            blocks(C, a, pw, ((0, -1.2, .7), (w + 1.0, 2.44, 2.2)), faces="xXZY"); blocks(C, a, pw, *[((g * (1.95 + w / 2 + .2) / 2, 4, .5), (w / 2 + .2 - 1.95, 9, 2.3)) for g in (-1, 1)])
            f = e + run + .3; V = np.array([[-W2, .02, e - .05], [W2, .02, e - .05], [W2, -dz, f], [-W2, -dz, f], [-W2, -dz - .6, e], [W2, -dz - .6, e]], "f4"); t = Mesh(); t.add(V, (0, 1, 0), [0, 0], (0, 0, 0, 0), (0, 0, 0, 0), [0, 1, 2, 0, 2, 3, 0, 3, 4, 1, 5, 2]); u = Mesh(); u.merge(t, a, pw); v, _, _, _, _, ix = u.arrays(); C += list(v[ix].reshape(-1, 3, 3))
        else:
            hs = [arch(x, 2.0, 2.7, kind="fer") for x in (-2.9, 0, 2.9)]; o.plate(cut(sbox(-w / 2, 0, w / 2, hw), hs), 0, .5, CREAM)
            for x in (-2.9, 0, 2.9): o.plate(ring(x, 2.0, 2.7, .3, kind="fer"), .08, .12, BRICK)
            o.solid((0, 5.5, .03), (w, .35, .12), BRICK); o.solid((0, hw + .1, .1), (w + .2, .4, .8), CREAM); o.wall((-w / 2, -.5), (w / 2, -.5), 0, hw, "claustra_diamond", (3, 2), IN) if i % 2 else o.wall((-w / 2, -.5), (w / 2, -.5), 0, hw, "g_epicerie" if i % 4 == 2 else "claustra_circle", (3, 1) if i % 4 == 2 else (3, 2), IN)
            for x in np.linspace(-w / 2, w / 2, 8)[:-1]: o.solid((x + w / 14, hw + .55, .1), (w / 14, .5, .3), CREAM)
            q.wall((wi / 2, -.56), (-wi / 2, -.56), 0, 2.0, "blank", None, IN); q.wall((wi / 2, -.56), (-wi / 2, -.56), 2.0, hw, "claustra_diamond" if i % 2 else "claustra_circle", (3, 2), IN); q.solid((0, 2.0, -.6), (wi, .16, .14), BRICK, "zYy")
            blocks(C, a, pw, ((0, 3.5, -.25), (w + .2, 10, 1.0)))
        k.merge(o, a, at); h.merge(q, a, at)
    k.spin([(R - .3, hw - .1), (12.9, 11.66)], (132, 150, 138), n * 2, lay="r_metal"); k.spin([(13.0, 11.3), (13.0, 14.25)], CREAM, n * 2, lay="claustra_grid"); k.spin([(14.0, 14.1), (13.9, 14.3), (5.0, 17.6)], (132, 150, 138), n * 2, lay="r_metal"); k.spin([(4.9, 17.4), (4.9, 19.4), (5.6, 19.4), (5.5, 19.6), (.25, 22.4), (.1, 24.2), (0, 24.3)], GREEN, 16)
    # intérieur : sol, dessous des toits, lanterneau, colonnes de fonte, lampes
    h.spin([(ap - .1, .02), (12, .02), (.01, .02)], (214, 196, 166), n * 2, lay="r_flat"); h.spin([(13.1, 11.4), (R - .5, hw - .25)], (150, 158, 146), n * 2, lay="r_metal"); h.spin([(13.0, 14.1), (13.0, 11.3)], IN, n * 2, lay="claustra_grid"); h.spin([(4.9, 17.3), (13.6, 14.05)], (150, 158, 146), n * 2, lay="r_metal"); h.spin([(4.9, 19.4), (4.9, 17.3)], IN, 16, lay="claustra_grid"); h.spin([(.01, 19.5), (5.0, 19.4)], GREEN, 16)
    for i in range(n):
        a = (i + .5) * 2 * np.pi / n; x, y = HA.POST * np.sin(a), HA.POST * np.cos(a); h.spin([(.26, 0), (.26, .5), (.12, .7), (.1, 9.6), (.3, 10.6), (.3, 11.5)], GREEN, 6, (x, 0, y))
        a = i * 2 * np.pi / n; x, y = HA.BULB * np.sin(a), HA.BULB * np.cos(a)
        if i % 2 == 0: D.tube(p + [x, 5.9, y], p + [x, 9.6, y], .015, .015, (40, 40, 42), sides=3, caps=False); D.lathe([(.34, 5.62), (.06, 5.95)], (52, 74, 66), sides=8, at=p + [x, 0, y]); D.box(p + [x, 5.6, y], (.2, .1, .2), (255, 236, 190), (2, 0, 0, 0))
    F_ = Mesh(); F_.lathe([(ap + .1, 0), (.01, 0)], (0, 0, 0), sides=n); o = Mesh(); o.merge(F_, 0, p); v, _, _, _, _, ix = o.arrays(); C += list(v[ix].reshape(-1, 3, 3))
    h.k = [np.column_stack([np.concatenate(h.k)[:, :3], np.full(h.count, 255)]).astype("u1")]          # drapeau « intérieur » lu par facade.gdshader
    for m in (M, L): m.merge(k, 0, p); m.merge(h, 0, p)
    for q in (0, 1, 2, 3): sign(D, "t_kermel", 0, 8.35, ap + 1.45, 6.6, .95, q * np.pi / 2, p)


def cathedrale(s, M, D, L, C):
    o, rot, w, d = rect_front(s, (-600, -330)); k = K(); W = (248, 240, 218); hn = 11.5; tw = 7.4
    # nef et bas-côtés
    for g in (-1, 1): a, b = ((-13.5, -40), (-13.5, -5)) if g < 0 else ((13.5, -5), (13.5, -40)); k.wall(a, b, -1, hn, "col_closed", (9, 2), W, 7); k.solid((g * 13.5, hn + .2, -22.5), (.9, .7, 35.6), W)
    k.solid((0, hn, -22.5), (27, .3, 35), STONE, "Y")
    k.spin([(13.5, 0), (13.5, hn), (14.0, hn), (14.0, hn + .5), (0, hn + .6)], W, 20, (0, 0, -40))
    # tambour et coupole
    k.spin([(9.6, hn), (9.6, 16.4), (10.1, 16.4), (10.1, 16.9)], W, 24, (0, 0, -24), "claustra_circle"); k.spin([(9.9, 16.8), (9.6, 18.6), (8.6, 20.6), (6.8, 22.4), (4.2, 23.7), (1.4, 24.3), (.9, 24.4), (.9, 25.6), (1.2, 25.7), (.3, 26.9), (0, 27.0)], (236, 226, 200), 24, (0, 0, -24))
    k.solid((0, 28.0, -24), (.16, 2.2, .16), (196, 160, 60)); k.solid((0, 28.4, -24), (1.0, .16, .16), (196, 160, 60))
    for g in range(4): a = g * np.pi / 2 + np.pi / 4; k.solid((np.cos(a) * 10.6, 14.4, -24 + np.sin(a) * 10.6), (2.0, 6, 2.0), W); k.spin([(1.3, 17.3), (.8, 18.4), (.1, 20.0), (0, 20.1)], (236, 226, 200), 8, (np.cos(a) * 10.6, 0, -24 + np.sin(a) * 10.6))
    # façade et deux tours
    mid = unary_union([sbox(-9.4, 0, 9.4, 14.2), Polygon([(-9.4, 14.2), (-5, 16), (5, 16), (9.4, 14.2)])]); k.plate(cut(mid, [arch(0, 4.2, 5.6, kind="brise"), arch(-6.1, 2.4, 3.6, kind="brise"), arch(6.1, 2.4, 3.6, kind="brise")]), -.6, 1.2, W); k.wall((-9.4, -1.9), (9.4, -1.9), 0, 13, "door_wood", (5, 3), (180, 150, 120), 2); k.plate(ring(0, 4.2, 5.6, .5, kind="brise"), -.45, .2, OCHRE); k.solid((0, 7, -4), (18.8, 14, 4), W, "Y")
    for x in (-3.7, -2.9, 2.9, 3.7): k.column(x, -.1, 7.6, 13.6, .34, (214, 184, 140), 8)
    for g in (-1, 1):
        x = 13.1 * g; k.solid((x, 9, -3.4), (tw, 20, tw), W); k.solid((x, 19.2, -3.4), (tw + .7, .5, tw + .7), W, "xXzZyY"); k.solid((x, 21.9, -3.4), (tw - 1.6, 5.2, tw - 1.6), W); k.spin([(4.35, 24.4), (4.35, 24.8), (2.6, 26.4), (1.1, 29.4), (.12, 31.6), (0, 31.8)], (236, 226, 200), 4, (x, 0, -3.4))
        for y in (3.6, 8.4, 13.2): k.solid((x, y, .33), (1.0, 3.0, .1), (60, 62, 74), "ZxXyY")
        for q in (-1, 0, 1): k.solid((x + q * 1.35, 21.9, -.62), (.75, 3.4, .1), (52, 54, 66), "ZxXyY")
        for q in (-1, 1): k.solid((x + q * (tw / 2 - .35), 9.6, .25), (.7, 19.0, .5), (240, 228, 200))
    steps(k, 24, 5.0, 6, 1.2, -.6) if False else None
    p = place(s, k, o, rot, M, L, C, solids=[((0, 7, -26), (27.5, 14, 44)), ((-13.1, 10, -3.4), (tw, 20, tw)), ((13.1, 10, -3.4), (tw, 20, tw)), ((0, 7, -2.4), (19, 14, 2.4))]); sign(D, "t_cathedrale", 0, 14.8, -.52, 7.4, .72, rot, p)


SANDAGA = dict(c=(-641.0, 84.0), w=44.0, d=30.0, rot=np.radians(-1.0))


def sandaga(s, M, D, L, C):
    """Halle d'allure néo-soudanaise : évoque l'ancien bâtiment. L'état actuel du chantier n'a pas pu être vérifié."""
    k = K(); w, d = SANDAGA["w"], SANDAGA["d"]; H = w / 2; O = (208, 150, 98); h = 8.6; E = (184, 122, 76)
    for g, (a, b) in enumerate((((-H, d / 2), (H, d / 2)), ((H, d / 2), (H, -d / 2)), ((H, -d / 2), (-H, -d / 2)), ((-H, -d / 2), (-H, d / 2)))):
        L_ = np.hypot(b[0] - a[0], b[1] - a[1]); r = np.arctan2(-(b[1] - a[1]), b[0] - a[0]); m = np.array([(a[0] + b[0]) / 2, 0, (a[1] + b[1]) / 2]); o = K(); n = int(L_ // 4.8); st = L_ / n; hs = [arch((i + .5) * st - L_ / 2, 2.7, 2.5, kind="brise") for i in range(n)]; up = [arch((i + .5) * st - L_ / 2, 1.3, 6.0, 5.4, "brise") for i in range(n)]
        o.plate(cut(sbox(-L_ / 2, 0, L_ / 2, h), hs + up), 0, .7, O); o.wall((-L_ / 2, -.7), (L_ / 2, -.7), 0, 5, ["g_tissus", "g_epicerie", "g_boutique", "g_phone"][g], (n, 1), O, 2); o.wall((-L_ / 2, -.72), (L_ / 2, -.72), 5, h, "claustra_diamond", (n * 2, 1), O)
        for i in range(n + 1): x = i * st - L_ / 2; o.solid((x, h / 2 + .6, .2), (.95, h + 1.2, 1.0), O); o.spin([(.5, h + 1.2), (.36, h + 1.9), (.12, h + 2.7), (0, h + 2.75)], O, 6, (x, 0, .2))
        for i in range(n * 3): x = (i + .5) * L_ / n / 3 - L_ / 2; o.tube((x, h - .8, 0), (x, h - .8, .55), .07, .06, (96, 66, 44), sides=5)
        o.solid((0, 5.05, .05), (L_, .3, .3), E); k.merge(o, r, m)
    k.solid((0, h - .2, 0), (w - 1, .3, d - 1), STONE, "Y")
    for x in (-9, 9):
        k.solid((x, h + 2.6, 0), (6, 6, 6), O); k.spin([(4.3, h + 5.6), (3.2, h + 7.0), (1.3, h + 9.2), (.1, h + 10.6), (0, h + 10.7)], O, 4, (x, 0, 0))
        for i in range(4): k.solid((x + (2.8 if i % 2 else -2.8), h + 6.2, 2.8 if i < 2 else -2.8), (.7, 1.6, .7), O)
    z = float(height(*SANDAGA["c"])) + .25; p = place(s, k, SANDAGA["c"], SANDAGA["rot"], M, L, C, z, [((0, 5, 0), (w, 10, d))])
    sign(D, "t_sandaga", 0, 7.6, d / 2 + .75, 9, 1.05, SANDAGA["rot"], p); sign(D, "t_sandaga", 0, 7.6, d / 2 + .75, 9, 1.05, SANDAGA["rot"] + np.pi, p)


# ---------- monument « Demba et Dupont » ----------
# Emplacement : lieu « Le Monument Demba et Dupont » des données Overture, au centre du rond-point de la place du Tirailleur.
# Œuvre de Paul Ducuing (1867-1949), 1923. Pose, socle et orientation : interprétation, aucune cote n'a pu être vérifiée.
MONUMENT = (-120.5, 613.0)
CLEAR = [(*MONUMENT, 8.6)]          # pas d'arbre ni d'étal contre le socle


def monument(M, D, L, C):
    x, y = MONUMENT; z = float(height(x, y)) + .12; f = np.load(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data", "monument.npz")); rot = np.arctan2(650 - y, -140 - x) + np.pi / 2
    k = K(); st = (214, 204, 184)
    for w, d, y0, y1, c in ((5.6, 5.0, -.9, .16, STONE), (4.7, 4.1, .16, .34, STONE), (3.8, 3.2, .34, .52, STONE), (2.75, 2.05, .52, .95, st), (2.35, 1.65, .95, 2.75, st), (2.62, 1.92, 2.75, 2.95, st), (2.45, 1.75, 2.95, 3.05, st)):
        k.solid((0, (y0 + y1) / 2, 0), (w, y1 - y0, d), c, "xXzZY")
    for sx, sz, w, d in ((0, .84, 1.5, .05), (0, -.84, 1.5, .05), (1.19, 0, .05, 1.0), (-1.19, 0, .05, 1.0)): k.solid((sx, 1.85, sz), (w, 1.1, d), (74, 66, 46), "xXzZY")
    p = g3(x, y, z); M.merge(k, rot, p); L.merge(k, rot, p)
    for T, q in ((D, "n"), (L, "f")):
        v, n, t, ao, mat = (f[q + a] for a in "vntom"); up = np.clip(n[:, 1], 0, 1)[:, None]; a = np.clip(ao, .25, 1.1)[:, None]
        col = np.array([[74, 58, 34]]) * (.30 + .70 * a) * (1 - .30 * up) + np.array([[70, 104, 88]]) * .30 * up * a; m = Mesh(); m.add(v, n, [0, 0], np.column_stack([np.clip(col, 0, 255), np.full(len(v), 60)]).astype("u1"), (6, 0, 0, 0) if q == "n" else (F["blank"], 0, 0, 0), t[:, ::-1])
        T.merge(m, rot, p + np.array([0, 3.05, 0], "f4"), 1.42)
    for c, sz in (((0, -.2, 0), (5.6, .72, 5.0)), ((0, .1, 0), (4.7, .48, 4.1)), ((0, .2, 0), (3.8, .64, 3.2)), ((0, 2.8, 0), (2.6, 5.6, 1.9))):
        m = Mesh(); m.box(c, sz, (0, 0, 0), faces="xXzZY", rot=rot); v, _, _, _, _, i = m.arrays(); w = v + p; C += list(w[i].reshape(-1, 3, 3))


def palais(s, M, D, L, C):
    """Palais de la République : corps blanc à colonnade sur perron, ailes en retrait, drapeau. Interprétation."""
    o, rot, w, d = rect_front(s, (-114, -440)); k = K(); W = (250, 248, 242); G = (226, 220, 206); w, d = max(w, 30), min(d, 34); h = 14.5; f = 22.0
    k.solid((0, .1, -d / 2), (w + 2, 2.6, d + 2), STONE)                                     # soubassement
    for a, b in (((w / 2, -3.0), (w / 2, -d)), ((w / 2, -d), (-w / 2, -d)), ((-w / 2, -d), (-w / 2, -3.0))): k.wall(a, b, 1.3, h, "shut_closed", (max(3, int(np.hypot(b[0] - a[0], b[1] - a[1]) // 4)), 3), W)
    for g in (-1, 1):                                                                       # ailes : arcades au rez, persiennes à l'étage
        x0, x1 = sorted((g * f / 2, g * w / 2)); u = x1 - x0; n = max(2, int(u // 4)); st = u / n
        k.wall((x0, -4.6), (x1, -4.6), 1.3, 6.6, "g_col_door", (n, 1), W); k.wall((x0, -3.0), (x1, -3.0), 6.6, h, "shut_closed", (n, 2), W); k.solid(((x0 + x1) / 2, 6.5, -3.8), (u, .4, 1.8), W, "ZyY"); p = cut(sbox(x0, 1.3, x1, 6.6), [arch(x0 + (i + .5) * st, 2.7, 4.3, 1.3) for i in range(n)]); k.plate(p, -3.0, .5, W)
    k.wall((-f / 2, -5.2), (f / 2, -5.2), 1.3, h, "col_open", (6, 2), W); k.solid((0, h + .9, -2.4), (f + 2.2, 2.4, 7.2), W, "xXzZYy"); k.solid((0, h + 2.3, -2.4), (f + 3.2, .5, 8.2), G, "xXzZYy")      # portique central
    for g in (-1, 1): k.solid((g * f / 2, 8, -3), (.8, 13.5, 5), W)
    for i in range(8): k.column((i - 3.5) * f / 7.6, .2, 1.3, h - .2, .58, W, 12)
    k.solid((0, h + .35, -d / 2 - 1.5), (w + 1.2, .9, d - 2), W); k.solid((0, h + 2.4, -d / 2 - 4), (w * .5, 3.4, d * .45), W); k.solid((0, 7.6, -3.4), (f, .4, 3.4), W, "ZyY")
    for i in range(int(w // 2.4)): k.solid((-w / 2 + (i + .5) * w / int(w // 2.4), h + 1.3, -3.2), (1.5, .8, .35), W)
    for i in range(8): k.solid((0, 1.2 - i * .17 - .1, 2.2 + i * .42), (f + i * .5, .2, .9), G, "xXZY")
    k.tube((0, h + 4, -6), (0, h + 13, -6), .09, .05, (210, 212, 214), sides=6)
    p = place(s, k, o, rot, M, L, C, solids=[((0, 7, -d / 2 - 2.6), (w, 15, d - 5)), ((0, .1, -d / 2), (w + 2, 2.6, d + 2)), ((0, .0, 3.2), (f + 2, 1.3, 2.4))]); flag(D, (0, h + 12.6, -6), 2.0, rot, p)


BUILD = dict(palais=palais, gare=gare, mairie=mairie, chambre=chambre, kermel=kermel, cathedrale=cathedrale, sandaga=sandaga)
EXTRA = {Bd.tile_of(*MONUMENT): [monument]}
