"""Les cinq musiques de DAKAR LIFE, composées et jouées par ce programme. Usage : python musique.py [menu jour nuit interieur conduite]

Compositions originales. Les timbres évoquent la kora, le balafon, le sabar, le tama et la calebasse ; aucune mélodie existante n'est reprise.
"""
import sys
from functools import lru_cache
import numpy as np
from synth import *


# ---------- instruments mis en mémoire (chaque note existe en trois variantes) ----------
@lru_cache(None)
def _note(kind, m, v, k, sec):
    r = rng((hash((kind, m, k)) & 0xffff) + 17 * k)
    vel = v / 10.0
    return {"kora": lambda: kora(m, sec or 2.4, vel, r), "bala": lambda: balafon(m, vel, 0.38, r), "bass": lambda: bass(m, sec or 0.5, vel, 0.0, r), "slide": lambda: bass(m, sec or 0.5, vel, 2.0, r),
            "gtr": lambda: guitar(m, sec or 0.7, vel, False, r), "mute": lambda: guitar(m, sec or 0.3, vel, True, r), "mar": lambda: marimba(m, sec or 0.45, vel)}[kind]()


@lru_cache(None)
def _hit(kind, v, k):
    r = rng((hash((kind, k)) & 0xffff) + 31 * k)
    vel = v / 10.0
    if kind in ("gin", "tol", "pax", "tan", "tek", "cek"):
        return sabar(kind, vel, r)
    if kind in ("b", "t"):
        return calabash(kind, vel, r)
    if kind == "sh":
        return shaker(vel, 0.07, r)
    if kind == "shs":
        return shaker(vel, 0.035, r)
    raise KeyError(kind)


import builtins
def hash(x):                                             # stable d'une exécution à l'autre
    h = 2166136261
    for c in repr(x).encode():
        h = ((h ^ c) * 16777619) & 0xffffffff
    return h


