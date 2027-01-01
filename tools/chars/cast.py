"""Distribution : chaque silhouette = un corps + une tenue. Les corps viennent de MakeHuman, les habits d'ici."""
import numpy as np
from human import Human
from outfit import *


AIR = (("expression/units/african/mouth-corner-puller", .20), ("expression/units/african/eyebrows-left-up", .22), ("expression/units/african/eyebrows-right-up", .22), ("expression/units/african/eye-left-opened-up", .12), ("expression/units/african/eye-right-opened-up", .12))


def d_(**k):
    """Corps avec un air ouvert : sourcils un peu levés, léger sourire."""
    k = dict(k); k["extra"] = tuple(k.get("extra", ())) + AIR; d = Dresser(Human(**k)); d.lift = 0.0; return d


def metre(d, L):
    """Mètre de couturière passé autour du cou, posé sur le vêtement."""
    from scipy.spatial import cKDTree
    from scipy.ndimage import gaussian_filter1d as lisse
    L = [p for p in L if p.mat[0] in (SKIN, TOP)]; V, N, W = (np.concatenate([getattr(p, k) for p in L]) for k in ("v", "n", "W")); k = cKDTree(V); y = d.J["neck_01"][1]; z = d.J["neck_01"][2]
    h = np.array([(.066, -.34, .15), (.072, -.24, .15), (.078, -.14, .12), (.080, -.05, .08), (.074, .005, .03), (.058, .030, -.02), (.030, .042, -.055)]); P = np.concatenate([h, [(0, .045, -.065)], h[::-1] * [-1, 1, 1]]) + [0, y, z]; P[:3, 1] += .03; s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]; u = np.linspace(0, s[-1], 46); P = np.column_stack([np.interp(u, s, P[:, j]) for j in range(3)])
    for _ in range(12):
        i = k.query(P, 6)[1]; c = V[i].mean(1); n = nrm(N[i].mean(1)); P = P + n * (.016 - ((P - c) * n).sum(1))[:, None]; P = np.column_stack([lisse(P[:, j], 1.2, mode="nearest") for j in range(3)])
    i = k.query(P, 6)[1]; n = nrm(N[i].mean(1)); sd = nrm(np.cross(np.gradient(P, axis=0), n)) * .0085; m = len(P); q = np.array([[j, j + 1, m + j + 1, m + j] for j in range(m - 1)]); return Part(np.concatenate([P - sd, P + sd]), np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]), np.column_stack([np.repeat([0.0, 1.0], m), np.tile(u, 2)]), TRIM, np.concatenate([W[i].mean(1)] * 2))


def tail(d):
    """Tresses ramenées en queue, dans le dos."""
    c = d.J["head"]; return [d.lathe_head([(.0, .03), (.034, .02), (.040, -.01), (.030, -.05), (.034, -.10), (.030, -.17), (.018, -.24), (.0, -.265)], BRAID, np.array([0, d.top_y - .075, c[2] - .105]), .28, 1.15, .9, 10)]


def foulard(d, knot=True):
    """Foulard de tête (moussor) : volume ample vers l'arrière, noeud sur le côté."""
    p = lambda r, a: .018 * np.clip(-r[:, 2] / .09, 0, 1) + .022 * sm(.10, .19, r[:, 1]) + .003 * np.sin(r[:, 1] * 120 + r[:, 0] * 45); L = [d.scalp(.013, HEADW, .006, p, True)]; c = d.J["head"]
    if knot: L += [d.lathe_head([(0, .0), (.030, .008), (.044, .03), (.038, .055), (.018, .072), (0, .078)], HEADW, np.array([.045, d.top_y - .035, c[2] - .06]), -.5, 1.2, .8, 10), d.lathe_head([(0, .0), (.022, .01), (.034, .035), (.026, .06), (0, .07)], HEADW, np.array([-.01, d.top_y - .02, c[2] - .075]), -.2, 1.3, .7, 9)]
    return L


