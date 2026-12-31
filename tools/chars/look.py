"""Aperçu rapide de maillages : rendu orthographique ombré, en numpy (tri par profondeur)."""
import numpy as np
from PIL import Image


def shade(V, tri, col, yaw=0, h=640, w=360, cx=0, cy=.9, s=340, light=(.4, .6, .7)):
    a = np.radians(yaw); R = np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]]); P = V @ R.T
    img = np.full((h, w, 3), (.80, .84, .88)); zb = np.full((h, w), -9e9)
    X = (P[:, 0] - cx) * s + w / 2; Y = h / 2 - (P[:, 1] - cy) * s; Z = P[:, 2]
    n = np.cross(P[tri[:, 1]] - P[tri[:, 0]], P[tri[:, 2]] - P[tri[:, 0]]); n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
    L = np.array(light) / np.linalg.norm(light); k = .42 + .62 * np.clip(n @ L, 0, 1)
    for t in np.where(n[:, 2] > 0)[0]:
        i = tri[t]; x, y = X[i], Y[i]; x0, x1, y0, y1 = int(max(0, np.floor(x.min()))), int(min(w - 1, np.ceil(x.max()))), int(max(0, np.floor(y.min()))), int(min(h - 1, np.ceil(y.max())))
        if x1 < x0 or y1 < y0: continue
        d = (y[1] - y[2]) * (x[0] - x[2]) + (x[2] - x[1]) * (y[0] - y[2])
        if abs(d) < 1e-9: continue
        yy, xx = np.mgrid[y0:y1 + 1, x0:x1 + 1]; a_ = ((y[1] - y[2]) * (xx - x[2]) + (x[2] - x[1]) * (yy - y[2])) / d; b_ = ((y[2] - y[0]) * (xx - x[2]) + (x[0] - x[2]) * (yy - y[2])) / d; c_ = 1 - a_ - b_
        m = (a_ >= -1e-6) & (b_ >= -1e-6) & (c_ >= -1e-6); z = a_ * Z[i[0]] + b_ * Z[i[1]] + c_ * Z[i[2]]; q = m & (z > zb[y0:y1 + 1, x0:x1 + 1])
        zb[y0:y1 + 1, x0:x1 + 1][q] = z[q]; cc = col[i]; img[y0:y1 + 1, x0:x1 + 1][q] = ((a_[..., None] * cc[0] + b_[..., None] * cc[1] + c_[..., None] * cc[2]) * k[t])[q]
    return Image.fromarray((np.clip(img, 0, 1) * 255).astype("u1"))
