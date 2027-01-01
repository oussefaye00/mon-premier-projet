"""Étape 5 : bâtiments. Chaque façade est découpée en modules (une fenêtre, une vitrine, une porte...)."""
import pickle
import numpy as np, shapely, mapbox_earcut as earcut
from rasterio.features import rasterize
from rasterio.transform import from_origin
from shapely.geometry import Polygon, Point, LineString, box
from scipy import ndimage as nd
from common import *
from relief import T, height, normal
from meshkit import Mesh, g3
from facade_layers import F, WALLS, ACCENTS

Z = pickle.load(open(f"{OUT}/zone.pkl", "rb"))
PL = pickle.load(open(f"{OUT}/plan.pkl", "rb"))


# ---------- cartes de repérage (0,5 m) : numéro de bâtiment et nature du sol ----------
RES = 0.5
MX0, MY0, MX1, MY1 = ZONE[0] - 96, ZONE[1] - 96, ZONE[2] + 96, ZONE[3] + 96
MW, MH = int((MX1 - MX0) / RES), int((MY1 - MY0) / RES)
TR = from_origin(MX0, MY1, RES, RES)
ALL = Z["buildings"]
near_i = [k for k, b in enumerate(ALL) if b["poly"].intersects(box(MX0, MY0, MX1, MY1))]
# à Sandaga, la donnée ouverte couvre toute la parcelle : seule la halle est bâtie, le reste est une place de marché
HALL = box(-664, 68, -618, 100)
BID = rasterize(((HALL if ALL[k].get("name") == "Marché Sandaga" else ALL[k]["poly"], k + 1) for k in near_i), out_shape=(MH, MW), transform=TR, fill=0, dtype="int32")
PUB = rasterize([(PL[k], v) for k, v in (("yard", 5), ("quay", 6), ("walk", 2), ("plaza", 3), ("lawn", 4), ("curb", 2), ("road", 1), ("serv", 7)) if not PL[k].is_empty], out_shape=(MH, MW), transform=TR, fill=0, dtype="uint8")


def look(a, x, y):
    c = np.clip(((np.asarray(x) - MX0) / RES).astype(int), 0, MW - 1)
    r = np.clip(((MY1 - np.asarray(y)) / RES).astype(int), 0, MH - 1)
    return a[r, c]


LANDMARKS = {"Gare de Dakar": "gare", "Hôtel de Ville de Dakar": "mairie", "Chambre de Commerce, d'Industrie et d'Agriculture de Dakar": "chambre",
             "Cathédrale du Souvenir africain": "cathedrale", "Marché Sandaga": "sandaga"}
KERMEL = (307.0, 116.0)

SHOP_CAT = {"g_tissus": ("fashion", "arts_crafts", "apparel", "flowers"), "g_phone": ("electronics", "printing", "books", "media"), "g_resto": ("restaurant", "eatery", "cafe", "coffee", "fast_food", "bar"),
            "g_pharma": ("pharmacy",), "g_epicerie": ("food_and_beverage", "warehouse", "grocery"), "g_vitrine": ("shopping", "beauty", "personal_care", "department", "hotel", "travel", "gallery"),
            "g_office": ("bank", "financial", "government", "professional", "real_estate", "corporate", "b2b", "embassy", "health", "clinic")}
PLXY = np.array([(p["x"], p["y"]) for p in Z["places"]])


def shop_of(cat):
    for k, w in SHOP_CAT.items():
        if isinstance(cat, str) and any(x in cat for x in w):
            return k
    return None


PLK = [shop_of(p["cat"]) for p in Z["places"]]
_w = np.array([w for _, w in WALLS], float); _w /= _w.sum()

STY = {
    "pop": dict(win=["naco", "slide", "shut_closed", "grille", "slide_grille"], hg=3.7, hf=3.05, para=0.75),
    "apt": dict(win=["slide", "slide_grille", "shut_open", "shut_mix"], hg=3.9, hf=3.1, para=0.95),
    "modern": dict(win=["shut_mix", "shut_closed", "brise_v", "brise_egg", "brise_h"], hg=4.1, hf=3.15, para=0.9),
    "colonial": dict(win=["col_closed", "col_open"], hg=4.2, hf=3.7, para=0.7),
    "office": dict(win=["ribbon", "acp", "slide"], hg=4.3, hf=3.4, para=1.0),
    "glass": dict(win=["glass_a", "glass_b"], hg=4.6, hf=3.5, para=1.2),
    "hangar": dict(win=["corrugated"], hg=4.2, hf=3.4, para=0.0),
    "raw": dict(win=["block_open"], hg=3.7, hf=3.05, para=0.6),
}


