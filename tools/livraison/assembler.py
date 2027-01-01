"""Assemble la version navigateur : découpe le paquet, compresse le moteur, range les dalles de la ville à part.
Beaucoup d'hébergeurs de pages refusent les types de fichiers inconnus : chaque donnée voyage donc dans un petit module
WebAssembly valide, comme section « dakar » (les sections personnalisées de la norme servent à cela). L'en-tête fait 20 octets.
python assembler.py <export web de Godot> <racine du dépôt> <dossier de sortie>"""
import gzip, json, os, shutil, sys
SRC, ROOT, OUT = (os.path.abspath(p) for p in sys.argv[1:4])
PART = 30 * 1024 * 1024                                  # un hébergeur de pages refuse souvent les fichiers de plus de 32 Mio
if os.path.isdir(OUT): shutil.rmtree(OUT)
os.makedirs(OUT + "/ville"); os.makedirs(OUT + "/polices")
size = lambda f: os.path.getsize(f)


def box(path, data):
    n = len(data) + 6                                    # longueur de la section : nom (1 + 5 octets) puis données
    leb = bytes([n & 127 | 128, n >> 7 & 127 | 128, n >> 14 & 127 | 128, n >> 21 & 127 | 128, n >> 28 & 127])
    with open(path, "wb") as f: f.write(b"\0asm\1\0\0\0\0" + leb + b"\5dakar" + data)
    return size(path)


for f in ("index.js", "index.audio.worklet.js", "index.audio.position.worklet.js"): shutil.copy(f"{SRC}/{f}", OUT)
for f in ("index.html", "chargeur.js", "accueil.jpg"): shutil.copy(f"{ROOT}/web/{f}", OUT)
shutil.copy(ROOT + "/game/assets/icon/launcher.png", OUT + "/icone.png")
for a, b in (("LilitaOne", "titre"), ("Baloo2", "bouton"), ("Rubik", "texte")): shutil.copy(f"{ROOT}/game/assets/fonts/{a}.ttf", f"{OUT}/polices/{b}.ttf")
with open(SRC + "/index.wasm", "rb") as f: wasm = f.read()
plan = {"moteur": box(OUT + "/moteur.wasm", gzip.compress(wasm, 9, mtime=0)), "wasm": len(wasm), "jeu": [], "ville": {}}
with open(SRC + "/index.pck", "rb") as f:
    while b := f.read(PART):
        n = f"jeu{len(plan['jeu']) + 1}.wasm"; plan["jeu"].append([n, box(f"{OUT}/{n}", b)])
T = ROOT + "/game/assets/tiles/"
for f in sorted(os.listdir(T)):
    if f[:2] in ("m_", "n_") and f.endswith(".res"):
        with open(T + f, "rb") as q: plan["ville"][f[:-4]] = box(f"{OUT}/ville/{f[:-4]}.wasm", q.read())
json.dump(plan, open(OUT + "/plan.json", "w"), separators=(",", ":"))
print(f"moteur {plan['moteur'] / 1e6:.1f} Mo, jeu {sum(n for _, n in plan['jeu']) / 1e6:.1f} Mo en {len(plan['jeu'])} parties, ville {sum(plan['ville'].values()) / 1e6:.1f} Mo en {len(plan['ville'])} dalles")
