"""Quatorze matières de sol raccordables, 512 x 512, calculées. A = couleur + relief, B = normale x, y, rugosité, occlusion."""
import sys, os
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
from noise import *

N = 512
OUT = sys.argv[1]


def base(c, seed, amp=.12, beta=1.6):
    return rgb(*c) * (1 - amp + 2 * amp * fbm(N, seed, beta))[..., None]


def cracks(seed, cells=5, w=1.4):
    f1, f2, _ = voronoi(N, cells, seed)
    wob = fbm(N, seed + 1, 1.6)
    return sm(w * 1.6, w * .3, f2 - f1) * sm(.46, .58, wob)


def grid(nx, ny, off=0.0, gap=1.6, seed=0):
    """Pavage nx x ny par texture, décalé d'un rang sur l'autre. Rend (joint, bord arrondi, tirage par pavé)."""
    y, x = np.mgrid[0:N, 0:N] + .5
    row = np.floor(y / N * ny).astype(int)
    u = (x / N * nx + off * (row % 2)) % nx
    col = np.floor(u).astype(int)
    dx = np.minimum(u % 1, 1 - u % 1) * N / nx
    v = y / N * ny % 1
    dy = np.minimum(v, 1 - v) * N / ny
    d = np.minimum(dx, dy)
    r = np.random.default_rng(seed).random((ny, nx))[row, col]
    return sm(gap, gap * .4, d), sm(0, gap * 3.2, d), r


def asphalt(seed, tone=(86, 85, 84), wear=1.0):
    f1, _, i = voronoi(N, 96, seed, 1.0)
    st = np.random.default_rng(seed).random(96 * 96)[i]
    ag = sm(3.0, .6, f1) * (st > .45)
    big = fbm(N, seed + 3, 2.4); med = fbm(N, seed + 4, 1.5)
    c = rgb(*tone) * (.74 + .42 * big + .16 * (med - .5))[..., None]
    c = mix(c, rgb(150, 144, 134) * (.7 + .5 * st)[..., None], ag * .34)
    oil = sm(.60, .74, fbm(N, seed + 7, 2.2, 2)); c = c * (1 - .28 * oil[..., None])
    ck = cracks(seed + 9) * .8 * wear; c = c * (1 - .55 * ck[..., None])
    du = sm(.48, .72, fbm(N, seed + 12, 2.0)); c = mix(c, rgb(176, 152, 118), du * .16)
    h = ag * .5 + med * .6 - ck * 1.6
    return c, h, .93 - .30 * oil - .05 * ag, 1 - .4 * ck, 1.5


def pavers(seed):
    j, b, r = grid(20, 20, .5, 1.3, seed)
    c = rgb(176, 150, 128) * (.80 + .28 * r)[..., None]; c = mix(c, rgb(150, 104, 86) * (.85 + .3 * r)[..., None], (r > .55) * .55)
    c = c * (.88 + .24 * fbm(N, seed + 1, 1.2))[..., None]; c = mix(c, rgb(132, 114, 92), j * .8)
    st = sm(.55, .75, fbm(N, seed + 2, 2.2)); c = c * (1 - .20 * st[..., None])
    return c, b * 1.4 + r * .25 + fbm(N, seed + 3, 1) * .3, .86 - .06 * r, 1 - .5 * j, 2.2


def slab(seed):
    j, b, r = grid(8, 8, 0, 1.5, seed)
    c = rgb(186, 178, 164) * (.88 + .14 * r)[..., None] * (.86 + .28 * fbm(N, seed + 1, 1.7))[..., None]
    ck = cracks(seed + 5, 4, 1.2); st = sm(.52, .74, fbm(N, seed + 2, 2.3)); c = mix(c, rgb(138, 118, 92), st * .35); c = mix(c, rgb(104, 92, 76), np.maximum(j * .85, ck * .7))
    return c, b + fbm(N, seed + 3, 1.2) * .5 - ck, .88 - .04 * r, 1 - .5 * np.maximum(j, ck * .7), 1.8


def curb(seed):
    y, x = np.mgrid[0:N, 0:N] / N
    j = sm(.012, .004, np.minimum(x * 2 % 1, 1 - x * 2 % 1) / 2)
    c = rgb(196, 190, 178) * (.82 + .34 * fbm(N, seed, 1.6))[..., None]; sc = sm(.55, .75, fbm2(N, seed + 1, .4, 2)); c = mix(c, rgb(96, 88, 78), sc * .4); c = mix(c, rgb(80, 72, 62), j * .8)
    return c, fbm(N, seed + 2, 1.2) - j, .88 + 0 * x, 1 - .5 * j, 1.6


def grass(seed):
    a = fbm2(N, seed, 1.0, .35, 1.0); b = fbm(N, seed + 1, .8, 8); g = fbm(N, seed + 2, 2.2)
    c = mix(rgb(62, 84, 34), rgb(136, 152, 72), np.clip(a * 1.2 - .1 + (b - .5) * .9, 0, 1)); dry = sm(.52, .72, g); c = mix(c, rgb(164, 142, 88) * (.8 + .4 * b)[..., None], dry * .62)
    return c, a + b * .8, .97 + 0 * a, .75 + .25 * b, 2.6


def dirt(seed):
    a, b = fbm(N, seed, 1.9), fbm(N, seed + 1, .9, 6); f1, f2, i = voronoi(N, 46, seed + 2, 1.0); r = np.random.default_rng(seed).random(46 * 46)[i]; peb = sm(4.4, 1.2, f1 + r * 3) * (r < .3)
    c = mix(rgb(168, 134, 94), rgb(206, 176, 132), a) * (.86 + .28 * b)[..., None]; c = mix(c, rgb(150, 138, 122) * (.8 + .5 * r)[..., None], peb * .8)
    return c, a + b * .5 + peb, .97 + 0 * a, 1 - .15 * peb, 1.8