def classify(b, r):
    p = b["poly"]; a = p.area; f = b["floors"]
    c = p.representative_point()
    if int(look(PUB, c.x, c.y)) == 6 or PL["quay"].distance(c) < 1.0:
        return "hangar" if a > 160 else "pop"
    mrr = p.minimum_rotated_rectangle.area
    rect = a / max(mrr, 1)
    if f >= 9:
        return str(r.choice(["glass", "office", "modern", "apt"], p=[.28, .27, .27, .18]))
    if f >= 4:
        return str(r.choice(["modern", "apt", "office"], p=[.42, .44, .14]))
    if a > 500 and f <= 2 and r.random() < .3:
        return "hangar"
    if f >= 2:
        if rect > .85 and 90 < a < 700 and r.random() < .42:
            return "colonial"
        return str(r.choice(["apt", "modern", "pop", "raw"], p=[.40, .22, .33, .05]))
    if rect > .85 and 90 < a < 600 and r.random() < .30:
        return "colonial"
    return str(r.choice(["pop", "apt", "raw"], p=[.8, .15, .05]))


def tri(pts):
    v = np.asarray(pts, float)
    i = earcut.triangulate_float64(v, np.array([len(v)], "u4")).reshape(-1, 3)
    a, b, c = v[i[:, 0]], v[i[:, 1]], v[i[:, 2]]
    s = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0])
    i = i[np.abs(s) > 1e-6]; s = s[np.abs(s) > 1e-6]
    i[s > 0] = i[s > 0][:, ::-1]
    return i


class B:
    """Un bâtiment prêt à être dessiné."""

    def __init__(s, k):
        b = ALL[k]
        s.k = k; s.b = b
        c = b["poly"].centroid
        s.r = r = rng("b", round(c.x * 2), round(c.y * 2))
        s.cx, s.cy = c.x, c.y
        s.poly = b["poly"]
        s.pts = np.array(s.poly.exterior.coords)[:-1]
        s.style = classify(b, r)
        st = STY[s.style]
        s.floors = b["floors"]
        s.landmark = LANDMARKS.get(b["name"])
        if np.hypot(c.x - KERMEL[0], c.y - KERMEL[1]) < 14 and s.poly.area > 700:
            s.landmark = "kermel"
        if np.hypot(c.x + 103, c.y + 568) < 14 and s.poly.area > 1200:
            s.landmark = "palais"
        s.hg, s.hf = st["hg"], st["hf"]
        s.para = st["para"] * float(r.uniform(.75, 1.25))
        per = shapely.segmentize(s.poly.exterior, 4.0)
        q = np.array(per.coords)
        h = height(q[:, 0], q[:, 1])
        s.zmin = float(h.min()) - 0.5
        # niveau du rez-de-chaussée : le trottoir le plus haut côté rue
        n = q[1:] - q[:-1]
        L = np.hypot(n[:, 0], n[:, 1]) + 1e-9
        o = np.stack([n[:, 1] / L, -n[:, 0] / L], -1)
        m = (q[1:] + q[:-1]) / 2 + o * 1.6
        pub = np.isin(look(PUB, m[:, 0], m[:, 1]), (1, 2, 3, 4, 7)) & (look(BID, m[:, 0], m[:, 1]) == 0)
        s.onstreet = bool(pub.any())
        hm = height(m[:, 0], m[:, 1])
        s.z0 = float((np.percentile(hm[pub], 80) if s.onstreet else h.max()) + SIDEWALK_H)
        s.hip = s.style == "colonial" and s.poly.area / s.poly.minimum_rotated_rectangle.area > .85
        if s.hip:
            s.para = 0.0
        s.zroof = s.z0 + s.hg + (s.floors - 1) * s.hf
        s.ztop = s.zroof + s.para
        s.wall = WALLS[int(r.choice(len(WALLS), p=_w))][0]
        if s.style == "colonial":
            s.wall = [(250, 246, 234), (240, 214, 160), (232, 190, 140), (244, 232, 200), (226, 170, 130)][int(r.integers(5))]
        if s.style in ("glass", "office"):
            s.wall = [(236, 238, 238), (214, 216, 216), (240, 236, 226), (180, 186, 190)][int(r.integers(4))]
        if s.style == "hangar":
            s.wall = [(196, 204, 206), (158, 180, 192), (206, 196, 170), (170, 178, 160)][int(r.integers(4))]
        if s.style == "raw":
            s.wall = (205, 200, 190)
        s.accent = int(r.choice(len(ACCENTS), p=np.array([14, 9, 14, 13, 8, 8, 6, 9, 6, 3, 7, 3]) / 100))
        s.win = str(r.choice(st["win"]))
        s.win2 = str(r.choice(st["win"]))
        s.stair = str(r.choice(["claustra_circle", "claustra_diamond", "claustra_grid"]))
        s.bal = str(r.choice(["none", "alt", "all", "pair", "ends"], p=dict(pop=[.7, .1, .1, .1, 0], apt=[.12, .28, .25, .2, .15], modern=[.35, .15, .3, .1, .1], colonial=[.35, .1, .45, 0, .1]).get(s.style, [1, 0, 0, 0, 0])))
        s.rail = int(r.integers(3)); s.cut = int(r.integers(100))
        s.tex_wall = "blank" if r.random() < .55 else "stain"


BL = {}


def get(k):
    if k not in BL:
        BL[k] = B(k)
    return BL[k]


