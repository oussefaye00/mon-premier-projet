"""Lecture minimale d'animations GLB (données CC0 de mesh2motion et de Quaternius)."""
import json, struct
import numpy as np

CT = {5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}; NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def qm(q):
    """Quaternions (x, y, z, w) -> matrices."""
    q = q / np.linalg.norm(q, axis=-1, keepdims=True); x, y, z, w = np.moveaxis(q, -1, 0)
    return np.stack([1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w), 2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w), 2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)], -1).reshape(q.shape[:-1] + (3, 3))


def mq(m):
    """Matrices -> quaternions (x, y, z, w), signe continu le long du premier axe."""
    from scipy.spatial.transform import Rotation as R
    q = R.from_matrix(m.reshape(-1, 3, 3)).as_quat().reshape(m.shape[:-2] + (4,))
    for i in range(1, len(q)): q[i] = np.where((q[i] * q[i - 1]).sum(-1, keepdims=True) < 0, -q[i], q[i])
    return q


class Glb:
    def __init__(s, path):
        b = open(path, "rb").read(); n = struct.unpack("<I", b[12:16])[0]; s.j = json.loads(b[20:20 + n]); s.b = b[20 + n + 8:]; j = s.j; s.unpack(); s.nodes = j["nodes"]; s.par = {c: i for i, k in enumerate(s.nodes) for c in k.get("children", [])}; sk = j["skins"][0]; s.joints = sk["joints"]; s.names = [s.nodes[i]["name"] for i in s.joints]; ibm = s.acc(sk["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1); s.bind = {n: np.linalg.inv(m) for n, m in zip(s.names, ibm)}

    def unpack(s):
        """Décompresse les vues EXT_meshopt_compression (ajoutées bout à bout au tampon)."""
        import meshoptimizer as mo
        for v in s.j["bufferViews"]:
            e = v.get("extensions", {}).get("EXT_meshopt_compression")
            if not e: continue
            o = e.get("byteOffset", 0); raw = s.b[o:o + e["byteLength"]]; n, st = e["count"], e["byteStride"]
            if e["mode"] != "ATTRIBUTES": continue
            x = np.asarray(mo.decode_vertex_buffer(n, st, raw)); x = np.frombuffer(x.tobytes()[:n * st], "u1"); f = e.get("filter", "NONE")
            if f == "EXPONENTIAL":
                k = np.frombuffer(x.tobytes(), "<i4"); x = np.ldexp(((k << 8) >> 8).astype(float), k >> 24).astype("<f4")
            elif f == "QUATERNION":
                q = np.frombuffer(x.tobytes(), "<i2").reshape(n, 4).astype(float); w3 = np.frombuffer(x.tobytes(), "<i2").reshape(n, 4)[:, 3]; c = q[:, :3] * (np.sqrt(.5) / (w3 | 3))[:, None]; w = np.sqrt(np.clip(1 - (c * c).sum(1), 0, None)); m = w3 & 3; r = np.zeros((n, 4)); a = np.arange(n)
                for i in range(3): r[a, (m + 1 + i) % 4] = c[:, i]
                r[a, m] = w; x = np.round(r * 32767).astype("<i2")
            v["byteOffset"] = len(s.b); v["byteStride"] = 0; s.b += x.tobytes()

    def acc(s, i):
        a = s.j["accessors"][i]; v = s.j["bufferViews"][a["bufferView"]]; o = v.get("byteOffset", 0) + a.get("byteOffset", 0); n = NC[a["type"]]; d = np.dtype(CT[a["componentType"]]); st = v.get("byteStride", 0)
        if st and st != n * d.itemsize: return np.stack([np.frombuffer(s.b, d, n, o + k * st) for k in range(a["count"])]).astype(float)
        x = np.frombuffer(s.b, d, a["count"] * n, o).reshape(a["count"], n).astype(float)
        return x / {"i2": 32767, "u2": 65535, "i1": 127, "u1": 255}[d.str[1:]] if a.get("normalized") else x

    def clip(s, name=None, fps=30):
        """Poses globales des os, échantillonnées : {os: (R[t], p[t])}, durée."""
        an = next(a for a in s.j["animations"] if name is None or a["name"] == name); T = max(s.j["accessors"][x["input"]]["max"][0] for x in an["samplers"]); n = max(2, int(round(T * fps))); t = np.arange(n + 1) / n * T; loc = {}
        for i, k in enumerate(s.nodes):
            if "matrix" in k: m = np.array(k["matrix"]).reshape(4, 4).T; loc[i] = [np.repeat(m[None, :3, 3], n + 1, 0), None, np.ones((n + 1, 3)), np.repeat(m[None, :3, :3], n + 1, 0)]; continue
            loc[i] = [np.repeat(np.array(k.get("translation", [0, 0, 0]), float)[None], n + 1, 0), np.repeat(np.array(k.get("rotation", [0, 0, 0, 1]), float)[None], n + 1, 0), np.repeat(np.array(k.get("scale", [1, 1, 1]), float)[None], n + 1, 0), None]
        for c in an["channels"]:
            x = an["samplers"][c["sampler"]]; ti = s.acc(x["input"])[:, 0]; v = s.acc(x["output"]); m = x.get("interpolation", "LINEAR"); p = {"translation": 0, "rotation": 1, "scale": 2}.get(c["target"]["path"])
            if p is None: continue
            if m == "CUBICSPLINE": v = v.reshape(len(ti), 3, -1)[:, 1]
            k = np.clip(np.searchsorted(ti, t, "right") - 1, 0, max(len(ti) - 2, 0)); k1 = np.minimum(k + 1, len(ti) - 1); u = np.clip((t - ti[k]) / np.maximum(ti[k1] - ti[k], 1e-9), 0, 1)[:, None]; a, b = v[k], v[k1]
            if m == "STEP": u = u * 0
            if p == 1: b = np.where((a * b).sum(1, keepdims=True) < 0, -b, b)
            loc[c["target"]["node"]][p] = a + (b - a) * u
        G = {}

        def glob(i):
            if i not in G:
                tr, q, sc, m = loc[i]; L = (qm(q) if m is None else m) * sc[:, None, :]
                if i in s.par: R, p = glob(s.par[i]); G[i] = (R @ L, p + np.einsum("tij,tj->ti", R, tr))
                else: G[i] = (L, tr)
            return G[i]
        out = {}
        for n_, i in zip(s.names, s.joints):
            R, p = glob(i); out[n_] = (R / np.linalg.norm(R, axis=1, keepdims=True), p)
        return out, T
