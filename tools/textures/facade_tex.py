"""Finition des modules de façade : coulures, poussière, enduit écaillé, fresques. Sort deux planches de 52 couches."""
import sys, os
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "bake"))
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage as nd
from noise import *
from facade_layers import NAMES
SRC, OUT, FONTS = sys.argv[1:4]
N = 512
W1, W2, W3 = fbm(N, 11, 2.1), fbm(N, 12, 1.4), fbm(N, 13, .8, 10)
STR = fbm2(N, 14, .22, 6.0, 1.1)                      # veines verticales pour les coulures
PEEL = fbm(N, 15, 1.9)


def streaks(nu, tint, k=.55):
    """Coulures sous tout ce qui dépasse (appuis, corniches) : on cumule vers le bas."""
    led = np.clip((nu - .35) * 2, 0, 1); a = np.zeros(N); o = np.zeros((N, N))
    for y in range(N):
        a = np.maximum(a * .9885, led[y]); o[y] = a
    o = nd.gaussian_filter(o, (3, 1.5), mode=("nearest", "wrap"))
    return o * sm(.46, .66, STR) * k * (tint > .9)


def mural(k):
    """Fresques originales, peintes à plat façon rue : 1 = pirogue et soleil, 2 = baobab et losanges."""
    Q = 2; S = N * Q; im = Image.new("RGB", (S, S), (24, 92, 128)); d = ImageDraw.Draw(im); m = Image.new("L", (S, S), 0); dm = ImageDraw.Draw(m)
    x0, y0, x1, y1 = int(.0 * S), int(.22 * S), S, int(.93 * S); dm.rectangle([x0, y0, x1, y1], fill=255)
    if k == 1:
        d.rectangle([0, 0, S, S], fill=(244, 176, 64)); cx, cy = int(.62 * S), int(.52 * S)
        for i, c in enumerate(((236, 120, 48), (246, 206, 96), (214, 74, 46))): R = int(S * (.27 - .07 * i)); d.ellipse([cx - R, cy - R, cx + R, cy + R], fill=c)
        for i in range(24):
            a = i * 6.283 / 24; d.line([(cx + np.cos(a) * .3 * S, cy + np.sin(a) * .3 * S), (cx + np.cos(a) * .36 * S, cy + np.sin(a) * .36 * S)], fill=(214, 74, 46), width=9 * Q)
        for j, c in enumerate(((26, 98, 140), (20, 74, 116), (14, 54, 92))):
            y = .64 + .09 * j; pts = [(x, S * (y + .018 * np.sin(x / S * 6.283 * (3 + j) + j))) for x in range(0, S + 1, 8)]; d.polygon(pts + [(S, S), (0, S)], fill=c)
        b = [(.12, .60), (.20, .70), (.50, .715), (.70, .69), (.84, .56), (.70, .635), (.45, .655), (.22, .64)]; d.polygon([(S * u, S * v) for u, v in b], fill=(250, 246, 232))
        for i, c in enumerate(((206, 44, 38), (247, 196, 48), (28, 128, 78))): d.polygon([(S * (.20 + .012 * i), S * (.655 + .016 * i)), (S * .70, S * (.648 + .014 * i)), (S * .70, S * (.660 + .014 * i)), (S * (.21 + .012 * i), S * (.668 + .016 * i))], fill=c)
        for u in (.32, .42, .55): d.ellipse([S * (u - .017), S * .545, S * (u + .017), S * .579], fill=(40, 26, 22)); d.polygon([(S * (u - .028), S * .66), (S * (u - .02), S * .58), (S * (u + .02), S * .58), (S * (u + .028), S * .66)], fill=((206, 44, 38), (34, 110, 84), (250, 246, 232))[int(u * 10) % 3])
    else:
        d.rectangle([0, 0, S, S], fill=(20, 110, 104)); d.ellipse([S * .60, S * .28, S * .84, S * .52], fill=(247, 196, 48)); T = (58, 32, 26)
        d.polygon([(S * u, S * v) for u, v in ((.27, .86), (.31, .62), (.27, .5), (.33, .5), (.36, .42), (.40, .5), (.47, .5), (.43, .62), (.48, .86))], fill=T)
        r = np.random.default_rng(5)
        for a in np.linspace(-2.9, -.25, 11):
            p = np.array([.37, .5]); L = .2 + .06 * r.random(); q = p + np.array([np.cos(a), np.sin(a) * .8]) * L; d.line([(S * p[0], S * p[1]), (S * q[0], S * q[1])], fill=T, width=int(11 * Q)); R = .03 + .02 * r.random(); d.ellipse([S * (q[0] - R), S * (q[1] - R), S * (q[0] + R), S * (q[1] + R)], fill=((92, 160, 70), (140, 186, 74))[int(r.random() * 2)])
        for i in range(9):
            for j, c in enumerate(((206, 44, 38), (247, 196, 48))): u = (i + .5) / 9; h = .045 - .018 * j; d.polygon([(S * (u - h), S * .885), (S * u, S * (.885 - h)), (S * (u + h), S * .885), (S * u, S * (.885 + h))], fill=c)
            d.polygon([(S * i / 9, S * .22), (S * (i + 1) / 9, S * .22), (S * (i + .5) / 9, S * .27)], fill=(250, 246, 232))
        f = ImageFont.truetype(f"{FONTS}/Bangers-Regular.ttf" if os.path.exists(f"{FONTS}/Bangers-Regular.ttf") else sorted(os.path.join(FONTS, x) for x in os.listdir(FONTS) if x.startswith("Bangers") and x.endswith(".ttf"))[0], int(.105 * S)); d.text((S * .72, S * .66), "SET\nSETAL", font=f, fill=(250, 246, 232), anchor="mm", align="center", spacing=4)
    return np.asarray(im.resize((N, N), Image.LANCZOS), "f4") / 255, np.asarray(m.resize((N, N), Image.LANCZOS), "f4") / 255