def modules(s):
    """Découpe des murs : liste de modules (position, exposition, voisin)."""
    out = []
    P = s.pts; N = len(P)
    for e in range(N):
        p, q = P[e], P[(e + 1) % N]
        L = float(np.hypot(*(q - p)))
        if L < 0.05:
            continue
        t = (q - p) / L; n = np.array([t[1], -t[0]])
        W = 3.2 if s.style not in ("hangar",) else 4.0
        k = max(1, int(round(L / W)))
        w = L / k
        c = p + t * ((np.arange(k) + .5) * w)[:, None]
        # voisin immédiat : mur mitoyen
        nb = np.zeros(k)
        for d in (.55, 1.1):
            o = look(BID, *(c + n * d).T)
            for i in range(k):
                if o[i] and o[i] - 1 != s.k:
                    nb[i] = max(nb[i], get(o[i] - 1).zroof if get(o[i] - 1).landmark is None else 0)
        # exposition : que voit-on devant ?
        kind = np.zeros(k, int)      # 0 cour, 1 sur rue, 2 visible de loin
        for i in range(k):
            if nb[i] > s.z0 + 2:
                continue
            for d in (.8, 1.6, 2.6, 3.6, 5, 7, 9, 12, 16, 20, 26):
                x, y = c[i] + n * d
                o = look(BID, x, y)
                if o and o - 1 != s.k:
                    break
                g = look(PUB, x, y)
                if g in (1, 2, 3, 4):
                    kind[i] = 1 if d <= 2.7 else 2
                    break
                if g == 6 and d > 3:
                    kind[i] = 2; break
                if g == 0 and d > 5:
                    kind[i] = 2; break
        out.append(dict(p=p, q=q, t=t, n=n, L=L, w=w, k=k, c=c, nb=nb, kind=kind))
    return out


def ground_plan(s, mods):
    """Choisit portes, vitrines et rideaux du rez-de-chaussée, d'après les commerces réellement relevés à proximité."""
    r = s.r
    street = [(e, i) for e, m in enumerate(mods) for i in range(m["k"]) if m["kind"][i] == 1 and m["w"] > 1.7]
    res = {}
    if not street:
        return res
    xy = np.array([mods[e]["c"][i] for e, i in street])
    d = np.hypot(PLXY[:, 0] - s.cx, PLXY[:, 1] - s.cy)
    near = np.where(d < 70)[0]
    busy = min(1.0, (d < 60).sum() / 14.0)
    if s.style == "colonial":
        for n, (e, i) in enumerate(street):
            res[(e, i)] = "g_arcade" if (r.random() < .35 or s.bal == "all") else ("g_col_door" if n % 3 == 1 else "col_closed")
    elif s.style == "glass":
        for n, (e, i) in enumerate(street):
            res[(e, i)] = "g_office" if n % 4 == 1 else "g_vitrine"
    elif s.style == "hangar":
        for n, (e, i) in enumerate(street):
            res[(e, i)] = "g_hangar" if n % 3 == 1 else "corrugated"
    else:
        for (e, i) in street:
            u = r.random()
            if u < .16 + .5 * busy:
                res[(e, i)] = str(r.choice(["g_roller", "g_roller2", "g_boutique", "g_epicerie", "g_tissus", "g_phone", "g_vitrine"], p=[.2, .2, .16, .1, .12, .1, .12]))
            elif u < .72 + .2 * busy:
                res[(e, i)] = str(r.choice(["g_roller", "g_poster", "grille", "g_garage", s.win, "blank"], p=[.18, .16, .2, .1, .24, .12]))
            else:
                res[(e, i)] = str(r.choice(["g_mural1", "g_mural2", "g_poster", "stain"], p=[.12, .12, .38, .38]))
        # une vraie entrée d'immeuble
        k = int(r.integers(len(street)))
        res[street[k]] = "g_door" if s.style != "office" else "g_office"
    # commerces relevés dans les données : bon type, au bon endroit
    for j in near:
        if PLK[j] is None:
            continue
        dd = np.hypot(xy[:, 0] - PLXY[j, 0], xy[:, 1] - PLXY[j, 1])
        k = int(dd.argmin())
        if dd[k] < 9 and s.style not in ("hangar", "colonial"):
            res[street[k]] = PLK[j]
    return res


