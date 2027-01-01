"""Bâtiments de toute la région : emprise réelle, hauteur, matières plausibles, couleur de toit prise sur l'image satellite."""
from base import *
import sys, mapbox_earcut as ec
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "bake"))
from facade_layers import F, WALLS
from scipy.spatial import cKDTree
SAT = np.array([0, 6.4, 8.2, 10.4, 12.6, 14.4, 16.7, 21.5, 23.4, 29.9, 34.4, 38.0, 42.0, 60.0, 90.0])
LEV = np.array([1, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11.5, 13, 18, 27])
R = pickle.load(open(f"{SRC}/routes.pkl", "rb")); E = R["E"]
MARKED = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "reperes.json")))      # bâtiments remplacés par un modèle particulier


def sat():
    d = np.load(f"{SRC}/raster/TCI.npy").astype("f4"); return d          # 3, 3600, 5050 ; coin nord-ouest UTM 223000, 1649000


def satpix(d, x, y):
    c = np.clip(((np.asarray(x) + X0 - 223000) / 10).astype(int), 0, d.shape[2] - 1); r = np.clip(((1649000 - np.asarray(y) - Y0) / 10).astype(int), 0, d.shape[1] - 1)
    return d[:, r, c].T


def make():
    t, g = load("buildings_building", ["geometry", "names", "class", "subtype", "height", "num_floors", "is_underground"])
    c = shapely.centroid(g); cx, cy = shapely.get_x(c), shapely.get_y(c); ar = shapely.area(g)
    ok = (ar > 13) & (cx > WEST) & (cx < EAST) & (cy > SOUTH) & (cy < NORTH) & ~((cx >= ZONE[0]) & (cx < ZONE[2]) & (cy >= ZONE[1]) & (cy < ZONE[3])) & (t.is_underground.fillna(False).values != True)
    for x, y, r in MARKED["efface"]: ok &= np.hypot(cx - x, cy - y) > r
    ok = np.flatnonzero(ok); print("bâtiments gardés", len(ok), "sur", len(g))
    # hauteur satellite : moyenne des pixels bâtis dans chaque emprise
    with rasterio.open(f"{SRC}/raster/ob_3m.tif") as s: hb, pb = s.read(1), s.read(2); tr = s.transform
    u = shapely.transform(g[ok], lambda a: a + [X0, Y0]); lab = rasterize(((q, k + 1) for k, q in enumerate(u)), out_shape=hb.shape, transform=tr, fill=0, dtype="i4")
    n = len(ok) + 1; w = np.bincount(lab.ravel(), (pb * (pb > .3)).ravel(), n); s = np.bincount(lab.ravel(), (hb * pb * (pb > .3)).ravel(), n); hs = np.where(w > .3, s / np.maximum(w, 1e-6), 0)[1:]
    col = np.floor(((cx[ok] + X0) - tr.c) / 3).astype(int); row = np.floor((tr.f - (cy[ok] + Y0)) / 3).astype(int); inr = (col >= 0) & (row >= 0) & (col < hb.shape[1]) & (row < hb.shape[0]); p0 = np.zeros(len(ok)); p0[inr] = np.where(pb[row[inr], col[inr]] > .25, hb[row[inr], col[inr]], 0)
    hs = np.where(hs > 0, hs, p0); print("hauteur connue %.0f %%" % (100 * (hs > 0).mean()))
    # rues proches : commerces sur les grandes voies, porte du côté de la rue
    S, K = [], []
    for a, b, k, f, w2, ni, l, lv in E:
        if k <= 7 and not lv:
            for q in range(len(l) - 1): m = max(1, int(np.hypot(*(l[q + 1] - l[q])) / 9)); S.append(l[q] + (l[q + 1] - l[q]) * (np.arange(m)[:, None] + .5) / m); K += [k] * m
    S = np.concatenate(S); K = np.array(K); allr = cKDTree(S); big = cKDTree(S[K <= 4]); dr, ir = allr.query(np.column_stack([cx[ok], cy[ok]])); db, _ = big.query(np.column_stack([cx[ok], cy[ok]]))
    ind, ig = load("base_land_use", ["geometry", "subtype", "class"]); gz = [q for q, k in zip(ig, ind["class"]) if k in ("industrial", "military", "airfield", "military_airport")]; it = shapely.STRtree(gz); pt = shapely.points(cx[ok], cy[ok]); hit = np.zeros(len(ok), bool); hit[it.query(pt, "within")[0]] = True
    px = satpix(sat(), cx[ok], cy[ok]); rg = np.random.default_rng(221); out = []; pw = np.array([w for _, w in WALLS], float); pw /= pw.sum()
    WIN1 = [F[k] for k in ("shut_closed", "slide_grille", "grille", "naco", "shut_mix", "claustra_diamond", "blank", "slide")]; WIN2 = [F[k] for k in ("slide", "slide_grille", "shut_closed", "shut_mix", "loggia", "brise_v", "naco", "col_closed", "loggia_arch", "grille")]; TALL = [F[k] for k in ("slide", "ribbon", "glass_a", "brise_v", "brise_h", "loggia", "acp")]
    SHOP = [F[k] for k in ("g_roller", "g_boutique", "g_epicerie", "g_tissus", "g_phone", "g_vitrine", "g_roller2", "g_resto", "g_garage", "g_pharma")]; HOME = [F[k] for k in ("g_door", "g_wood", "g_garage", "g_col_door", "g_door")]
    fl0 = t.num_floors.values[ok]; ho = t.height.values[ok]; cls = t["class"].values[ok]; nom = t.nom.values[ok]; drop = 0
    for k, i in enumerate(ok):
        q = max(parts(g[i]), key=lambda z: z.area, default=None)
        if q is None: continue
        a = ar[i]; s1 = q.simplify(.35 if a < 400 else .7); q = s1 if s1.geom_type == "Polygon" and s1.area > .8 * q.area else q
        P = np.array(shapely.geometry.polygon.orient(q, 1).exterior.coords)[:-1, :2]
        if len(P) > 120: P = np.array(shapely.geometry.polygon.orient(q.simplify(2.0), 1).exterior.coords)[:-1, :2]
        if len(P) < 3 or len(P) > 250: drop += 1; continue
        T = ec.triangulate_float64(P, np.array([len(P)], "u4")).reshape(-1, 3)
        h = hs[k]; r = rg.random(6)
        if fl0[k] == fl0[k] and fl0[k] and fl0[k] < 60: n = int(fl0[k])
        elif h > 0: n = int(round(np.interp(h, SAT, LEV)))
        else: n = 1 if a < 120 or r[0] < .5 else 2
        n = max(1, min(n, 27)); mosque = cls[k] in ("mosque",) or (isinstance(nom[k], str) and "osqu" in nom[k] and "ue" in nom[k])
        shed = a > 450 and n <= 2 and (hit[k] or a > 1800 or cls[k] in ("warehouse", "industrial", "hangar")) and not mosque
        roof, rcol = F["r_flat"], px[k]
        wall = int(rg.choice(len(WALLS), p=pw)); acc = int(r[1] * 12); flags = 0
        if shed: H_ = 7.0 if h <= 0 else float(np.clip(h * .8, 5, 16)); win = F["corrugated"] if r[2] < .55 else F["g_hangar"]; gl = F["g_hangar"]; roof = F["r_metal"]; flags |= 1
        else:
            H_ = (3.6 if n > 1 else 3.3) + (n - 1) * 3.05 + .55; main = db[k] < 26 or (K[ir[k]] <= 5 and dr[k] < 16)
            if ho[k] == ho[k] and ho[k] > 2.5 and ho[k] < 130: H_ = float(ho[k])
            win = (TALL if n >= 9 else WIN1 if n <= 2 else WIN2)[int(r[2] * (7 if n >= 9 else 8 if n <= 2 else 10))]
            shop = r[3] < (.72 if main else .13) and a > 30; gl = SHOP[int(r[4] ** 1.3 * 10)] if shop else HOME[int(r[4] * 5)]
            if n == 1 and a < 60 and r[5] < .35: roof = F["r_metal"]
            if r[5] < .30 and n <= 4: wall = -1                                          # parpaing ou enduit gris : maison en chantier
            if r[5] > .45 and n >= 2 and a > 50: flags |= 2                                 # cage d'escalier sur la terrasse
            if .30 <= r[5] < .55 and n <= 4: flags |= 4                                     # fers en attente
        if mosque: flags |= 8; wall = 12; win = F["brise_egg"] if n > 1 else F["claustra_circle"]; gl = F["g_arcade"]; H_ = max(H_, 7.0)
        z = height(P[:, 0], P[:, 1]); out.append((P, T, float(z.min()), float(z.max()), H_, n, wall, acc, win, gl, roof, flags, rcol))
    print("écartés", drop); return out, cx, cy


if __name__ == "__main__":
    o, _, _ = make(); pickle.dump(o, open(f"{SRC}/villes.pkl", "wb"), 4)
    n = np.array([b[5] for b in o]); print("sommets", sum(len(b[0]) for b in o), "triangles de toit", sum(len(b[1]) for b in o), "étages", np.bincount(n)[:12], "sheds", sum(b[11] & 1 for b in o), "mosquées", sum((b[11] & 8) > 0 for b in o))
