"""Fabrique tous les personnages : maillages (3 niveaux de détail), animations, texture d'os de la foule."""
import os, sys, json, struct, ctypes
import numpy as np
from multiprocessing import Pool
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import meshoptimizer as mo
from cast import cast, CAST
from anim import Rig, locomotion, standing, slip, ORDER, PAR
from glb import mq
from outfit import *

from meshoptimizer.simplifier import lib as _lib
_p, _z, _f = ctypes.c_void_p, ctypes.c_size_t, ctypes.c_float      # le paquet ne déclare pas les types : sans cela, plantage
_lib.meshopt_simplifyWithAttributes.argtypes = [_p, _p, _z, _p, _z, _z, _p, _z, _p, _z, _p, _z, _f, ctypes.c_uint, _p]; _lib.meshopt_simplifyWithAttributes.restype = _z
_lib.meshopt_simplifySloppy.argtypes = [_p, _p, _z, _p, _z, _z, _z, _f, _p]; _lib.meshopt_simplifySloppy.restype = _z
OUT = os.environ.get("DAKAR_CHARS", "/tmp/claude-0/s/645757009633/scratchpad/people/out")
FOOT = [b for b in BONES if b != "Root" and b not in FING]              # os de la foule : 22, sans les doigts
CL = {SKIN: "peau", EYE: "yeux", TOP: "tissu", BOT: "tissu", SHOE: "pieds", SOLE: "pieds", HAIR: "tete", BRAID: "tete", HEADW: "tete", TRIM: "charge", BASIN: "charge", PHONE: "tel"}
FIN = dict(visage=5600, peau=2600, tissu=4300, pieds=620, tete=620, yeux=166, tel=12, charge=100); LOIN = dict(visage=1100, peau=420, tissu=1150, pieds=150, tete=170, yeux=44, tel=12, charge=40)
FOULE = [dict(visage=900, peau=420, tissu=1150, pieds=170, tete=210, charge=520, yeux=36, tel=12), dict(visage=210, peau=110, tissu=400, pieds=56, tete=80, charge=150, yeux=14, tel=12), dict(visage=60, peau=56, tissu=130, pieds=20, tete=30, charge=70, yeux=0, tel=0)]

# (nom, genre, clip source, réglages)
W, G_ = "loco", "geste"
CLIPS = {
    "idle": (G_, "idle-subtle", {}), "idle2": (G_, "idle-foldarms", {}), "listen": (G_, "idle-listening", {}), "talk": (G_, "idle-talking", {}), "phone": (G_, "idle-talkingphone", {}), "greet": (G_, "greeting", dict(loop=False)), "clap": (G_, "clapping", {}), "sit": (G_, "sitting-idle", dict(fix=False)), "sit_talk": (G_, "sitting-talking", dict(fix=False)), "drive": (G_, "driving", dict(fix=False)), "hammer": (G_, "hammering", {}),
    "interact": (G_, "interact", dict(loop=False)), "pickup": (G_, "pickup-table", dict(loop=False)), "drink": (G_, "consume", dict(loop=False)), "air": (G_, "jump-air", dict(fix=False, b=.5)), "land": (G_, "jump-land", dict(loop=False, fix=False, a=.12, b=.75)),
    "walk": (W, "ual:Walk_Loop", dict(up=.012, dos=9)), "walk_m": (W, "walk-relaxed", dict(up=.012)), "walk_f": (W, "walk-female", {}), "walk_d": (W, "ual:Walk_Formal_Loop", dict(lam=.9)), "walk_txt": (W, "texting-walk", dict(lam=1.1)), "jog": (W, "run-female", dict(up=.02, dos=10)), "sprint": (W, "sprint", dict(lam=.70, up=.06, dos=24)), "jog_f": (W, "run-female", dict(up=.02, dos=6)),
}
SETS = {"hero": ["idle", "walk", "jog", "sprint", "air", "land", "talk", "listen", "phone", "greet", "sit", "drive", "interact", "pickup", "drink", "clap"], "nom": ["idle", "listen", "talk", "idle2", "walk", "greet", "sit", "sit_talk", "phone", "drive"], "foule": ["idle", "idle2", "listen", "talk", "phone", "clap", "greet", "sit", "sit_talk", "hammer", "walk", "walk_m", "walk_f", "walk_d", "walk_txt", "jog", "jog_f"]}


