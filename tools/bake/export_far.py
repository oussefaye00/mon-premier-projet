"""Étape 10 : horizon. Volumes simples de tous les bâtiments (zone + anneau), relief à maille 32 m, distance au rivage."""
import pickle, json, os, time
import numpy as np, shapely
from shapely.geometry import box, Point
from scipy import ndimage as nd
from PIL import Image
from rasterio.features import rasterize
from rasterio.transform import from_origin
from common import *
from relief import T, height
import buildings as Bd
from facade_layers import F, WALLS, ACCENTS
from meshkit import Mesh, g3, write_meshes

DST = os.path.join(OUT, "tiles"); os.makedirs(DST, exist_ok=True)
CH = 512.0
Z = Bd.Z
LAND = Z["land"]; shapely.prepare(LAND)
NC = int(np.ceil((OUTER[2] - OUTER[0]) / CH))
M = {}
WIN = ["slide", "shut_closed", "naco", "shut_mix", "slide_grille", "ribbon", "brise_v"]
zb = box(*ZONE)
n = 0
for k, b in enumerate(Z["buildings"]):
    p = b["poly"]; c = p.centroid
    if not (OUTER[0] < c.x < OUTER[2] and OUTER[1] < c.y < OUTER[3]): continue
    inz = ZONE[0] <= c.x < ZONE[2] and ZONE[1] <= c.y < ZONE[3]
    if p.area < (30 if inz else 45): continue
    ch = (int((c.x - OUTER[0]) // CH), int((c.y - OUTER[1]) // CH)); m = M.setdefault(ch, Mesh())
    if inz:
        s = Bd.get(k); z0, z1, wall, acc, win = s.zmin, s.ztop if not s.hip else s.zroof + 1.2, s.wall, s.accent, s.win; hg, hf, fl = s.hg, s.hf, s.floors; ti, tj = Bd.tile_of(c.x, c.y); roof = "r_tile" if s.hip else ("r_metal" if s.style == "hangar" else "r_flat")
        q = p.simplify(1.2)
    else:
        r = rng("o", round(c.x), round(c.y)); fl = b["floors"]; hg, hf = 3.8, 3.1; q0 = np.array(p.exterior.coords); h = height(q0[:, 0], q0[:, 1]); z0 = float(h.min()) - .5; z1 = float(h.max()) + hg + (fl - 1) * hf + .8; wall = WALLS[int(r.choice(len(WALLS), p=Bd._w))][0]; acc = int(r.integers(12)); win = str(r.choice(WIN)); ti = tj = -1; roof = "r_flat" if r.random() < .93 else "r_metal"
        q = p.minimum_rotated_rectangle if p.area / p.minimum_rotated_rectangle.area > .8 or p.area < 200 else p.simplify(2.5)
    if q.geom_type != "Polygon" or q.is_empty: continue
    q = shapely.geometry.polygon.orient(q, 1); P = np.array(q.exterior.coords)[:-1, :2]; cu = (0, acc, ti + 1, tj + 1); n += 1
    for i in range(len(P)):
        a, d = P[i], P[(i + 1) % len(P)]; L = float(np.hypot(*(d - a)))
        if L < .8: continue
        t = (d - a) / L; nn = (t[1], 0, t[0]); w = max(1, round(L / 3.2)); v = max(1, round((z1 - z0) / hf))
        m.add([g3(*a, z0), g3(*d, z0), g3(*d, z1), g3(*a, z1)], nn, [[0, v], [w, v], [w, 0], [0, 0]], [(*wall, 0), (*wall, 0), (*wall, 200), (*wall, 200)], (F[win if L > 2.4 else "blank"], *cu[1:]), [0, 2, 1, 0, 3, 2])
    m.add(g3(P[:, 0], P[:, 1], np.full(len(P), z1)), (0, 1, 0), P * [1 / 3.2, -1 / 3.2], (176, 170, 158, 200), (F[roof], *cu[1:]), Bd.tri(P))
meshes = {}; org = {}
for (i, j), m in M.items():
    o = np.array([OUTER[0] + (i + .5) * CH, 0, -(OUTER[1] + (j + .5) * CH)], "f4"); m.arrays(); m.v = [m.v[0] - o]; meshes[f"b_{i}_{j}"] = m; org[f"b_{i}_{j}"] = o.tolist()
# relief lointain
ST = 4; X = np.arange(OUTER[0], OUTER[2] + 1, CELL * ST); Y = np.arange(OUTER[1], OUTER[3] + 1, CELL * ST)
K = 18
for i in range(0, len(X) - 1, K):
    for j in range(0, len(Y) - 1, K):
        x, y = X[i:i + K + 1], Y[j:j + K + 1]; gx, gy = np.meshgrid(x, y); h = height(gx, gy)
        if not LAND.intersects(box(x[0], y[0], x[-1], y[-1])): continue
        w = len(x); m = Mesh(); idx = []
        for a in range(len(y) - 1):
            for b in range(w - 1):
                if not LAND.intersects(box(x[b], y[a], x[b + 1], y[a + 1])): continue
                p = a * w + b; idx += [p, p + w, p + 1, p + 1, p + w, p + w + 1]
        if not idx: continue
        gz = np.stack([-(height(gx + 16, gy) - height(gx - 16, gy)) / 32, np.ones_like(h), (height(gx, gy + 16) - height(gx, gy - 16)) / 32], -1); gz /= np.linalg.norm(gz, axis=-1, keepdims=True)
        V = g3(gx.ravel(), gy.ravel(), np.maximum(h.ravel(), .35)); o = np.array([(x[0] + x[-1]) / 2, 0, -(y[0] + y[-1]) / 2], "f4"); idx = np.array(idx).reshape(-1, 3); q = V[idx[0]]
        if np.cross(q[1] - q[0], q[2] - q[0])[1] > 0: idx = idx[:, ::-1]
        m.add(V - o, gz.reshape(-1, 3), np.stack([(gx.ravel() - OUTER[0]) / (OUTER[2] - OUTER[0]), (OUTER[3] - gy.ravel()) / (OUTER[3] - OUTER[1])], -1), (255, 255, 255, 255), (0, 0, 0, 0), idx); meshes[f"g_{i // K}_{j // K}"] = m; org[f"g_{i // K}_{j // K}"] = o.tolist()
write_meshes(f"{DST}/far.dkl", meshes, dict(origins=org))
# distance au rivage : R = au large (0..160 m), G = terre
N = 1024; e = OUTER[2] - OUTER[0]; A = 1.5; ext = e * A; x0, y1 = OUTER[0] - e * (A - 1) / 2, OUTER[3] + e * (A - 1) / 2
lm = rasterize([(LAND, 1)], out_shape=(N * 2, N * 2), transform=from_origin(x0, y1, ext / N / 2, ext / N / 2), fill=0, dtype="uint8")
d = nd.distance_transform_edt(lm == 0) * ext / N / 2
Image.fromarray(np.stack([np.clip(np.sqrt(d / 160), 0, 1) * 255, lm * 255.0, lm * 0], -1).astype("u1")).resize((N, N), Image.BILINEAR).save(f"{OUT}/shore.png")
json.dump(dict(shore=[x0, y1, ext]), open(f"{OUT}/shore.json", "w"))
t = [(k, m.tris) for k, m in meshes.items()]
print("bâtiments", n, "| blocs", len(M), "triangles", sum(v for k, v in t if k[0] == "b"), "| relief", len(t) - len(M), "blocs", sum(v for k, v in t if k[0] == "g"), "triangles |", round(os.path.getsize(f"{DST}/far.dkl") / 1e6, 1), "Mo")
