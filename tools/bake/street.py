"""Étape 6 : vie de la rue. Place lampadaires, poteaux, arbres, étals, voitures garées, abris, conteneurs, sans rien superposer."""
import pickle
import numpy as np, shapely
from shapely.geometry import Point, LineString, box
from buildings import *          # cartes de repérage, relief, plan

R0 = rng("rue", 1)
OCC = (BID > 0).copy()
items = []           # (type, x, y, z, rot, graine)
trees_l = []         # (type, x, y, z, rot, échelle)
parked = []          # (type, x, y, z, rot, teinte)
lamps = []           # (x, y, z) sources de lumière
solids = []          # (x, y, rayon, hauteur) obstacles cylindriques
wire_l = []
EDG = [e for e in Z["edges"] if e["line"].intersects(box(*ZONE).buffer(40)) and e["level"] == 0]
MAIN = [e for e in EDG if e["cls"] != "service"]
node_e = {}
for e in MAIN:
    node_e.setdefault(e["a"], []).append(e); node_e.setdefault(e["b"], []).append(e)


def ground(x, y):
    g = int(look(PUB, x, y))
    return float(height(x, y)) + (SIDEWALK_H if g in (2, 3) else .22 if g == 4 else .1 if g == 5 else 0), g


def free(x, y, r, claim=True):
    c = int((x - MX0) / RES); w = int((MY1 - y) / RES); k = max(1, int(np.ceil(r / RES)))
    if not (k <= c < MW - k and k <= w < MH - k):
        return False
    s = OCC[w - k:w + k + 1, c - k:c + k + 1]
    yy, xx = np.ogrid[-k:k + 1, -k:k + 1]
    d = xx * xx + yy * yy <= (r / RES) ** 2 + .3
    if (s & d).any():
        return False
    if claim:
        s |= d
    return True


def inzone(x, y, m=0.0):
    return ZONE[0] + m <= x < ZONE[2] - m and ZONE[1] + m <= y < ZONE[3] - m


def at(ln, s):
    a = np.array(ln.interpolate(max(0, s - .4)).coords[0]); b = np.array(ln.interpolate(min(ln.length, s + .4)).coords[0]); t = b - a; t /= np.hypot(*t) + 1e-9
    return np.array(ln.interpolate(s).coords[0]), t


def gap_node(e, s):
    """Distance le long de la rue jusqu'au carrefour le plus proche, moins la demi-largeur de la rue croisée."""
    d = 1e9
    for n, q in ((e["a"], s), (e["b"], e["line"].length - s)):
        o = [k for k in node_e.get(n, []) if k is not e]
        if len(o) >= 2:
            d = min(d, q - max(k["width"] for k in o) / 2)
    return d


