"""Halle du marché Kermel : mesures communes au bâtiment, aux étals et aux cheminements.
L'emprise et la position viennent des données ouvertes ; l'intérieur (colonnes, étals, allées, perrons) est une interprétation."""
import numpy as np
from relief import height

KC = np.array([308.6, 119.8]); R = 23.6; N = 16; ANG = np.pi / N
AP, W = R * np.cos(ANG), 2 * R * np.sin(ANG)          # distance du centre aux murs, largeur d'un pan
FLOOR = 13.55                                         # niveau du sol de la halle
DOORS = (0, 4, 8, 12); EDGE = AP + 1.8                # pans percés d'une porte, bord du perron
STEP, TREAD, WIDE = .165, .32, W + .2                 # contremarche, giron, largeur des marches
POST, BULB = 13.0, 15.3                               # colonnes, lampes


def way(i):
    """Direction (est, nord) du pan i."""
    a = i * 2 * np.pi / N; return np.array([np.sin(a), -np.cos(a)])


def stairs(i):
    """Marches d'une porte : nombre de contremarches, longueur au sol, dénivelé."""
    d = way(i); n, run, dz = 1, 0.0, 0.0
    for _ in range(4): dz = FLOOR - float(height(*(KC + d * (EDGE + run)))) - .1; n = max(1, int(np.ceil(dz / STEP))); run = (n - 1) * TREAD
    return n, run, dz


def level(x, y, base):
    """Hauteur praticable au point (x, y) : sol de la halle, marches, sinon « base »."""
    q = np.array([x, y]) - KC; r = float(np.hypot(*q))
    if r > EDGE + 4: return base
    for i in DOORS:
        d = way(i); u, v = float(q @ d), abs(float(q @ [d[1], -d[0]]))
        if u > AP - 1 and v < WIDE / 2:
            n, run, dz = stairs(i); return FLOOR if u <= EDGE else FLOOR - dz * min(1.0, (u - EDGE) / (run + .3))
    return FLOOR if r < AP else base
