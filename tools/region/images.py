"""Images de la région : sol satellite (4 couches), rivage, carte, et trame de toits pour les vues d'avion."""
from base import *
from PIL import Image, ImageDraw
from scipy.ndimage import map_coordinates
import sys
GAME = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game", "assets", "region"); os.makedirs(GAME, exist_ok=True)
Image.MAX_IMAGE_PIXELS = None
R = pickle.load(open(f"{SRC}/routes.pkl", "rb")); E = R["E"]; town = np.load(f"{SRC}/town.npy"); w, wg = load("base_water")
SX, SY = EAST - WEST, NORTH - SOUTH


TUN = 8


def water(res):
    tr, sh = grid(res); m = rasterize([(g, 1) for g, s in zip(wg, w.subtype) if s in ("lake", "pond", "reservoir", "river", "water", "human_made") and g.geom_type.endswith("Polygon")], out_shape=sh, transform=tr, fill=0, dtype="u1")
    ln = [(g.buffer(2.0), 1) for g, s in zip(wg, w.subtype) if s in ("canal",) and g.geom_type.endswith("LineString")]
    return np.maximum(m, rasterize(ln, out_shape=sh, transform=tr, fill=0, dtype="u1"))


def sat():
    d = np.load(f"{SRC}/raster/TCI.npy"); wt = Image.fromarray(water(8.0) * 255); W_, H_ = 5120, 3584
    x = WEST + (np.arange(W_) + .5) * SX / W_; y = NORTH - (np.arange(H_) + .5) * SY / H_; cx = (x + X0 - 223000) / 10 - .5; cy = (1649000 - y - Y0) / 10 - .5; yy, xx = np.meshgrid(cy, cx, indexing="ij")
    im = np.stack([map_coordinates(d[k].astype("f4"), [yy, xx], order=1, mode="nearest") for k in range(3)], -1)
    # fond marin sous la mer du jeu : sable qui s'assombrit
    a = np.array(wt.resize((W_, H_), Image.BOX)); tw = np.array(Image.fromarray(np.clip(town * 400, 0, 255).astype("u1")).resize((W_, H_), Image.BILINEAR)); al = np.where(a > 100, 0, 128 + np.minimum(tw.astype(int), 255) // 2).astype("u1")          # alpha : 0 eau ; 128 à 255 densité bâtie
    rd = Image.new("L", (W_, H_), 0); dr = ImageDraw.Draw(rd); col = Image.new("RGB", (W_, H_)); dc = ImageDraw.Draw(col)
    for e in E:          # les grandes voies, trop fines pour l'image à 10 m, sont soulignées
        if e[2] <= 4 and not (e[3] & TUN): p = [((a - WEST) / SX * W_, (NORTH - b) / SY * H_) for a, b in e[6]]; dr.line(p, fill=(150 if e[2] <= 2 else 110), width=2 if e[2] <= 1 else 1); dc.line(p, fill=(104, 100, 98), width=3)
    m = np.array(rd)[..., None] / 255.0; im = im * (1 - m) + np.array(col) * m
    o = np.dstack([np.clip(im, 0, 255).astype("u1"), al])
    Image.fromarray(o).save(f"{GAME}/sol.png")          # importée en quatre couches de 2560 x 1792


def shore():
    sd = Image.fromarray(SD[::-1]).resize((2528, 1808), Image.BILINEAR); d = np.array(sd); Image.fromarray((np.sqrt(np.clip(np.where(d < 0, -d, 0) / 160, 0, 1)) * 255).astype("u1")).save(f"{GAME}/rivage.png")


def roofs():
    """Un kilomètre carré réel de Pikine, rendu répétable : toits clairs, rues de sable."""
    B = [b for b in pickle.load(open(f"{SRC}/villes.pkl", "rb")) if 3900 < b[0][0][0] < 5150 and 9400 < b[0][0][1] < 10650]; n = 2048; k = n / 1024; im = Image.new("L", (n, n), 96); d = ImageDraw.Draw(im); r = np.random.default_rng(3)
    for dx in (-1024, 0, 1024):
        for dy in (-1024, 0, 1024):
            for b in B:
                c = b[0].mean(0)
                if not (4000 <= c[0] < 5024 and 9500 <= c[1] < 10524): continue
                q = (b[0] - (4000, 9500) + (dx, dy)) * k
                if q.max() < 0 or q.min() > n: continue
                g = int(128 + (hash(tuple(c.round(1))) % 90)); d.polygon([(a + 2.4, n - b_ + 1.6) for a, b_ in q], fill=58); d.polygon([(a, n - b_) for a, b_ in q], fill=g)
    im.resize((1024, 1024), Image.LANCZOS).save(f"{GAME}/toits.png")


def carte():
    k = 1 / 10.0; S2 = 2; W_, H_ = int(SX * k), int(SY * k); W_, H_ = W_ // 4 * 4, H_ // 4 * 4; im = Image.new("RGB", (W_ * S2, H_ * S2), (244, 232, 206)); d = ImageDraw.Draw(im); f = W_ * S2 / SX
    px = lambda a: [((x - WEST) * f, (NORTH - y) * f) for x, y in np.asarray(a)[:, :2]]
    sea = Image.fromarray(((SD[::-1] < 0) * 255).astype("u1")).resize(im.size, Image.BILINEAR).point(lambda v: 255 if v > 127 else 0)
    lu, lg = load("base_land_use"); ld, dg = load("base_land")
    tw = Image.fromarray(np.clip(town * 900, 0, 255).astype("u1")).resize(im.size, Image.BILINEAR); im.paste((233, 214, 184), (0, 0), tw); d = ImageDraw.Draw(im)
    for c, g in list(zip(lu["class"], lg)) + [("park", g) for g, s in zip(dg, ld.subtype) if s == "forest"]:
        col = {"park": (176, 204, 142), "garden": (176, 204, 142), "golf_course": (176, 204, 142), "cemetery": (196, 210, 164), "zoo": (176, 204, 142), "farmland": (224, 224, 178), "orchard": (200, 214, 160), "stadium": (214, 168, 128), "industrial": (222, 210, 200), "university": (230, 206, 170), "airfield": (216, 210, 204)}.get(c)
        if col:
            for q in parts(g): d.polygon(px(q.exterior.coords), fill=col)
    for g, s in zip(wg, w.subtype):
        if s in ("lake", "pond", "reservoir", "river", "water"):
            for q in parts(g): d.polygon(px(q.exterior.coords), fill=(128, 188, 206))
    im.paste((110, 176, 200), (0, 0), sea); d = ImageDraw.Draw(im); WD = {0: 9, 1: 8, 2: 7, 3: 6, 4: 4, 5: 3, 6: 2, 7: 1, 8: 1}; CO = {0: (222, 120, 62), 1: (236, 152, 74), 2: (246, 186, 92), 3: (250, 208, 120), 4: (255, 250, 236)}
    for hi in (0, 1):
        for e in sorted(E, key=lambda e: -e[2]):
            if e[2] in WD:
                if hi == 0 and e[2] <= 4: d.line(px(e[6]), fill=(166, 120, 84), width=WD[e[2]] + 3)
                elif hi == 1: d.line(px(e[6]), fill=CO.get(e[2], (255, 252, 244)), width=WD[e[2]])
            elif e[2] == 12 and hi: d.line(px(e[6]), fill=(96, 84, 96), width=2)
    for l, c in zip(pickle.load(open(f"{SRC}/lignes.pkl", "rb")), ((62, 78, 140), (190, 40, 46))):
        d.line(px(l["p"]), fill=c, width=6)
        for i in l["stop"]: x, y = px(l["p"][i:i + 1])[0]; d.ellipse([x - 9, y - 9, x + 9, y + 9], fill=(255, 250, 240), outline=c, width=4)
    im.resize((W_, H_), Image.LANCZOS).save(f"{GAME}/carte.webp", quality=88, method=4); print("carte", W_, H_)


if __name__ == "__main__":
    for f in (sys.argv[1:] or ["sat", "shore", "roofs", "carte"]): globals()[f]()
