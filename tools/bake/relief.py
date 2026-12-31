"""Hauteur du sol nu, partagée par toutes les étapes."""
import pickle
import numpy as np
from common import *

T = pickle.load(open(f"{OUT}/zone.pkl", "rb"))["T"]


def height(x, y):
    """Interpolation bilinéaire sur la grille de 8 m ; accepte nombres et tableaux."""
    fx = np.clip((np.asarray(x, float) - OUTER[0]) / CELL, 0, T.shape[1] - 1.001)
    fy = np.clip((np.asarray(y, float) - OUTER[1]) / CELL, 0, T.shape[0] - 1.001)
    i, j = fx.astype(int), fy.astype(int)
    u, v = fx - i, fy - j
    return (T[j, i] * (1 - u) + T[j, i + 1] * u) * (1 - v) + (T[j + 1, i] * (1 - u) + T[j + 1, i + 1] * u) * v


_gy, _gx = np.gradient(T, CELL)


def normal(x, y):
    fx = np.clip((np.asarray(x, float) - OUTER[0]) / CELL, 0, T.shape[1] - 1.001)
    fy = np.clip((np.asarray(y, float) - OUTER[1]) / CELL, 0, T.shape[0] - 1.001)
    i, j = np.round(fx).astype(int), np.round(fy).astype(int)
    n = np.stack([-_gx[j, i], np.ones_like(_gx[j, i]), _gy[j, i]], -1)
    return (n / np.linalg.norm(n, axis=-1, keepdims=True)).astype("f4")
