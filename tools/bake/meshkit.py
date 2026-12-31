"""Construction de maillages pour Godot (x = est, y = haut, z = -nord ; faces avant dans le sens horaire)."""
import json, struct
import numpy as np


def g3(x, y, h):
    """Repère carte (est, nord, hauteur) -> repère Godot."""
    return np.stack([np.asarray(x, "f4"), np.asarray(h, "f4"), -np.asarray(y, "f4")], -1)


class Mesh:
    """Sommets : position, normale, uv, couleur RGBA8, custom RGBA8."""

    def __init__(s):
        s.v, s.n, s.uv, s.c, s.k, s.i = [], [], [], [], [], []
        s.count = 0
        s.cut = None          # maillage associé à texture découpée (garde-corps, feuillages)

    def add(s, v, n, uv, c, k, idx):
        m = len(v)
        s.v.append(np.asarray(v, "f4").reshape(-1, 3))
        s.n.append(np.broadcast_to(np.asarray(n, "f4"), (m, 3)))
        s.uv.append(np.broadcast_to(np.asarray(uv, "f4"), (m, 2)))
        s.c.append(np.broadcast_to(np.asarray(c, "u1"), (m, 4)))
        s.k.append(np.broadcast_to(np.asarray(k, "u1"), (m, 4)))
        s.i.append(np.asarray(idx, "u4").ravel() + s.count)
        s.count += m

    def quad(s, a, b, c, d, n, uv, col, cus):
        """Quadrilatère vu de face : a bas-gauche, b bas-droite, c haut-droite, d haut-gauche."""
        s.add([a, b, c, d], n, uv, col, cus, [0, 2, 1, 0, 3, 2])

    def merge(s, o, rot=0.0, pos=(0, 0, 0), scale=1.0):
        """Ajoute une copie de o, tournée autour de la verticale puis déplacée."""
        if o.count == 0:
            return
        v, n, uv, c, k, i = o.arrays()
        ca, sa = np.cos(rot), np.sin(rot)
        R = np.array([[ca, 0, sa], [0, 1, 0], [-sa, 0, ca]], "f4")
        s.add((v * scale) @ R.T + np.asarray(pos, "f4"), n @ R.T, uv, c, k, i)

    def arrays(s):
        if s.count == 0:
            return (np.zeros((0, 3), "f4"), np.zeros((0, 3), "f4"), np.zeros((0, 2), "f4"), np.zeros((0, 4), "u1"), np.zeros((0, 4), "u1"), np.zeros(0, "u4"))
        r = tuple(np.concatenate(a) for a in (s.v, s.n, s.uv, s.c, s.k, s.i))
        s.v, s.n, s.uv, s.c, s.k, s.i = [[a] for a in r]
        return r

    @property
    def tris(s):
        return sum(len(a) for a in s.i) // 3

    # ---------- primitives (repère local Godot) ----------
    def box(s, c, size, col, cus=(0, 0, 0, 0), rot=0.0, uv=None, faces="xXyYzZ", ao=0.0):
        """Boîte centrée en c. ao assombrit le bas des faces latérales."""
        x, y, z = np.array(size, "f4") / 2
        P = {"x": ([-x, -y, -z], [-x, -y, z], [-x, y, z], [-x, y, -z], (-1, 0, 0)), "X": ([x, -y, z], [x, -y, -z], [x, y, -z], [x, y, z], (1, 0, 0)),
             "z": ([x, -y, -z], [-x, -y, -z], [-x, y, -z], [x, y, -z], (0, 0, -1)), "Z": ([-x, -y, z], [x, -y, z], [x, y, z], [-x, y, z], (0, 0, 1)),
             "Y": ([-x, y, z], [x, y, z], [x, y, -z], [-x, y, -z], (0, 1, 0)), "y": ([-x, -y, -z], [x, -y, -z], [x, -y, z], [-x, -y, z], (0, -1, 0))}
        ca, sa = np.cos(rot), np.sin(rot)
        R = np.array([[ca, 0, sa], [0, 1, 0], [-sa, 0, ca]], "f4")
        col = np.asarray(col, "f4")
        if len(col) == 3:
            col = np.concatenate([col, np.array([255], "f4")])
        for f in faces:
            a, b, cc, d, n = P[f]
            q = np.array([a, b, cc, d], "f4") @ R.T + np.asarray(c, "f4")
            cl = np.tile(col, (4, 1))
            if ao and f in "xXzZ":
                cl[:2, :3] *= 1 - ao
            if f == "y":
                cl[:, :3] *= 0.55
            u = [[0, 1], [1, 1], [1, 0], [0, 0]] if uv is None else [[uv[0], uv[3]], [uv[2], uv[3]], [uv[2], uv[1]], [uv[0], uv[1]]]
            s.add(q, R @ np.array(n, "f4"), u, cl.astype("u1"), cus, [0, 2, 1, 0, 3, 2])

    def tube(s, p0, p1, r0, r1, col, cus=(0, 0, 0, 0), sides=8, caps=True):
        p0, p1 = np.asarray(p0, "f4"), np.asarray(p1, "f4")
        d = p1 - p0
        L = np.linalg.norm(d)
        d = d / max(L, 1e-6)
        a = np.array([1, 0, 0], "f4") if abs(d[0]) < 0.8 else np.array([0, 0, 1], "f4")
        u = np.cross(d, a); u /= np.linalg.norm(u)
        w = np.cross(d, u)
        t = np.linspace(0, 2 * np.pi, sides + 1)
        n = np.outer(np.cos(t), u) + np.outer(np.sin(t), w)
        v = np.concatenate([p0 + n * r0, p1 + n * r1])
        k = sides + 1
        uv = np.concatenate([np.stack([t / 6.2832, np.ones(k)], -1), np.stack([t / 6.2832, np.zeros(k)], -1)])
        idx = []
        for i in range(sides):
            idx += [i, i + 1, k + i, i + 1, k + i + 1, k + i]
        col = np.asarray(col, "f4")
        if len(col) == 3:
            col = np.concatenate([col, np.array([255], "f4")])
        # orientation : normales vers l'extérieur, sens horaire
        e1 = v[1] - v[0]; e2 = v[k] - v[0]
        if np.dot(np.cross(e1, e2), n[0]) > 0:
            idx = np.array(idx).reshape(-1, 3)[:, ::-1]
        s.add(v, np.concatenate([n, n]), uv, col.astype("u1"), cus, idx)
        if caps:
            for p, r, dd in ((p1, r1, d), (p0, r0, -d)):
                if r < 0.01:
                    continue
                vv = np.concatenate([[p], p + n * r])
                id2 = np.array([[0, i + 1, i + 2] for i in range(sides)])
                if np.dot(np.cross(vv[1] - vv[0], vv[2] - vv[0]), dd) > 0:
                    id2 = id2[:, ::-1]
                s.add(vv, dd, [0.5, 0.5], col.astype("u1"), cus, id2)

    def lathe(s, prof, col, cus=(0, 0, 0, 0), sides=12, at=(0, 0, 0)):
        """Révolution verticale d'un profil [(rayon, hauteur), ...] du bas vers le haut."""
        prof = np.asarray(prof, "f4")
        t = np.linspace(0, 2 * np.pi, sides + 1)
        k = len(prof)
        dr = np.gradient(prof[:, 0]); dh = np.gradient(prof[:, 1])
        nr, nh = dh, -dr
        ln = np.hypot(nr, nh) + 1e-6
        v = np.stack([np.outer(prof[:, 0], np.cos(t)), np.repeat(prof[:, 1:2], sides + 1, 1), np.outer(prof[:, 0], np.sin(t))], -1).reshape(-1, 3) + np.asarray(at, "f4")
        n = np.stack([np.outer(nr / ln, np.cos(t)), np.repeat((nh / ln)[:, None], sides + 1, 1), np.outer(nr / ln, np.sin(t))], -1).reshape(-1, 3)
        idx = []
        w = sides + 1
        for j in range(k - 1):
            for i in range(sides):
                a, b, c, d = j * w + i, j * w + i + 1, (j + 1) * w + i, (j + 1) * w + i + 1
                idx += [a, b, c, b, d, c]
        col = np.asarray(col, "f4")
        if len(col) == 3:
            col = np.concatenate([col, np.array([255], "f4")])
        uv = np.stack([np.tile(t / 6.2832, k), np.repeat(1 - np.linspace(0, 1, k), w)], -1)
        s.add(v, n, uv, col.astype("u1"), cus, idx)


def write_meshes(path, meshes, extra=None):
    """Fichier d'échange lu par bake_tiles.gd : entête JSON + tableaux bruts."""
    head, blob = {"meshes": {}, "extra": extra or {}}, b""

    def put(a):
        nonlocal blob
        o = len(blob)
        b = a.tobytes()
        blob += b + b"\0" * (-len(b) % 4)
        return [o, len(b)]
    for k, m in meshes.items():
        if m is None or m.count == 0:
            continue
        v, n, uv, c, cu, i = m.arrays()
        head["meshes"][k] = dict(n=len(v), v=put(v), nrm=put(n.astype("f4")), uv=put(uv), c=put(c), k=put(cu), i=put(i.astype("i4")))
    for k, a in list(head["extra"].items()):
        if isinstance(a, np.ndarray):
            head["extra"][k] = dict(arr=put(a.astype("f4")), shape=list(a.shape))
    h = json.dumps(head).encode()
    h += b" " * (-len(h) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sI", b"DKL1", len(h)) + h + blob)
