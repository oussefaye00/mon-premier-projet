"""Repère et réglages communs à la fabrication d'une zone."""
import os, sys
import numpy as np, shapely
from pyproj import Transformer

# Origine du jeu : centre de la Place de l'Indépendance, UTM 28N
X0, Y0 = 238096.97766930223, 1623168.8151980098
TILE = 128.0                                     # côté d'une dalle (m)
ZONE = (-768.0, -640.0, 640.0, 768.0)            # ouest, sud, est, nord : zone jouable
OUTER = (-1792.0, -1664.0, 1664.0, 1792.0)       # anneau visible au loin, non accessible
CELL = 8.0                                       # maille du relief
SIDEWALK_H = 0.15

WORK = os.environ.get("DAKAR_WORK", "/tmp/claude-0/s/645757009633/scratchpad/geo_work")
OUT = os.environ.get("DAKAR_OUT", os.path.join(WORK, "bake"))
os.makedirs(OUT, exist_ok=True)

_T = Transformer.from_crs(4326, 32628, always_xy=True)


def to_local(geom):
    """WGS84 -> mètres autour de la Place (x = est, y = nord)."""
    return shapely.transform(geom, lambda a: np.column_stack(_T.transform(a[:, 0], a[:, 1])) - np.array([X0, Y0]))


def primary_name(v):
    try:
        return v["primary"]
    except Exception:
        return None


def tiles(zone=ZONE):
    nx = int((zone[2] - zone[0]) / TILE)
    ny = int((zone[3] - zone[1]) / TILE)
    for j in range(ny):
        for i in range(nx):
            yield i, j, (zone[0] + i * TILE, zone[1] + j * TILE, zone[0] + (i + 1) * TILE, zone[1] + (j + 1) * TILE)


def rng(*key):
    """Aléa reproductible : même clé, même résultat."""
    h = 1469598103934665603
    for k in key:
        for b in str(k).encode():
            h = ((h ^ b) * 1099511628211) & 0xFFFFFFFFFFFFFFFF
    return np.random.default_rng(h)
