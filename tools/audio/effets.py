"""Bruitages et ambiances. Usage : python effets.py [nom…] (tous par défaut)."""
import sys
import numpy as np
from synth import *

DONE = {}


def sound(fn):
    DONE[fn.__name__] = fn
    return fn


def var(name, xs, level=-3.0, q=0.35):
    """Plusieurs variantes, au même niveau relatif."""
    top = max(np.abs(x).max() for x in xs)
    for i, x in enumerate(xs):
        save(f"{name}{i + 1}", x * db(level) / top, q)


def bell(f, tau, n, r, parts=((1, 1), (2.76, .6), (5.4, .35), (8.9, .2))):
    t = time(n)
    return sum(a * np.sin(2 * np.pi * f * m * t + r.random() * 6.28) * np.exp(-t / (tau / m ** 0.6)) for m, a in parts if f * m < 20000)


def put(o, x, at, g=1.0):
    i = n_of(at) if at > 0 else 0
    m = min(len(x), len(o) - i)
    if m > 0:
        o[i:i + m] += x[:m] * g


# ---------- interface ----------
@sound
def clic():
    x = calabash("t", 1.0, rng(1))
    put(x, balafon(86, 0.5, 0.0, rng(2)) * decay(n_of(0.95), 0.03), 0, 0.5)
    save("clic", peak(fade(x, 0.0005, 0.01), -6))


@sound
def indice():
    o = np.zeros(n_of(1.3))
    for k, (at, m) in enumerate(((0, 74), (0.09, 79))):
        put(o, kora(m, 1.1, 0.8, rng(20 + k)), at, 0.8)
        put(o, balafon(m, 0.5, 0.1, rng(30 + k)), at, 0.4)
    save("indice", peak(wet(fade(o), 0.7, 0.18, loop=False), -5))


@sound
def niveau():
    o = np.zeros(n_of(2.2))
    for k, (at, m) in enumerate(((0, 67), (0.08, 71), (0.16, 74), (0.24, 79), (0.40, 83))):
        put(o, kora(m, 1.7, 0.75 + 0.05 * k, rng(40 + k)), at, 0.7)
    put(o, tama(55, 62, 0.22, 0.8, rng(4)), 0.40, 0.6)
    save("niveau", peak(wet(fade(o), 1.0, 0.22, loop=False), -4))


@sound
def reussite():
    """Petite fanfare : kora, balafon et sabar, 4 secondes."""
    o = np.zeros(n_of(4.2))
    b = 60 / 122
    line = [(0, 67), (0.5, 71), (1.0, 74), (1.5, 76), (2.0, 74), (2.5, 79), (3.0, 78), (3.5, 74), (4.0, 79)]
    for k, (at, m) in enumerate(line):
        put(o, kora(m, 1.6, 0.8, rng(50 + k)), at * b, 0.62)
        put(o, balafon(m - 12 if k % 2 else m, 0.8, 0.3, rng(60 + k)), at * b, 0.42)
    for k, (at, s) in enumerate(((0, "gin"), (0.5, "tek"), (0.75, "tek"), (1, "pax"), (1.5, "gin"), (1.75, "tek"), (2, "pax"), (2.5, "gin"), (2.75, "tek"), (3, "pax"), (3.25, "tek"), (3.5, "tek"), (3.75, "tek"), (4, "gin"), (4, "pax"))):
        put(o, sabar(s, 0.8, rng(70 + k)), at * b, 0.55)
    for m in (43, 47, 50):
        put(o, bass(m, 1.6, 0.6, r=rng(m)), 4 * b, 0.4)
    save("reussite", peak(wet(fade(o, 0.001, 0.9), 1.3, 0.22, loop=False), -3), 0.45)


# ---------- argent et objets ----------
def coin(r, f, g=1.0):
    n = n_of(0.35)
    return g * bell(f, 0.07 + 0.05 * r.random(), n, r, ((1, 1), (1.51, .5), (2.41, .7), (3.9, .35), (5.2, .2)))


@sound
def pieces():
    r = rng(80); o = np.zeros(n_of(0.75))
    for k in range(6):
        put(o, coin(r, 2300 + 1500 * r.random()), 0.02 + 0.055 * k + 0.02 * r.random(), 0.9 - 0.08 * k)
    save("pieces", peak(fade(hp(o, 900), 0.001, 0.1), -7))


