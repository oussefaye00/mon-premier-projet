"""Boîte à sons de DAKAR LIFE : tout est calculé, aucun échantillon enregistré.

Cordes pincées (kora, basse, guitare), lames (balafon), peaux (sabar, tama, calebasse), souffle (flûte), voix sans paroles, bruits.
"""
import os
import numpy as np
import scipy.signal as sg
import soundfile as sf

SR = 44100
OUT = os.environ.get("DAKAR_AUDIO", os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../game/assets/audio"))


# ---------- base ----------
def rng(seed):
    return np.random.default_rng(seed)


def n_of(sec):
    return max(1, int(round(sec * SR)))


def time(n):
    return np.arange(n) / SR


def hz(midi):
    return 440.0 * 2.0 ** ((midi - 69) / 12.0)


def db(x):
    return 10.0 ** (x / 20.0)


def _sos(kind, f, order):
    f = np.clip(np.asarray(f, float) / (SR / 2), 1e-5, 0.995)
    return sg.butter(order, f, kind, output="sos")


def lp(x, f, order=2):
    return sg.sosfilt(_sos("low", f, order), x, axis=-1)


def hp(x, f, order=2):
    return sg.sosfilt(_sos("high", f, order), x, axis=-1)


def bp(x, a, b, order=2):
    return sg.sosfilt(_sos("band", (a, b), order), x, axis=-1)


def reson(x, f, q, gain=1.0):
    b, a = sg.iirpeak(min(f, SR * 0.45), q, SR)
    return gain * sg.lfilter(b, a, x)


def decay(n, tau, attack=0.001):
    """Attaque douce puis extinction exponentielle (tau en secondes)."""
    t = time(n)
    e = np.exp(-t / tau)
    a = n_of(attack)
    if a > 1:
        e[:a] *= 0.5 - 0.5 * np.cos(np.pi * np.arange(min(a, n)) / a)[:n]
    return e


def fade(x, a=0.002, b=0.01):
    x = x.copy()
    na, nb = min(n_of(a), x.shape[-1]), min(n_of(b), x.shape[-1])
    x[..., :na] *= np.linspace(0, 1, na)
    x[..., -nb:] *= np.linspace(1, 0, nb)
    return x


def pink(n, r):
    f = np.fft.rfftfreq(n, 1 / SR)
    s = np.fft.rfft(r.standard_normal(n))
    s /= np.sqrt(np.maximum(f, 12.0))
    x = np.fft.irfft(s, n)
    return x / (np.std(x) + 1e-9)


def slow(n, r, f, lo, hi):
    """Courbe lente et bouclée entre lo et hi (variations d'intensité)."""
    s = np.zeros(n // 2 + 1, complex)
    k = max(2, int(f * n / SR) + 1)
    s[1:k] = r.standard_normal(k - 1) + 1j * r.standard_normal(k - 1)
    x = np.fft.irfft(s, n)
    x = (x - x.min()) / (np.ptp(x) + 1e-9)
    return lo + (hi - lo) * x


# ---------- piste à bouclage exact ----------
class Track:
    """Piste stéréo de durée fixe : ce qui dépasse la fin revient au début, la boucle est donc parfaite."""

    def __init__(self, sec, tail=6.0):
        self.n = n_of(sec)
        self.x = np.zeros((2, self.n + n_of(tail)))

    def add(self, s, at, gain=1.0, pan=0.0):
        i = n_of(at) % self.n if at > 0 else 0
        s = np.atleast_2d(s)
        a = (pan + 1.0) * np.pi / 4.0
        g = np.array([[np.cos(a)], [np.sin(a)]]) * np.sqrt(2.0) if s.shape[0] == 1 else np.ones((2, 1))
        m = min(s.shape[1], self.x.shape[1] - i)
        self.x[:, i:i + m] += g * s[:, :m] * gain

    def loop(self):
        o = self.x[:, :self.n].copy()
        rest = self.x[:, self.n:]
        k = 0
        while k < rest.shape[1]:
            m = min(self.n, rest.shape[1] - k)
            o[:, :m] += rest[:, k:k + m]
            k += self.n
        return o


def looped(x, over):
    """Rend bouclable un son continu en fondant sa fin dans son début."""
    k = n_of(over)
    a = np.sqrt(np.linspace(0, 1, k))
    o = x[..., :-k].copy()
    o[..., :k] = o[..., :k] * a + x[..., -k:] * a[::-1]
    return o


def ring(fn, x):
    """Applique un filtre à une boucle sans créer de saut au raccord."""
    k = x.shape[-1]
    return fn(np.concatenate([x, x], axis=-1))[..., k:]


# ---------- espace ----------
_rooms = {}


def room(sec=1.4, dark=4200.0, seed=1, pre=0.012):
    key = (sec, dark, seed, pre)
    if key not in _rooms:
        r = rng(seed)
        n = n_of(sec * 1.25)
        t = time(n)
        h = r.standard_normal((2, n)) * np.exp(-6.9 * t / sec)
        h = lp(h, dark, 1) * 0.6 + lp(h, dark * 0.3, 1) * 0.9 * np.exp(-1.5 * t / sec)
        h = hp(h, 160.0, 1)
        for k in range(9):                                   # premières réflexions
            i = n_of(0.006 + 0.007 * k + r.random() * 0.006)
            h[r.integers(0, 2), i] += 1.5 * 0.82 ** k * (1 if r.random() < 0.5 else -1)
        h = np.concatenate([np.zeros((2, n_of(pre))), h], axis=1)
        _rooms[key] = h / np.sqrt((h ** 2).sum() / 2)
    return _rooms[key]


def wet(x, sec=1.4, mix=0.2, dark=4200.0, seed=1, loop=True):
    """Ajoute la résonance d'un lieu. Sur une boucle, la queue revient au début."""
    x = np.atleast_2d(x)
    if x.shape[0] == 1:
        x = np.repeat(x, 2, 0)
    h = room(sec, dark, seed)
    y = np.stack([sg.fftconvolve(x[c], h[c]) for c in range(2)])
    n = x.shape[1]
    if loop:
        o = y[:, :n].copy()
        k = n
        while k < y.shape[1]:
            m = min(n, y.shape[1] - k)
            o[:, :m] += y[:, k:k + m]
            k += n
        y = o
        return x * (1 - mix * 0.5) + y * mix
    o = np.zeros_like(y)
    o[:, :n] = x * (1 - mix * 0.5)
    return o + y * mix


def soft(x, drive=1.0):
    return np.tanh(x * drive) / np.tanh(drive)


def glue(x, target=-17.0, ceiling=-1.2, press=2.2):
    """Compression lente bouclée, volume moyen visé, crêtes tenues."""
    x = np.atleast_2d(x)
    m = np.sqrt(ring(lambda q: lp(q, 6.0, 1), (x ** 2).mean(0)[None])[0].clip(1e-9))
    ref = np.sqrt((x ** 2).mean()) + 1e-9
    g = np.where(m > ref, (m / ref) ** (1.0 / press - 1.0), 1.0)
    x = x * g
    x = x * db(target) / (np.sqrt((x ** 2).mean()) + 1e-9)
    c = db(ceiling)
    k = 0.72 * c
    a = np.abs(x)
    return np.where(a > k, np.sign(x) * (k + (c - k) * np.tanh((a - k) / (c - k))), x)


def peak(x, level=-3.0):
    return x * db(level) / (np.abs(x).max() + 1e-9)


def save(name, x, q=0.42):
    """q : 0 = petit fichier, 1 = meilleure qualité."""
    os.makedirs(OUT, exist_ok=True)
    x = np.atleast_2d(x)
    assert np.isfinite(x).all(), name
    assert np.abs(x).max() <= 1.0, (name, np.abs(x).max())
    p = os.path.join(OUT, name + ".ogg")
    # par petits blocs : l'encodeur Vorbis de libsndfile déborde sur de longues écritures
    with sf.SoundFile(p, "w", SR, x.shape[0], format="OGG", subtype="VORBIS", compression_level=1.0 - q) as f:
        d = x.T.astype(np.float32)
        for i in range(0, len(d), 4096):
            f.write(d[i:i + 4096])
    return os.path.getsize(p)


# ---------- cordes ----------
def pluck(f, sec, bright=0.5, t60=2.2, pos=0.18, r=None, damp=0.10):
    """Corde pincée : bruit court qui tourne dans une ligne à retard accordée finement."""
    r = r or rng(0)
    n = n_of(sec)
    per = SR / f
    d = damp
    want = per - 1.0
    k = int(np.floor(want))
    fr = want - k
    g = 10.0 ** (-3.0 * per / SR / t60)
    taps = np.convolve([1 - fr, fr], [d, 1 - 2 * d, d]) * g
    a = np.zeros(k + len(taps))
    a[0] = 1.0
    a[k:k + len(taps)] -= taps
    e = np.zeros(n)
    m = min(n, int(np.ceil(per)))
    b = r.standard_normal(m)
    b -= b.mean()
    e[:m] = b
    e = lp(e, 500.0 + 9000.0 * bright ** 1.5, 1)
    p = max(1, int(pos * per))
    e[p:] -= 0.92 * e[:-p].copy()
    y = sg.lfilter([1.0], a, e)
    y = hp(y, max(30.0, f * 0.5), 1)
    return fade(y / (np.abs(y).max() + 1e-9), 0.0006, 0.03)


def kora(midi, sec=2.2, vel=0.8, r=None):
    f = hz(midi)
    r = r or rng(int(midi * 7))
    y = pluck(f, sec, 0.30 + 0.45 * vel, 1.1 + 160.0 / f, 0.13 + 0.05 * r.random(), r, 0.07)
    body = 0.55 * reson(y, 118, 3) + 0.45 * reson(y, 236, 4) + 0.30 * reson(y, 415, 5) + 0.18 * reson(y, 1250, 4)
    nail = bp(r.standard_normal(n_of(0.012)), 1800, 6500) * np.linspace(1, 0, n_of(0.012))
    o = y * 0.75 + body
    o[:len(nail)] += nail * 0.10 * vel
    return o * vel * 0.62


def bass(midi, sec=0.6, vel=0.8, slide=0.0, r=None):
    f = hz(midi)
    r = r or rng(int(midi))
    n = n_of(sec)
    t = time(n)
    y = pluck(f, sec, 0.10 + 0.22 * vel, 1.6, 0.30, r, 0.16)
    ph = 2 * np.pi * np.cumsum(f * 2 ** (-slide * np.exp(-t / 0.05) / 12)) / SR
    s = (np.sin(ph) + 0.28 * np.sin(2 * ph) + 0.10 * np.sin(3 * ph)) * decay(n, max(0.18, sec * 0.7), 0.004)
    return fade(soft(0.55 * lp(y, 1400) + 0.62 * s, 1.5), 0.002, 0.03) * vel


def guitar(midi, sec=0.5, vel=0.7, mute=False, r=None):
    f = hz(midi)
    r = r or rng(int(midi * 3))
    y = pluck(f, sec, 0.42 + 0.25 * vel, 0.20 if mute else 1.5, 0.11, r, 0.05 if not mute else 0.14)
    n = len(y)
    t = time(n)
    d = 0.0021 + 0.0007 * np.sin(2 * np.pi * 0.9 * t + midi)       # léger chœur
    i = np.clip(np.arange(n) - d * SR, 0, n - 1)
    c = np.interp(i, np.arange(n), y)
    return fade(hp(np.stack([y * 0.8 + c * 0.35, y * 0.55 + c * 0.6]), 130, 1), 0.001, 0.03) * vel * 0.55


# ---------- lames ----------
def balafon(midi, vel=0.8, buzz=0.35, r=None):
    f = hz(midi)
    r = r or rng(int(midi * 11))
    n = n_of(0.95)
    t = time(n)
    y = np.zeros(n)
    for k, (m, a, d) in enumerate(((1.0, 1.0, 0.30), (2.92, 0.36, 0.10), (5.55, 0.20, 0.045), (8.9, 0.09, 0.022))):
        if f * m < SR * 0.45:
            y += a * vel ** (0.4 * k) * np.sin(2 * np.pi * f * m * t + r.random() * 0.3) * np.exp(-t / (d * (330.0 / f) ** 0.35))
    b = np.tanh(5.0 * y * np.abs(np.sin(2 * np.pi * f * t))) * np.exp(-t / 0.12)     # membrane de la calebasse
    y = y * 0.72 + buzz * 0.22 * bp(b, 900, 3600)
    k = n_of(0.02)
    y[:k] += bp(r.standard_normal(k), 350, 1900) * np.exp(-np.arange(k) / (k * 0.25)) * 0.5 * vel
    return fade(y, 0.0008, 0.05) * vel * 0.7


def marimba(midi, sec=0.45, vel=0.8):
    """Clavier électrique à modulation de fréquence, très sec."""
    f = hz(midi)
    n = n_of(sec)
    t = time(n)
    i = 2.4 * vel * np.exp(-t / 0.045) + 0.25
    y = np.sin(2 * np.pi * f * t + i * np.sin(2 * np.pi * f * 4.0 * t)) * decay(n, 0.17, 0.001)
    y += 0.35 * np.sin(2 * np.pi * f * 2.0 * t) * decay(n, 0.07, 0.001)
    return fade(y, 0.001, 0.04) * vel * 0.5


# ---------- peaux ----------
_MEMB = ((1.0, 1.0), (1.594, 0.62), (2.136, 0.42), (2.296, 0.35), (2.653, 0.26), (2.918, 0.20), (3.60, 0.12))


def skin(f, tau, bend=0.25, bendt=0.03, snap=0.5, snapf=(1200, 5200), ringing=1.0, vel=0.9, r=None, sec=None):
    r = r or rng(5)
    n = n_of(sec or min(1.2, tau * 6 + 0.06))
    t = time(n)
    fr = f * (1.0 + bend * np.exp(-t / bendt))
    ph = 2 * np.pi * np.cumsum(fr) / SR
    y = np.zeros(n)
    for k, (m, a) in enumerate(_MEMB):
        y += a * (ringing ** k) * np.sin(ph * m + r.random() * 6.28 * (k > 0)) * np.exp(-t / (tau / (1.0 + 0.9 * k)))
    k = n_of(0.03)
    s = bp(r.standard_normal(k), *snapf) * np.exp(-np.arange(k) / n_of(0.005))
    y[:k] += s * snap
    return fade(y, 0.0006, 0.02) * vel


def sabar(kind, vel=0.9, r=None):
    r = r or rng(3)
    j = 1.0 + 0.012 * r.standard_normal()
    if kind == "gin":                      # paume au centre : grave
        return lp(skin(88 * j, 0.20, 0.55, 0.018, 0.16, (300, 1800), 0.55, vel, r), 1500) * 1.05
    if kind == "tol":                      # gros tambour d'accompagnement
        return lp(skin(118 * j, 0.24, 0.35, 0.03, 0.18, (400, 2200), 0.6, vel, r), 2200) * 0.95
    if kind == "pax":                      # main claquée
        return skin(255 * j, 0.055, 0.12, 0.01, 1.0, (900, 5200), 0.95, vel, r) * 0.62
    if kind == "tan":                      # main ouverte, sonnante
        return skin(232 * j, 0.13, 0.10, 0.015, 0.45, (700, 3600), 0.85, vel, r) * 0.62
    if kind == "tek":                      # baguette, sec
        return hp(skin(415 * j, 0.040, 0.06, 0.006, 1.5, (1700, 8200), 1.0, vel, r), 260) * 0.52
    if kind == "cek":                      # baguette étouffée
        return hp(skin(520 * j, 0.016, 0.05, 0.005, 1.3, (2400, 9500), 0.8, vel, r), 420) * 0.42
    raise KeyError(kind)


def tama(a, b, sec=0.24, vel=0.8, r=None):
    """Tambour d'aisselle : la hauteur glisse de a vers b pendant la frappe."""
    r = r or rng(8)
    n = n_of(sec + 0.10)
    t = time(n)
    f = hz(a) * (hz(b) / hz(a)) ** np.clip(t / sec, 0, 1) ** 0.8
    ph = 2 * np.pi * np.cumsum(f) / SR
    y = (np.sin(ph) + 0.35 * np.sin(2.02 * ph) + 0.14 * np.sin(3.1 * ph)) * np.exp(-t / (sec * 0.42))
    k = n_of(0.02)
    y[:k] += bp(r.standard_normal(k), 900, 4800) * np.exp(-np.arange(k) / n_of(0.003)) * 0.8
    return fade(y, 0.0006, 0.03) * vel * 0.62


def calabash(kind, vel=0.8, r=None):
    r = r or rng(9)
    if kind == "b":                        # poing : grave rond
        return lp(skin(74, 0.16, 0.5, 0.02, 0.10, (300, 1500), 0.35, vel, r), 900) * 1.15
    n = n_of(0.09)                         # bagues sur la coque
    y = sum(np.sin(2 * np.pi * f * time(n) + r.random() * 6) * np.exp(-time(n) / d) for f, d in ((640, .018), (1130, .014), (1890, .010), (3100, .007)))
    y += bp(r.standard_normal(n), 2200, 7600) * np.exp(-time(n) / 0.006) * 0.9
    return fade(y, 0.0005, 0.01) * vel * 0.30


def shaker(vel=0.6, long=0.07, r=None):
    r = r or rng(10)
    n = n_of(long + 0.05)
    t = time(n)
    e = np.minimum(t / (long * 0.55), 1.0) ** 2 * np.exp(-np.maximum(t - long * 0.55, 0) / 0.014)
    return fade(bp(r.standard_normal(n), 4200, 12500) * e, 0.001, 0.01) * vel * 0.36


# ---------- souffle et nappes ----------
def flute(notes, bpm, r, air=0.16, vib=0.006):
    """Phrase liée : [(temps en noires, durée, hauteur midi, intensité)...]. Rend un son continu avec glissés et souffle."""
    b = 60.0 / bpm
    end = max(a + d for a, d, _, _ in notes) * b + 0.5
    n = n_of(end)
    t = time(n)
    f = np.zeros(n)
    a = np.zeros(n)
    last = hz(notes[0][2])
    for at, du, m, v in notes:
        i, j = n_of(at * b), min(n, n_of((at + du) * b))
        k = j - i
        target = hz(m)
        gl = np.exp(-np.arange(n - i) / n_of(0.022))
        f[i:] = target + (last - target) * gl
        last = target
        e = np.ones(k)
        up = min(k, n_of(0.055))
        dn = min(k, n_of(0.09))
        e[:up] = np.linspace(0, 1, up) ** 0.7
        e[-dn:] *= np.linspace(1, 0, dn) ** 0.8
        a[i:j] = np.maximum(a[i:j], e * v)
    f[f == 0] = last
    a = lp(np.concatenate([a, np.zeros(100)]), 28, 1)[:n].clip(0)
    deep = np.minimum(1.0, time(n) % 1.0 * 1.0 + 0.4)
    f = f * (1 + vib * deep * np.sin(2 * np.pi * 5.1 * t + 0.4 * np.sin(2 * np.pi * 0.7 * t)))
    ph = 2 * np.pi * np.cumsum(f) / SR
    y = np.sin(ph) + 0.34 * a * np.sin(2 * ph + 0.4) + 0.16 * a ** 2 * np.sin(3 * ph)
    w = r.standard_normal(n)
    breath = bp(w, 900, 5200, 1) * 0.6 + bp(w, 350, 900, 1) * 0.5
    y = y * a * (1 + 0.10 * lp(r.standard_normal(n), 9, 1) * 12) + breath * air * a ** 0.7
    return y * 0.42


def pad(chord, sec, vel=0.5, dark=900.0, r=None):
    r = r or rng(12)
    n = n_of(sec + 1.6)
    t = time(n)
    o = np.zeros((2, n))
    for m in chord:
        for c in range(2):
            for de in (-0.07, 0.05, 0.11):
                f = hz(m + de * (1 if c else -1))
                ph = f * t + r.random()
                o[c] += 2 * (ph % 1.0) - 1
    e = np.minimum(t / 1.1, 1.0) ** 1.5 * np.clip((sec + 1.6 - t) / 1.6, 0, 1) ** 1.5
    o = lp(lp(o, dark, 2), dark * 1.6, 1) * e
    return o * vel / (len(chord) * 3)


# ---------- voix sans paroles ----------
VOWELS = {"a": (760, 1250, 2600), "e": (480, 1850, 2600), "i": (300, 2250, 3000), "o": (480, 880, 2500), "u": (320, 780, 2300), "eu": (430, 1400, 2400)}


def syllable(f0, vowel, sec, r, cons="", bend=0.0, breath=0.05, size=1.0):
    n = n_of(sec)
    t = time(n)
    f = f0 * (1 + bend * (t / sec - 0.4)) * (1 + 0.010 * np.sin(2 * np.pi * 5.5 * t))
    ph = np.cumsum(f) / SR
    # source glottique : impulsions arrondies
    s = ph % 1.0
    src = np.where(s < 0.55, np.sin(np.pi * s / 0.55) ** 2, 0.0)
    src = np.diff(src, prepend=0.0) * 14 + r.standard_normal(n) * breath
    y = np.zeros(n)
    for k, F in enumerate(VOWELS[vowel]):
        y += reson(src, F * size * (1 + 0.03 * r.standard_normal()), 6 + 3 * k, (1.0, 0.62, 0.28)[k])
    e = np.minimum(t / 0.018, 1.0) * np.clip((sec - t) / min(0.05, sec * 0.4), 0, 1)
    y *= e
    if cons in ("t", "k", "d", "s", "ch"):
        k = n_of({"t": .012, "k": .018, "d": .010, "s": .055, "ch": .06}[cons])
        band = {"t": (2500, 8000), "k": (1200, 3500), "d": (1500, 5000), "s": (4500, 10000), "ch": (2000, 6000)}[cons]
        c = bp(r.standard_normal(k), *band) * np.hanning(k)
        y = np.concatenate([c * 0.20, y])
    elif cons in ("m", "n"):
        k = n_of(0.045)
        c = reson(src[:k] if n > k else src, 280, 5) * np.hanning(min(k, n)) * 0.5
        y = np.concatenate([c, y])
    return y