def upper_plan(s, m):
    """Travées d'étage d'une façade : composition régulière, pas de hasard fenêtre par fenêtre."""
    k = m["k"]; r = s.r
    col = [s.win] * k
    if s.style in ("apt", "modern", "pop", "raw") and k >= 3:
        if r.random() < .4:
            col = [s.win if i % 2 == 0 else s.win2 for i in range(k)]
        if s.floors >= 3 and k >= 4:
            col[int(r.choice([0, k // 2, k - 1]))] = s.stair
    bal = [False] * k
    if s.floors >= 2 and s.bal != "none":
        for i in range(k):
            on = dict(alt=i % 2 == 1, all=True, pair=i % 3 != 2, ends=i in (0, k - 1)).get(s.bal, False)
            if on and not col[i].startswith("claustra"):
                bal[i] = True
                col[i] = "door_wood" if s.style in ("modern", "colonial", "pop") else "door_alu"
    return col, bal


UVQ = np.array([[0, 1], [1, 1], [1, 0], [0, 0]], "f4")


def hv(z, z0):
    return int(np.clip((z - z0) / 25.0, 0, 1) * 255)


def wall_quad(M, m, a, b, z0, z1, lay, s, seed, uv=(1.0, 1.0), tint=None, vb=1.0):
    """Quadrilatère de mur entre les abscisses a et b (m) et les hauteurs z0 et z1."""
    if z1 - z0 < .02:
        return
    p0 = m["p"] + m["t"] * a; p1 = m["p"] + m["t"] * b
    v = np.array([g3(p0[0], p0[1], z0), g3(p1[0], p1[1], z0), g3(p1[0], p1[1], z1), g3(p0[0], p0[1], z1)])
    c = np.zeros((4, 4), "u1"); c[:, :3] = tint if tint is not None else s.wall
    c[:2, 3] = hv(z0, s.z0); c[2:, 3] = hv(z1, s.z0)
    u = UVQ * np.array([uv[0], 1]) if uv[1] == 1.0 else UVQ * np.array(uv)
    if vb != 1.0:
        u = u.copy(); u[:2, 1] = vb
    M.add(v, (m["n"][0], 0, -m["n"][1]), u, c, (F[lay], s.accent, seed, 0), [0, 2, 1, 0, 3, 2])


def draw_near(s, M, D):
    """Niveau proche : un quadrilatère par module, plus les volumes (balcons, corniches...) dans D."""
    r = s.r
    mods = modules(s)
    s.mods = mods
    gp = ground_plan(s, mods)
    s.gp = gp
    s.fronts = []
    for e, m in enumerate(mods):
        k, w = m["k"], m["w"]
        vis = m["kind"].max() > 0
        wide = w > 1.7
        # soubassement jusqu'au sol réel
        if m["nb"].min() < s.z0 + 1:
            wall_quad(M, m, 0, m["L"], s.zmin, s.z0, "plinth", s, 0, (m["L"] / 3.2, 1))
        if not vis or not wide:
            # mur de cour ou retour étroit : une seule pièce au-dessus du voisin
            zb = s.z0 if (m["nb"] == 0).any() else float(m["nb"].min())
            if zb < s.zroof - .3:
                lay = "party" if zb > s.z0 + 1 else (s.tex_wall if (not wide or r.random() < .4) else ("bath" if r.random() < .5 else "naco"))
                if s.style == "hangar": lay = "corrugated"
                if s.style == "glass": lay = "glass_a"
                nf = (s.zroof - zb) / s.hf
                wall_quad(M, m, 0, m["L"], zb, s.zroof, lay, s, int(r.integers(255)), (max(1, round(m["L"] / 3.2)) if wide else m["L"] / 3.2, max(1, round(nf))))
            if s.para > 0:
                wall_quad(M, m, 0, m["L"], s.zroof, s.ztop, "parapet", s, 0, (m["L"] / 3.2, 1))
        else:
            col, bal = upper_plan(s, m)
            for i in range(k):
                a, b = i * w, (i + 1) * w
                nb = m["nb"][i]; kd = m["kind"][i]
                if nb < s.z0 + 2:
                    lay = gp.get((e, i)) or (s.win if kd == 2 and r.random() < .6 else s.tex_wall)
                    if s.style == "hangar" and (e, i) not in gp: lay = "corrugated"
                    if s.style == "glass" and (e, i) not in gp: lay = "g_vitrine"
                    wall_quad(M, m, a, b, s.z0, s.z0 + s.hg, lay, s, int(r.integers(255)))
                    if kd == 1:
                        s.fronts.append((e, i, lay))
                for f in range(1, s.floors):
                    z = s.z0 + s.hg + (f - 1) * s.hf
                    if nb > z + 1.2:
                        continue
                    if kd == 0 and nb > 0:
                        lay = "party"
                    elif kd == 0 and nb == 0 and False:
                        lay = s.tex_wall
                    else:
                        lay = col[i]
                        u = r.random()
                        if lay in ("shut_closed", "shut_open", "shut_mix"):
                            lay = str(r.choice(["shut_closed", "shut_open", "shut_mix"], p=[.45, .3, .25]))
                        elif lay in ("col_closed", "col_open"):
                            lay = "col_closed" if u < .6 else "col_open"
                        elif lay in ("slide", "slide_grille") and u < .10:
                            lay = "loggia"
                    wall_quad(M, m, a, b, z, z + s.hf, lay, s, int(r.integers(255)))
                    if bal[i] and kd > 0 and nb < z:
                        balcony(s, m, a, b, z, D, not (i and bal[i - 1]), not (i < k - 1 and bal[i + 1]))
                    elif kd > 0 and s.style in ("apt", "pop", "modern", "office") and lay not in ("brise_v", "brise_egg", "brise_h") and not lay.startswith("claustra") and r.random() < .17:
                        ac_unit(s, m, (a + b) / 2 + float(r.uniform(-.9, .9)), z + float(r.choice([.35, 2.35])), D)
                if s.para > 0 and nb < s.zroof:
                    wall_quad(M, m, a, b, s.zroof, s.ztop, "parapet", s, 0)
            if m["kind"].max() == 1 or s.floors > 3:
                cornice(s, m, D)
        # intérieur de l'acrotère, visible du ciel
        if s.para > 0:
            p0, p1 = m["p"], m["q"]
            v = np.array([g3(p1[0], p1[1], s.zroof), g3(p0[0], p0[1], s.zroof), g3(p0[0], p0[1], s.ztop), g3(p1[0], p1[1], s.ztop)])
            M.add(v, (-m["n"][0], 0, m["n"][1]), UVQ * np.array([m["L"] / 3.2, 1]), (*s.wall, hv(s.zroof, s.z0)), (F["parapet"], s.accent, 0, 0), [0, 2, 1, 0, 3, 2])
    roof(s, M, D)
    if s.onstreet:
        shopfronts(s, D)


def balcony(s, m, a, b, z, D, left=True, right=True):
    """Balcon : dalle, puis garde-corps plein ou ajouré (texture découpée, dans D.cut)."""
    dep = 1.15 if s.style != "colonial" else 1.5
    c = m["p"] + m["t"] * ((a + b) / 2) + m["n"] * dep / 2
    rot = np.arctan2(m["t"][1], m["t"][0])
    w = b - a
    D.box(g3(c[0], c[1], z - .03), (w, .15, dep), tuple(int(v * .93) for v in s.wall), rot=rot, faces=("x" if left else "") + ("X" if right else "") + "yYZ")
    h = .95
    f = m["p"] + m["t"] * ((a + b) / 2) + m["n"] * (dep - .05)
    ends = [q for q, on in ((a + .04, left), (b - .04, right)) if on]
    if s.rail == 0:
        D.box(g3(f[0], f[1], z + h / 2 + .04), (w, h, .09), s.wall, rot=rot, faces="zYZ", ao=.12)
        for sd in ends:
            q = m["p"] + m["t"] * sd + m["n"] * dep / 2
            D.box(g3(q[0], q[1], z + h / 2 + .04), (.08, h, dep), s.wall, rot=rot, faces="xXY", ao=.12)
        return
    col = ACCENTS[s.accent] if s.rail == 1 else (52, 52, 54)
    u0 = (.0 if s.style == "modern" else .25) if s.rail == 1 else (.5 if s.style == "colonial" or s.cut % 2 else .75)
    uv = lambda k: [[u0 + .002, .998], [u0 + .25 * k - .002, .998], [u0 + .25 * k - .002, .752], [u0 + .002, .752]]

    def pane(p, q, n, k):
        D.cut.quad(g3(*p, z + .03), g3(*q, z + .03), g3(*q, z + h + .05), g3(*p, z + h + .05), (n[0], 0, -n[1]), uv(k), (*col, 0), (1, 0, 0, 0))
    pane(m["p"] + m["t"] * a + m["n"] * (dep - .05), m["p"] + m["t"] * b + m["n"] * (dep - .05), m["n"], 1)
    for sd in ends:
        q = m["p"] + m["t"] * sd
        pane(q + m["n"] * .02, q + m["n"] * (dep - .05), m["t"] * (1 if sd > (a + b) / 2 else -1), .4)


def ac_unit(s, m, x, z, D):
    c = m["p"] + m["t"] * x + m["n"] * .2
    rot = np.arctan2(m["t"][1], m["t"][0])
    D.box(g3(c[0], c[1], z + .3), (.82, .56, .32), (222, 222, 216), rot=rot, faces="xXyY")
    q = c + m["n"] * .165
    # façade du climatiseur : case « clim » de l'atlas
    from props import cell
    D.box(g3(q[0], q[1], z + .3), (.82, .56, .01), (255, 255, 255), rot=rot, faces="Z", uv=cell("clim"), cus=(1, 0, 0, 0))


def cornice(s, m, D):
    c = (m["p"] + m["q"]) / 2 + m["n"] * .1
    rot = np.arctan2(m["t"][1], m["t"][0])
    col = tuple(int(v * .96) for v in s.wall)
    if s.style == "hangar" or s.style == "glass" or m["nb"].max() > s.zroof:
        return
    if s.para > 0:
        D.box(g3(c[0], c[1], s.ztop - .06), (m["L"] + .2, .14, .32), col, rot=rot, faces="xXyYZ")
    if s.style in ("modern", "colonial") and m["kind"].max() == 1:
        D.box(g3(c[0], c[1], s.z0 + s.hg - .05), (m["L"] + .1, .16, .34), col, rot=rot, faces="xXyYZ")
        if s.style == "modern":
            D.box(g3(*(c + m["n"] * .12), s.zroof), (m["L"] + .1, .14, .5), col, rot=rot, faces="xXyYZ")


def roof(s, M, D):
    r = s.r
    if s.hip:
        hip_roof(s, M)
        return
    v = g3(s.pts[:, 0], s.pts[:, 1], np.full(len(s.pts), s.zroof))
    lay = "r_metal" if s.style == "hangar" else "r_flat"
    M.add(v, (0, 1, 0), s.pts * [1 / 3.2, -1 / 3.2], (178, 172, 160, hv(s.zroof, s.z0)), (F[lay], 0, 0, 0), tri(s.pts))
    if s.style == "hangar":
        return
    inner = s.poly.buffer(-1.6)
    if inner.is_empty or s.poly.area < 40:
        return
    if inner.geom_type != "Polygon":
        inner = max(inner.geoms, key=lambda g: g.area)
    mrr = np.array(s.poly.minimum_rotated_rectangle.exterior.coords)
    ax = mrr[1] - mrr[0]; rot = float(np.arctan2(ax[1], ax[0]))

    def spot():
        x0, y0, x1, y1 = inner.bounds
        for _ in range(12):
            q = (float(r.uniform(x0, x1)), float(r.uniform(y0, y1)))
            if inner.contains(Point(q)):
                return q
        c = inner.representative_point(); return c.x, c.y
    if s.floors >= 3 and s.poly.area > 90:
        x, y = spot()
        D.box(g3(x, y, s.zroof + 1.3), (3.0, 2.6, 3.4), tuple(int(v * .94) for v in s.wall), rot=rot, faces="xXYzZ", ao=.1)
    if r.random() < .42:
        x, y = spot()
        col = [(38, 40, 44), (40, 92, 150), (226, 226, 220)][int(r.choice(3, p=[.5, .25, .25]))]
        D.lathe([(.55, .3), (.6, .35), (.6, 1.45), (.5, 1.62), (.16, 1.7), (.0, 1.72)], col, sides=10, at=g3(x, y, s.zroof))
        D.box(g3(x, y, s.zroof + .15), (1.2, .3, 1.2), (170, 166, 158), rot=rot, faces="xXzZ")
    for _ in range(int(r.choice([0, 1, 2, 3], p=[.35, .35, .2, .1]))):
        x, y = spot(); dish(D, g3(x, y, s.zroof), float(r.uniform(.4, .65)))
    if s.floors <= 4 and r.random() < .22:
        x, y = spot(); laundry(D, x, y, s.zroof, rot, r)


def dish(D, at, rad):
    """Parabole orientée au sud-est, comme les antennes réelles de la région."""
    d = np.array([.62, .62, .48]); d /= np.linalg.norm(d)
    a = np.cross(d, [0, 1, 0]); a /= np.linalg.norm(a); b = np.cross(a, d)
    c = np.asarray(at) + np.array([0, .75, 0])
    t = np.linspace(0, 2 * np.pi, 9)[:-1]
    rim = c + rad * (np.outer(np.cos(t), a) + np.outer(np.sin(t), b)) + d * rad * .28
    for sgn, col in ((1, (214, 214, 208)), (-1, (150, 150, 146))):
        idx = np.array([[0, i + 1, (i + 1) % 8 + 1] for i in range(8)])
        v = np.concatenate([[c], rim])
        if np.dot(np.cross(v[1] - v[0], v[2] - v[0]), d * sgn) > 0:
            idx = idx[:, ::-1]
        D.add(v, d * sgn, [.5, .5], (*col, 255), (0, 0, 0, 0), idx)
    D.tube(np.asarray(at), c, .03, .03, (110, 110, 108), sides=4, caps=False)


def laundry(D, x, y, z, rot, r):
    t = np.array([np.cos(rot), np.sin(rot)])
    p0, p1 = np.array([x, y]) - t * 2.6, np.array([x, y]) + t * 2.6
    for p in (p0, p1):
        D.tube(g3(p[0], p[1], z), g3(p[0], p[1], z + 1.9), .03, .03, (120, 116, 108), sides=4, caps=False)
    for i in range(6):
        w = .5 + .25 * r.random(); h = .6 + .5 * r.random()
        c = p0 + t * (.6 + i * .8)
        col = [(214, 66, 58), (244, 236, 220), (52, 98, 168), (238, 188, 60), (62, 142, 96), (150, 74, 140), (240, 150, 80)][int(r.integers(7))]
        for f in ("z", "Z"):
            D.box(g3(c[0], c[1], z + 1.85 - h / 2), (w, h, .01), col, rot=rot, faces=f)


def hip_roof(s, M):
    q = np.array(s.poly.minimum_rotated_rectangle.exterior.coords)[:4]
    if shapely.geometry.Polygon(q).exterior.is_ccw is False:
        q = q[::-1]
    if np.hypot(*(q[1] - q[0])) < np.hypot(*(q[2] - q[1])):
        q = np.roll(q, -1, 0)
    u = (q[1] - q[0]) / np.hypot(*(q[1] - q[0])); v = (q[3] - q[0]) / np.hypot(*(q[3] - q[0]))
    o = .55
    q = np.array([q[0] - u * o - v * o, q[1] + u * o - v * o, q[2] + u * o + v * o, q[3] - u * o + v * o])
    W = np.hypot(*(q[3] - q[0]))
    h = min(3.4, W * .24)
    a = (q[0] + q[3]) / 2 + u * W * .5; b = (q[1] + q[2]) / 2 - u * W * .5
    if np.dot(b - a, u) < 0.2:
        a = b = (a + b) / 2
    z0 = s.zroof - .02; z1 = z0 + h
    s.ztop = z1
    col = (255, 255, 255, 255)
    for f in ([q[0], q[1], b, a], [q[1], q[2], b], [q[2], q[3], a, b], [q[3], q[0], a]):
        zz = [z0, z0, z1, z1][:len(f)]
        P = np.array([g3(p[0], p[1], z) for p, z in zip(f, zz)])
        n = np.cross(P[1] - P[0], P[2] - P[0]); n /= np.linalg.norm(n) + 1e-9
        if n[1] < 0: n = -n
        w = np.hypot(*(f[1] - f[0])); sl = np.hypot(h, W / 2)
        if len(f) == 4:
            uv = np.array([[0, sl], [w, sl], [w - W / 2, 0], [W / 2, 0]]) / 3.2
            M.add(P, n, uv, col, (F["r_tile"], 0, 0, 0), [0, 2, 1, 0, 3, 2])
        else:
            uv = np.array([[0, sl], [w, sl], [w / 2, 0]]) / 3.2
            M.add(P, n, uv, col, (F["r_tile"], 0, 0, 0), [0, 2, 1])
    # sous-face du débord
    P = np.array([g3(p[0], p[1], z0) for p in q])
    M.add(P, (0, -1, 0), [[0, 0], [3, 0], [3, 3], [0, 3]], (150, 130, 110, 60), (F["blank"], 0, 0, 0), [0, 1, 2, 0, 2, 3])


def shopfronts(s, D):
    from props import awning, signboard
    r = s.r
    for e, i, lay in s.fronts:
        if not lay.startswith("g_") or lay in ("g_door", "g_garage", "g_col_door", "g_arcade", "g_poster", "g_mural1", "g_mural2", "g_wood", "g_hangar"):
            continue
        m = s.mods[e]
        a, b = i * m["w"], (i + 1) * m["w"]
        if r.random() < .78:
            signboard(D, m, a, b, s.z0 + s.hg - .62, lay, r)
        if lay not in ("g_office",) and r.random() < .42:
            awning(D, m, a, b, s.z0 + 2.75, r)


def draw_mid(s, M):
    """Niveau moyen : une pièce par mur et par usage (rez-de-chaussée, étages)."""
    mods = getattr(s, "mods", None) or modules(s)
    gp = getattr(s, "gp", {})
    for e, m in enumerate(mods):
        nbmin = float(m["nb"].min()) if (m["nb"] > 0).all() else 0.0
        if nbmin >= s.zroof - .5:
            continue
        vis = m["kind"].max() > 0; k = m["k"]
        z = max(s.z0, nbmin)
        if z <= s.z0 + 1:
            c = [gp.get((e, i)) for i in range(k) if gp.get((e, i))]
            lay = max(set(c), key=c.count) if c else (s.win if vis else s.tex_wall)
            if s.style == "hangar": lay = "corrugated"
            wall_quad(M, m, 0, m["L"], s.zmin, s.z0 + s.hg, lay, s, 7, (k, 1))
            z = s.z0 + s.hg
        nf = (s.zroof - z) / s.hf
        if nf > .4:
            lay = s.win if vis else ("party" if nbmin > 0 else "bath")
            if s.style == "hangar": lay = "corrugated"
            if s.style == "glass": lay = s.win
            wall_quad(M, m, 0, m["L"], z, s.zroof, lay, s, 11, (k, max(1, round(nf))))
        if s.para > 0:
            wall_quad(M, m, 0, m["L"], s.zroof, s.ztop, "parapet", s, 0, (m["L"] / 3.2, 1))
    if s.hip:
        hip_roof(s, M)
    else:
        v = g3(s.pts[:, 0], s.pts[:, 1], np.full(len(s.pts), s.zroof + (s.para if s.para < 1.3 else 0)))
        M.add(v, (0, 1, 0), s.pts * [1 / 3.2, -1 / 3.2], (178, 172, 160, 255), (F["r_metal" if s.style == "hangar" else "r_flat"], 0, 0, 0), tri(s.pts))


def draw_solid(s, C):
    """Volume de collision : murs et toit simples."""
    P = s.pts
    for i in range(len(P)):
        p, q = P[i], P[(i + 1) % len(P)]
        C.append([g3(*p, s.zmin - 1), g3(*q, s.ztop), g3(*q, s.zmin - 1)]); C.append([g3(*p, s.zmin - 1), g3(*p, s.ztop), g3(*q, s.ztop)])
    v = g3(P[:, 0], P[:, 1], np.full(len(P), s.zroof))
    for t in tri(P):
        C.append([v[t[0]], v[t[1]], v[t[2]]])


def mitre(c):
    """Pour chaque sommet d'un mur, direction et longueur du décalage qui garde des angles fermés."""
    d = np.diff(c, axis=0); d = d / (np.linalg.norm(d, axis=1, keepdims=True) + 1e-9); n = np.stack([d[:, 1], -d[:, 0]], -1); o = np.empty_like(c)
    o[0], o[-1] = n[0], n[-1]
    for i in range(1, len(c) - 1):
        m = n[i - 1] + n[i]; k = np.hypot(*m)
        o[i] = n[i] if k < .3 else m / k * min(2 / k, 2.2)
    return o


def fence(M, f):
    """Clôture maçonnée : panneaux de 3,2 m, portails de temps en temps."""
    r = np.random.default_rng(f["seed"])
    c = np.array(f["line"].coords)
    tint = WALLS[int(r.choice(len(WALLS), p=_w))][0]
    acc = int(r.integers(len(ACCENTS)))
    tot = f["line"].length; gate_at = r.uniform(.2, .8) * tot if tot > 9 and not f["port"] else -1
    done = 0.0

    class S: pass
    mt = mitre(c)
    for j, (p, q) in enumerate(zip(c[:-1], c[1:])):
        L = float(np.hypot(*(q - p)))
        if L < .06:
            continue
        t = (q - p) / L; n = np.array([t[1], -t[0]])
        k = max(1, int(round(L / 3.2))); w = L / k
        for i in range(k):
            a, b = p + t * i * w, p + t * (i + 1) * w
            za, zb = float(height(*a)), float(height(*b))
            lay = "fence"
            if gate_at >= 0 and done <= gate_at < done + w and w > 2.2:
                lay = "gate"
            elif r.random() < .10 and w > 2.6 and not f["port"]:
                lay = str(r.choice(["g_mural1", "g_mural2", "g_poster"]))
            done += w
            h = f["h"]; S.wall = tint; S.accent = acc; S.z0 = min(za, zb)
            oa, ob = mt[j] * .1 if i == 0 else n * .1, mt[j + 1] * .1 if i == k - 1 else n * .1
            for sg in (1, -1):
                A, B_ = (a + oa, b + ob) if sg == 1 else (b - ob, a - oa)
                z0, z1 = (za, zb) if sg == 1 else (zb, za)
                v = np.array([g3(*A, z0 - .3), g3(*B_, z1 - .3), g3(*B_, z1 + h), g3(*A, z0 + h)])
                cc = np.zeros((4, 4), "u1"); cc[:, :3] = tint; cc[2:, 3] = 25
                M.add(v, (n[0] * sg, 0, -n[1] * sg), UVQ * [w / 3.2, 1], cc, (F[lay], acc, 0, 0), [0, 2, 1, 0, 3, 2])
            v = np.array([g3(*(a + oa), za + h), g3(*(b + ob), zb + h), g3(*(b - ob), zb + h), g3(*(a - oa), za + h)])
            M.add(v, (0, 1, 0), UVQ * [w / 3.2, .06], (*[int(x * .95) for x in tint], 25), (F["blank"], acc, 0, 0), [0, 2, 1, 0, 3, 2])


def fence_solid(C, f):
    """Obstacle : deux faces opposées de 20 cm d'écart, car le moteur physique n'arrête que ce qui vient de l'avant d'une face."""
    c = np.array(f["line"].coords); mt = mitre(c) * .1; H = f["h"]
    z = [float(height(*p)) for p in c]; n = len(c)
    for sg in (1, -1):
        for i in range(n - 1):
            j, k = (i, i + 1) if sg == 1 else (i + 1, i)
            p, q, a, b = c[j] + mt[j] * sg, c[k] + mt[k] * sg, z[j], z[k]
            C.append([g3(*p, a - 1), g3(*q, b + H), g3(*q, b - 1)]); C.append([g3(*p, a - 1), g3(*p, a + H), g3(*q, b + H)])
    for i in range(n - 1):                               # dessus
        p, q, u, v = c[i] + mt[i], c[i + 1] + mt[i + 1], c[i + 1] - mt[i + 1], c[i] - mt[i]
        C.append([g3(*p, z[i] + H), g3(*u, z[i + 1] + H), g3(*q, z[i + 1] + H)]); C.append([g3(*p, z[i] + H), g3(*v, z[i] + H), g3(*u, z[i + 1] + H)])
    for i, sg in ((0, 1), (n - 1, -1)):                  # bouts
        p, q = c[i] - mt[i] * sg, c[i] + mt[i] * sg
        C.append([g3(*p, z[i] - 1), g3(*q, z[i] + H), g3(*q, z[i] - 1)]); C.append([g3(*p, z[i] - 1), g3(*p, z[i] + H), g3(*q, z[i] + H)])


def tile_of(x, y):
    return int((x - ZONE[0]) // TILE), int((y - ZONE[1]) // TILE)


# doublons : volumes détectés automatiquement qui recouvrent un lieu repère
_lm = [ALL[k]["poly"] for k in near_i if get(k).landmark and get(k).landmark != "sandaga"] + [HALL]
BY = {}
for k in near_i:
    c = ALL[k]["poly"].centroid
    if get(k).landmark is None and any(ALL[k]["poly"].intersection(q).area > .06 * ALL[k]["poly"].area for q in _lm):
        continue
    if ZONE[0] <= c.x < ZONE[2] and ZONE[1] <= c.y < ZONE[3]:
        BY.setdefault(tile_of(c.x, c.y), []).append(k)
FY = {}
for f in PL["fences"]:
    c = f["line"].interpolate(.5, normalized=True)
    if ZONE[0] <= c.x < ZONE[2] and ZONE[1] <= c.y < ZONE[3]:
        FY.setdefault(tile_of(c.x, c.y), []).append(f)