@sound
def paie():
    r = rng(81); o = np.zeros(n_of(0.45))
    for k in range(2):
        put(o, coin(r, 2100 + 900 * r.random()), 0.01 + 0.09 * k, 0.8)
    k = n_of(0.16); put(o, bp(r.standard_normal(k), 1500, 6500) * np.hanning(k), 0.12, 0.25)
    save("paie", peak(fade(hp(o, 700), 0.001, 0.08), -8))


@sound
def objet():
    o = np.zeros(n_of(0.5)); put(o, balafon(72, 0.7, 0.1, rng(82)), 0, 0.7); put(o, balafon(79, 0.6, 0.1, rng(83)), 0.07, 0.5)
    k = n_of(0.10); put(o, bp(rng(84).standard_normal(k), 700, 3200) * np.hanning(k), 0, 0.25)
    save("objet", peak(fade(o, 0.001, 0.08), -7))


@sound
def boire():
    r = rng(85); o = np.zeros(n_of(1.15))
    k = n_of(0.30); s = bp(r.standard_normal(k), 1400, 5200) * np.hanning(k) ** 0.7 * (0.6 + 0.4 * np.sin(2 * np.pi * 38 * time(k)))    # aspiration
    put(o, s, 0.0, 0.5)
    for at in (0.42, 0.78):                                                                                                            # gorgées
        n = n_of(0.14); t = time(n); f = 210 + 330 * (t / 0.14) ** 1.6
        put(o, np.sin(2 * np.pi * np.cumsum(f) / SR) * np.hanning(n) + 0.3 * bp(r.standard_normal(n), 300, 1200) * np.hanning(n), at, 0.55)
    save("boire", peak(fade(o), -9))


@sound
def croque():
    r = rng(86); o = np.zeros(n_of(1.0))
    for k in range(4):
        n = n_of(0.13); e = np.zeros(n)
        for _ in range(26):
            i = r.integers(0, n - 200); e[i:i + 160] += r.random() * np.exp(-np.arange(160) / 30)
        put(o, bp(r.standard_normal(n) * e, 600, 6000), 0.02 + 0.23 * k, 0.9 - 0.15 * k)
    save("croque", peak(fade(o), -9))


@sound
def papier():
    r = rng(87); n = n_of(0.7); e = np.zeros(n)
    for _ in range(60):
        i = int(r.random() ** 1.4 * (n - 900)); m = int(120 + 700 * r.random()); e[i:i + m] += r.random() ** 2 * np.hanning(m)
    save("papier", peak(fade(hp(bp(r.standard_normal(n) * e, 1400, 9500), 1200), 0.004, 0.1), -9))


@sound
def tissu():
    r = rng(88); n = n_of(0.6); t = time(n)
    e = np.exp(-((t - 0.13) / 0.07) ** 2) + 0.8 * np.exp(-((t - 0.36) / 0.09) ** 2)
    save("tissu", peak(fade(bp(r.standard_normal(n), 500, 4200, 1) * e, 0.005, 0.08), -11))


# ---------- corps ----------
def step(r, hard=True):
    n = n_of(0.20); o = np.zeros(n)
    def tap(at, g, bright):
        m = n_of(0.06); t = time(m)
        x = np.sin(2 * np.pi * (95 + 25 * r.random()) * t * (1 - 1.2 * t)) * np.exp(-t / 0.016) * 0.9
        x += bp(r.standard_normal(m), 500, 2600 + 2600 * bright) * np.exp(-t / 0.010) * 0.75
        put(o, x, at, g)
    if hard:
        tap(0.0, 1.0, r.random()); tap(0.055 + 0.02 * r.random(), 0.45, 0.8 * r.random())
        m = n_of(0.05); put(o, bp(r.standard_normal(m), 2600, 8200) * np.hanning(m), 0.05, 0.10)
    else:                                               # sable : souffle granuleux
        m = n_of(0.17); e = np.zeros(m)
        for _ in range(70):
            i = int(r.beta(1.6, 3.2) * (m - 300)); e[i:i + 240] += r.random() * np.exp(-np.arange(240) / 55)
        put(o, bp(r.standard_normal(m) * (e + 0.25 * np.hanning(m)), 700, 5200), 0, 0.6)
        put(o, lp(r.standard_normal(n_of(0.08)), 260) * np.hanning(n_of(0.08)), 0, 1.6)
    return fade(o, 0.001, 0.02)


