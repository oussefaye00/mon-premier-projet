"""Bruits raccordables (se répètent sans couture), en numpy pur."""
import numpy as np


def fbm(n, seed, beta=2.0, lo=1, hi=None):
    """Bruit fractal raccordable n x n, valeurs 0..1. beta : pente du spectre ; lo..hi : fréquences conservées."""
    r = np.random.default_rng(seed)
    f = np.fft.fftfreq(n) * n
    k = np.hypot(*np.meshgrid(f, f)); k[0, 0] = 1
    a = k ** (-beta / 2) * (k >= lo) * (k <= (hi or n))
    z = np.fft.ifft2(np.fft.fft2(r.normal(size=(n, n))) * a).real
    z = (z - z.mean()) / (z.std() + 1e-9)
    return np.clip(z / 5 + .5, 0, 1)


def fbm2(n, seed, kx, ky, beta=1.5):
    """Bruit étiré : kx, ky dilatent les fréquences (coulures, veines, ondulations)."""
    r = np.random.default_rng(seed)
    f = np.fft.fftfreq(n) * n
    fx, fy = np.meshgrid(f, f)
    k = np.hypot(fx * kx, fy * ky); k[0, 0] = 1
    z = np.fft.ifft2(np.fft.fft2(r.normal(size=(n, n))) * k ** (-beta)).real
    z = (z - z.mean()) / (z.std() + 1e-9)
    return np.clip(z / 5 + .5, 0, 1)


def voronoi(n, cells, seed, jitter=.9):
    """Distances F1, F2 et numéro de cellule, raccordables."""
    r = np.random.default_rng(seed)
    from scipy.spatial import cKDTree
    g = np.stack(np.meshgrid(np.arange(cells), np.arange(cells)), -1).reshape(-1, 2)
    p = (g + .5 + jitter * (r.random((len(g), 2)) - .5)) / cells * n
    q = np.concatenate([p + [dx * n, dy * n] for dx in (-1, 0, 1) for dy in (-1, 0, 1)])
    yy, xx = np.mgrid[0:n, 0:n]
    d, i = cKDTree(q).query(np.stack([xx.ravel() + .5, yy.ravel() + .5], -1), k=2)
    return d[:, 0].reshape(n, n), d[:, 1].reshape(n, n), (i[:, 0] % len(p)).reshape(n, n)


def normal(h, s):
    """Normale (x, haut de l'image) à partir d'un relief raccordable, s = force."""
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * s
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * s
    l = np.sqrt(dx * dx + dy * dy + 1)
    return -dx / l, dy / l


def mix(a, b, t):
    t = np.asarray(t)
    if np.ndim(a) == 3 or np.ndim(b) == 3 or np.ndim(a) == 1:
        t = t[..., None]
    return a * (1 - t) + b * t


def sm(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def rgb(*c):
    return np.array(c, float) / 255