class Band:
    def __init__(self, bpm, bars, beats=4, seed=1, loose=0.0045):
        self.b = 60.0 / bpm
        self.beats = beats
        self.bars = bars
        self.sec = bars * beats * self.b
        self.tr = {}
        self.r = rng(seed)
        self.loose = loose

    def t(self, name):
        if name not in self.tr:
            self.tr[name] = Track(self.sec, 7.0)
        return self.tr[name]

    def at(self, bar, beat):
        return max(0.0, (bar * self.beats + beat) * self.b + self.loose * float(np.clip(self.r.standard_normal(), -2, 2)))

    def note(self, tr, kind, bar, beat, m, v=0.7, sec=None, pan=0.0, g=1.0):
        vv = int(np.clip(round((v + 0.05 * self.r.standard_normal()) * 10), 1, 10))
        self.t(tr).add(_note(kind, m, vv, int(self.r.integers(0, 3)), sec), self.at(bar, beat), g, pan)

    def hit(self, tr, kind, bar, beat, v=0.7, pan=0.0, g=1.0):
        vv = int(np.clip(round((v + 0.06 * self.r.standard_normal()) * 10), 1, 10))
        self.t(tr).add(_hit(kind, vv, int(self.r.integers(0, 4))), self.at(bar, beat), g, pan)

    def sing(self, tr, bar, notes, bpm, g=1.0, pan=0.0, **kw):
        self.t(tr).add(flute(notes, bpm, self.r, **kw), bar * self.beats * self.b, g, pan)

    def mix(self, level, parts, target=-18.0, press=1.8):
        """parts : piste -> (niveau voulu en dB quand l'instrument joue, part de résonance)."""
        o = np.zeros((2, n_of(self.sec)))
        w = n_of(0.4)
        for k, t in self.tr.items():
            x = t.loop()[:, :o.shape[1]]
            e = (x ** 2).mean(0)[:x.shape[1] // w * w].reshape(-1, w).mean(1)
            loud = 10 * np.log10(e[e > e.max() * 0.02].mean() + 1e-12)                # niveau des passages joués
            want, reverb = parts[k]
            o += wet(x, level["sec"], reverb, level["dark"], 21) * db(want - loud)
        return glue(ring(lambda q: hp(q, 42, 1), o), target, -1.5, press)


def scale(root, steps, lo, hi):
    return [m for m in range(lo, hi + 1) if (m - root) % 12 in steps]


def walk(S, i, moves):
    o = []
    for m in moves:
        i = int(np.clip(i + m, 0, len(S) - 1))
        o.append(S[i])
    return o


# ---------- 1. menu : lever du jour ----------
def menu():
    """Fa lydien, 12/8 calme. Kora seule, puis flûte, calebasse et nappe."""
    B = Band(66, 20, 4, 11, 0.006)
    T = 1 / 3.0
    # accompagnement de kora sur deux mesures : [temps en triolets, hauteur, force]
    A = [(0, 41, .8), (2, 57, .5), (3, 60, .6), (5, 64, .55), (6, 48, .7), (7, 67, .5), (8, 64, .5), (9, 53, .65), (10, 60, .5), (11, 57, .45),
         (12, 43, .8), (14, 59, .5), (15, 62, .6), (17, 67, .55), (18, 50, .7), (19, 71, .5), (20, 67, .5), (21, 55, .65), (22, 62, .5), (23, 59, .45)]
    C = [(0, 45, .8), (2, 60, .5), (3, 64, .6), (5, 67, .5), (6, 52, .7), (8, 72, .5), (9, 57, .6), (10, 64, .5), (11, 60, .45),
         (12, 40, .8), (14, 59, .5), (15, 64, .55), (17, 67, .55), (18, 47, .7), (20, 71, .5), (21, 52, .6), (22, 67, .5), (23, 64, .45)]
    D = [(0, 38, .8), (2, 57, .5), (3, 62, .6), (5, 65, .5), (6, 50, .7), (8, 69, .55), (9, 57, .6), (10, 65, .5), (11, 62, .45),
         (12, 43, .8), (14, 59, .5), (15, 62, .55), (17, 65, .5), (18, 50, .7), (20, 71, .5), (21, 55, .6), (22, 67, .5), (23, 62, .45)]
    form = [A, A, C, A, D, A, C, D, A, A]
    for k, P in enumerate(form):
        for at, m, v in P:
            if B.r.random() < 0.05 and at % 3:
                continue
            B.note("kora", "kora", 2 * k, at * T, m, v * (0.92 if k in (0, 9) else 1.0), None, -0.35 if m < 56 else 0.25)
    S = scale(5, (0, 2, 4, 6, 7, 9, 11), 60, 84)
    for bar, start, moves in ((3, 10, (0, -1, -1, -1, 1, -2, 1, -2, -1)), (7, 12, (0, -1, 1, -2, -1, 1, -2, -1, -1)), (11, 9, (0, 1, 1, -1, -1, -1, 2, -3, 1)), (15, 13, (0, -1, -1, 1, -2, 1, -2, -1, -1)), (19, 11, (0, -1, -1, -1, -1, 2, -1, -1, -1))):
        for j, m in enumerate(walk(S, start, moves)):                 # trait rapide qui descend à la fin des phrases
            B.note("trait", "kora", bar, 2.5 + j / 6.0, m, 0.62 - 0.02 * j, 1.8, 0.35)
    # flûte : deux longues phrases
    B.sing("flute", 4, [(0, 1.5, 72, .75), (1.5, .5, 74, .7), (2, 1.8, 76, .85), (4, 1, 74, .75), (5, 1, 71, .7), (6, 1.8, 67, .7), (8, 1.5, 69, .7), (9.5, .5, 71, .7), (10, 1, 72, .8), (11, 1, 69, .7), (12, 3.4, 67, .7)], 66, 0.8)
    B.sing("flute", 10, [(0, .67, 76, .8), (.67, .33, 77, .7), (1, 1.6, 79, .9), (3, 1, 76, .75), (4, 1.67, 74, .8), (5.67, .33, 72, .6), (6, 1.8, 71, .75), (8, 1, 69, .7), (9, 1, 72, .75), (10, .67, 71, .7), (10.67, .33, 69, .6), (11, 1, 67, .7), (12, 3.3, 65, .7),
                         (16, 1.5, 72, .75), (17.5, .5, 74, .7), (18, 1, 76, .8), (19, 1, 79, .8), (20, 1.5, 81, .85), (21.5, .5, 79, .7), (22, 1.8, 76, .75), (24, 1, 74, .7), (25, 1, 71, .7), (26, 1, 72, .7), (27, 1, 69, .65), (28, 3.5, 65, .7)], 66, 0.8)
    for bar in range(4, 20):
        for bt, k, v in ((0, "b", .75), (1, "t", .45), (1.67, "t", .3), (2, "b", .5), (2.67, "b", .35), (3, "t", .5), (3.67, "t", .28)):
            B.hit("peaux", k, bar, bt, v, 0.05)
        if bar >= 8:
            for j in range(12):
                B.hit("grain", "shs", bar, j * T, (.42, .2, .28)[j % 3], -0.4)
    for bar, ch in ((2, (53, 60, 64, 71)), (4, (57, 60, 64)), (6, (53, 60, 67)), (8, (50, 57, 65)), (10, (53, 60, 64, 71)), (12, (57, 60, 64)), (14, (50, 57, 62, 65)), (16, (53, 60, 64)), (18, (53, 60, 67))):
        B.t("nappe").add(pad(ch, 2 * B.beats * B.b, 0.5, 800, B.r), bar * B.beats * B.b, 0.7)
    for bar, m in ((4, 45), (5, 40), (6, 41), (7, 43), (8, 38), (9, 43), (10, 41), (11, 43), (12, 45), (13, 40), (14, 38), (15, 43), (16, 41), (17, 43), (18, 41), (19, 43)):
        B.note("basse", "bass", bar, 0, m, .55, 2.6)
        B.note("basse", "bass", bar, 2.67, m + 7 if m < 43 else m - 5, .4, 0.9)
    return B.mix(dict(sec=2.1, dark=4600), dict(kora=(-19, .26), trait=(-22, .34), flute=(-20, .42), peaux=(-25, .16), grain=(-37, .2), nappe=(-28, .3), basse=(-23, .08)), -18.5)


# ---------- 2. jour : marcher en ville ----------
def jour():
    """Sol majeur, 100 à la noire, léger et aéré pour laisser la place à la rue."""
    B = Band(100, 32, 4, 12)
    q = 0.25
    for bar in range(32):
        full = bar not in (15, 31)
        for p, k, v in ((0, "b", .8), (3, "t", .3), (4, "t", .55), (7, "b", .35), (10, "b", .65), (12, "t", .6), (14, "t", .3)):
            if full or p < 10:
                B.hit("peaux", k, bar, p * q, v, 0.05)
        for p in range(0, 16, 2 if bar < 8 else 1):
            B.hit("grain", "shs", bar, p * q + (0.02 if p % 2 else 0), (.5, .16, .30, .18)[p % 4], -0.45)
        if 16 <= bar < 24:
            for p, k, v in ((0, "tek", .4), (3, "tek", .5), (4, "tan", .4), (6, "tek", .4), (8, "tek", .35), (10, "tek", .5), (11, "tek", .3), (12, "pax", .5), (14, "tek", .35)):
                B.hit("sabar", k, bar, p * q, v, 0.4)
        # basse qui évite le premier temps
        root = (43, 48, 43, 45)[bar % 4] if bar % 8 < 4 else (40, 45, 48, 50)[bar % 4]
        for p, m, v in ((3, root, .7), (6, root, .55), (8, root + 7 if root < 45 else root - 5, .65), (11, root + 4 if root in (43, 48) else root + 3, .5), (14, root, .6)):
            if full or p < 8:
                B.note("basse", "bass", bar, p * q, m, v, 0.42)
    # guitare : petite boucle étouffée sur deux mesures
    chords = {43: (67, 71, 74, 79), 48: (67, 72, 76, 79), 45: (69, 72, 76, 81), 40: (67, 71, 76, 79), 50: (66, 69, 74, 78)}
    for bar in range(32):
        root = (43, 48, 43, 45)[bar % 4] if bar % 8 < 4 else (40, 45, 48, 50)[bar % 4]
        c = chords[root]
        for p, i, v in ((0, 0, .5), (2, 2, .4), (3, 1, .45), (5, 3, .4), (6, 2, .45), (8, 0, .5), (10, 1, .4), (11, 3, .45), (13, 2, .4), (14, 1, .4)):
            if 24 <= bar < 28 and p % 2:
                continue
            B.note("guitare", "mute" if p % 3 else "gtr", bar, p * q, c[i] - 12, v, None, -0.15)
    # kora : phrase chantante, réponse au balafon
    A = [(0, 0.5, 79), (0.5, 0.5, 78), (1, 1, 74), (2.5, .5, 71), (3, 1, 74), (4.5, .5, 76), (5, .5, 74), (5.5, .5, 71), (6, 1.5, 67)]
    A2 = [(0, 0.5, 79), (0.5, 0.5, 81), (1, 1, 83), (2.5, .5, 81), (3, .5, 79), (3.5, .5, 76), (4, 1, 76), (5.5, .5, 74), (6, 1.5, 72)]
    E = [(0.5, .5, 76), (1, .5, 79), (1.5, 1, 83), (3, .5, 81), (3.5, .5, 79), (4, 1.5, 76), (6, .5, 74), (6.5, 1, 78)]
    for bar, L in ((8, A), (10, A2), (12, E), (14, A), (24, A2), (26, A), (28, E), (30, A2)):
        for a, d, m in L:
            B.note("kora", "kora", bar, a, m, .72, 2.0, 0.3)
            if d >= 1:
                B.note("kora", "kora", bar, a + 0.02, m - 12, .45, 2.0, 0.1)
    for bar in list(range(8, 16)) + list(range(24, 32)):
        root = (43, 48, 43, 45)[bar % 4] if bar % 8 < 4 else (40, 45, 48, 50)[bar % 4]
        for p, d in ((0, 12), (1.5, 19), (2.5, 24), (3.25, 19)):
            B.note("kora", "kora", bar, p, root + d, .4, 1.6, -0.2)
    R = [(0, 74), (.5, 71), (.75, 74), (1.25, 76), (1.75, 74), (2.5, 71), (3, 67), (3.5, 69), (4, 71), (4.75, 72), (5.25, 71), (5.75, 69), (6.5, 67), (7, 64), (7.5, 67)]
    for k, bar in enumerate(range(16, 24, 2)):
        up = (0, 0, 5, 2)[k]
        for a, m in R:
            mm = m + up if (m + up) % 12 in (7, 9, 11, 0, 2, 4, 6) else m + up - 1
            B.note("balafon", "bala", bar, a, mm, .7, None, 0.25)
            if a % 1 == 0:
                B.note("balafon", "bala", bar, a, mm - 12, .5, None, -0.1)
    for bar in (7, 15, 23, 31):
        for k, (a, b) in enumerate(((55, 60), (55, 62), (62, 55))):
            B.t("tama").add(tama(a, b, 0.2, .6, B.r), B.at(bar, 2.5 + 0.5 * k), 0.5, -0.35)
    return B.mix(dict(sec=1.3, dark=4200), dict(peaux=(-24, .10), grain=(-35, .12), sabar=(-29, .22), basse=(-22, .04), guitare=(-26, .16), kora=(-20, .24), balafon=(-20, .22), tama=(-24, .24)), -21.0)


# ---------- 3. nuit : la corniche ----------
def nuit():
    """Ré mineur, 12/8 très lent : nappe, kora grave, flûte lointaine."""
    B = Band(56, 16, 4, 13, 0.008)
    T = 1 / 3.0
    ch = [(38, (62, 65, 69, 72)), (34, (58, 62, 65, 69)), (43, (58, 62, 67, 70)), (45, (57, 62, 64, 69))]
    for bar in range(16):
        root, c = ch[(bar // 2) % 4]
        if bar % 2 == 0:
            B.t("nappe").add(pad((root + 12,) + c, 2 * B.beats * B.b, 0.55, 620, B.r), bar * B.beats * B.b, 0.9)
        B.note("basse", "bass", bar, 0, root if root > 36 else root + 12, .5, 3.6)
        if bar % 2:
            B.note("basse", "bass", bar, 2.67, (root if root > 36 else root + 12) + 7, .35, 1.4)
        for p, i, v in ((0, 0, .55), (2, 1, .4), (3, 2, .5), (5, 3, .45), (6, 1, .4), (8, 2, .4), (9, 3, .5), (11, 2, .35)):
            if B.r.random() < 0.12 and p:
                continue
            B.note("kora", "kora", bar, p * T, c[i] - (12 if p == 0 else 0), v, 3.0, -0.2 + 0.12 * i)
        if bar >= 4:
            for bt, k, v in ((0, "b", .5), (1.67, "t", .22), (2, "b", .3), (3, "t", .3)):
                B.hit("peaux", k, bar, bt, v)
        if bar % 4 == 3:
            B.t("tama").add(tama(50, 45, 0.34, .5, B.r), B.at(bar, 3.0), 0.5, 0.4)
            B.t("tama").add(tama(45, 52, 0.30, .4, B.r), B.at(bar, 3.5), 0.45, 0.4)
    S = scale(2, (0, 2, 3, 5, 7, 8, 10), 62, 86)
    for bar, start, mv in ((3, 10, (0, -1, -1, 1, -2, -1)), (7, 8, (0, 1, 1, -1, -2, -1)), (11, 11, (0, -1, -2, 1, -2, -1)), (15, 7, (0, 1, -1, -1, -1, -1))):
        for j, m in enumerate(walk(S, start, mv)):
            B.note("trait", "kora", bar, 2.0 + j * T, m, .5 - .02 * j, 2.8, 0.3)
    B.sing("flute", 4, [(0, 2, 69, .7), (2, 1, 72, .7), (3, .9, 74, .75), (4, 3.4, 69, .7), (8, 1, 70, .7), (9, 1, 69, .65), (10, 1, 67, .7), (11, .9, 65, .65), (12, 3.6, 64, .7)], 56, 0.8, 0.1, air=0.24)
    B.sing("flute", 10, [(0, 1.5, 74, .75), (1.5, .5, 77, .7), (2, 1.8, 76, .8), (4, 1, 74, .7), (5, 1, 72, .65), (6, 1.8, 70, .7), (8, 1, 69, .7), (9, 1, 67, .65), (10, 1, 65, .65), (11, .9, 64, .6), (12, 3.6, 62, .7), (18, 1, 69, .55), (19, .9, 65, .5), (20, 3.4, 62, .6)], 56, 0.8, 0.1, air=0.24)
    return B.mix(dict(sec=2.8, dark=3400), dict(nappe=(-25, .35), basse=(-24, .08), kora=(-20, .38), trait=(-23, .45), peaux=(-28, .2), tama=(-28, .4), flute=(-22, .52)), -22.0, press=1.5)


# ---------- 4. intérieur : la radio de la pièce ----------
def interieur():
    """Do majeur, deux guitares et clavier, entendus dans un petit poste."""
    B = Band(108, 24, 4, 14)
    q = 0.25
    ch = [(48, (60, 64, 67)), (53, (60, 65, 69)), (55, (59, 62, 67)), (48, (60, 64, 67)), (45, (60, 64, 69)), (53, (57, 60, 65)), (55, (59, 65, 67)), (48, (60, 64, 67))]
    for bar in range(24):
        root, c = ch[bar % 8]
        for p, i, v in ((0, 0, .6), (2, 1, .5), (3, 2, .6), (5, 1, .5), (6, 2, .55), (8, 0, .6), (10, 2, .55), (11, 1, .5), (13, 2, .55), (14, 0, .5)):
            B.note("g1", "gtr", bar, p * q, c[i], v, 0.5, -0.4)
        for p, i in ((2, 0), (6, 1), (10, 2), (14, 1)):
            B.note("g2", "mute", bar, p * q, c[i] + 12, .5, None, 0.4)
        for p, m, v in ((0, root, .75), (6, root, .55), (8, root + 7 if root < 53 else root - 5, .7), (12, root + 4 if root != 45 else root + 3, .55), (14, root, .5)):
            B.note("basse", "bass", bar, p * q, m - 12, v, 0.45)
        for p, k, v in ((0, "b", .8), (4, "t", .6), (6, "b", .4), (8, "b", .7), (12, "t", .65), (14, "t", .35)):
            B.hit("peaux", k, bar, p * q, v)
        for p in range(0, 16, 2):
            B.hit("grain", "sh", bar, p * q, .5 if p % 4 else .3)
    M = [(0, 76), (.75, 74), (1.5, 72), (2, 74), (2.75, 76), (3.5, 79), (4.5, 77), (5.25, 76), (6, 74), (7, 72)]
    N = [(0, 79), (.5, 81), (1.25, 79), (2, 76), (3, 74), (3.75, 72), (4.5, 74), (5.25, 71), (6, 72)]
    for bar, L in ((8, M), (10, N), (12, M), (14, N), (16, N), (18, M), (20, M), (22, N)):
        for a, m in L:
            B.note("clavier", "mar", bar, a, m, .75, 0.5)
            B.note("clavier", "mar", bar, a, m - 3 if (m - 3) % 12 in (0, 2, 4, 5, 7, 9, 11) else m - 4, .5, 0.5)
    x = B.mix(dict(sec=0.7, dark=3800), dict(g1=(-22, .1), g2=(-26, .1), basse=(-21, 0), peaux=(-22, .06), grain=(-32, .06), clavier=(-20, .16)), -16.0)
    x = np.repeat(x.mean(0)[None], 2, 0)                                                   # petit haut-parleur : bande étroite, un peu saturé
    x = soft(ring(lambda y: bp(y, 380, 3300, 2), x) * 2.4)
    n = x.shape[1]
    r = rng(99)
    hiss = ring(lambda y: bp(y, 1500, 6000, 1), r.standard_normal((1, n))) * 0.012
    return glue(wet(x + hiss, 0.45, 0.22, 3000, 31), -24.0, -6, 1.6)


# ---------- 5. conduite : grand rythme ----------
def conduite():
    """La mineur, 118 à la noire : ensemble de sabars, tama, basse et clavier."""
    B = Band(118, 40, 4, 15, 0.004)
    q = 0.25
    for bar in range(40):
        brk = bar % 8 == 7
        sec = bar // 8
        dense = sec in (1, 3, 4)
        # tambour d'accompagnement (main et baguette)
        for p, k, v in ((0, "tek", .7), (2, "gin", .65), (3, "tek", .6), (4, "pax", .8), (6, "tek", .6), (8, "tek", .55), (10, "gin", .7), (11, "tek", .55), (12, "pax", .85), (14, "tek", .6), (15, "tek", .35)):
            if not brk or p < 8:
                B.hit("sabar1", k, bar, p * q, v, -0.35)
        # tambour grave
        for p, k, v in ((0, "tol", .85), (6, "tol", .55), (8, "tol", .7), (11, "tol", .5)):
            B.hit("grave", k, bar, p * q, v, 0.0)
        # petit tambour aigu, contretemps de trois contre deux
        if sec >= 1:
            for j in range(12):
                v = (.5, .2, .35)[j % 3]
                B.hit("sabar2", "cek" if j % 3 else "tek", bar, j / 3.0, v, 0.45, 0.8)
        # solo de baguette
        if dense and bar % 4 == 3:
            for p, k, v in ((0, "tan", .8), (1, "tek", .6), (2, "tek", .7), (3, "tan", .8), (5, "tek", .7), (6, "tan", .8), (7, "tek", .5), (8, "pax", .9), (9, "tek", .6), (10, "tek", .7), (11, "tan", .8), (12, "tek", .6), (13, "tek", .7), (14, "pax", .9)):
                B.hit("solo", k, bar, p * q, v, 0.15)
        for p in range(0, 16):
            B.hit("grain", "shs", bar, p * q, (.55, .2, .38, .24)[p % 4], 0.5)
        root = (45, 43, 41, 43)[(bar // 2) % 4]
        fifth = root + 7 if root < 43 else root - 5
        for p, m, v in ((0, root, .75), (3, root, .6), (6, fifth, .65), (8, root, .7), (10, root + 12, .5), (11, fifth, .55), (14, root + 10 if root != 41 else root + 9, .6)):
            if sec == 0 and p in (3, 10):
                continue
            B.note("basse", "bass" if p != 10 else "slide", bar, p * q, m, v, 0.34)
        # clavier : deux notes qui se répondent très vite
        c = {45: (69, 72, 76), 43: (67, 71, 74), 41: (65, 69, 72)}[root]
        if sec != 2 or bar % 8 < 4:
            for p in range(0, 16):
                if p in (0, 3, 4, 7, 8, 10, 11, 14):
                    B.note("clavier", "mar", bar, p * q, c[(p * 2 + bar) % 3], .6 if p % 4 else .75, 0.32, 0.3 if p % 2 else -0.05)
    # mélodie de balafon et kora
    L1 = [(0, 81), (.5, 79), (.75, 81), (1.5, 76), (2, 74), (2.75, 76), (3.5, 72), (4.5, 74), (5, 76), (5.5, 74), (6, 71), (6.75, 69), (7.5, 67)]
    L2 = [(0, 69), (.5, 72), (1, 74), (1.5, 76), (2.5, 79), (3, 81), (3.75, 79), (4.5, 76), (5, 77), (5.5, 76), (6, 74), (7, 71)]
    for bar, L, kind in ((8, L1, "bala"), (10, L2, "bala"), (12, L1, "bala"), (14, L2, "bala"), (16, L2, "kora"), (18, L1, "kora"), (20, L2, "kora"), (22, L1, "kora"), (32, L1, "bala"), (34, L2, "bala"), (36, L1, "bala"), (38, L2, "bala")):
        for a, m in L:
            B.note("chant", kind, bar, a, m, .8, None, 0.1)
            B.note("chant", kind, bar, a + 0.01, m - 12, .55, None, -0.15)
    # tama bavard
    for bar in range(3, 40, 4):
        for k, (a, b, at) in enumerate(((57, 64, 2.0), (64, 57, 2.33), (57, 62, 2.67), (62, 69, 3.0), (57, 52, 3.5))):
            B.t("tama").add(tama(a, b, 0.16 + 0.04 * (k == 3), .8, B.r), B.at(bar, at), 0.6, -0.5)
    for bar in range(24, 32, 2):                                                           # cuivres synthétiques, courts
        root = (45, 43, 41, 43)[(bar // 2) % 4]
        for at, ln in ((0, .5), (1.5, .3), (2.5, .8), (5.5, .3), (6, 1.0)):
            n = n_of(ln * B.b + 0.1)
            t = time(n)
            y = sum((2 * ((hz(root + d + de) * t + 0.3 * d) % 1.0) - 1) for d in (12, 19, 24) for de in (-.05, .06)) / 6
            e = np.minimum(t / 0.018, 1) * np.clip((ln * B.b + 0.08 - t) / 0.08, 0, 1)
            B.t("cuivres").add(lp(y, 2600, 2) * e, B.at(bar, at), 0.42, 0.0)
    return B.mix(dict(sec=1.1, dark=4600), dict(sabar1=(-21, .14), grave=(-22, .10), sabar2=(-28, .18), solo=(-21, .22), grain=(-35, .1), basse=(-20, .03), clavier=(-25, .14), chant=(-20, .2), tama=(-24, .22), cuivres=(-25, .25)), -18.0, press=2.4)


ALL = dict(menu=menu, jour=jour, nuit=nuit, interieur=interieur, conduite=conduite)
if __name__ == "__main__":
    import time as clock
    for k in (sys.argv[1:] or list(ALL)):
        a = clock.time()
        x = ALL[k]()
        s = save(k, x, 0.36)
        print(f"{k} : {x.shape[1] / SR:.1f} s, {s / 1e6:.2f} Mo ({clock.time() - a:.0f} s de calcul)", flush=True)
