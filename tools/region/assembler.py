"""Écrit game/assets/data/dakar.bin (secteurs, volumes lointains, relief, lignes) et les images de la région dans game/assets/region/."""
from base import *
import sys, zlib, time
from PIL import Image, ImageDraw
from multiprocessing import Pool
Image.MAX_IMAGE_PIXELS = None
GAME = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game", "assets"); os.makedirs(f"{GAME}/region", exist_ok=True)
T0 = time.time(); say = lambda *a: print("%5.0f s" % (time.time() - T0), *a, flush=True)
R = pickle.load(open(f"{SRC}/routes.pkl", "rb")); E, P, up = R["E"], R["P"], R["up"]
B = pickle.load(open(f"{SRC}/villes.pkl", "rb")); LI = pickle.load(open(f"{SRC}/lignes.pkl", "rb")); rg = np.random.default_rng(7)
# couloirs du TER et du BRT : ni bâtiment, ni arbre, ni ancienne voie ferrée dessus
WAY = {n: shapely.LineString(l["p"][:, :2]) for n, l in zip(("TER", "BRT"), LI)}; CO = [WAY["TER"].buffer(5.2), WAY["BRT"].buffer(4.6)] + [shapely.Point(*LI[1]["p"][i, :2]).buffer(52).intersection(WAY["BRT"].buffer(8.5)) for i in LI[1]["stop"]]; COR = shapely.union_all(CO); shapely.prepare(COR)
_hit = shapely.intersects(COR, shapely.polygons([shapely.linearrings(b[0]) for b in B])); print("bâtiments retirés des couloirs :", int(_hit.sum())); B = [b for b, h in zip(B, _hit) if not h]; _w = WAY["TER"].buffer(9); shapely.prepare(_w)
# auvents de péage et emprises contredites par une rue : la rue l'emporte, sinon les voitures traverseraient les murs
_P = shapely.polygons([shapely.linearrings(b[0]) for b in B]); _T = shapely.STRtree(_P); _out = set()
for a, b, k, f, w, ni, l, lv in E:
    if k <= 8 and up[a] + up[b] <= .6 and lv >= 0: g = shapely.LineString(l); _out |= {int(i) for i in _T.query(g, predicate="intersects") if _P[i].intersection(g).length > 2.5}
print("bâtiments en travers d'une rue, retirés :", len(_out)); B = [b for i, b in enumerate(B) if i not in _out]
E = [e for e in E if not (e[2] == 12 and _w.contains(shapely.LineString(e[6]).interpolate(.5, normalized=True)))]
I = lambda a: np.asarray(a, "i8")
BLK = 4                                                        # un bloc = 4 x 4 secteurs
secB, secR, secT, secO, secW = ({} for _ in range(5)); box = {}


def xy(p, s, base=400.0, k=50.0):
    """Deux coordonnées locales au secteur dans un entier : 2 cm près."""
    o = np.array([WEST + s[0] * SEC - base, SOUTH + s[1] * SEC - base]); q = np.clip(np.round((np.atleast_2d(p) - o) * k), 0, 65535).astype("i8"); return q[:, 0] | q[:, 1] << 16


def i32(a): return (np.asarray(a, "i8") & 0xffffffff).astype("u4").astype("<i4")