@sound
def pas_dalle():
    var("pas_dalle", [step(rng(100 + k)) for k in range(6)], -8, 0.25)


@sound
def pas_sable():
    var("pas_sable", [step(rng(120 + k), False) for k in range(6)], -8, 0.25)


@sound
def saut():
    r = rng(89); n = n_of(0.32); t = time(n)
    save("saut", peak(fade(bp(r.standard_normal(n), 350, 2400, 1) * np.exp(-((t - 0.10) / 0.06) ** 2) + step(rng(90))[0] * 0, 0.01, 0.05), -13), 0.2)


@sound
def atterrit():
    o = np.zeros(n_of(0.4)); put(o, step(rng(91)), 0, 1.0); put(o, step(rng(92)), 0.03, 0.8)
    n = n_of(0.2); put(o, np.sin(2 * np.pi * 68 * time(n)) * np.exp(-time(n) / 0.05), 0, 0.9)
    save("atterrit", peak(fade(o), -6), 0.25)


# ---------- voix (timbres chantés, aucun mot) ----------
@sound
def voix():
    L = []
    for k, (v, c) in enumerate((("a", ""), ("e", "n"), ("o", "k"), ("i", "d"), ("u", "m"), ("eu", "t"), ("a", "m"), ("o", "d"))):
        r = rng(140 + k)
        L.append(fade(lp(syllable(172 * (1 + 0.05 * r.standard_normal()), v, 0.105 + 0.02 * r.random(), r, c, 0.12 * r.standard_normal(), 0.03), 5200), 0.004, 0.02))
    L = [x / (np.sqrt((x ** 2).mean()) + 1e-9) for x in L]
    var("voix", L, -4, 0.3)


# ---------- véhicules ----------
def horn(fs, sec, bright, r, drift=0.0):
    n = n_of(sec); t = time(n); y = np.zeros(n)
    for f in fs:
        ph = f * t * (1 + 0.002 * np.sin(2 * np.pi * 6 * t)) - drift * f * np.exp(-t / 0.05) * 0.05
        for h in range(1, 18):
            if f * h < 9000:
                y += np.sin(2 * np.pi * ph * h + h * 0.7) * (h ** -0.75) * np.exp(-((f * h - bright) / (bright * 0.9)) ** 2 * 0.5)
    y = soft(y / (np.abs(y).max() + 1e-9) * 2.0)
    e = np.minimum(t / 0.012, 1.0) * np.clip((sec - t) / 0.03, 0, 1)
    return y * e


@sound
def klaxon():
    var("klaxon", [wet(np.concatenate([horn(f, s, 2300, rng(1)), np.zeros(n_of(0.2))]), 0.6, 0.10, loop=False)[0] for f, s in (((415, 522), 0.34), ((392, 494), 0.20), ((440, 554), 0.48))], -4, 0.35)


@sound
def klaxon_moto():
    var("klaxon_moto", [horn((f,), s, 2900, rng(2)) for f, s in ((610, 0.16), (640, 0.24))], -7, 0.3)


@sound
def klaxon_bus():
    x = np.concatenate([horn((233, 294, 349), 0.62, 1400, rng(3), 1.0), np.zeros(n_of(0.25))])
    save("klaxon_bus", peak(wet(x, 0.8, 0.12, loop=False)[0], -4), 0.35)


@sound
def bus_porte():
    r = rng(150); o = np.zeros(n_of(1.35))
    n = n_of(0.75); t = time(n); put(o, bp(r.standard_normal(n), 1800, 9000) * np.exp(-t / 0.20) * np.minimum(t / 0.01, 1), 0, 0.55)
    for at, g in ((0.62, 1.0), (0.71, 0.6)):
        n = n_of(0.22); t = time(n); put(o, (np.sin(2 * np.pi * 92 * t) + 0.5 * bell(410, 0.05, n, r)) * np.exp(-t / 0.045) + 0.5 * bp(r.standard_normal(n), 300, 2600) * np.exp(-t / 0.02), at, g * 0.8)
    n = n_of(0.35); t = time(n); put(o, bp(r.standard_normal(n), 2500, 9000) * np.exp(-t / 0.08), 0.95, 0.22)
    save("bus_porte", peak(fade(o, 0.002, 0.1), -6), 0.3)


