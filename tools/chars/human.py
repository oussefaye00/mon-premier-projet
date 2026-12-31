"""Corps humain paramétrique d'après MakeHuman (géométrie et cibles CC0). Unités : mètres, Y vers le haut, visage vers +Z."""
import os, json, functools
import numpy as np

MH = os.environ.get("MAKEHUMAN", "/tmp/claude-0/s/645757009633/scratchpad/ref/makehuman/makehuman/data")
RIG = os.environ.get("MPFB_RIG", "/tmp/claude-0/s/645757009633/scratchpad/ref/mpfb2/src/mpfb/data/rigs/standard")


@functools.lru_cache(None)
def base():
    """Sommets, uv, faces (quadrilatères) et groupes du maillage de référence."""
    V, T, F, G, g = [], [], [], {}, ""
    for l in open(f"{MH}/3dobjs/base.obj", encoding="utf-8"):
        p = l.split()
        if not p: continue
        if p[0] == "v": V.append([float(x) for x in p[1:4]])
        elif p[0] == "vt": T.append([float(x) for x in p[1:3]])
        elif p[0] == "g": g = p[1]
        elif p[0] == "f":
            q = [tuple(int(a) - 1 if a else -1 for a in s.split("/")) for s in p[1:]]
            if len(q) == 3: q.append(q[2])
            G.setdefault(g, []).append(len(F)); F.append(q)
    F = np.array([[[c[0], c[1] if len(c) > 1 else -1] for c in f] for f in F])
    return np.array(V), np.array(T), F, {k: np.array(v) for k, v in G.items()}


@functools.lru_cache(None)
def target(name):
    i, d = [], []
    for l in open(f"{MH}/targets/{name}.target", encoding="utf-8"):
        if l.startswith("#") or not l.strip(): continue
        p = l.split(); i.append(int(p[0])); d.append([float(x) for x in p[1:4]])
    return np.array(i, int), np.array(d, float).reshape(-1, 3)


def mix(v, lo, mid, hi):
    """Poids de trois cibles pour un curseur 0..1 (0,5 = milieu)."""
    return {lo: max(0, 1 - 2 * v), mid: 1 - abs(2 * v - 1), hi: max(0, 2 * v - 1)}


class Human:
    def __init__(s, male=1.0, age=.5, muscle=.5, weight=.5, height=.5, prop=.7, extra=()):
        V = base()[0].copy()
        s.male = male

        def add(n, w):
            if abs(w) > 1e-4:
                i, d = target(n); np.add.at(V, i, d * w)
        gd = {"male": male, "female": 1 - male}
        ag = {"young": 1 - max(0, (age - .5) * 2), "old": max(0, (age - .5) * 2)}
        mu = mix(muscle, "minmuscle", "averagemuscle", "maxmuscle"); we = mix(weight, "minweight", "averageweight", "maxweight")
        for g, a in gd.items():
            for y, b in ag.items():
                add(f"macrodetails/african-{g}-{y}", a * b)
                for m, c in mu.items():
                    for w, d in we.items():
                        k = a * b * c * d
                        if k < 1e-4: continue
                        add(f"macrodetails/universal-{g}-{y}-{m}-{w}", k)
                        if height != .5: add(f"macrodetails/height/{g}-{y}-{m}-{w}-{'max' if height > .5 else 'min'}height", k * abs(height - .5) * 2)
                        if prop != .5: add(f"macrodetails/proportions/{g}-{y}-{m}-{w}-{'ideal' if prop > .5 else 'uncommon'}proportions", k * abs(prop - .5) * 2)
        for n, w in extra: add(n, w)
        s.v = V / 10
        s.joints()
        s.v[:, 1] -= s.floor(); s.joints()

    def floor(s):
        F, G = base()[2:]; return s.v[np.unique(F[G["body"]][:, :, 0]), 1].min()

    def cube(s, n):
        F, G = base()[2:]; return s.v[np.unique(F[G[n]][:, :, 0])].mean(0)

    def joints(s):
        r = json.load(open(f"{RIG}/rig.game_engine.json")); s.bones = {}

        def pt(e):
            if e["strategy"] == "CUBE": return s.cube(e["cube_name"])
            if e["strategy"] == "VERTEX": return s.v[e["vertex_index"]]
            if e["strategy"] == "MEAN": return s.v[e["vertex_indices"]].mean(0)
            raise ValueError(e["strategy"])
        for n, b in r.items(): s.bones[n] = (pt(b["head"]), pt(b["tail"]), b["parent"])

    @functools.cached_property
    def weights(s):
        """Dictionnaire os -> tableau de poids pour les 19158 sommets."""
        w = json.load(open(f"{RIG}/weights.game_engine.json"))["weights"]; n = len(s.v); o = {}
        for b, l in w.items():
            a = np.zeros(n)
            if l: i, k = zip(*l); a[list(i)] = k
            o[b] = a
        return o


def region(name, thr=0.0):
    """Masque doux (0..1) des sommets déplacés par une cible : lèvres, sourcils, nez..."""
    i, d = target(name); m = np.zeros(len(base()[0])); l = np.linalg.norm(d, axis=1); m[i] = l / l.max(); return np.where(m > thr, m, 0)
