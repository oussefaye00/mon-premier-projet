"""Région de Dakar : repère, lecture des données et relief à 16 m. Tout est en mètres autour de la Place de l'Indépendance (x est, y nord)."""
import os, pickle, heapq, json, zlib, struct
import numpy as np, shapely, pyarrow.parquet as pq, rasterio
from pyproj import Transformer
from scipy import ndimage as nd
from rasterio.features import rasterize
from rasterio.transform import from_origin
from rasterio.warp import reproject, Resampling

SRC = os.environ["DAKAR_REGION"]                    # dossier de travail : overture/ et raster/
X0, Y0 = 238096.97766930223, 1623168.8151980098
SEC = 256.0                                         # côté d'un secteur
WEST, SOUTH, NX, NY = -15104.0, -10240.0, 197, 141
EAST, NORTH = WEST + NX * SEC, SOUTH + NY * SEC
CELL = 16.0
ZONE = (-768.0, -640.0, 640.0, 768.0)               # Plateau détaillé, fabriqué à part (tools/bake)
_T = Transformer.from_crs(4326, 32628, always_xy=True)


def local(g):
    return shapely.transform(g, lambda a: np.column_stack(_T.transform(a[:, 0], a[:, 1])) - [X0, Y0])


def load(name, cols=None):
    t = pq.read_table(f"{SRC}/overture/{name}.parquet", columns=cols).to_pandas()
    g = local(shapely.from_wkb(t.geometry.values)); del t["geometry"]
    if "names" in t: t["nom"] = [v["primary"] if v else "" for v in t.names]
    return t, g


def parts(g, kind="Polygon"):
    if g is None or g.is_empty: return []
    return [q for q in shapely.get_parts(g) if q.geom_type == kind] if not g.geom_type == kind else [g]


def cached(name, f):
    p = f"{SRC}/{name}.pkl"
    if os.path.exists(p): return pickle.load(open(p, "rb"))
    v = f(); pickle.dump(v, open(p, "wb"), 4); return v


def grid(res):
    w, h = int((EAST - WEST) / res), int((NORTH - SOUTH) / res)
    return from_origin(WEST, NORTH, res, res), (h, w)


def relief():
    W, _ = load("base_water", ["geometry", "subtype", "class", "names"])
    w, g = load("base_water")
    sea = [q for s, q in zip(w.subtype, g) if s == "ocean"]
    R = 8.0; tr, sh = grid(R); tu = from_origin(WEST + X0, NORTH + Y0, R, R)
    lm = rasterize([(s, 1) for s in sea if s.geom_type.endswith("Polygon")], out_shape=sh, transform=tr, fill=0, dtype="u1") == 0
    d = np.zeros(sh, "f4")
    with rasterio.open(f"{SRC}/raster/dem.tif") as s: reproject(rasterio.band(s, 1), d, dst_transform=tu, dst_crs="EPSG:32628", resampling=Resampling.cubic)
    pr = np.zeros(sh, "f4")
    with rasterio.open(f"{SRC}/raster/ob_3m.tif") as s: reproject(rasterio.band(s, 2), pr, dst_transform=tu, dst_crs="EPSG:32628", resampling=Resampling.average)
    # le satellite voit les toits : en ville on garde le bas du relief, ailleurs le relief lui-même
    k = 4; s = d[::k, ::k]; low = nd.percentile_filter(nd.minimum_filter(s, 1), 18, size=5); low = nd.zoom(low, k, order=1)[:sh[0], :sh[1]]
    low = np.pad(low, ((0, sh[0] - low.shape[0]), (0, sh[1] - low.shape[1])), mode="edge")
    town = np.clip(nd.gaussian_filter(nd.maximum_filter(pr, 5), 4) * 3, 0, 1)
    t = nd.gaussian_filter(d * (1 - town) + low * town, 2.6)
    sd = np.where(lm, nd.distance_transform_edt(lm), -nd.distance_transform_edt(~lm)) * R
    sd = nd.gaussian_filter(sd, .8)
    land = np.minimum(np.maximum(t, .9), .12 + sd * .11 + np.maximum(sd - 25, 0) * .35)          # plage ou rive en pente douce
    h = np.where(sd > 0, land, np.maximum(sd * .10, -9.0))
    # noeuds de la grille : x = WEST + i*16, y = SOUTH + j*16
    nx, ny = int((EAST - WEST) / CELL) + 1, int((NORTH - SOUTH) / CELL) + 1
    gx = (np.arange(nx) * CELL) / R - .5; gy = (NORTH - (SOUTH + np.arange(ny) * CELL)) / R - .5
    yy, xx = np.meshgrid(gy, gx, indexing="ij")
    return dict(h=nd.map_coordinates(h, [yy, xx], order=1, mode="nearest").astype("f4"), sd=nd.map_coordinates(sd, [yy, xx], order=1, mode="nearest").astype("f4"))