COM = np.zeros((MH // 20 + 1, MW // 20 + 1))
for x, y in PLXY:
    if MX0 < x < MX1 and MY0 < y < MY1: COM[int((MY1 - y) / RES) // 20, int((x - MX0) / RES) // 20] += 1
COM = nd.gaussian_filter(COM, 2.2)


def busy(x, y):
    return float(COM[min(int((MY1 - y) / RES) // 20, COM.shape[0] - 1), min(int((x - MX0) / RES) // 20, COM.shape[1] - 1)])


CROSS = np.array([c[0] for c in PL["crossings"]])
MARKETS = [np.array([-600.0, 40.0]), np.array([307.0, 116.0]), np.array([-150.0, 640.0])]

# ---------- passages piétons : zones interdites ----------
for c in CROSS:
    free(c[0], c[1], 1.0)
    k = int(5 / RES); cc = int((c[0] - MX0) / RES); w = int((MY1 - c[1]) / RES)
    if k < cc < MW - k and k < w < MH - k:
        yy, xx = np.ogrid[-k:k + 1, -k:k + 1]; OCC[w - k:w + k + 1, cc - k:cc + k + 1] |= xx * xx + yy * yy <= 9 * 4

# ---------- marché de Sandaga : allées d'étals sur l'esplanade ----------
# L'emplacement vient des données ouvertes ; la disposition des étals est inventée.
SQUARE = next((g for g in getattr(PL["plaza"], "geoms", [PL["plaza"]]) if g.contains(Point(-636, 50))), None)
if SQUARE is not None:
    r = rng("sandaga"); hall = box(-664, 68, -618, 100); inner = SQUARE.buffer(-.7).difference(hall.buffer(3.6)); gate = lambda x, y: abs(x + 640 + (y - 42) * .02) < 3.4

    def stall(kd, x, y, rot, w, d, rad):
        c, s_ = np.cos(rot), np.sin(rot); P_ = shapely.geometry.Polygon([(x + c * a - s_ * b, y + s_ * a + c * b) for a, b in ((d, w), (-d, w), (-d, -w), (d, -w))])
        if gate(x, y) or not inner.contains(P_) or not free(x, y, rad): return False
        z, _ = ground(x, y); items.append((kd, x, y, z, float(rot), int(r.integers(1e9)))); return True

    # cantines de tôle le long de la rue en biais, tournées vers la rue
    u = np.array([1.0, -1.0]) / 2 ** .5; k = 0; s = 8.0
    while s < 104:
        q = np.array([-700.0, 103.0]) + u * s + np.array([1.0, 1.0]) / 2 ** .5 * 2.9
        if k % 5 < 4 and stall("cantine", q[0], q[1], -.75 * np.pi, 1.6, 1.5, 1.3):
            for a in (-.9, 0, .9): solids.append((q[0] + u[0] * a, q[1] + u[1] * a, .85, 2.4))
        s += 3.45 if k % 5 < 4 else 3.0; k += 1
    # rangées dos à dos, ouvertes sur des allées de 5 m
    y = 96.0; back = False
    while y > 34:
        x = -700.0 + 2 * r.random()
        while x < -606:
            kd = str(r.choice(["stall_cloth", "stall_fruit", "stall_craft", "stall_mat", "cantine"], p=[.33, .29, .14, .12, .12])); w = 1.65 if kd in ("cantine", "stall_cloth") else 1.4
            if stall(kd, x, y, np.pi / 2 if back else -np.pi / 2, w, 1.2 if kd != "cantine" else 1.45, 1.05):
                if kd == "cantine": [solids.append((x + a, y, .85, 2.4)) for a in (-.8, 0, .8)]
                elif kd not in ("stall_mat", "stall_craft"): solids.append((x, y, 1.0, 1.3))
                x += 3.7 + .7 * r.random()
            else: x += .6
        y -= 2.7 if back else 7.4; back = not back

# ---------- feux tricolores ----------
signals = []
for n in PL["sig_nodes"]:
    if n not in Z["nodes"]: continue
    for e in node_e.get(n, []):
        end_b = e["b"] == n
        if e["oneway"] and not end_b: continue          # on n'arrive pas au carrefour par ici
        o = [k for k in node_e[n] if k is not e]; off = max([k["width"] for k in o] + [6]) / 2 + 2.2
        L = e["line"].length
        if L < off + 6: continue
        p, t = at(e["line"], L - off if end_b else off)
        if not end_b: t = -t
        q = p + np.array([t[1], -t[0]]) * (e["width"] / 2 + .45)
        if inzone(*q):
            z, g = ground(*q); free(q[0], q[1], .5); signals.append(dict(node=n, edge=EDG.index(e), dir=1 if end_b else 0, x=float(q[0]), y=float(q[1]), z=z, rot=float(np.arctan2(-t[1], -t[0]))))
            solids.append((q[0], q[1], .12, 3.4))

# ---------- le long des rues ----------
for k, e in enumerate(MAIN):
    ln, w = e["line"], e["width"]; L = ln.length; r = rng("e", e["a"], e["b"])
    big = e["cls"] in ("primary", "tertiary") or w >= 9
    # éclairage public
    step = 27.0 if big else 34.0; side = 1 if r.random() < .5 else -1
    for i, s in enumerate(np.arange(step * .45, L, step)):
        if gap_node(e, s) < 3: continue
        p, t = at(ln, s); n = np.array([-t[1], t[0]]) * side
        if big: side = -side
        q = p + n * (w / 2 + .45)
        if not inzone(*q) or look(PUB, *q) not in (2, 3): continue
        if free(q[0], q[1], .5):
            z, _ = ground(*q); items.append(("lamp", q[0], q[1], z, float(np.arctan2(-n[1], -n[0])), 0)); lp = q - n * 1.75; lamps.append((lp[0], lp[1], z + 7.9, 1.0)); solids.append((q[0], q[1], .13, 6))
    # poteaux et câbles sur les rues secondaires
    if not big and e["cls"] == "residential" and L > 26:
        prev = None; side2 = -side
        for s in np.arange(6, L - 3, 31.0):
            p, t = at(ln, s); n = np.array([-t[1], t[0]]) * side2; q = p + n * (w / 2 + .5)
            if not inzone(*q) or look(PUB, *q) not in (2, 3) or gap_node(e, s) < 2 or not free(q[0], q[1], .5): prev = None; continue
            z, _ = ground(*q); rot = float(np.arctan2(t[1], t[0]) + np.pi / 2); items.append(("pole", q[0], q[1], z, rot, 0)); solids.append((q[0], q[1], .16, 6)); top = (q[0], q[1], z + 7.95)
            if prev is not None and np.hypot(prev[0] - top[0], prev[1] - top[1]) < 45: wire_l.append((prev, top, int(r.integers(1e9))))
            prev = top
    # alignements d'arbres sur les avenues et rues larges
    if (big and r.random() < .75) or r.random() < .28:
        kind = str(r.choice(["cailcedrat", "neem", "flamboyant", "royal", "cocotier"], p=[.38, .32, .14, .08, .08]))
        for sd in (1, -1):
            for s in np.arange(8 + 5 * r.random(), L - 5, 13.0 if kind != "cailcedrat" else 17.0):
                p, t = at(ln, s); n = np.array([-t[1], t[0]]) * sd; q = p + n * (w / 2 + .85)
                f = p + n * (w / 2 + 2.6)
                if not inzone(*q) or look(PUB, *q) not in (2, 3) or look(BID, *f) or gap_node(e, s) < 6 or r.random() < .30: continue
                if free(q[0], q[1], .7):
                    z, _ = ground(*q); trees_l.append((kind, q[0], q[1], z, r.random() * 6.28, float(r.uniform(.72, 1.05)))); solids.append((q[0], q[1], .3, 4))
    # voitures garées : un côté, là où la chaussée le permet
    if w >= 5.6 and e["cls"] in ("residential", "tertiary") or (w > 9 and e["oneway"]):
        for sd in ((1, -1) if w > 9.5 else (int(r.choice([1, -1])),)):
            s = 6.0 + 4 * r.random()
            while s < L - 6:
                p, t = at(ln, s); n = np.array([-t[1], t[0]]) * sd; q = p + n * (w / 2 - 1.02)
                dc = np.hypot(CROSS[:, 0] - q[0], CROSS[:, 1] - q[1]).min()
                if inzone(q[0], q[1], 3) and gap_node(e, s) > 7 and dc > 7 and r.random() < .62 and look(PUB, *q) == 1 and look(PUB, *(p + n * (w / 2 + .5))) in (2, 3) and free(q[0], q[1], 1.9):
                    kind = str(r.choice(["berline", "compacte", "suv", "pickup", "taxi", "van"], p=[.30, .27, .20, .08, .10, .05])); d = t if (e["oneway"] or sd == -1) else -t
                    if r.random() < .12: d = -d
                    parked.append((kind, q[0], q[1], float(height(*q)), float(np.arctan2(d[1], d[0]) + r.normal(0, .02)), int(r.integers(1000))))
                s += 5.6 + 1.3 * r.random()
    # vendeurs, kiosques, bancs, poubelles
    mk = min(np.hypot(*(np.array(ln.interpolate(.5, normalized=True).coords[0]) - m)) for m in MARKETS); dens = min(1.0, busy(*ln.interpolate(.5, normalized=True).coords[0]) / 1.3) * .55 + (1.0 if mk < 120 else .45 if mk < 230 else 0)
    for sd in (1, -1):
        s = 5.0 + 5 * r.random()
        while s < L - 4:
            p, t = at(ln, s); n = np.array([-t[1], t[0]]) * sd
            # largeur de trottoir disponible ici
            wd = 0
            for d in np.arange(.3, 7, .5):
                q = p + n * (w / 2 + d)
                if look(BID, *q) or look(PUB, *q) not in (2, 3): break
                wd = d
            u = r.random(); near = p + n * (w / 2 + .95); back = p + n * (w / 2 + wd - .9); rot = float(np.arctan2(-n[1], -n[0]))
            if gap_node(e, s) > 3 and wd > 2.9 and u < dens * .8:
                kd = str(r.choice(["stall_fruit", "stall_cloth", "stall_mat", "cafe_cart", "kiosk"], p=[.32, .22, .2, .14, .12])); q = back if wd > 3.4 else near; rad = dict(kiosk=1.3, stall_cloth=1.5, stall_fruit=1.4).get(kd, 1.1)
                if wd > 3.4 or kd in ("cafe_cart", "stall_mat"):
                    if inzone(q[0], q[1], 1) and free(q[0], q[1], rad * .82):
                        z, _ = ground(*q); items.append((kd, q[0], q[1], z, rot, int(r.integers(1e9))))
                        if kd != "stall_mat": solids.append((q[0], q[1], rad * .72, 1.3 if kd != "kiosk" else 2.3))
                s += 3.2 + 3 * r.random()
            elif u > .955 and wd > 1.2 and inzone(*near) and free(near[0] - n[0] * .5, near[1] - n[1] * .5, .35):
                q = near - n * .5; z, _ = ground(*q); items.append(("bin", q[0], q[1], z, rot, 0)); solids.append((q[0], q[1], .3, .9))
            elif wd > 1.4 and gap_node(e, s) < 4.5 and gap_node(e, s) > .4 and u < .75:
                q = p + n * (w / 2 + .38)
                if inzone(*q) and free(q[0], q[1], .3): z, _ = ground(*q); items.append(("bollard", q[0], q[1], z, 0, int(r.integers(2)))); solids.append((q[0], q[1], .11, .9))
                s += 1.6; continue
            s += 4.0 + 3 * r.random()

# ---------- grands panneaux aux carrefours importants ----------
for n, es in node_e.items():
    if len(es) >= 3 and sum(e["cls"] in ("primary", "tertiary") for e in es) >= 2 and n in Z["nodes"]:
        c = np.array(Z["nodes"][n]); r = rng("pan", n)
        if r.random() < .5:
            for _ in range(10):
                a = r.random() * 6.28; q = c + np.array([np.cos(a), np.sin(a)]) * r.uniform(9, 20)
                if inzone(q[0], q[1], 4) and look(PUB, *q) in (2, 3, 5) and free(q[0], q[1], 2.1):
                    z, _ = ground(*q); items.append(("billboard", q[0], q[1], z, float(a + np.pi), int(r.integers(1e9)))); solids += [(q[0], q[1], 1.9, 3)]; break

# ---------- arrêts de bus réels ----------
stops = []
for f in Z["infra"]:
    if f["cls"] in ("bus_stop",) and f["geom"].geom_type == "Point" and inzone(f["geom"].x, f["geom"].y, 3):
        p = np.array([f["geom"].x, f["geom"].y]); e = min(MAIN, key=lambda q: q["line"].distance(f["geom"])); s = e["line"].project(f["geom"]); c, t = at(e["line"], s); sd = 1 if np.cross(np.append(t, 0), np.append(p - c, 0))[2] > 0 else -1; n = np.array([-t[1], t[0]]) * sd; q = c + n * (e["width"] / 2 + 1.25)
        if look(PUB, *q) in (2, 3):
            z, _ = ground(*q); stops.append(dict(x=float(q[0]), y=float(q[1]), z=z, name=f["name"] or "Arrêt"))
            if free(q[0], q[1], 1.3): items.append(("bus_shelter", q[0], q[1], z, float(np.arctan2(-n[1], -n[0])), int(rng("bs", int(q[0])).integers(1e9)))); solids.append((q[0] + n[0] * .5, q[1] + n[1] * .5, 1.2, 2.2))

# ---------- jardins et places ----------
r = rng("jardin")
for g in list(getattr(PL["lawn"], "geoms", [PL["lawn"]])):
    if g.area < 25: continue
    x0, y0, x1, y1 = g.bounds
    for _ in range(int(g.area / 75)):
        q = np.array([r.uniform(x0, x1), r.uniform(y0, y1)])
        if g.buffer(-.8).contains(Point(q)) and inzone(*q) and free(q[0], q[1], 2.4):
            z, _ = ground(*q); on_place = -60 < q[0] < 10 and -160 < q[1] < 130
            trees_l.append((str(r.choice(["royal", "cocotier", "cailcedrat", "flamboyant"], p=[.55, .15, .15, .15] if on_place else [.15, .2, .4, .25])), q[0], q[1], z, r.random() * 6.28, float(r.uniform(.8, 1.1)))); solids.append((q[0], q[1], .3, 4))
for g in list(getattr(PL["plaza"], "geoms", [PL["plaza"]])):
    if g.area < 60: continue
    b = g.buffer(-1.1); b = b if b.geom_type == "Polygon" else (max(b.geoms, key=lambda a: a.area) if not b.is_empty else None)
    if b is None: continue
    for s in np.arange(3, b.exterior.length, 7.5):
        q, t = at(LineString(b.exterior.coords), s); n = np.array([-t[1], t[0]])
        if not inzone(*q) or look(PUB, *q) != 3: continue
        k = int(s / 7.5) % 4; z, _ = ground(*q); rot = float(np.arctan2(n[1], n[0]))
        if k == 0 and free(q[0], q[1], .5): items.append(("lamp_old", q[0], q[1], z, 0, 0)); lamps.append((q[0], q[1], z + 3.5, .7)); solids.append((q[0], q[1], .16, 4))
        elif k in (1, 3) and free(q[0], q[1], .9): items.append(("bench", q[0], q[1], z, rot, 0)); solids.append((q[0], q[1], .6, .55))
        elif free(q[0], q[1], .7): items.append(("planter", q[0], q[1], z, 0, int(r.integers(1e9)))); solids.append((q[0], q[1], .6, .8))
    if g.area > 900 and g is not SQUARE:
        for _ in range(int(g.area / 260)):
            x0, y0, x1, y1 = b.bounds; q = np.array([r.uniform(x0, x1), r.uniform(y0, y1)])
            if b.contains(Point(q)) and inzone(*q) and look(PUB, *q) == 3 and free(q[0], q[1], 1.7):
                kd = str(r.choice(["parasol_table", "stall_mat", "cafe_cart", "kiosk"], p=[.4, .25, .2, .15])); z, _ = ground(*q); items.append((kd, q[0], q[1], z, r.random() * 6.28, int(r.integers(1e9))))
                if kd != "stall_mat": solids.append((q[0], q[1], .8, 1.2))
# ---------- arbres des cours : on voit leurs couronnes par-dessus les murs ----------
for g in list(getattr(PL["yard"], "geoms", [PL["yard"]])):
    if g.area < 60: continue
    x0, y0, x1, y1 = g.bounds; c = g.representative_point(); r = rng("cour", int(c.x), int(c.y))
    for _ in range(min(14, int(g.area / 190) + int(r.random() < .5))):
        q = np.array([r.uniform(x0, x1), r.uniform(y0, y1)])
        if inzone(*q) and look(PUB, *q) == 5 and free(q[0], q[1], 1.8): z, _ = ground(*q); trees_l.append((str(r.choice(["cailcedrat", "neem", "flamboyant", "cocotier"], p=[.2, .42, .16, .22])), q[0], q[1], z, r.random() * 6.28, float(r.uniform(.65, 1.0))))

# arbres relevés dans OpenStreetMap
for x, y, nm in Z["trees"]:
    if inzone(x, y) and free(x, y, .6): z, _ = ground(x, y); trees_l.append(("royal" if nm and "almier" in nm else "cailcedrat", x, y, z, 1.0, .95)); solids.append((x, y, .3, 4))

# ---------- port : conteneurs et grues ----------
containers = []; cranes = []
r = rng("port")
for g in list(getattr(PL["quay"], "geoms", [PL["quay"]])):
    if g.area < 900: continue
    b = g.buffer(-5); x0, y0, x1, y1 = g.bounds; a = np.array(g.minimum_rotated_rectangle.exterior.coords); ax = a[1] - a[0]; ax2 = a[2] - a[1]; ax = ax if np.hypot(*ax) > np.hypot(*ax2) else ax2; ax = ax / np.hypot(*ax); ay = np.array([-ax[1], ax[0]]); c0 = np.array([(x0 + x1) / 2, (y0 + y1) / 2]); R = np.hypot(x1 - x0, y1 - y0) / 2
    for u in np.arange(-R, R, 14.0):
        for v in np.arange(-R, R, 5.6):
            q = c0 + ax * u + ay * v
            if (int(v / 5.6) % 4) == 3 or r.random() < .35 or not inzone(q[0], q[1], 8): continue
            rect = shapely.geometry.Polygon([q + ax * 6.4 + ay * 1.5, q - ax * 6.4 + ay * 1.5, q - ax * 6.4 - ay * 1.5, q + ax * 6.4 - ay * 1.5])
            if b.contains(rect) and not any(look(BID, *(q + ax * d)) for d in (-6, -3, 0, 3, 6)) and free(q[0], q[1], 1.5):
                containers.append((q[0], q[1], float(height(*q)), float(np.arctan2(ax[1], ax[0])), int(r.choice([1, 2, 3], p=[.4, .4, .2])), int(r.integers(1e9))))
    if g.area > 9000:
        for u in (-.5, .1, .6):
            q = c0 + ax * R * u
            if inzone(*q) and look(BID, *q) == 0: cranes.append((q[0], q[1], float(height(*q)), float(np.arctan2(ax[1], ax[0]))))
# ---------- rochers de la corniche ----------
rocks = []
sh = PL["shore"]
for g in (list(sh.geoms) if hasattr(sh, "geoms") else [sh]):
    for s in np.arange(0, g.length, 2.6):
        p = np.array(g.interpolate(s).coords[0])
        if inzone(*p) and PL["quay"].distance(Point(p)) > 4 and PL["beach"].distance(Point(p)) > 4:
            r = rng("roc", int(p[0] * 3), int(p[1] * 3)); q = p + r.normal(0, 2.4, 2); rocks.append((q[0], q[1], float(r.uniform(-.7, .7)), int(r.integers(1e9))))

# ---------- halle du marché Kermel : étals en couronnes ----------
# Bâtiment réel, disposition intérieure inventée. Ajouté en dernier : rien d'autre ne bouge dans la ville.
import halle as HA
r = rng("kermel"); PAIR = .168


def hall_stall(a, rad, out, kinds, p):
    d = np.array([np.sin(a), -np.cos(a)]); q = HA.KC + d * rad; f = d if out else -d
    items.append((str(r.choice(kinds, p=p)), float(q[0]), float(q[1]), HA.FLOOR + .02, float(np.arctan2(f[1], f[0])), int(r.integers(1e9)))); solids.append((float(q[0]), float(q[1]), 1.05, 2.4))


for i in range(HA.N):
    a = i * 2 * np.pi / HA.N
    if i not in HA.DOORS:
        for g in (-1, 1): hall_stall(a + g * PAIR / 1.75, 19.2, False, ["stall_fruit", "stall_cloth", "stall_craft"], [.60, .24, .16])
        hall_stall(a, 11.2, True, ["stall_fruit", "stall_craft"], [.75, .25])
    if i % 4 == 2: hall_stall(a, 4.0, True, ["stall_fruit"], [1.0])
    b = a + np.pi / HA.N; q = HA.KC + HA.POST * np.array([np.sin(b), -np.cos(b)]); solids.append((float(q[0]), float(q[1]), .24, 4.0))
    if i % 2 == 0: q = HA.KC + HA.BULB * HA.way(i); lamps.append((float(q[0]), float(q[1]), HA.FLOOR + 5.6, .6))

if __name__ == "__main__":
    import collections
    print("objets", dict(collections.Counter(i[0] for i in items)))
    print("arbres", dict(collections.Counter(t[0] for t in trees_l)), "| garées", len(parked), "| lampes", len(lamps), "| feux", len(signals), "| arrêts", len(stops), "| conteneurs", len(containers), "| grues", len(cranes), "| rochers", len(rocks), "| câbles", len(wire_l))
    pickle.dump(dict(items=items, trees=trees_l, parked=parked, lamps=lamps, signals=signals, stops=stops, containers=containers, cranes=cranes, rocks=rocks, wires=wire_l, solids=solids), open(f"{OUT}/street.pkl", "wb"))