def voile(d):
    """Voile : posé sur la tête, serré sous le menton, tombant sur les épaules ; ouverture autour du visage."""
    v = d.h.v; hd = np.where((d.headw > .5) & (v[:, 1] > d.J["head"][1] - .02))[0]; bi = np.unique(d.F[d.G["body"]][:, :, 0]); hd = np.intersect1d(hd, bi); sh = d.ti0[np.maximum(d.arm["l"], d.arm["r"])[d.ti0] < .98]; ns = d.J["neck_01"][1]; top = d.top_y; chin = d.J["head"][1] - .035; ys = np.concatenate([top + .012 - .10 * np.linspace(0, 1, 7) ** 2, np.linspace(top - .11, chin, 6)[1:], np.linspace(chin - .02, ns - .20, 9)]); zh, zt = d.J["head"][2] + .018, d.J["neck_01"][2] - .005; cz = np.interp(ys, [ns - .1, chin, top], [zt, lerp(zt, zh, .6), zh]); A = d.hull(hd, ys, cz) + .013; A[0] = .012; A[1] = np.maximum(A[1] * .9, .035); B = d.hull(sh, ys, cz, h=.035) + .024 + .05 * sm(ns - .02, ns - .20, ys)[:, None]; g = sm(chin + .035, chin - .05, ys)[:, None]; R = np.where(ys[:, None] > ns + .02, lerp(A, np.maximum(A * .86, .075), g), np.maximum(B, .085)); R = nd.gaussian_filter(R, (.9, 1.3), mode=("nearest", "wrap")); R[0] = .010; R = R[:, ::2]; yc = (d.hairline(0.0) - .012 + chin + .008) / 2; hh = (d.hairline(0.0) - .012 - chin - .008) / 2; src = np.concatenate([hd, sh]); return [d.sheet(ys, cz, R, HEADW, src, .12, lambda V: np.where(V[:, 2] > zh - .02, np.hypot(V[:, 0] / .068, (V[:, 1] - yc) / hh) - 1, 1.0) * .06)]


def kopati(d):
    """Bonnet droit brodé."""
    c = d.J["head"]; y = d.hairline(0.0) - .010; R = .086; return [d.lathe_head([(R * .98, -.012), (R, .0), (R * .985, .058), (R * .92, .071), (0, .076)], HEADW, np.array([0, y, c[2] + .008]), .16, .90, 1.12, 20)]


def bassine(d):
    """Bassine de marchande portée sur la tête, sur un tortillon de tissu, remplie de mangues."""
    c = d.J["head"]; at = np.array([0, d.top_y + .012, c[2] + .012]); L = [d.lathe_head([(.035, .0), (.070, .004), (.078, .020), (.066, .036), (.03, .036)], HEADW, at, 0, 1, 1, 14), d.lathe_head([(0, .034), (.15, .034), (.235, .135), (.25, .138), (.25, .146), (.228, .143), (.16, .06)], BASIN, at, 0, 1, 1, 20)]; r = np.random.default_rng(4)
    for k in range(17):
        a, q = r.random() * 6.28, .185 * np.sqrt(r.random()); L.append(d.lathe_head([(0, -.045), (.040, -.018), (.036, .026), (0, .05)], TRIM, at + [np.sin(a) * q, .135 + (.19 - q) * .28, np.cos(a) * q], r.random() * 3, 1, .85, 6))
    return L


# ---------- tenues ----------
def t_jean(d, **k): return [d.skin(.72), d.top(k.get("m", .78), -.05, .012, -.08, 1.32), d.trousers(1.93, .012, 1.04), d.shoes()]
def t_chemise(d, **k): return [d.skin(1.88), d.top(1.93, -.09, .014, .0, 1.36, .012), d.trousers(1.95, .013, 1.10), d.shoes()]
def t_chemisette(d, **k): return [d.skin(.80, None, .11), d.top(.86, -.085, .015, .02, 1.42, 0, TOP, .05), d.trousers(1.93, .012, 1.05), d.shoes()]
def t_sport(d, **k): return [d.skin(.62, .82, .09), d.top(.70, -.08, .014, .02, 1.45, 0, TOP, .02), d.trousers(.92, .016, 1.22), d.shoes(.009, .05)]
def t_boubou(d, **k): y = d.J["upperarm_l"][1]; return [d.skin(1.5, 1.45, .11), d.top(.50, .22, .022, .05, 1.2, 0, TOP, .05), d.robe(y - .06, .10, .035, .13, 9, .12, 40, 14), d.wide_sleeve("l"), d.wide_sleeve("r"), d.sandals()]
def t_caftan(d, **k): y = d.J["upperarm_l"][1]; kn = d.J["calf_l"][1]; return [d.skin(1.80, 1.75, .10), d.top(1.86, .16, .016, .04, 1.45, .01, TOP, .04), d.robe(y - .13, kn - .02, .022, .10, 7, .06, 36, 11), d.trousers(1.86, .012, 1.15, -.10, TOP), d.sandals()]
def t_taille_basse(d, **k): y = d.J["pelvis"][1]; return [d.skin(-9, 1.6, .16), d.top(.66, -.02, .009, -.8, 1.28, -.03), d.robe(y + .07, .075, .013, .10, 10, .13, 40, 14), d.sandals()]
def t_grand_boubou(d, **k): y = d.J["upperarm_l"][1]; return [d.skin(1.45, 1.6, .06), d.top(.50, .22, .022, .05, 1.2, -.02), d.robe(y - .06, .07, .035, .14, 10, .13, 40, 14), d.wide_sleeve("l", 1.55, .085, .18, .17), d.wide_sleeve("r", 1.55, .085, .18, .17), d.sandals()]
def t_moderne(d, **k): return [d.skin(.50, None, .055), d.top(.60, -.03, .009, -.35, 1.18, -.015), d.trousers(1.92, .008, .94), d.shoes()]
def t_voilee(d, **k): y = d.J["upperarm_l"][1]; return [d.skin(1.88, 1.7), d.top(1.95, .16, .014, .02, 1.45), d.robe(y - .12, .07, .022, .12, 9, .11, 40, 14), d.sandals()]


