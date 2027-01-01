"""Liste des lieux à visiter : repères vérifiés, stations, quartiers, avec leur position réelle."""
from base import *
import unicodedata
D = os.path.dirname(os.path.abspath(__file__)); LI = pickle.load(open(f"{SRC}/lignes.pkl", "rb"))
# nom, x, y, famille ; « vol » : hauteur d'arrivée en vol
L = [
 ("Palais de la République", -103, -566, "monument"), ("Place de l'Indépendance", -149, 668, "monument"), ("Gare de Dakar (TER)", -177, 731, "gare"), ("Marché Kermel", 90, 520, "marché"), ("Marché Sandaga", -560, 420, "marché"), ("Cathédrale du Souvenir africain", -380, -270, "culte"),
 ("Grand Théâtre national", -505, 1084, "culture"), ("Musée des Civilisations noires", -444, 1025, "culture"), ("Musée Théodore Monod (IFAN)", -674, -639, "culture"), ("Ancien palais de justice, Cap Manuel", -151, -1922, "monument"), ("Embarcadère de Gorée", 93, 572, "port"),
 ("Grande Mosquée de Dakar", -1149, 979, "culte"), ("Mosquée omarienne", -1827, 506, "culte"), ("Mosquée Massalikoul Djinane", -1777, 3526, "culte"), ("Mosquée de la Divinité", -6264, 5200, "culte"), ("Monument de la Renaissance africaine", -6746, 5921, "monument"), ("Phare des Mamelles", -7457, 6086, "monument"),
 ("Cinéma Pathé Dakar", -4801, 4277, "culture"), ("Sea Plaza", -4554, 2717, "marché"), ("Université Cheikh Anta Diop", -3454, 1986, "culture"), ("Place de la Nation (Obélisque)", -1447, 2794, "monument"), ("Stade Léopold Sédar Senghor", -2074, 8589, "sport"), ("Stade Demba Diop", -2786, 4630, "sport"), ("Stade Iba Mar Diop", -1602, 1137, "sport"),
 ("Stade Abdoulaye Wade", 24890, 6716, "sport"), ("Centre de conférences de Diamniadio", 25505, 7640, "culture"), ("Parc de Hann", -119, 6371, "nature"), ("Grande Niaye (Technopole)", 2900, 9350, "nature"), ("Lac Rose", 22431, 17577, "nature"), ("Ancien aéroport de Yoff", -5488, 7814, "gare"),
 ("Maison des Esclaves, Gorée", 3724, -219, "monument"), ("Fort d'Estrées, Gorée", 3455, 72, "monument"), ("Gare des Baux Maraîchers", 3291, 7905, "gare"), ("Gare routière Petersen", -1040, 696, "gare"), ("Péage de Rufisque", 16225, 8203, "gare")]

# où se poser pour voir la façade (x, nord)
VUES = {"Palais de la République": (-111, -484), "Grand Théâtre national": (-420, 1022), "Musée des Civilisations noires": (-398, 942), "Cinéma Pathé Dakar": (-4756, 4285), "Mosquée Massalikoul Djinane": (-1760, 3436),
 "Mosquée de la Divinité": (-6256, 5158), "Grande Mosquée de Dakar": (-1072, 957), "Mosquée omarienne": (-1880, 512), "Monument de la Renaissance africaine": (-6610, 5868), "Phare des Mamelles": (-7440, 6072),
 "Place de la Nation (Obélisque)": (-1432, 2752), "Maison des Esclaves, Gorée": (3699, -249), "Stade Léopold Sédar Senghor": (-2074, 8375), "Stade Abdoulaye Wade": (24972, 6420), "Stade Demba Diop": (-2590, 4605)}


def key(s): return "".join(c for c in unicodedata.normalize("NFD", s.lower()) if c.isalpha())


def main():
    o = [dict(n=n, x=x, y=y, f=f, **({"v": VUES[n]} if n in VUES else {})) for n, x, y, f in L]; t, g = load("divisions_division_area"); q = []
    for s, n, a in zip(t.subtype, t.nom, g):
        if s not in ("localadmin", "locality", "macrohood", "microhood", "neighborhood") or not n: continue
        big = n.startswith(("Commune", "Communauté")); nm = n
        for w in ("Commune de ", "Commune du ", "Communauté rurale de ", "Commune d'"): nm = nm.replace(w, "")
        if nm.isupper(): nm = nm.title().replace("Ii", "II").replace("IIi", "III").replace("Iv", "IV").replace("Vi ", "VI ").replace("'O", "'O").replace("Hlm", "HLM")
        p = a.representative_point() if not a.centroid.within(a) else a.centroid
        if not (WEST + 200 < p.x < EAST - 200 and SOUTH + 200 < p.y < NORTH - 200): continue
        if nm == "Cambérène": p = type(p)(560, 11250)      # le milieu de la commune tombe en mer
        q.append([a.area, dict(n=nm.strip(), x=int(p.x), y=int(p.y), f="commune" if big else "quartier")])
    seen = {}
    for a, d in sorted(q, key=lambda z: -z[0]):
        k = key(d["n"])
        if k in seen and np.hypot(seen[k]["x"] - d["x"], seen[k]["y"] - d["y"]) < 4000: continue
        seen[k] = d; o.append(d)
    for l, f in zip(LI, ("TER", "BRT")):
        for i, n in zip(l["stop"], l["names"]): o.append(dict(n=f"{f} {n}", x=int(l["p"][i, 0]), y=int(l["p"][i, 1]), f=f))
    json.dump(o, open(os.path.join(D, "..", "..", "game", "assets", "data", "lieux.json"), "w"), ensure_ascii=False, indent=0); print(len(o), "lieux ;", [d["n"] for d in o if d["f"] == "commune"])


main()