def simplify(v, n, uv, ao, tri, goal, lock=None, prune=True):
    if len(tri) <= goal: return tri
    if goal <= 0: return tri[:0]
    use, inv = np.unique(tri, return_inverse=True); P = v[use].astype("<f4"); A = np.column_stack([n[use], uv[use] * .5, ao[use]]).astype("<f4"); w = np.array([.45, .45, .45, .25, .25, .15], "<f4"); I = inv.astype("<u4").ravel(); D = np.zeros_like(I); k = mo.simplify_with_attributes(D, I, P, A, w, target_index_count=goal * 3, target_error=.6, options=mo.SIMPLIFY_PRUNE if prune else 0, vertex_lock=None if lock is None else lock[use].astype('u1')); r = D[:k]
    if k > goal * 3 * 1.6 or k < goal * 3 * .3:
        D = np.zeros_like(I); k = mo.simplify_sloppy(D, I, P, target_index_count=goal * 3, target_error=1.0); r = D[:k] if k else r
    return use[r.reshape(-1, 3)]


def lod(m, B):
    """Réduit chaque partie du corps selon son budget de triangles ; la couture cou-buste ne s'ouvre pas."""
    mt = m.mat[m.tri[:, 0]]; hd = m.W[:, BONES.index("head")] + m.W[:, BONES.index("neck_01")]; T = []; cl = np.array([CL[int(k)] for k in mt], dtype=object); lock = None
    if B["visage"] > 600:
        cl[(mt == SKIN) & (hd[m.tri].mean(1) > .3)] = "visage"; key = np.unique(np.round(m.v, 5), axis=0, return_inverse=True)[1].ravel(); a, b = np.zeros(key.max() + 1, bool), np.zeros(key.max() + 1, bool); a[key[m.tri[cl == "visage"]]] = True; b[key[m.tri[cl == "peau"]]] = True; lock = (a & b)[key]
    else: B = dict(B, peau=B["peau"] + B["visage"], visage=0)
    far = B["yeux"] == 0; key = np.unique(np.round(m.v, 5), axis=0, return_inverse=True)[1].ravel(); first = np.zeros(key.max() + 1, int); first[key[::-1]] = np.arange(len(key))[::-1]
    for c, g in B.items():
        t = m.tri[cl == c]
        if far and len(t):            # très loin, on soude les coutures : aucune fente ne peut s'ouvrir
            t = first[key[t]]; t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]; r = simplify(m.v, m.n, m.uv * 0, m.ao, t, g, None, False); T.append(r); continue
        if len(t): T.append(simplify(m.v, m.n, m.uv, m.ao, t, g, lock if c in ("visage", "peau") else None, c in ("visage", "peau", "tissu")))
    T = np.concatenate(T); use, inv = np.unique(T, return_inverse=True); return use, inv.reshape(-1, 3)


def write(path, meshes, extra):
    blob, h = bytearray(), {}

    def put(a):
        while len(blob) % 4: blob.append(0)
        o = len(blob); blob.extend(a.tobytes()); return [o, a.nbytes]
    for n, d in meshes.items(): h[n] = {k: put(a) for k, a in d.items()} | {"n": len(d["v"])}
    ex = {}
    for k, x in extra.items(): ex[k] = {"arr": put(x), "shape": list(x.shape)} if isinstance(x, np.ndarray) else x
    j = json.dumps(dict(meshes=h, extra=ex)).encode()
    while len(j) % 4: j += b" "
    open(path, "wb").write(b"DKC1" + struct.pack("<I", len(j)) + j + blob)


def arrays(m, use, tri, d, crowd=False):
    v, n = m.v[use], m.n[use]; W = m.W[use]
    if crowd:                         # doigts rattachés à la main, 3 os au plus par sommet
        w = W[:, [BONES.index(b) for b in FOOT]].copy()
        for f in FING: w[:, FOOT.index("hand_" + f[-1])] += W[:, BONES.index(f)]
        W = w
    k = 3 if crowd else 4; ix = np.argsort(-W, 1)[:, :k]; ww = np.take_along_axis(W, ix, 1); ww /= ww.sum(1, keepdims=True) + 1e-9; c = d.J["neck_01"]; uv2 = np.column_stack([m.v[use, 0] / .36 + .5, (c[1] + .015 + d.lift - m.v[use, 1]) / .50]); uv2[m.v[use, 2] < c[2] - .01, 0] = 4.0; o = dict(v=v.astype("<f4"), nrm=n.astype("<f4"), uv=m.uv[use].astype("<f4"), uv2=uv2.astype("<f4"), i=tri[:, ::-1].astype("<i4").ravel())
    if crowd: o["k0"] = np.column_stack([ix, m.mat[use]]).astype("u1"); o["k1"] = np.column_stack([np.round(ww[:, :2] * 255), np.clip(m.ao[use], 0, 1.3) * 190, np.zeros(len(use))]).astype("u1")
    else:
        o["c"] = np.column_stack([m.mat[use] * 16 + 8, np.clip(m.ao[use], 0, 1.3) * 190, np.zeros(len(use)), np.full(len(use), 255)]).astype("u1"); o["bi"] = ix.astype("<i4"); o["bw"] = ww.astype("<f4")
        if np.abs(m.D[use]).max() > 1e-6: o["bs"] = m.D[use].transpose(1, 0, 2).astype("<f4")
    return o