@sound
def portiere():
    r = rng(151); o = np.zeros(n_of(0.6))
    n = n_of(0.06); put(o, bell(1650, 0.012, n, r), 0, 0.25)                        # poignée
    n = n_of(0.35); t = time(n)
    put(o, np.sin(2 * np.pi * (84 - 40 * t) * t) * np.exp(-t / 0.055) * 1.3 + 0.7 * bp(r.standard_normal(n), 180, 1500) * np.exp(-t / 0.022) + 0.25 * bell(520, 0.04, n, r), 0.12, 1.0)
    put(o, bp(r.standard_normal(n_of(0.05)), 1200, 5000) * np.hanning(n_of(0.05)), 0.15, 0.25)
    save("portiere", peak(fade(o), -4), 0.3)


@sound
def clef():
    r = rng(152); o = np.zeros(n_of(0.7))
    for k in range(9):
        put(o, bell(3100 + 2600 * r.random(), 0.05, n_of(0.25), r, ((1, 1), (1.63, .6), (2.5, .4))), 0.04 * k + 0.03 * r.random(), 0.35 + 0.5 * r.random())
    save("clef", peak(fade(hp(o, 1800), 0.001, 0.1), -10), 0.3)


def firing(f, sec, r, cyl=4, rough=0.06, tone=1.0, drop=None):
    """Moteur : une impulsion par explosion, irrégulière, dans un échappement résonant."""
    n = n_of(sec); f = np.broadcast_to(np.asarray(f, float), (n,)).copy()
    ph = np.cumsum(f) / SR
    k = np.floor(ph).astype(int); s = ph - k
    cycles = max(1, int(ph[-1]) + 2)
    base = 1.0 + 0.16 * np.sin(np.arange(cyl) * 2.1 + 0.6)                          # chaque cylindre a son caractère
    amp = base[np.arange(cycles) % cyl] * (1 + rough * r.standard_normal(cycles))
    p = amp[k] * (np.exp(-s * 5.5) - 0.18) * np.minimum(s * 24, 1.0)
    w = r.standard_normal(n) * np.exp(-s * 3.2) * amp[k]
    y = p * 1.0 + 0.16 * bp(w, 500, 3800 * tone)
    return p, w, y


def motor_loop(name, f, cyl, seed, parts, noise, clatter, sec=4.0, level=-15.0, width=0.0):
    r = rng(seed)
    cyc = round(sec * f / cyl) * cyl                                                  # nombre entier de cycles : la boucle retombe juste
    sec = cyc / f
    n = n_of(sec); ff = cyc / (n / SR)
    ph = np.arange(n) * ff / SR
    k = np.floor(ph).astype(int) % cyc; s = ph - np.floor(ph)
    base = 1.0 + 0.20 * np.sin(np.arange(cyl) * 2.4 + 0.9)
    amp = base[np.arange(cyc) % cyl] * (1 + 0.07 * r.standard_normal(cyc))
    p = amp[k] * (np.exp(-s * 5.0) - 0.19) * np.minimum(s * 30, 1.0)
    y = ring(lambda q: sum(reson(q, F, Q, G) for F, Q, G in parts) + 0.35 * lp(q, 900), p)
    w = r.standard_normal(n) * amp[k] * np.exp(-s * 3.0)
    y += noise * ring(lambda q: bp(q, 350, 3000), w)
    c = r.standard_normal(n) * np.exp(-((s - 0.32) % 1.0) * 40) * amp[(k + 1) % cyc]
    y += clatter * ring(lambda q: bp(q, 1700, 6500), c)
    y *= 1 + 0.05 * np.sin(2 * np.pi * np.arange(n) * 3 / n) + 0.04 * np.sin(2 * np.pi * np.arange(n) * 7 / n + 1)
    save(name, glue(soft(y / np.abs(y).max() * 1.6)[None], level, -2.0), 0.4)