ras = lambda d: [d.scalp(.0045)]
court = lambda d: [d.scalp(.0085)]
nu = lambda d: []
# nom : (corps, coiffe, tenue)
H = dict(male=1, age=.42, muscle=.58, weight=.45, height=.50, prop=.8, extra=(("chin/chin-width-decr", .25), ("nose/nose-scale-horiz-decr", .2)))
CAST = {
    # le joueur et sa garde-robe
    "hero_jean": (H, court, t_jean), "hero_chemisette": (H, court, t_chemisette), "hero_caftan": (H, court, t_caftan), "hero_boubou": (H, court, t_boubou), "hero_sport": (H, court, t_sport),
    # les personnages de l'histoire
    "ibou": (dict(male=1, age=.70, muscle=.48, weight=.66, height=.46, prop=.55, extra=(("head/head-round", .45), ("nose/nose-width1-incr", .4), ("cheek/l-cheek-volume-incr", .4), ("cheek/r-cheek-volume-incr", .4))), kopati, t_chemise),
    "coumba": (dict(male=0, age=.70, muscle=.4, weight=.76, height=.46, prop=.55, extra=(("head/head-round", .5), ("cheek/l-cheek-volume-incr", .5), ("cheek/r-cheek-volume-incr", .5))), foulard, t_grand_boubou),
    "sarr": (dict(male=1, age=.98, muscle=.36, weight=.40, height=.52, prop=.6, extra=(("head/head-oval", .5), ("nose/nose-scale-depth-incr", .3))), kopati, t_boubou),
    "sokhna": (dict(male=0, age=.40, muscle=.45, weight=.42, height=.52, prop=.82, extra=(("head/head-oval", .4), ("mouth/mouth-scale-horiz-incr", .2))), lambda d: [d.scalp(.009, BRAID)] + tail(d), t_moderne),
    "maimouna": (dict(male=0, age=.60, muscle=.42, weight=.55, height=.50, prop=.7, extra=(("head/head-diamond", .4), ("chin/chin-prominent-incr", .3))), foulard, t_taille_basse),
    "pape": (dict(male=1, age=.36, muscle=.45, weight=.36, height=.48, prop=.75, extra=(("head/head-triangular", .4), ("ears/l-ear-scale-incr", .3), ("ears/r-ear-scale-incr", .3))), lambda d: d.cap(), t_jean),
    # la foule
    "f_jean": (dict(male=1, age=.45, muscle=.5, weight=.42, height=.46, prop=.7), lambda d: d.cap(), t_jean),
    "f_chemise": (dict(male=1, age=.62, muscle=.45, weight=.6, height=.48, prop=.6), ras, t_chemise),
    "f_chemisette": (dict(male=1, age=.52, muscle=.55, weight=.5, height=.50, prop=.7, extra=(("head/head-square", .4),)), court, t_chemisette),
    "f_boubou": (dict(male=1, age=.80, muscle=.45, weight=.62, height=.50, prop=.6), kopati, t_boubou),
    "f_caftan": (dict(male=1, age=.55, muscle=.5, weight=.5, height=.52, prop=.7, extra=(("head/head-oval", .3),)), ras, t_caftan),
    "f_taille_basse": (dict(male=0, age=.45, muscle=.45, weight=.52, height=.52, prop=.75), foulard, t_taille_basse),
    "f_grand_boubou": (dict(male=0, age=.72, muscle=.4, weight=.72, height=.48, prop=.6), foulard, t_grand_boubou),
    "f_moderne": (dict(male=0, age=.42, muscle=.45, weight=.45, height=.50, prop=.8), lambda d: [d.scalp(.009, BRAID)] + tail(d), t_moderne),
    "f_voilee": (dict(male=0, age=.5, muscle=.4, weight=.55, height=.48, prop=.65), voile, t_voilee),
    "f_marchande": (dict(male=0, age=.58, muscle=.45, weight=.58, height=.50, prop=.7), lambda d: foulard(d, False) + bassine(d), t_taille_basse),
}
NAMES = list(CAST)


def cast(name):
    c, h, t = CAST[name]; d = d_(**c); L = flat([t(d), d.eyes(), h(d), d.phone()]); L += [metre(d, L)] if name == "maimouna" else []; return d, merge(L, d.lift)