A, B = [], []
for name in NAMES:
    z = np.load(f"{SRC}/{name}.npz"); alb, nrm, ao, tint, emit, ro = (z[k].astype("f4") for k in ("alb", "nrm", "ao", "tint", "emit", "rough"))
    if alb.max() > 2: alb = alb / 255
    hole = (np.abs(nrm).sum(-1) < .05) | ((alb.sum(-1) <= 0) & (ro <= 0))          # coins où aucun volume n'a été rendu : on prolonge le voisin
    if hole.any() and hole.mean() < .2:
        ii = nd.distance_transform_edt(hole, return_distances=False, return_indices=True); alb, nrm, ao, tint, emit, ro = (q[ii[0], ii[1]] for q in (alb, nrm, ao, tint, emit, ro))
    z0 = ao <= .003                                                               # volumes qui se chevauchent : occlusion fausse
    if z0.any(): z0 = nd.binary_dilation(z0, iterations=5); ii = nd.distance_transform_edt(z0, return_distances=False, return_indices=True); ao = np.where(z0, np.maximum(ao[ii[0], ii[1]], .8), ao)
    if name in ("g_poster", "g_roller2", "g_door", "stain", "g_garage"): emit = emit * 0                # papier et portes n'éclairent pas
    alb = np.clip(alb, 0, 1) ** (1 / 2.2)                                         # rendu linéaire -> sRGB
    nx, nu = nrm[..., 0].copy(), nrm[..., 1].copy(); wall = (tint > .9).astype("f4"); c = alb.copy(); h = np.zeros((N, N))
    grain = (.93 + .14 * W1) * (.965 + .07 * W3); ground = name.startswith("g_"); top = name in ("r_flat", "r_metal", "r_tile")
    if name in ("plinth", "party", "r_flat", "block_blank", "block_open"): c = c * 0 + rgb(214, 208, 196) * (.80 + .34 * W2)[..., None] if name in ("plinth", "party", "r_flat") else c
    if name == "plinth": c = mix(c, rgb(120, 104, 84), sm(.35, .75, W1) * .5); tint = tint * 0 + .0; h = W2 * 1.5
    if name == "party":                          # mur mitoyen brut : parpaings apparents par endroits
        j, b, r = np.zeros((N, N)), np.zeros((N, N)), 0; y, x = np.mgrid[0:N, 0:N] / N; ry = np.floor(y * 14).astype(int); u = (x * 7 + .5 * (ry % 2)) % 1; v = y * 14 % 1; e = np.minimum(np.minimum(u, 1 - u) / 7, np.minimum(v, 1 - v) / 14) * N; jt = sm(2.2, .8, e); sh = sm(.44, .54, PEEL); c = mix(c, rgb(150, 146, 138) * (.86 + .26 * W2)[..., None], sh * .8); c = mix(c, rgb(112, 106, 98), jt * sh * .8); h = W2 - jt * sh * 2; tint = np.where(sh > .5, 0, 1.0); tint = tint * 0 + 1.0
    if name == "r_flat": st = sm(.50, .72, fbm(N, 21, 2.3, 2)); c = mix(c, rgb(132, 120, 104), st * .5); h = W2; tint = tint * 0 + .0
    if name == "r_metal": ru = sm(.50, .74, fbm2(N, 22, 1.4, .5, 1.5)); c = mix(c * (.72 + .3 * W1)[..., None], rgb(148, 84, 50) * (.7 + .5 * W2)[..., None], ru * .8); ro = ro * (1 - ru) + .9 * ru; tint = tint * (1 - ru) if tint.max() > 0 else tint
    if name == "r_tile": c = c * (.72 + .5 * W2)[..., None]; c = mix(c, rgb(84, 66, 54), sm(.56, .76, W1) * .5)
    if name == "corrugated": ru = sm(.56, .78, fbm2(N, 23, 1.6, .4, 1.4)); c = mix(c * (.84 + .2 * W1)[..., None], rgb(146, 88, 54), ru * .7); tint = np.where(ru > .6, 0, tint)
    if not top and name not in ("glass_a", "glass_b", "corrugated"):
        c = c * np.where(wall > 0, grain, 1)[..., None]; s = streaks(nu, tint, .62 if name != "stain" else .8)
        if name == "stain":                      # mur aveugle marqué par la pluie, à partir du haut
            y = np.linspace(0, 1, N)[:, None]; s = np.maximum(s, sm(.5, .68, STR) * np.exp(-y * 2.2) * .62)
        if name in ("parapet", "fence"): y = np.linspace(0, 1, N)[:, None]; s = np.maximum(s, sm(.46, .66, STR) * np.exp(-y * 1.6) * .75)
        c = mix(c, c * rgb(116, 100, 80), s); pl = sm(.655, .69, PEEL) * wall * (1 if ground or name in ("stain", "fence", "blank", "parapet") else .55); c = mix(c, rgb(196, 188, 174) * (.8 + .3 * W2)[..., None], pl * .75); h = h + W3 * .35 + W1 * .5 - pl * .9
    if name in ("g_mural1", "g_mural2"):
        pc, m = mural(1 if name[-1] == "1" else 2); m = m * sm(.30, .36, PEEL * .6 + W2 * .4); c = mix(c, pc * grain[..., None], m * .94); tint = np.where(m > .4, 0, tint)
    dx, dy = normal(h, 1.1); flat = wall if not top else 1.0
    if name in ("plinth", "party", "r_flat"): flat = 1.0
    nx, nu = nx + dx * flat, nu - dy * flat; l = np.sqrt(np.maximum(nx * nx + nu * nu, 1e-9)); k = np.where(l > .95, .95 / l, 1); nx, nu = nx * k, nu * k
    c = np.clip(c, 0, 1) * (np.clip(ao, 0, 1) ** .8)[..., None]
    A.append(np.dstack([c, np.clip(tint, 0, 1)])); B.append(np.dstack([nx * .5 + .5, nu * .5 + .5, np.clip(ro, .04, 1), np.clip(emit, 0, 1)]))
for n, L in (("facade_a", A), ("facade_b", B)):
    L = L + [L[0]] * (56 - len(L)); im = np.concatenate([np.concatenate(L[k * 8:k * 8 + 8], 1) for k in range(7)], 0); Image.fromarray((np.clip(im, 0, 1) * 255 + .5).astype("u1"), "RGBA").save(f"{OUT}/{n}.png")
print("façades ok", len(A))