@sound
def moteur():
    # vieux diesel de taxi, au ralenti accéléré : 52 explosions par seconde
    motor_loop("moteur", 52.0, 4, 160, ((62, 3, 1.0), (118, 4, 0.9), (205, 5, 0.6), (420, 5, 0.28), (880, 6, 0.10)), 0.10, 0.11)


@sound
def moteur_moto():
    motor_loop("moteur_moto", 31.0, 1, 161, ((92, 4, 0.8), (185, 4, 1.0), (330, 5, 0.7), (640, 5, 0.42), (1300, 6, 0.22)), 0.16, 0.07)


@sound
def demarrage():
    r = rng(162); sec = 1.9; n = n_of(sec); t = time(n); o = np.zeros(n)
    m = n_of(0.85); tt = time(m)
    wh = np.abs(np.sin(np.pi * 5.6 * tt)) ** 0.6
    put(o, (np.sin(2 * np.pi * np.cumsum(118 + 42 * wh) / SR) + 0.5 * np.sin(2 * np.pi * np.cumsum(355 + 126 * wh) / SR)) * (0.4 + 0.6 * wh) * np.minimum(tt / 0.02, 1), 0, 0.35)
    put(o, bp(r.standard_normal(m), 500, 3000) * wh, 0, 0.16)
    m = n_of(1.05); tt = time(m); f = 26 + 50 * np.exp(-((tt - 0.28) / 0.22) ** 2) + 18 * np.minimum(tt / 0.2, 1)
    p, w, y = firing(f, 1.05, r)
    e = np.minimum(tt / 0.05, 1) * np.clip((1.05 - tt) / 0.35, 0, 1)
    put(o, (reson(p, 70, 3) + 0.8 * reson(p, 130, 4) + 0.5 * reson(p, 240, 5) + 0.35 * lp(p, 900) + 0.10 * bp(w, 500, 3200)) * e, 0.84, 1.0)
    save("demarrage", peak(fade(soft(o / np.abs(o).max() * 1.4)), -5), 0.35)


@sound
def demarrage_moto():
    r = rng(163); o = np.zeros(n_of(1.3))
    n = n_of(0.16); t = time(n); put(o, bp(r.standard_normal(n), 300, 1800) * np.exp(-t / 0.04) + np.sin(2 * np.pi * 110 * t) * np.exp(-t / 0.03), 0, 0.6)
    m = n_of(1.05); tt = time(m); f = 18 + 62 * np.exp(-((tt - 0.34) / 0.24) ** 2) + 10 * np.minimum(tt / 0.2, 1)
    p, w, y = firing(f, 1.05, r, 1, 0.1)
    e = np.minimum(tt / 0.04, 1) * np.clip((1.05 - tt) / 0.3, 0, 1)
    put(o, (reson(p, 190, 4) + 0.8 * reson(p, 340, 5) + 0.5 * reson(p, 680, 5) + 0.3 * lp(p, 1500) + 0.14 * bp(w, 600, 4200)) * e, 0.22, 1.0)
    save("demarrage_moto", peak(fade(soft(o / np.abs(o).max() * 1.4)), -6), 0.35)


@sound
def choc():
    L = []
    for k in range(3):
        r = rng(170 + k); n = n_of(0.85); t = time(n)
        y = np.sin(2 * np.pi * (78 - 30 * t) * t) * np.exp(-t / 0.07) * 1.4 + bp(r.standard_normal(n), 150, 1400) * np.exp(-t / 0.05)
        for _ in range(7):
            m = n_of(0.3); put(y, bell(420 + 1900 * r.random(), 0.05 + 0.05 * r.random(), m, r), 0.01 + 0.10 * r.random(), 0.14)
        for _ in range(10):
            m = n_of(0.05); put(y, bp(r.standard_normal(m), 2500, 9000) * np.exp(-time(m) / 0.008), 0.05 + 0.4 * r.random() ** 1.5, 0.25 * r.random())
        L.append(fade(soft(y * 1.3), 0.0005, 0.1))
    var("choc", L, -3, 0.35)


