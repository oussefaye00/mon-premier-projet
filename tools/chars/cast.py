"""Distribution : chaque silhouette = un corps + une tenue."""
import numpy as np
from human import Human
from outfit import *


def d_(**k): return Dresser(Human(**k))


def tail(d, n=1):
    """Tresses ramenées en queue, dans le dos."""
    c = d.J["head"]; y = d.top_y - .075; z = c[2] - .105; return [d.lathe_head([(.0, .03), (.034, .02), (.040, -.01), (.030, -.05), (.034, -.10), (.030, -.17), (.018, -.24), (.0, -.265)], HAIR, np.array([0, y, z]), .28, 1.15, .9, 10)]


def foulard(d, knot=True):
    """Foulard de tête (moussor) : volume ample vers l'arrière, noeud sur le côté."""
    p = lambda r, a: .016 * np.clip(-r[:, 2] / .09, 0, 1) + .020 * sm(.10, .19, r[:, 1]) + .004 * np.sin(r[:, 1] * 150 + r[:, 0] * 60); L = [d.scalp(.013, HEADW, .004, p)]; c = d.J["head"]
    if knot: L.append(d.lathe_head([(0, .0), (.030, .008), (.044, .03), (.038, .055), (.018, .072), (0, .078)], HEADW, np.array([.045, d.top_y - .035, c[2] - .06]), -.5, 1.2, .8, 10)); L.append(d.lathe_head([(0, .0), (.022, .01), (.034, .035), (.026, .06), (0, .07)], HEADW, np.array([-.01, d.top_y - .02, c[2] - .075]), -.2, 1.3, .7, 9))
    return L


def voile(d):
    """Voile couvrant cheveux, cou et épaules."""
    p = lambda r, a: .010 * np.clip(-r[:, 2] / .09, 0, 1); a = d.scalp(.010, HEADW, .055, p); y = d.J["neck_01"][1]; b = d.robe(y + .075, y - .20, .020, .30, 7, .05, 28, 8, HEADW, 5, y + .08); return [a, b]


def kopati(d):
    """Bonnet droit brodé."""
    c = d.J["head"]; y = d.hairline(0.0) - .002; R = .094; return [d.lathe_head([(R * .97, -.012), (R, .0), (R * 1.0, .060), (R * .93, .076), (0, .082)], HEADW, np.array([0, y, c[2] + .012]), .12, .90, 1.10, 20)]


def cast(name):
    if name == "heros":
        d = d_(male=1, age=.42, muscle=.58, weight=.45, height=.50, prop=.8, extra=(("chin/chin-width-decr", .25),)); return d, d.skin(.72) + d.eyes() + [d.scalp(.0075), d.top(.78, -.05, .012, -.10, 1.30), d.trousers(1.93, .012, 1.02), d.shoes()]
    if name == "jean":
        d = d_(male=1, age=.45, muscle=.5, weight=.4, height=.46, prop=.7); return d, d.skin(.72) + d.eyes() + d.cap() + [d.top(.78, -.05, .012, -.08, 1.32), d.trousers(1.93, .012, 1.05), d.shoes()]
    if name == "chemise":
        d = d_(male=1, age=.62, muscle=.45, weight=.6, height=.48, prop=.6); return d, d.skin(1.88) + d.eyes() + [d.scalp(.004), d.top(1.93, -.09, .014, .0, 1.36), d.trousers(1.95, .013, 1.10), d.shoes()]
    if name == "boubou":
        d = d_(male=1, age=.80, muscle=.45, weight=.62, height=.50, prop=.6); y = d.J["upperarm_l"][1]; return d, d.skin(1.5, 1.45) + d.eyes() + kopati(d) + [d.top(.50, .22, .022, .05, 1.2), d.robe(y - .06, .10, .035, .13, 9, .12, 40, 14), d.wide_sleeve("l"), d.wide_sleeve("r")] + d.sandals()
    if name == "caftan":
        d = d_(male=1, age=.55, muscle=.5, weight=.5, height=.52, prop=.7); y = d.J["upperarm_l"][1]; kn = d.J["calf_l"][1]; return d, d.skin(1.80, 1.75) + d.eyes() + [d.scalp(.005), d.top(1.86, .16, .016, .04, 1.45), d.robe(y - .13, kn - .02, .022, .10, 7, .06, 36, 11), d.trousers(1.86, .012, 1.15, -.10, TOP)] + d.sandals()
    if name == "taille_basse":
        d = d_(male=0, age=.45, muscle=.45, weight=.52, height=.52, prop=.75); y = d.J["pelvis"][1]; return d, d.skin(.62, 1.6) + d.eyes() + foulard(d) + [d.top(.66, -.02, .009, -.8, 1.28), d.robe(y + .07, .075, .013, .10, 10, .13, 40, 14)] + d.sandals()
    if name == "grand_boubou":
        d = d_(male=0, age=.72, muscle=.4, weight=.72, height=.48, prop=.6); y = d.J["upperarm_l"][1]; return d, d.skin(1.45, 1.6) + d.eyes() + foulard(d) + [d.top(.50, .22, .022, .05, 1.2), d.robe(y - .06, .07, .035, .14, 10, .13, 40, 14), d.wide_sleeve("l", 1.55, .085, .18, .17), d.wide_sleeve("r", 1.55, .085, .18, .17)] + d.sandals()
    if name == "moderne":
        d = d_(male=0, age=.42, muscle=.45, weight=.42, height=.50, prop=.8); return d, d.skin(.55) + d.eyes() + [d.scalp(.009)] + tail(d) + [d.top(.60, -.03, .009, -.35, 1.18), d.trousers(1.92, .008, .94), d.shoes()]
    if name == "voilee":
        d = d_(male=0, age=.5, muscle=.4, weight=.55, height=.48, prop=.65); y = d.J["upperarm_l"][1]; return d, d.skin(1.88, 1.7) + d.eyes() + voile(d) + [d.top(1.95, .16, .014, .02, 1.45), d.robe(y - .12, .07, .022, .12, 9, .11, 40, 14)] + d.sandals()
    raise KeyError(name)


NAMES = ["heros", "jean", "chemise", "boubou", "caftan", "taille_basse", "grand_boubou", "moderne", "voilee"]