_r = cached("relief", relief)
H, SD = _r["h"], _r["sd"]
# collines des Mamelles : le lissage des toits les avait rabotées ; on leur rend leur sommet relevé (93 et 104 m)
for _x, _y, _t, _s in ((-6746.0, 5921.0, 93.0, 75.0), (-7462.0, 6110.0, 104.0, 75.0)):
    _X, _Y = np.meshgrid(WEST + np.arange(H.shape[1]) * CELL, SOUTH + np.arange(H.shape[0]) * CELL); _d = np.hypot(_X - _x, _Y - _y); H[:] += np.where(SD > 0, np.exp(-(_d / _s) ** 2) * (_t - H[int((_y - SOUTH) // CELL), int((_x - WEST) // CELL)]), 0)
# raccord avec le Plateau : même sol de part et d'autre de sa limite
_z = f"{os.environ.get('DAKAR_OUT', '')}/zone.pkl"
if os.path.exists(_z):
    T = pickle.load(open(_z, "rb"))["T"]; O = (-1792.0, -1664.0)
    nx, ny = H.shape[1], H.shape[0]; X = WEST + np.arange(nx) * CELL; Y = SOUTH + np.arange(ny) * CELL
    ii = np.where((X >= O[0]) & (X <= 1656))[0]; jj = np.where((Y >= O[1]) & (Y <= 1784))[0]
    sub = T[np.ix_(((Y[jj] - O[1]) / 8).astype(int), ((X[ii] - O[0]) / 8).astype(int))]
    ex = np.maximum(np.maximum(ZONE[0] - X[ii], X[ii] - ZONE[2]), 0)[None, :]; ey = np.maximum(np.maximum(ZONE[1] - Y[jj], Y[jj] - ZONE[3]), 0)[:, None]
    k = np.clip(1 - np.hypot(ex, ey) / 700, 0, 1); sel = np.ix_(jj, ii); m = (SD[sel] > 12) | (k > .97)
    H[sel] = np.where(m, H[sel] * (1 - k) + sub * k, H[sel])


def height(x, y):
    """Hauteur sur les triangles du sol, comme dans le jeu (diagonale du coin sud-ouest au coin nord-est)."""
    fx = np.clip((np.asarray(x, float) - WEST) / CELL, 0, H.shape[1] - 1.001); fy = np.clip((np.asarray(y, float) - SOUTH) / CELL, 0, H.shape[0] - 1.001)
    i, j = fx.astype(int), fy.astype(int); u, v = fx - i, fy - j
    a, b, c, d = H[j, i], H[j, i + 1], H[j + 1, i], H[j + 1, i + 1]
    return np.where(u > v, a + (b - a) * u + (d - b) * v, a + (d - c) * u + (c - a) * v)


def sec_of(x, y):
    return int((x - WEST) // SEC), int((y - SOUTH) // SEC)


def inzone(x, y, m=0.0):
    return ZONE[0] - m <= x < ZONE[2] + m and ZONE[1] - m <= y < ZONE[3] + m