@sound
def crissement():
    r = rng(180); sec = 3.4; n = n_of(sec)
    w = r.standard_normal(n); f = slow(n, r, 3.0, 860, 1080)
    ph = 2 * np.pi * np.cumsum(f) / SR; e = slow(n, r, 14.0, 0.45, 1.0)
    y = (np.sin(ph + 0.8 * lp(w, 90, 1) * 3) + 0.45 * np.sin(2.01 * ph) + 0.2 * np.sin(3.02 * ph)) * e * 0.5 + bp(w, 650, 2600) * 0.55
    save("crissement", glue(looped(y, 0.4)[None], -17, -3), 0.35)


@sound
def roulement():
    r = rng(181); n = n_of(4.4); w = r.standard_normal((2, n))
    y = lp(w, 420, 1) * 1.6 + bp(w, 500, 1500, 1) * 0.22
    y *= slow(n, r, 3.0, 0.75, 1.0)
    save("roulement", glue(looped(y, 0.4), -19, -3), 0.3)


# ---------- lieux ----------
@sound
def porte():
    r = rng(182); o = np.zeros(n_of(0.95))
    n = n_of(0.42); t = time(n); f = 210 + 120 * np.sin(2 * np.pi * 1.4 * t) + 40 * lp(r.standard_normal(n), 14, 1) * 10
    s = (np.cumsum(f) / SR) % 1.0; g = (np.exp(-s * 9) - 0.1) * (0.4 + 0.6 * np.abs(np.sin(2 * np.pi * 3.2 * t)))
    put(o, (reson(g, 620, 6) + reson(g, 1240, 7) * 0.6 + reson(g, 2150, 8) * 0.35) * np.hanning(n) ** 0.5, 0.10, 0.45)
    for at, a in ((0.0, 0.5), (0.62, 1.0)):
        n = n_of(0.22); t = time(n); put(o, np.sin(2 * np.pi * 122 * t) * np.exp(-t / 0.035) + 0.6 * bp(r.standard_normal(n), 250, 2400) * np.exp(-t / 0.014) + 0.12 * bell(1900, 0.02, n, r), at, a)
    save("porte", peak(fade(o), -6), 0.3)


@sound
def appareil():
    r = rng(183); o = np.zeros(n_of(0.4))                                              # on sort l'appareil : étui et bague
    n = n_of(0.16); put(o, bp(r.standard_normal(n), 700, 4200) * np.hanning(n), 0, 0.35)
    for k in range(5):
        n = n_of(0.03); put(o, bell(2600 + 200 * k, 0.006, n, r), 0.18 + 0.028 * k, 0.3)
    save("appareil", peak(fade(o), -10), 0.25)


@sound
def declic():
    r = rng(184); o = np.zeros(n_of(0.42))
    for at, g, f in ((0.0, 1.0, 1500), (0.055, 0.5, 2300), (0.13, 0.8, 1250)):
        n = n_of(0.07); t = time(n); put(o, bell(f, 0.010, n, r) * 0.5 + bp(r.standard_normal(n), 1200, 7500) * np.exp(-t / 0.006) + np.sin(2 * np.pi * 190 * t) * np.exp(-t / 0.012) * 0.6, at, g)
    save("declic", peak(fade(o), -5), 0.3)


@sound
def piece():
    r = rng(185); n = n_of(10.8); t = time(n)
    y = lp(r.standard_normal((2, n)), 260, 1) * 1.1 + bp(r.standard_normal((2, n)), 400, 1400, 1) * 0.10
    y = looped(y, 0.8); m = y.shape[1]; k = np.arange(m) / m
    blades = 1 + 0.16 * np.sin(2 * np.pi * 47 * k)                                    # pales du ventilateur (47 tours exacts : boucle juste)
    hum = np.sin(2 * np.pi * 500 * k) * 0.05 + np.sin(2 * np.pi * 1000 * k) * 0.06 + np.sin(2 * np.pi * 1500 * k) * 0.02
    save("piece", glue(y * blades + hum, -22, -4), 0.3)