# ---------- bâtiments et volumes lointains ----------
def volume(Pt, s, zl, H_, wall, acc, win, gl, n, rcol):
    r = shapely.minimum_rotated_rectangle(shapely.Polygon(Pt)); c = np.array(r.exterior.coords)[:4] if r.geom_type == "Polygon" else None
    if c is None: return None
    u, v = c[1] - c[0], c[2] - c[1]; w, l = np.hypot(*u), np.hypot(*v); k = float(np.sqrt(np.clip(shapely.Polygon(Pt).area / max(w * l, 1e-6), .3, 1))); a = np.arctan2(u[1], u[0]) % np.pi
    if a >= np.pi / 2: a -= np.pi / 2; w, l = l, w
    b = (s[0] // BLK, s[1] // BLK); m = c.mean(0); q = xy(m, (b[0] * BLK, b[1] * BLK), 400, 40)[0]
    return b, w * l * H_, [q, int(w * k * 20) | int(min(l * k, 1600) * 20) << 16, int(np.clip(zl * 100 + 2000, 0, 65535)) | int(H_ * 100) << 16, int(rcol[0]) | int(rcol[1]) << 8 | int(rcol[2]) << 16 | int(a / (np.pi / 2) * 127) << 24, (wall + 1) | acc << 4 | win << 8 | gl << 16 | n << 24]


# murs tournés vers une rue : eux seuls portent boutiques, portes et rangées de fenêtres
from scipy.spatial import cKDTree
S, SW = [], []
for a, b, k, f, w, ni, l, lv in E:
    if k <= 8 and not lv:
        for q in range(len(l) - 1): m = max(1, int(np.hypot(*(l[q + 1] - l[q])) / 3)); S.append(l[q] + (l[q + 1] - l[q]) * (np.arange(m)[:, None] + .5) / m); SW += [w / 2] * m
KT = cKDTree(np.concatenate(S)); SW = np.array(SW); Pa = np.concatenate([b[0] for b in B]); Pn = np.concatenate([np.roll(b[0], -1, 0) for b in B]); tv = Pn - Pa; ln = np.hypot(*tv.T) + 1e-9; nv_ = np.stack([tv[:, 1], -tv[:, 0]], 1) / ln[:, None]
dd, ii = KT.query((Pa + Pn) / 2 + nv_ * 2.5); d0, _ = KT.query((Pa + Pn) / 2); FR = (dd < SW[ii] + 8.0) & (dd < d0) & (ln > 2.0); start = np.r_[0, np.cumsum([len(b[0]) for b in B])]
say("façades sur rue %.0f %% des murs" % (100 * FR.mean()), "| bâtiments sans façade sur rue %.0f %%" % (100 * np.mean([not FR[start[i]:start[i + 1]].any() for i in range(len(B))])))


def front(i):
    m = FR[start[i]:start[i + 1]][:30]
    if not m.any(): k = ln[start[i]:start[i + 1]][:30]; return 1 << int(k.argmax())
    return int((m * (1 << np.arange(len(m), dtype="i8"))).sum())


for i_, (Pt, Tr, zl, zh, H_, n, wall, acc, win, gl, roof, fl, rc) in enumerate(B):
    c = Pt.mean(0) if len(Pt) < 9 else np.array(shapely.Polygon(Pt).centroid.coords)[0]; s = sec_of(*c); zl = max(zl, -3.0)
    secB.setdefault(s, []).append(np.concatenate([[len(Pt) | len(Tr) << 8 | win << 16 | n << 24, gl | roof << 8 | ((wall + 1) | acc << 4) << 16 | fl << 24, int(zl * 100 + 2000) | int(H_ * 100) << 16,
                                                   int(rc[0]) | int(rc[1]) << 8 | int(rc[2]) << 16 | int(min((zh - zl) * 10, 127)) << 24, front(i_)], xy(Pt, s), Tr[:, 0].astype("i8") | Tr[:, 1].astype("i8") << 8 | Tr[:, 2].astype("i8") << 16]))
    v = volume(Pt, s, zl, H_, wall, acc, win, gl, n, rc)
    if v: box.setdefault(v[0], []).append(v[1:])
# Plateau détaillé : seulement ses volumes, pour le voir de loin
ZP = f"{os.environ['DAKAR_OUT']}/zone.pkl"
for b in pickle.load(open(ZP, "rb"))["buildings"]:
    q = max(parts(b["poly"]), key=lambda z: z.area, default=None)
    if q is None: continue
    c = np.array(q.centroid.coords)[0]
    if not inzone(*c): continue
    r = rg.random(3); v = volume(np.array(q.exterior.coords)[:-1, :2], sec_of(*c), float(height(*c)), b["floors"] * 3.1 + 1.0, int(r[0] * 15), int(r[1] * 12), 5 if b["floors"] > 3 else 2, 28, min(b["floors"], 27), (196, 190, 180))
    if v: box.setdefault(v[0], []).append(v[1:])
say("bâtiments", sum(map(len, secB.values())), "volumes", sum(map(len, box.values())))

# ---------- rues ----------
deg = np.zeros(len(P), "i4")
for e in E: deg[e[0]] += 1; deg[e[1]] += 1
inseg = lambda p: inzone(*p, 0.0)
for i, (a, b, k, f, w, ni, l, lv) in enumerate(E):
    m = l[len(l) // 2] if len(l) > 2 else (l[0] + l[-1]) / 2; s = sec_of(*m)
    if not (0 <= s[0] < NX and 0 <= s[1] < NY): continue
    if len(l) > 2:
        g = shapely.LineString(l).simplify(.12 if k <= 4 else .25); l = np.array(g.coords)
    secR.setdefault(s, []).append(np.concatenate([[a | min(deg[a], 7) << 20, b | min(deg[b], 7) << 20, k | f << 4 | int(w * 10) << 12 | min(len(l), 255) << 20, ni, int(up[a] * 100) | int(up[b] * 100) << 16], xy(l[:255], s)]))
say("rues", sum(map(len, secR.values())))

# ---------- occupation du sol à 4 m : où un arbre ou un poteau peut tenir ----------
tr, sh = grid(4.0); occ = rasterize([(shapely.Polygon(b[0]).buffer(1.2), 1) for b in B], out_shape=sh, transform=tr, fill=0, dtype="u1", all_touched=True)
road = rasterize([(shapely.LineString(e[6]).buffer(e[4] / 2 + .8), 1) for e in E if e[2] not in (8, 9)], out_shape=sh, transform=tr, fill=0, dtype="u1", all_touched=True) | rasterize([(COR.buffer(2.0), 1)], out_shape=sh, transform=tr, fill=0, dtype="u1", all_touched=True)
pix = lambda x, y: (np.clip(((NORTH - np.asarray(y)) / 4).astype(int), 0, sh[0] - 1), np.clip(((np.asarray(x) - WEST) / 4).astype(int), 0, sh[1] - 1))
town = nd.zoom(nd.gaussian_filter(occ[::8, ::8].astype("f4"), 3), 1, order=1)          # densité bâtie, 32 m
twn = lambda x, y: town[np.clip(((NORTH - np.asarray(y)) / 32).astype(int), 0, town.shape[0] - 1), np.clip(((np.asarray(x) - WEST) / 32).astype(int), 0, town.shape[1] - 1)]
say("occupation")

# ---------- arbres : densité tirée de la végétation vue par satellite ----------
r4, r8 = np.load(f"{SRC}/raster/B04.npy").astype("f4").squeeze(), np.load(f"{SRC}/raster/B08.npy").astype("f4").squeeze(); nv = (r8 - r4) / np.maximum(r8 + r4, 1)
at = lambda im, x, y: im[np.clip(((1649000 - np.asarray(y) - Y0) / 10).astype(int), 0, im.shape[0] - 1), np.clip(((np.asarray(x) + X0 - 223000) / 10).astype(int), 0, im.shape[1] - 1)]
lu, lg = load("base_land_use"); kd = {**{k: 1 for k in ("park", "garden", "cemetery", "zoo", "village_green", "golf_course", "grave_yard", "university", "hospital", "orchard", "plant_nursery", "nature_reserve", "national_park", "theme_park")}, **{k: 2 for k in ("farmland", "pitch", "track", "airfield", "salt_pond", "playground", "parking", "allotments")}}
green = rasterize([(g, kd[c]) for g, c in zip(lg, lu["class"]) if c in kd and g.geom_type.endswith("Polygon")], out_shape=sh, transform=tr, fill=0, dtype="u1")
ld, dg = load("base_land"); wood = rasterize([(g, 1) for g, s in zip(dg, ld.subtype) if s in ("forest",) and g.geom_type.endswith("Polygon")] or [(shapely.box(0, 0, 1, 1), 0)], out_shape=sh, transform=tr, fill=0, dtype="u1")
gx, gy = np.meshgrid(np.arange(WEST + 4, EAST, 7.0), np.arange(SOUTH + 4, NORTH, 7.0)); gx = (gx + rg.uniform(-3, 3, gx.shape)).ravel(); gy = (gy + rg.uniform(-3, 3, gy.shape)).ravel()
n_ = at(nv, gx, gy); dark = np.clip((950 - at(r4, gx, gy)) / 500, 0, 1); px = pix(gx, gy); tw = twn(gx, gy); gk = green[px]; wd = wood[px]
p = np.clip((n_ - .22) / .40, 0, 1) ** 1.5 * (.25 + .75 * dark) * np.where(wd > 0, .55, np.where(gk == 1, .75, np.where(tw > .10, .85, .085))) * np.where(gk == 2, .12, 1)
i = np.clip(((gx - WEST) / CELL).astype(int), 0, SD.shape[1] - 1); j = np.clip(((gy - SOUTH) / CELL).astype(int), 0, SD.shape[0] - 1); dsea = SD[j, i]
ok = (rg.random(len(gx)) < p) & (occ[px] == 0) & (road[px] == 0) & (dsea > 14) & ~((gx > ZONE[0]) & (gx < ZONE[2]) & (gy > ZONE[1]) & (gy < ZONE[3]))
TX, TY, TW, TD, TWd = gx[ok], gy[ok], tw[ok], dsea[ok], wd[ok]; real = np.array([np.array(q.coords)[0] for q, c in zip(dg, ld["class"]) if c == "tree" and q.geom_type == "Point"])
real = real[[WEST < a < EAST and SOUTH < b < NORTH and not inzone(a, b) for a, b in real]]; TX, TY = np.r_[TX, real[:, 0]], np.r_[TY, real[:, 1]]; TW = np.r_[TW, twn(*real.T)]; TD = np.r_[TD, np.full(len(real), 999.)]; TWd = np.r_[TWd, np.zeros(len(real))]
u = rg.random((len(TX), 3)); kind = np.where(TD < 260, np.where(u[:, 0] < .6, 3, 1), np.where(TW > .1, np.select([u[:, 0] < .42, u[:, 0] < .62, u[:, 0] < .76, u[:, 0] < .88], [1, 0, 2, 3], 4), np.select([u[:, 0] < .5, u[:, 0] < .72, (u[:, 0] < .9) & (TX > 12000)], [1, 0, 5], 1)))
for q in range(len(TX)):
    s = sec_of(TX[q], TY[q]); secT.setdefault(s, []).append([xy((TX[q], TY[q]), s)[0], int(kind[q]) | int(u[q, 1] * 255) << 8 | int(u[q, 2] * 255) << 16])
say("arbres", len(TX), np.bincount(kind.astype(int)).tolist())

# ---------- objets : lampadaires, pylônes, arrêts, étals, voitures garées ----------
LAMP, PYLON, STOP, CATEN, STALL, CAR, TANK, LIGHTS = range(8); nobj = np.zeros(8, int)


def face(t, sd): return np.arctan2(t[0] * sd, -t[1] * sd)          # regarde la rue, depuis son côté droit (sd = 1)


def put(k, x, y, rot, val=0, z=0.0):
    s = sec_of(x, y)
    if not (0 <= s[0] < NX and 0 <= s[1] < NY) or (inzone(x, y) and k != CATEN): return
    secO.setdefault(s, []).append([xy((x, y), s)[0], k | int((rot % (2 * np.pi)) / (2 * np.pi) * 1023) << 4 | val << 14, int(z * 100)]); nobj[k] += 1


RL = [shapely.LineString(q[6]) for q in E]; RT = shapely.STRtree(RL); RW = np.array([q[4] / 2 if q[2] <= 8 and up[q[0]] + up[q[1]] < .6 else -99 for q in E])


def clear(h, e, m):
    """Aucune autre chaussée à moins de m mètres : pas d'étal, de lampadaire ni de voiture garée au milieu d'une rue voisine."""
    g = shapely.Point(h); return all(i == e or RL[i].distance(g) > RW[i] + m for i in RT.query(g.buffer(14)))


inf, ig = load("base_infrastructure")
for c, g in zip(inf["class"], ig):
    if g.geom_type != "Point": continue
    x, y = g.x, g.y
    if c == "street_lamp": put(LAMP, x, y, rg.random() * 6.28)
    elif c == "power_tower": put(PYLON, x, y, rg.random() * 3.1)
    elif c == "storage_tank": pass
for e, (a, b, k, f, w, ni, l, lv) in enumerate(E):
    L = float(np.hypot(*np.diff(l, axis=0).T).sum()); sg = shapely.LineString(l); mid = sg.interpolate(L / 2); td = float(twn(mid.x, mid.y)); el = up[a] + up[b] > .6
    if k <= 3 or (k == 4 and td > .05 and f & 4):
        st = 36.0; off = w / 2 + 1.0
        for q in np.arange(st / 2, L, st):
            pt = np.array(sg.interpolate(q).coords)[0]; t = np.array(sg.interpolate(min(q + 1, L)).coords)[0] - np.array(sg.interpolate(max(q - 1, 0)).coords)[0]; t /= np.hypot(*t) + 1e-9
            for sd in ((1,) if f & 1 or k > 2 else (1, -1)):
                h = pt + np.array([t[1], -t[0]]) * off * sd; clear(h, e, .2) and put(LAMP, *h, face(t, sd), 0, up[a] + (up[b] - up[a]) * q / L)
    if el or k > 7 or k == 0: continue
    if td > .12:
        rate = (1 / 75 if k <= 5 else 1 / 300) * (L - 10)          # étals et tabliers : davantage sur les rues passantes
        for _ in range(rg.poisson(max(rate, 0))):
            q = rg.uniform(5, L - 5); pt = np.array(sg.interpolate(q).coords)[0]; t = np.array(sg.interpolate(min(q + 1, L)).coords)[0] - pt; t /= np.hypot(*t) + 1e-9; sd = rg.choice([1, -1]); h = pt + np.array([t[1], -t[0]]) * (w / 2 + 2.3) * sd
            if not occ[pix(*h)] and clear(h, e, 1.5): put(STALL, *h, face(t, sd), int(rg.integers(0, 7)))
        if k in (5, 6, 7, 4) and L > 24:
            for _ in range(rg.poisson((L - 20) / (46 if f & 4 else 62))):
                q = rg.uniform(10, L - 10); pt = np.array(sg.interpolate(q).coords)[0]; t = np.array(sg.interpolate(min(q + 1, L)).coords)[0] - pt; t /= np.hypot(*t) + 1e-9; sd = rg.choice([1, -1]); h = pt + np.array([t[1], -t[0]]) * (w / 2 + .4) * sd
                if not occ[pix(*h)] and clear(h, e, .9): put(CAR, *h, np.arctan2(t[0], -t[1]) + (np.pi if sd < 0 else 0), int(rg.choice(6, p=[.24, .26, .16, .08, .18, .08])) | int(rg.integers(0, 12)) << 3)
for l, kl in ((LI[0], CATEN),):
    q = l["p"]; stn = np.array(l["stop"])
    for i in range(20, len(q) - 20, 6):
        t = q[i + 1, :2] - q[i, :2]; t /= np.hypot(*t) + 1e-9
        if np.abs(stn - i).min() > 6: [put(kl, *(q[i, :2] + np.array([t[1], -t[0]]) * 5.5 * g), face(t, g), 0, q[i, 2] - float(height(*(q[i, :2] + np.array([t[1], -t[0]]) * 5.5 * g)))) for g in (1, -1)]
for c, g in zip(inf["class"], ig):          # arrêts de bus réels, tournés vers la rue
    if c == "bus_stop" and g.geom_type == "Point": put(STOP, g.x, g.y, rg.random() * 6.28)
for c, g in zip(inf["class"], ig):
    if c in ("wall", "fence", "city_wall") and g.geom_type == "LineString" and 3 < g.length:
        l = np.array(shapely.segmentize(g.simplify(.3), 60).coords); m = l.mean(0); s = sec_of(*m)
        for z in range(0, len(l) - 1, 4):
            q = l[z:z + 5]; s = sec_of(*q.mean(0))
            if 0 <= s[0] < NX and 0 <= s[1] < NY and not inzone(*q.mean(0)): secW.setdefault(s, []).append(np.concatenate([[len(q) | (0 if c == "wall" else 1) << 8], xy(q, s)]))
say("objets", dict(zip("lamp pylon stop caten stall car tank lights".split(), nobj.tolist())), "murs", sum(map(len, secW.values())))

# ---------- écriture ----------
head, blobs, pos = {}, [], 0


def blob(a, lvl=9):
    global pos
    raw = a if isinstance(a, bytes) else a.tobytes(); z = zlib.compress(raw, lvl); r = [pos, len(z), len(raw)]; blobs.append(z); pos += len(z); return r


idx = np.zeros((NY, NX, 3), "<i4")
for j in range(NY):
    for i in range(NX):
        s = (i, j); g = [secB.get(s, []), secR.get(s, []), secT.get(s, []), secO.get(s, []), secW.get(s, [])]
        if not any(len(q) for q in g): continue
        d = [np.concatenate([I(x) for x in q]) if len(q) else np.zeros(0, "i8") for q in g]; idx[j, i] = blob(i32(np.concatenate([np.array([len(q) for q in g] + [len(x) for x in d], "i8")] + d)))
say("secteurs", (idx[..., 1] > 0).sum(), "Mo", round(pos / 1e6, 1)); BX, BY = (NX + BLK - 1) // BLK, (NY + BLK - 1) // BLK; bid = np.zeros((BY, BX, 3), "<i4")
for (i, j), l in box.items():
    l.sort(key=lambda q: -q[0]); big = sum(q[0] > 1800 for q in l); bid[j, i] = blob(i32(np.concatenate([[len(l), big]] + [q[1] for q in l])))
say("volumes", round(pos / 1e6, 1))
head["index"] = blob(idx); head["boxes"] = blob(bid); hh = np.round(H * 20).astype("<i2"); head["relief"] = blob(hh); say("relief", round(pos / 1e6, 1))
head["lignes"] = [dict(nom=n, p=np.round(l["p"], 2).tolist(), arrets=l["stop"], noms=l["names"], trous=l["trous"]) for n, l in zip(("TER", "BRT"), LI)]
head["noms"] = [k for k, _ in sorted(R["names"].items(), key=lambda q: q[1])]; head["grille"] = dict(west=WEST, south=SOUTH, nx=NX, ny=NY, sec=SEC, cell=CELL, hx=H.shape[1], hy=H.shape[0], bx=BX, by=BY)
j = json.dumps(head, ensure_ascii=False, separators=(",", ":")).encode(); zj = zlib.compress(j, 9)
with open(f"{GAME}/data/dakar.bin", "wb") as f: f.write(struct.pack("<4sII", b"DKR1", len(zj), len(j))); f.write(zj); [f.write(b) for b in blobs]
say("dakar.bin", round(os.path.getsize(f"{GAME}/data/dakar.bin") / 1e6, 1), "Mo"); np.save(f"{SRC}/town.npy", town); np.save(f"{SRC}/occ.npy", occ)