def quay(seed):
    y, x = np.mgrid[0:N, 0:N] / N; j = sm(.006, .002, np.minimum(np.minimum(x, 1 - x), np.minimum(y, 1 - y)))
    c = rgb(168, 164, 154) * (.82 + .3 * fbm(N, seed, 1.7))[..., None]; o = sm(.58, .78, fbm(N, seed + 1, 2.2, 2)); c = c * (1 - .36 * o)[..., None]; ru = sm(.66, .8, fbm2(N, seed + 2, .5, 1.6)); c = mix(c, rgb(150, 98, 62), ru * .25); ck = cracks(seed + 3, 4, 1.1); c = c * (1 - .5 * np.maximum(j, ck * .8))[..., None]
    return c, fbm(N, seed + 4, 1.3) - j - ck, .86 - .2 * o, 1 - .4 * np.maximum(j, ck), 1.3


def plaza(seed):
    y, x = np.mgrid[0:N, 0:N] + .5
    j, b, r = grid(8, 8, 0, 1.2, seed); u, v = np.floor(x / N * 8).astype(int), np.floor(y / N * 8).astype(int); k = ((u // 2 + v // 2) % 2); acc = ((u % 4 == 0) & (v % 4 == 0))
    c = np.where(k[..., None], rgb(214, 196, 166), rgb(196, 170, 140)); c = np.where(acc[..., None], rgb(150, 84, 62), c) * (.90 + .14 * r)[..., None] * (.90 + .2 * fbm(N, seed + 1, 1.5))[..., None]; c = mix(c, rgb(120, 104, 84), j * .7); st = sm(.56, .76, fbm(N, seed + 2, 2.2)); c = c * (1 - .16 * st[..., None])
    return c, b + fbm(N, seed + 3, 1.2) * .3, .74 + .1 * st, 1 - .35 * j, 1.3


def sand(seed):
    rp = fbm2(N, seed, .35, 1.6, 1.3); f = fbm(N, seed + 1, .7, 10); a = fbm(N, seed + 2, 2.2)
    c = mix(rgb(206, 178, 132), rgb(236, 214, 172), np.clip(rp * .8 + a * .4 - .1, 0, 1)) * (.93 + .14 * f)[..., None]
    return c, rp * 1.6 + f * .25, .98 + 0 * a, .9 + .1 * rp, 2.0


def rock(seed):
    f1, f2, i = voronoi(N, 7, seed, 1.0); r = np.random.default_rng(seed).random(49)[i]; e = f2 - f1; a = fbm(N, seed + 1, 1.8); s = fbm2(N, seed + 2, 1.3, .5, 1.3)
    c = mix(rgb(74, 60, 52), rgb(142, 116, 94), np.clip(a * .8 + r * .4 - .1, 0, 1)) * (.8 + .4 * s)[..., None]; c = mix(c, rgb(34, 30, 28), sm(9, 0, e) * .8)
    return c, sm(0, 26, e) * 2 + a * 2.4 + r, .88 + 0 * a, .45 + .55 * sm(0, 14, e), 3.4


def paint(seed):
    w = fbm(N, seed, 1.4); f = fbm(N, seed + 1, .7, 12); c = np.ones((N, N, 3)) * (.80 + .2 * f)[..., None]; hole = sm(.42, .30, w * .7 + f * .3); c = mix(c, rgb(120, 118, 116), hole * .75)
    return c, f * .5 - hole, .82 + .1 * hole, 1 + 0 * w, 1.0


def tiles(seed):
    j, b, r = grid(10, 10, 0, 1.3, seed); c = rgb(206, 150, 112) * (.84 + .24 * r)[..., None] * (.9 + .2 * fbm(N, seed + 1, 1.4))[..., None]; c = mix(c, rgb(150, 132, 110), j * .85)
    return c, b, .62 + .1 * r, 1 - .4 * j, 1.8


def cobble(seed):
    f1, f2, i = voronoi(N, 15, seed, .55); e = f2 - f1; r = np.random.default_rng(seed).random(225)[i]; j = sm(5.5, 1.5, e); c = rgb(128, 114, 104) * (.7 + .5 * r)[..., None] * (.85 + .3 * fbm(N, seed + 1, 1.3))[..., None]; c = mix(c, rgb(108, 88, 66), j * .85)
    return c, sm(0, 15, e) * 2.4 + fbm(N, seed + 2, 1.2) * .4, .84 - .06 * r, 1 - .55 * j, 2.6


ORDER = [lambda: asphalt(1), lambda: asphalt(21, (110, 104, 96), 1.2), lambda: pavers(31), lambda: slab(41), lambda: curb(51), lambda: grass(61), lambda: dirt(71), lambda: quay(81), lambda: plaza(91), lambda: sand(101), lambda: rock(111), lambda: paint(121), lambda: tiles(131), lambda: cobble(141)]
A, B = [], []
for f in ORDER:
    c, h, ro, ao, s = f()
    nx, ny = normal(nd.gaussian_filter(h, .6, mode="wrap"), s)
    c = np.clip(c, 0, 1)
    A.append(np.dstack([c, sm(h.min(), h.max(), h)])); B.append(np.dstack([nx * .5 + .5, ny * .5 + .5, np.clip(ro, .05, 1), np.clip(ao, 0, 1)]))
for n, L in (("ground_a", A), ("ground_b", B)):
    im = np.concatenate([np.concatenate((L + [L[0]] * 2)[k * 4:k * 4 + 4], 1) for k in range(4)], 0)
    Image.fromarray((np.clip(im, 0, 1) * 255 + .5).astype("u1"), "RGBA").save(f"{OUT}/{n}.png")
print("sols ok")