# ---------- ambiances ----------
@sound
def pluie():
    r = rng(190); sec = 11.0; n = n_of(sec)
    y = bp(r.standard_normal((2, n)), 1100, 9500, 1) * 0.35 + lp(r.standard_normal((2, n)), 500, 1) * 0.25
    for _ in range(5200):
        m = n_of(0.006 + 0.010 * r.random()); f = 1800 + 5200 * r.random(); i = r.integers(0, n - m); c = r.random()
        d = np.sin(2 * np.pi * f * time(m)) * np.exp(-time(m) / (m / SR / 5)) * r.random() ** 2 * 0.9
        y[0, i:i + m] += d * (1 - c); y[1, i:i + m] += d * c
    for _ in range(260):                                                               # gouttes d'auvent et de flaque
        m = n_of(0.05); f = 420 + 700 * r.random(); i = r.integers(0, n - m); t = time(m); c = r.random()
        d = np.sin(2 * np.pi * np.cumsum(f * (1 + 1.2 * t / 0.05)) / SR) * np.exp(-t / 0.012) * (0.4 + 0.6 * r.random())
        y[0, i:i + m] += d * (1 - c); y[1, i:i + m] += d * c
    save("pluie", glue(looped(y, 0.7), -19, -3), 0.4)


@sound
def mer():
    r = rng(191); T = Track(30.0, 14.0)
    base = lp(r.standard_normal((2, T.n + n_of(1.5))), 380, 1) * 0.5
    T.x[:, :T.n] += looped(base, 1.5)
    at = 0.0
    while at < 29.0:
        up, dn = 1.9 + 1.2 * r.random(), 2.6 + 2.2 * r.random(); n = n_of(up + dn + 3.0); t = time(n)
        e = np.where(t < up, (t / up) ** 2.4, np.exp(-(t - up) / (dn * 0.42)))
        w = r.standard_normal((2, n)); lo = lp(w, 520, 1) * 1.25; mi = bp(w, 500, 2600, 1) * 0.75; hi = hp(w, 2600, 1) * 0.30
        wash = np.clip((t - up * 0.8) / 0.5, 0, 1)                                     # l'écume siffle après le déferlement
        y = lo * e + mi * e ** 1.3 + hi * e ** 1.1 * wash
        T.add(y, at, 0.5 + 0.5 * r.random())
        at += 4.2 + 2.4 * r.random()
    save("mer", glue(T.loop(), -20, -3, 1.6), 0.4)


@sound
def oiseaux():
    r = rng(192); T = Track(36.0, 5.0)
    def chirp(f0, f1, d, wob=0.0, h=0.12):
        n = n_of(d); t = time(n); u = t / d
        f = f0 + (f1 - f0) * u + wob * np.sin(2 * np.pi * 34 * t)
        ph = 2 * np.pi * np.cumsum(f) / SR
        return (np.sin(ph) + h * np.sin(2 * ph)) * np.hanning(n) ** 0.8
    for _ in range(26):                                                                # moineaux : petits cris groupés
        at = 35 * r.random(); pan = r.uniform(-0.9, 0.9); g = 0.10 + 0.25 * r.random() ** 2; f = 3200 + 1300 * r.random()
        for k in range(r.integers(2, 8)):
            T.add(chirp(f * (1 + .25 * r.random()), f * (0.75 + .2 * r.random()), 0.045 + 0.05 * r.random()), at, g * (0.6 + 0.4 * r.random()), pan); at += 0.11 + 0.16 * r.random()
    for _ in range(5):                                                                 # milan noir : long sifflement qui descend en tremblant
        at = 34 * r.random(); T.add(chirp(2650, 1950, 1.1, 90, 0.05), at, 0.10, r.uniform(-0.8, 0.8))
    for _ in range(7):                                                                 # tourterelle : trois notes graves
        at = 33 * r.random(); pan = r.uniform(-0.7, 0.7); g = 0.16 + 0.10 * r.random()
        for k, (f, d) in enumerate(((495, .20), (560, .34), (500, .26))):
            n = n_of(d); t = time(n); T.add(np.sin(2 * np.pi * f * t + 0.6 * np.sin(2 * np.pi * 19 * t)) * np.hanning(n) ** 0.6, at + (0, .26, .66)[k], g, pan)
    x = wet(T.loop(), 1.1, 0.35, 5200, 7)
    air = looped(lp(r.standard_normal((2, T.n + n_of(1.0))), 700, 1), 1.0)[:, :T.n] * 0.010
    save("oiseaux", peak(x + air, -9), 0.35)