def rest(d):
    J = {b: np.array(d.J[b]) for b in BONES}; J["Root"] = np.zeros(3); L = np.array([0, d.lift, 0]); return [[b, PAR.get(b, ""), *( (J[b] + (L if b != "Root" else 0)) - (J[PAR[b]] + (L if PAR[b] != "Root" else 0)) if b in PAR else J[b]).tolist()] for b in ["Root"] + ORDER]


def clips(d, names):
    rig = Rig(d); o = {}
    for n in names: k, src, kw = CLIPS[n]; A = (locomotion if k == W else standing)(rig, src, **kw); A["slip"] = max(slip(rig, A) or [0]); o[n] = A
    return rig, o


def calm_head(A):
    """Port de tête droit pour les marchandes : la bassine reste horizontale."""
    from scipy.spatial.transform import Rotation as R
    for b in ("neck_01", "head"): e = R.from_matrix(A["G"][b]).as_euler("yxz"); e[:, 1:] *= .12; e[:, 0] *= .4; A["G"][b] = R.from_euler("yxz", e).as_matrix()
    return A


def one(name):
    d, m = cast(name); crowd = name.startswith("f_"); rep = [name]
    if crowd:
        M = {}
        for k, B in enumerate(FOULE): use, t = lod(m, B); M[f"lod{k}"] = arrays(m, use, t, d, True); rep.append(len(t))
        rig, C = clips(d, SETS["foule"]); L = np.array([0, d.lift, 0]); rows, meta = [], {}
        for n, A in C.items():
            if name == "f_marchande": A = calm_head(A)
            N = max(2, int(round(A["T"] * 20))) if A["S"] == 0 else 24; N0 = len(A["pel"]) - 1; t = np.arange(N + 1) / N * N0; i = np.minimum(t.astype(int), N0 - 1); u = (t - i); P = rig.fk(A["G"], A["pel"]); row = np.zeros((N + 1, len(FOOT) * 3, 4))
            for j, b in enumerate(FOOT):
                R = A["G"][b][i] * (1 - u)[:, None, None] + A["G"][b][i + 1] * u[:, None, None]; R /= np.linalg.norm(R, axis=1, keepdims=True); p = P[b][i] * (1 - u)[:, None] + P[b][i + 1] * u[:, None] + L; row[:, j * 3:j * 3 + 3, :3] = R; row[:, j * 3:j * 3 + 3, 3] = p - np.einsum("tij,j->ti", R, rig.J[b] + L)
            meta[n] = [sum(len(r) for r in rows), N, round(float(A["T"]), 4), round(float(A["S"]), 4), round(float(A["slip"]), 2)]; rows.append(row)
        write(f"{OUT}/{name}.dkc", M, dict(kind="foule", name=name, clips=meta, bones=np.concatenate(rows).astype("<f2"), lift=d.lift, top=float(m.v[:, 1].max()))); rep.append(max(A["slip"] for A in C.values()))
    else:
        M = {}; hero = name.startswith("hero")
        for k, B in enumerate([FIN, LOIN]): use, t = lod(m, B); M[f"lod{k}"] = arrays(m, use, t, d); rep.append(len(t))
        ex = dict(kind="nom", name=name, rest=rest(d), top=float(m.v[:, 1].max()))
        if name in ("hero_jean",) or not hero:
            rig, C = clips(d, SETS["hero" if hero else "nom"]); L = {}; Q = []
            for n, A in C.items():
                loc = [mq(np.swapaxes(A["G"][PAR[b]], 1, 2) @ A["G"][b]) if PAR[b] != "Root" else mq(A["G"][b]) for b in ORDER]; q = np.stack(loc, 1).astype("<f4"); ex["q_" + n] = q; ex["p_" + n] = (A["pel"] + [0, d.lift, 0]).astype("<f4"); L[n] = [round(float(A["T"]), 4), round(float(A["S"]), 4), bool(A["loop"]), round(float(A["slip"]), 2)]
            ex["clips"] = L; rep.append(max(v[3] for v in L.values()))
        write(f"{OUT}/{name}.dkc", M, ex)
    return rep


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True); N = sys.argv[1:] or list(CAST)
    with Pool(4) as p:
        for r in p.imap(one, N, chunksize=1): print("%-18s" % r[0], "triangles", r[1:-1], "| glissement max %.2f cm" % r[-1] if isinstance(r[-1], float) else r[1:])
    print("total %.1f Mo" % (sum(os.path.getsize(f"{OUT}/{f}") for f in os.listdir(OUT)) / 1e6))
