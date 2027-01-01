"""Pose de vraies photos de matières (Poly Haven, CC0) dans les planches du jeu, sans changer leur teinte moyenne ni leur disposition.
Usage : photos.py <dossier des photos> <dossier des planches calculées> <sortie>
Chaque photo <nom>_Diffuse.jpg, _nor_gl.jpg, _Rough.jpg, _AO.jpg vient de https://polyhaven.com/a/<nom>, en 1K."""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage as nd
SRC, OLD, OUT = sys.argv[1:4]
Image.MAX_IMAGE_PIXELS = None
lin = lambda c: np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)
srgb = lambda c: np.where(c <= .0031308, c * 12.92, 1.055 * np.clip(c, 1e-9, None) ** (1 / 2.4) - .055)
N = 1024
# couche : (photo, répétitions, part de la photo dans la couleur, part de ses nuances de teinte)
SOLS = {0: ("asphalt_04", 1, 1, .5), 1: ("asphalt_02", 1, 1, .5), 2: ("brick_pavement_02", 2, 1, .6), 3: ("concrete_pavement", 2, 1, .6), 4: ("concrete_floor_worn_001", 1, 0, 1),
        5: ("sparse_grass", 2, 1, .8), 6: ("gravelly_sand", 2, 1, .5), 7: ("concrete_floor_worn_001", 1, 1, 1), 8: ("concrete_pavement", 2, 0, .5), 9: ("playground_sand", 2, 1, .6), 10: ("rocks_ground_02", 2, 1, 1),
        12: ("concrete_floor_worn_001", 1, 0, 1), 13: ("cobblestone_floor_04", 2, 1, .5)}


def photo(nm, k, n, tint=1.0):
    """Photo répétée k fois : nuances autour de 1 (linéaire), pente, rugosité, creux."""
    g = lambda s, m: np.asarray(Image.open(f"{SRC}/{nm}_{s}.jpg").convert(m).resize((n // k, n // k), Image.LANCZOS), "f4") / 255
    c = lin(g("Diffuse", "RGB")); s = n // k // 6; low = np.dstack([nd.gaussian_filter(c[..., i], s, mode="wrap") for i in range(3)]); c = c / (low * .55 + c.mean((0, 1)) * .45)        # taches larges atténuées : la répétition se voit moins
    l = c.mean(2, keepdims=True); c = l + (c - l) * tint; c /= c.mean((0, 1)); t = lambda a: np.tile(a, (k, k) + (1,) * (a.ndim - 2)); nr = g("nor_gl", "RGB")[..., :2]
    return t(c), t(nr), t(g("Rough", "L")), t(g("AO", "L"))


def sols():
    A, B = (np.asarray(Image.open(f"{OLD}/ground_{q}.png"), "f4") / 255 for q in "ab"); h = A.shape[0] // 4; O = [np.zeros((4 * N, 4 * N, 4), "f4") for _ in "ab"]
    for L in range(16):
        y, x = L // 4, L % 4; a, b = (np.dstack([nd.zoom(M[y * h:y * h + h, x * h:x * h + h, c], N / h, order=1, mode="grid-wrap", grid_mode=True) for c in range(4)]) for M in (A, B)); s = SOLS.get(L if L < 14 else 0)
        if s:
            nm, k, full, tint = s; c, nr, ro, ao = photo(nm, k, N, tint); m = lin(a[..., :3])
            a[..., :3] = srgb(np.clip((m.mean((0, 1)) if full else m) * c, 0, 1)); hgt = nd.gaussian_filter(c.mean(2), 2, mode="wrap"); hgt = (hgt - hgt.min()) / np.ptp(hgt)
            if full: a[..., 3] = hgt; b[..., :2] = nr; b[..., 2] = np.clip(ro * .5 + b[..., 2].mean() * .5, 0, 1); b[..., 3] = ao
            else: b[..., :2] = np.clip(b[..., :2] + nr - .5, 0, 1)
        O[0][y * N:y * N + N, x * N:x * N + N] = a; O[1][y * N:y * N + N, x * N:x * N + N] = b
    for M, q in zip(O, "ab"): Image.fromarray((np.clip(M, 0, 1) * 255 + .5).astype("u1"), "RGBA").save(f"{OUT}/ground_{q}.png")


def murs():
    """Grain d'enduit photographié, seulement sur les parties mates : ni les vitres ni les peintures brillantes."""
    A, B = (np.asarray(Image.open(f"{OLD}/facade_{q}.png"), "f4") / 255 for q in "ab"); n = 512; P = [photo("grey_plaster_02", 1, n, .5), photo("white_plaster_rough_01", 1, n, .35), photo("grey_plaster_02", 2, n, .5)]; A, B = A.copy(), B.copy()
    for y in range(A.shape[0] // n):
        for x in range(A.shape[1] // n):
            r = (slice(y * n, y * n + n), slice(x * n, x * n + n)); c, nr, _, _ = P[(x + 3 * y) % 3]; m = np.clip((B[r][..., 2] - .72) / .12, 0, 1)[..., None]
            A[r][..., :3] = srgb(np.clip(lin(A[r][..., :3]) * (1 + (np.clip(c, .35, 1.7) - 1) * .48 * m), 0, 1)); B[r][..., :2] = np.clip(B[r][..., :2] + (nr - .5) * .8 * m, 0, 1)
    for M, q in zip((A, B), "ab"): Image.fromarray((np.clip(M, 0, 1) * 255 + .5).astype("u1"), "RGBA").save(f"{OUT}/facade_{q}.png")


(sols() if "murs" not in sys.argv else 0); (murs() if "sols" not in sys.argv else 0); print("photos posées")