@sound
def grillons():
    r = rng(193); T = Track(14.0, 1.0)
    for v in range(6):
        f = 3900 + 900 * r.random(); per = 0.46 + 0.35 * r.random(); k = max(1, round(14.0 / per)); per = 14.0 / k; pan = r.uniform(-1, 1); g = 0.12 + 0.5 * r.random() ** 2; off = r.random() * per
        for i in range(k):
            if r.random() < 0.06:
                continue
            for j in range(3):
                n = n_of(0.022); T.add(np.sin(2 * np.pi * f * time(n)) * np.hanning(n), off + i * per + j * 0.036, g * (0.8 + 0.2 * r.random()), pan)
    x = wet(T.loop(), 0.8, 0.25, 6000, 8)
    save("grillons", peak(x, -12), 0.35)


@sound
def foule():
    """Rumeur : vingt-six voix qui parlent en même temps, sans aucun mot."""
    r = rng(194); T = Track(28.0, 4.0)
    for v in range(26):
        man = r.random() < 0.55; f0 = r.uniform(96, 140) if man else r.uniform(178, 255); size = 1.0 if man else 1.13; pan = r.uniform(-0.9, 0.9); far = r.random()
        line = np.zeros(T.n + n_of(3.0)); at = r.random() * 2.5
        while at < 27.0:
            for _ in range(r.integers(3, 15)):                                          # une phrase
                d = 0.085 + 0.11 * r.random(); y = syllable(f0 * (1 + 0.14 * r.standard_normal()), r.choice(list(VOWELS)), d, r, r.choice(["", "t", "k", "d", "s", "m", "n", "ch", ""]), 0.25 * r.standard_normal(), 0.05, size)
                put(line, y, at, 0.6 + 0.5 * r.random()); at += d + 0.02 + 0.05 * r.random()
                if at > 27.5:
                    break
            at += 0.5 + 3.2 * r.random() ** 1.5
        line = lp(line, 1500 + 3000 * (1 - far), 1)
        T.add(line / (np.std(line) + 1e-9), 0, 0.10 * (0.35 + 0.65 * (1 - far)), pan)
    x = hp(wet(T.loop(), 1.0, 0.42, 3200, 9), 140, 1)
    save("foule", glue(x, -20, -3), 0.4)


@sound
def rue():
    """Circulation au loin : grondement, passages de voitures et de motos, sans klaxon proche."""
    r = rng(195); T = Track(38.0, 10.0)
    base = looped(lp(r.standard_normal((2, T.n + n_of(2.0))), 190, 1) * 1.1 + bp(r.standard_normal((2, T.n + n_of(2.0))), 250, 1100, 1) * 0.10, 2.0)[:, :T.n]
    T.x[:, :T.n] += base * slow(T.n, r, 0.25, 0.55, 1.0)
    for k in range(13):
        sec = 5.0 + 3.0 * r.random(); n = n_of(sec); t = time(n); u = (t - sec * 0.5) / (sec * 0.13)
        near = 1.0 / (1.0 + u ** 2); side = 1 if r.random() < 0.5 else -1
        dop = 1 - 0.035 * np.tanh(u * 0.8); moto = r.random() < 0.3
        f = (95 if moto else 48) * (0.85 + 0.4 * r.random()) * dop
        p, w, _ = firing(f, sec, r, 1 if moto else 4)
        eng = (reson(p, 230, 3) + 0.6 * reson(p, 520, 4)) * 0.6 if moto else reson(p, 90, 3) + 0.4 * reson(p, 210, 4)
        tyre = bp(r.standard_normal(n), 380, 2400, 1) * near ** 1.5
        y = (eng * near * (0.42 if moto else 0.5) + tyre * 0.42) * np.hanning(n) ** 0.3
        a = (np.clip(side * u / 5.0, -1, 1) * 0.8 + 1) * np.pi / 4
        T.add(np.stack([np.cos(a), np.sin(a)]) * y, 37 * (k + 0.7 * r.random()) / 13, 0.45 + 0.55 * r.random())
    x = wet(T.loop(), 1.3, 0.22, 2600, 10)
    save("rue", glue(lp(x, 5200, 1), -20, -3, 1.8), 0.42)


if __name__ == "__main__":
    import time as clock
    for k in (sys.argv[1:] or list(DONE)):
        a = clock.time(); DONE[k](); print(f"{k} ({clock.time() - a:.1f} s)", flush=True)
