"""Atlas 2048 x 2048 des petits objets : enseignes peintes, tissus, étals, affiches, climatiseurs. Tout est dessiné ici, noms inventés."""
import json, math, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from common import OUT, rng

FONTS = os.environ.get("DAKAR_FONTS", "/tmp/claude-0/s/645757009633/scratchpad/fonts")
S = 2048
CELLS = {}
img = Image.new("RGB", (S, S), (128, 128, 128))

YEL, BLU, RED, GRN, WHI, BLK, ORA, TEA, PIN = (247, 196, 48), (24, 84, 158), (206, 44, 38), (28, 128, 78), (246, 240, 226), (28, 26, 28), (236, 120, 36), (22, 134, 140), (214, 84, 120)


def font(n, s):
    return ImageFont.truetype(f"{FONTS}/{n}.ttf", s)


def fit(d, txt, fn, w, h, start=120):
    s = start
    while s > 8:
        f = font(fn, s); b = d.textbbox((0, 0), txt, font=f)
        if b[2] - b[0] <= w and b[3] - b[1] <= h:
            return f, b
        s -= 2
    return f, b


def center(d, box, txt, fn, col, shadow=None, start=120):
    x0, y0, x1, y1 = box
    f, b = fit(d, txt, fn, x1 - x0, y1 - y0, start)
    x = x0 + (x1 - x0 - (b[2] - b[0])) / 2 - b[0]; y = y0 + (y1 - y0 - (b[3] - b[1])) / 2 - b[1]
    if shadow:
        d.text((x + 3, y + 3), txt, font=f, fill=shadow)
    d.text((x, y), txt, font=f, fill=col)


def paste(name, im, x, y):
    img.paste(im, (x, y)); CELLS[name] = [x, y, im.width, im.height]


def grime(im, k=.10, seed=0):
    """Vieillissement léger : coulures et poussière."""
    r = np.random.default_rng(seed); a = np.asarray(im, "f4")
    n = np.asarray(Image.fromarray((r.random((max(im.height // 16, 2), max(im.width // 16, 2))) * 255).astype("u1")).resize(im.size, Image.BICUBIC), "f4") / 255
    v = np.asarray(Image.fromarray((r.random((2, max(im.width // 5, 2))) * 255).astype("u1")).resize(im.size, Image.BICUBIC), "f4") / 255
    g = 1 - k * (n * .7 + v * .6)
    return Image.fromarray(np.clip(a * g[..., None] + np.array([10, 7, 3]) * (1 - g[..., None]) * 3, 0, 255).astype("u1"))


# ---------- enseignes 512 x 112 ----------
SIGNS = [
    ("epicerie", "BOUTIQUE DU COIN", "Alimentation générale", YEL, BLU, RED, "LilitaOne"), ("epicerie", "CHEZ MODOU", "Sucre • Riz • Lait • Gaz", WHI, RED, BLU, "Bangers"),
    ("epicerie", "TERANGA MARKET", "Ouvert tous les jours", BLU, YEL, WHI, "ArchivoBlack"), ("boutique", "MULTISERVICES", "Transfert • Crédit • Photocopie", TEA, WHI, YEL, "Anton"),
    ("boutique", "QUINCAILLERIE", "Peinture • Outils • Plomberie", ORA, BLK, WHI, "ArchivoBlack"), ("boutique", "BAZAR DU PLATEAU", "Tout pour la maison", RED, YEL, WHI, "LilitaOne"),
    ("tissus", "COUTURE ÉLÉGANCE", "Boubous • Taille basse", PIN, WHI, YEL, "Lobster"), ("tissus", "TISSUS & WAX", "Bazin • Voile • Broderie", BLU, ORA, WHI, "Shrikhand"),
    ("tissus", "ATELIER NDEYE", "Couture sur mesure", GRN, YEL, WHI, "Lobster"), ("tissus", "MODE DAKAROISE", "Homme • Femme • Enfant", BLK, YEL, WHI, "Anton"),
    ("phone", "TÉLÉPHONIE PLUS", "Vente • Réparation", ORA, WHI, BLK, "ArchivoBlack"), ("phone", "CYBER YAKAAR", "Internet • Impression", BLU, WHI, YEL, "Bungee"),
    ("phone", "STUDIO LUMIÈRE", "Photos d'identité 5 mn", YEL, BLK, RED, "Bangers"), ("resto", "CHEZ ADJA", "Thiéboudienne • Yassa • Mafé", GRN, WHI, YEL, "Lobster"),
    ("resto", "DIBITERIE DU PORT", "Grillades au feu de bois", RED, WHI, YEL, "Bangers"), ("resto", "LE PETIT KERMEL", "Restaurant • Terrasse", WHI, GRN, RED, "Shrikhand"),
    ("resto", "TANGANA EXPRESS", "Petit déjeuner • Café Touba", ORA, YEL, WHI, "LilitaOne"), ("resto", "CAFÉ DE LA GARE", "Café • Thé • Jus frais", BLU, WHI, YEL, "Lobster"),
    ("pharma", "PHARMACIE", "De garde le samedi", WHI, GRN, GRN, "ArchivoBlack"), ("vitrine", "GALERIE BAOBAB", "Art • Artisanat", BLK, ORA, WHI, "Anton"),
    ("vitrine", "COIFFURE BELLE", "Tresses • Tissage • Soins", PIN, YEL, WHI, "Lobster"), ("vitrine", "BIJOUTERIE SUNU OR", "Or • Argent • Réparation", BLU, YEL, YEL, "Shrikhand"),
    ("vitrine", "CHAUSSURES CONFORT", "Prix choc", YEL, RED, BLU, "Bangers"), ("vitrine", "LIBRAIRIE LE FLEUVE", "Livres • Cahiers • Presse", TEA, WHI, YEL, "ArchivoBlack"),
    ("office", "CABINET CONSEIL", "2e étage", (70, 76, 84), WHI, WHI, "Anton"), ("office", "BANQUE DU LITTORAL", "Agence du Plateau", (18, 60, 96), WHI, ORA, "ArchivoBlack"),
    ("office", "VOYAGES HARMATTAN", "Billets • Hadj • Tourisme", WHI, BLU, ORA, "ArchivoBlack"), ("office", "ASSURANCES JAMM", "Auto • Santé • Voyage", GRN, WHI, YEL, "Anton"),
    ("epicerie", "BOULANGERIE L'ÉPI", "Pain chaud • Pâtisserie", (120, 70, 34), YEL, WHI, "Lobster"), ("boutique", "PIÈCES AUTO MÉDINA", "Neuf et occasion", BLK, RED, WHI, "ArchivoBlack"),
    ("phone", "ÉLECTRO SERVICE", "TV • Ventilateurs • Radios", RED, WHI, YEL, "Anton"), ("resto", "JUS NATUREL", "Bissap • Bouye • Gingembre", (120, 22, 56), WHI, YEL, "LilitaOne"),
]


def icon(d, kind, x, y, s, c1, c2):
    if kind == "epicerie":
        d.polygon([(x, y + s * .35), (x + s, y + s * .35), (x + s * .82, y + s), (x + s * .18, y + s)], fill=c1); d.arc([x + s * .2, y, x + s * .8, y + s * .7], 180, 360, fill=c1, width=6)
    elif kind == "tissus":
        d.polygon([(x + s * .38, y), (x + s * .62, y), (x + s, y + s * .3), (x + s * .8, y + s * .45), (x + s * .72, y + s * .38), (x + s * .85, y + s), (x + s * .15, y + s), (x + s * .28, y + s * .38), (x + s * .2, y + s * .45), (x, y + s * .3)], fill=c1); d.line([(x + s * .5, y + s * .05), (x + s * .5, y + s * .6)], fill=c2, width=5)
    elif kind == "phone":
        d.rounded_rectangle([x + s * .25, y, x + s * .75, y + s], 8, fill=c1); d.rectangle([x + s * .31, y + s * .12, x + s * .69, y + s * .8], fill=c2)
    elif kind == "resto":
        d.ellipse([x, y + s * .35, x + s, y + s * 1.05], fill=c1); d.ellipse([x + s * .18, y + s * .42, x + s * .82, y + s * .8], fill=c2)
        for i in range(3): d.arc([x + s * (.2 + i * .22), y - s * .05, x + s * (.36 + i * .22), y + s * .4], 90, 270, fill=c1, width=4)
    elif kind == "pharma":
        d.rectangle([x + s * .35, y, x + s * .65, y + s], fill=c1); d.rectangle([x, y + s * .35, x + s, y + s * .65], fill=c1)
    elif kind == "vitrine":
        pts = [(x + s / 2 + s / 2 * (1 if i % 2 == 0 else .42) * math.sin(i * math.pi / 5), y + s / 2 - s / 2 * (1 if i % 2 == 0 else .42) * math.cos(i * math.pi / 5)) for i in range(10)]; d.polygon(pts, fill=c1)
    elif kind == "office":
        d.rectangle([x + s * .15, y, x + s * .85, y + s], fill=c1); [d.rectangle([x + s * (.24 + .22 * i), y + s * (.1 + .22 * k), x + s * (.36 + .22 * i), y + s * (.22 + .22 * k)], fill=c2) for i in range(3) for k in range(4)]
    else:
        d.ellipse([x, y, x + s, y + s], fill=c1); d.ellipse([x + s * .3, y + s * .3, x + s * .7, y + s * .7], fill=c2); [d.line([(x + s / 2, y + s / 2), (x + s / 2 + s * .58 * math.cos(a), y + s / 2 + s * .58 * math.sin(a))], fill=c1, width=9) for a in np.linspace(0, 6.283, 9)]


groups = {}
for i, (kind, t1, t2, bg, c1, c2, fn) in enumerate(SIGNS):
    im = Image.new("RGB", (512, 112), bg); d = ImageDraw.Draw(im); st = i % 4
    if st == 0:
        d.rectangle([5, 5, 506, 106], outline=c1, width=4)
    elif st == 1:
        for x in range(0, 512, 32): d.polygon([(x, 0), (x + 16, 14), (x + 32, 0)], fill=c2); d.polygon([(x, 112), (x + 16, 98), (x + 32, 112)], fill=c2)
    elif st == 2:
        d.rectangle([0, 80, 512, 112], fill=c2 if c2 != c1 else BLK)
    else:
        d.polygon([(0, 0), (90, 0), (50, 112), (0, 112)], fill=c2)
    side = i % 2
    ix = 18 if side == 0 or st == 3 else 512 - 18 - 74
    icon(d, kind, ix, 19, 74, c1 if st != 3 else bg, bg if st != 3 else c1)
    bx = (104, 14, 496, 72) if ix < 100 else (16, 14, 408, 72)
    sh = tuple(int(v * .45) for v in bg) if sum(bg) > 300 else (0, 0, 0)
    center(d, bx, t1, fn, c1, sh, 76)
    sc = c2 if st != 2 else (WHI if sum(c2) < 420 else BLK)
    if sc == bg: sc = c1
    center(d, (bx[0], 82 if st == 2 else 78, bx[2], 106 if st == 2 else 98), t2, "BarlowSC-SemiBold", sc, None, 25)
    n = f"sign{i}"; paste(n, grime(im, .14, i), (i % 4) * 512, (i // 4) * 112); groups.setdefault("g_" + kind, []).append(n)
groups["g_roller"] = groups["g_boutique"] + groups["g_epicerie"]; groups["g_roller2"] = groups["g_phone"] + groups["g_boutique"]

# ---------- tissus wax 128 x 128 ----------
y0 = 896


def wax(i):
    r = np.random.default_rng(100 + i); pal = [(BLU, YEL, WHI), (RED, ORA, BLK), (GRN, YEL, BLK), (PIN, WHI, TEA), (ORA, BLU, WHI), (TEA, ORA, WHI), (BLK, YEL, RED), ((90, 30, 90), YEL, WHI)][i % 8]
    im = Image.new("RGB", (128, 128), pal[0]); d = ImageDraw.Draw(im)
    for a in range(-1, 5):
        for b in range(-1, 5):
            cx, cy = a * 42.67 + (21 if b % 2 else 0), b * 32
            if i % 4 == 0:
                for q, c in ((19, pal[1]), (13, pal[0]), (8, pal[2]), (3, pal[1])): d.ellipse([cx - q, cy - q, cx + q, cy + q], fill=c)
            elif i % 4 == 1:
                d.polygon([(cx - 20, cy), (cx, cy - 15), (cx + 20, cy), (cx, cy + 15)], fill=pal[1]); d.polygon([(cx - 10, cy), (cx, cy - 8), (cx + 10, cy), (cx, cy + 8)], fill=pal[2])
            elif i % 4 == 2:
                for k in range(8): t = k * math.pi / 4; d.ellipse([cx + 11 * math.cos(t) - 5, cy + 11 * math.sin(t) - 5, cx + 11 * math.cos(t) + 5, cy + 11 * math.sin(t) + 5], fill=pal[1])
                d.ellipse([cx - 6, cy - 6, cx + 6, cy + 6], fill=pal[2])
            else:
                d.arc([cx - 18, cy - 18, cx + 18, cy + 18], 0, 180, fill=pal[1], width=6); d.arc([cx - 9, cy - 9, cx + 9, cy + 9], 180, 360, fill=pal[2], width=5)
    return im


for i in range(8): paste(f"wax{i}", wax(i), i * 128, y0)


# ---------- étals : fruits, légumes, poissons 128 x 128 ----------
def stall(i):
    r = np.random.default_rng(200 + i); base = [(92, 62, 34), (120, 84, 48)][i % 2]; im = Image.new("RGB", (128, 128), base); d = ImageDraw.Draw(im)
    pal = [[(238, 150, 40), (226, 96, 34), (246, 188, 60)], [(204, 40, 30), (226, 66, 40)], [(236, 128, 28), (246, 150, 40)], [(214, 176, 150), (190, 130, 110), (230, 200, 176)], [(60, 128, 44), (92, 160, 60), (40, 100, 40)], [(240, 208, 60), (222, 186, 44)], [(170, 184, 194), (130, 146, 160), (206, 214, 218)], [(150, 34, 40), (90, 20, 44), (120, 60, 40)]][i]
    if i == 6:
        for k in range(26):
            x, y = r.uniform(-6, 120), r.uniform(0, 124); L = r.uniform(30, 44); c = pal[int(r.integers(3))]
            d.ellipse([x, y, x + L, y + 11], fill=c, outline=(80, 90, 100)); d.polygon([(x + L - 2, y + 5), (x + L + 9, y - 1), (x + L + 9, y + 12)], fill=c); d.ellipse([x + 4, y + 3, x + 7, y + 6], fill=(20, 20, 20))
    elif i == 5:
        for k in range(22):
            x, y = r.uniform(-10, 110), r.uniform(-6, 112); d.arc([x, y, x + 46, y + 40], 200, 330, fill=(150, 120, 20), width=13); d.arc([x, y, x + 46, y + 40], 200, 330, fill=pal[k % 2], width=10)
    else:
        q = [13, 11, 12, 10, 12, 0, 0, 9][i]
        for y in range(0, 140, int(q * 1.55)):
            for x in range(0, 140, int(q * 1.8)):
                a, b = x + r.uniform(-3, 3) + (q if (y // int(q * 1.55)) % 2 else 0) - q, y + r.uniform(-3, 3) - 4; c = pal[int(r.integers(len(pal)))]
                d.ellipse([a - q, b - q + 2, a + q, b + q + 2], fill=tuple(int(v * .55) for v in c)); d.ellipse([a - q, b - q, a + q, b + q], fill=c); d.ellipse([a - q * .55, b - q * .6, a - q * .05, b - q * .15], fill=tuple(min(255, int(v * 1.25 + 30)) for v in c))
    return im


STALLS = ["mangues", "tomates", "oranges", "oignons", "legumes", "bananes", "poissons", "epices"]
for i, n in enumerate(STALLS): paste(n, stall(i), 1024 + i * 128, y0)
y0 += 128

# ---------- affiches 128 x 176 ----------
POST = [("GRAND\nCONCERT", "Place du Souvenir", RED, YEL), ("LUTTE", "Dimanche 16 h", BLU, WHI), ("FÊTE DE\nLA MUSIQUE", "Plateau", PIN, WHI), ("CAFÉ\nTOUBA", "Le vrai goût", (74, 40, 22), YEL), ("RIZ\nCASSÉ", "Qualité supérieure", GRN, YEL), ("COURS\nDU SOIR", "Maths • Anglais", WHI, BLU), ("EXPO\nPHOTO", "Dakar hier, demain", BLK, ORA), ("SAVON\nBLEU", "Lave tout", TEA, WHI)]
for i, (a, b, bg, c) in enumerate(POST):
    im = Image.new("RGB", (128, 176), bg); d = ImageDraw.Draw(im); r = np.random.default_rng(300 + i)
    for k in range(5): q = 20 + 14 * k; d.ellipse([64 - q, 118 - q, 64 + q, 118 + q], outline=tuple(int(v * .8 + .2 * w) for v, w in zip(bg, c)), width=5)
    lines = a.split("\n")
    for k, l in enumerate(lines): center(d, (8, 10 + k * 44, 120, 50 + k * 44), l, "Anton", c, None, 46)
    d.rectangle([0, 150, 128, 176], fill=c); center(d, (6, 153, 122, 172), b, "BarlowSC-SemiBold", bg, None, 20); paste(f"affiche{i}", grime(im, .16, i), i * 128, y0)


# ---------- divers ----------
def clim():
    im = Image.new("RGB", (192, 132), (222, 222, 216)); d = ImageDraw.Draw(im); d.rectangle([0, 0, 191, 131], outline=(170, 170, 164), width=4); d.ellipse([18, 12, 126, 120], fill=(60, 62, 64))
    for q in range(10, 54, 7): d.ellipse([72 - q, 66 - q, 72 + q, 66 + q], outline=(178, 180, 178), width=2)
    for a in np.linspace(0, 6.283, 13): d.line([(72, 66), (72 + 53 * math.cos(a), 66 + 53 * math.sin(a))], fill=(178, 180, 178), width=2)
    d.ellipse([62, 56, 82, 76], fill=(200, 200, 196)); [d.line([(140, y), (180, y)], fill=(176, 176, 170), width=3) for y in range(24, 112, 9)]; return grime(im, .22, 5)


paste("clim", clim(), 1024, y0)
AWN = [(RED, WHI), (BLU, WHI), (GRN, WHI), (ORA, YEL), (BLU, YEL), (TEA, WHI)]
for i, (a, b) in enumerate(AWN):
    im = Image.new("RGB", (128, 88), a); d = ImageDraw.Draw(im); [d.rectangle([x, 0, x + 15, 88], fill=b) for x in range(0, 128, 32)]; paste(f"store{i}", grime(im, .18, i), 1024 + 192 + i * 128, y0)
# caisse plastique, journal, sac de riz, cartons
for i, c in enumerate([RED, BLU, YEL, GRN]):
    im = Image.new("RGB", (64, 88), c); d = ImageDraw.Draw(im); [d.rectangle([x, y, x + 9, y + 13], fill=tuple(int(v * .5) for v in c)) for x in range(6, 60, 14) for y in range(12, 80, 19)]; paste(f"casier{i}", im, 1216 + i * 64, y0 + 88)
im = Image.new("RGB", (128, 88), (238, 230, 208)); d = ImageDraw.Draw(im); d.rectangle([0, 0, 127, 87], outline=(190, 176, 140), width=3); center(d, (10, 8, 118, 44), "RIZ", "Anton", GRN, None, 40); center(d, (10, 50, 118, 80), "50 kg", "ArchivoBlack", RED, None, 24); paste("sac_riz", im, 1472, y0 + 88)
im = Image.new("RGB", (128, 88), (176, 132, 84)); d = ImageDraw.Draw(im); d.rectangle([0, 38, 128, 48], fill=(206, 176, 126)); d.rectangle([12, 56, 50, 78], outline=(90, 60, 34), width=3); paste("carton", grime(im, .2, 3), 1600, y0 + 88)
im = Image.new("RGB", (128, 88), (232, 230, 222)); d = ImageDraw.Draw(im); center(d, (4, 2, 124, 26), "LE MATIN DU CAP", "Anton", BLK, None, 22); d.rectangle([4, 30, 60, 66], fill=(120, 126, 130)); [d.rectangle([66, 30 + k * 8, 66 + 50 - (k % 3) * 9, 33 + k * 8], fill=(90, 90, 90)) for k in range(6)]; [d.rectangle([4, 70 + k * 6, 122 - (k % 2) * 20, 72 + k * 6], fill=(110, 110, 110)) for k in range(3)]; paste("journal", im, 1728, y0 + 88)
y0 += 176

# ---------- grands panneaux 512 x 256 ----------
BB = [("CAFÉ TOUBA COUMBA", "Le réveil de Dakar", (70, 36, 20), YEL, "Shrikhand"), ("DAKAR S'ÉVEILLE", "Festival de quartier • Entrée libre", BLU, YEL, "LilitaOne"), ("BISSAP DIAMA", "Frais, rouge, naturel", (150, 16, 44), WHI, "Lobster"), ("PROTÉGEONS LA CORNICHE", "Un océan propre pour tous", TEA, WHI, "ArchivoBlack")]
for i, (a, b, bg, c, fn) in enumerate(BB):
    im = Image.new("RGB", (512, 256), bg); d = ImageDraw.Draw(im); acc = [ORA, RED, PIN, YEL][i]
    d.ellipse([330, -60, 610, 220], fill=acc); d.ellipse([365, -25, 575, 185], fill=tuple(int(v * .85 + 38) for v in acc))
    if i == 0: d.rounded_rectangle([410, 60, 490, 150], 12, fill=WHI); d.arc([470, 78, 512, 126], 270, 90, fill=WHI, width=10); [d.arc([420 + k * 22, 14, 440 + k * 22, 60], 90, 270, fill=WHI, width=5) for k in range(3)]
    elif i == 1: [d.polygon([(400 + k * 34, 180), (400 + k * 34, 180 - h), (428 + k * 34, 180 - h), (428 + k * 34, 180)], fill=BLK) for k, h in enumerate((60, 110, 80))]
    elif i == 2: d.polygon([(420, 50), (490, 50), (478, 170), (432, 170)], fill=(190, 20, 50)); d.rectangle([420, 50, 490, 66], fill=WHI)
    else: [d.arc([360 + k * 48, 80, 420 + k * 48, 140], 180, 360, fill=WHI, width=9) for k in range(3)]; [d.arc([384 + k * 48, 118, 444 + k * 48, 178], 180, 360, fill=WHI, width=9) for k in range(3)]
    f, bb = fit(d, a, fn, 330 if len(a) < 20 else 340, 90, 70); center(d, (18, 50, 352, 140), a, fn, c, (0, 0, 0), 70); d.rectangle([0, 206, 512, 256], fill=c); center(d, (20, 212, 492, 250), b, "BarlowSC-SemiBold", bg, None, 36); paste(f"panneau{i}", grime(im, .08, 40 + i), i * 512, y0)
y0 += 256

# ---------- plaques de rue et panneaux carrés ----------
for i, (t, bg, c) in enumerate([("TAXI", YEL, BLK), ("P", BLU, WHI), ("STOP", RED, WHI), ("30", WHI, BLK), ("ARRÊT BUS", BLU, WHI), ("GARE", GRN, WHI), ("SORTIE\nDE\nCAMIONS", ORA, BLK), ("TRAVAUX", RED, WHI)]):
    im = Image.new("RGB", (128, 128), bg); d = ImageDraw.Draw(im); d.rectangle([5, 5, 122, 122], outline=c, width=5); ls = t.split("\n"); h = 100 // len(ls); [center(d, (14, 14 + k * h, 114, 12 + (k + 1) * h), l, "ArchivoBlack", c, None, 74) for k, l in enumerate(ls)]; paste(f"plaque{i}", im, i * 128, y0)
# natte, bois, tôle, feuilles
r = np.random.default_rng(9)
a = np.zeros((128, 128, 3), "u1"); yy, xx = np.mgrid[:128, :128]; a[...] = (196, 160, 96); a[((xx // 6 + yy // 6) % 2) == 0] = (170, 130, 74); a[(yy // 24) % 3 == 0] = a[(yy // 24) % 3 == 0] * np.array([.8, .4, .35]); paste("natte", Image.fromarray(a), 1024, y0)
w = np.tile((r.random((128, 1, 1)) * 40 + 110), (1, 128, 1)) * np.array([1.0, .66, .40]); w = w + np.asarray(Image.fromarray((r.random((128, 8)) * 60).astype("u1")).resize((128, 128)), "f4")[..., None] * .5; w[::32] *= .5; paste("planche", Image.fromarray(np.clip(w, 0, 255).astype("u1")), 1152, y0)
t = (np.sin(xx / 128 * 2 * np.pi * 10) * 26 + 170)[..., None] * np.array([1, .99, .96]); t = t * (1 - .35 * np.asarray(Image.fromarray((r.random((9, 9)) * 255).astype("u1")).resize((128, 128), Image.BICUBIC), "f4")[..., None] / 255 * np.array([.4, .8, 1.1])); paste("tole", Image.fromarray(np.clip(t, 0, 255).astype("u1")), 1280, y0)



def _title_font(t, w, h):
    from PIL import ImageFont
    import glob, os
    p = sorted(glob.glob(os.path.join(FONTS, "ArchivoBlack*.ttf")))[0]
    for z in range(h, 10, -2):
        f = ImageFont.truetype(p, z)
        if f.getlength(t) <= w: return f
    return f

# inscriptions des lieux repères
for n, (k, t, bg, fg) in enumerate((("t_gare", "DAKAR", (244, 232, 206), (170, 72, 44)), ("t_mairie", "HÔTEL DE VILLE", (250, 247, 238), (70, 66, 60)), ("t_chambre", "CHAMBRE DE COMMERCE", (244, 232, 206), (84, 66, 48)), ("t_kermel", "MARCHÉ KERMEL", (46, 112, 88), (250, 240, 214)),
                                    ("t_cathedrale", "SOUVENIR AFRICAIN", (248, 240, 218), (150, 104, 56)), ("t_sandaga", "SANDAGA", (190, 132, 84), (74, 40, 24)))):
    q = Image.new("RGB", (1024, 128), bg); f = _title_font(t, 960, 104); ImageDraw.Draw(q).text((512, 62), t, font=f, fill=fg, anchor="mm"); paste(k, q.resize((512, 64), Image.LANCZOS), (n % 4) * 512, 1600 + (n // 4) * 64)

# ---------- portes ouvertes au joueur et intérieurs (ajoutés en bas de l'atlas, sans déplacer le reste) ----------
y1 = 1728
for i, (a, b, bg, c, c2, fn) in enumerate([("CHEZ TATA COUMBA", "Chambres • Café Touba", BLU, YEL, WHI, "Lobster"), ("MAÏMOUNA COUTURE", "Sur mesure • Broderie • Retouches", (122, 31, 61), YEL, WHI, "Shrikhand"),
                                           ("GARGOTE DU RAIL", "Thiéboudienne du jour", YEL, RED, BLU, "Bangers"), ("BOUTIQUE SUNU KËR", "Épicerie du quartier", GRN, WHI, YEL, "LilitaOne")]):
    im = Image.new("RGB", (512, 112), bg); d = ImageDraw.Draw(im)
    for k in range(32):                                  # frise peinte
        d.polygon([(k * 16, 0), (k * 16 + 16, 0), (k * 16 + 8, 11)], fill=[YEL, RED, WHI, TEA][k % 4]); d.polygon([(k * 16, 112), (k * 16 + 16, 112), (k * 16 + 8, 101)], fill=[RED, WHI, TEA, YEL][k % 4])
    center(d, (24, 14, 488, 70), a, fn, c, (0, 0, 0), 66); center(d, (40, 73, 472, 98), b, "BarlowSC-SemiBold", c2, None, 28); paste(f"porte_s{i}", grime(im, .10, 70 + i), i * 512, y1)
y1 += 112
for i, (c0, c1, c2) in enumerate([((226, 214, 190), (150, 52, 40), (36, 70, 92)), ((214, 206, 186), (38, 92, 84), (204, 150, 52)), ((232, 226, 210), (60, 60, 66), (168, 74, 44))]):     # carreaux de ciment
    im = Image.new("RGB", (192, 192), c0); d = ImageDraw.Draw(im); q = 96
    for X in (0, 96):
        for Y in (0, 96):
            cx, cy = X + 48, Y + 48
            d.polygon([(cx, cy - 40), (cx + 40, cy), (cx, cy + 40), (cx - 40, cy)], fill=c1); d.polygon([(cx, cy - 24), (cx + 24, cy), (cx, cy + 24), (cx - 24, cy)], fill=c0); d.ellipse([cx - 11, cy - 11, cx + 11, cy + 11], fill=c2)
            for sx in (0, 1):
                for sy in (0, 1): d.pieslice([X + sx * 96 - 26, Y + sy * 96 - 26, X + sx * 96 + 26, Y + sy * 96 + 26], 0, 360, fill=c2)
            d.rectangle([X, Y, X + 95, Y + 95], outline=tuple(int(v * .72) for v in c0))
    paste(f"carreau{i}", grime(im, .16, 80 + i), i * 192, y1)
def leaf(c, seed):
    im = Image.new("RGB", (104, 208), c); d = ImageDraw.Draw(im); dk = tuple(int(v * .62) for v in c); lt = tuple(min(255, int(v * 1.22) + 8) for v in c)
    for (a, b, e, f) in ((12, 12, 92, 74), (12, 86, 92, 132), (12, 144, 92, 196)): d.rectangle([a, b, e, f], outline=dk, width=3); d.rectangle([a + 6, b + 6, e - 6, f - 6], outline=lt, width=2)
    d.ellipse([84, 104, 94, 114], fill=(210, 180, 90)); return grime(im, .20, seed)
for i, c in enumerate([(36, 92, 158), (146, 44, 62), (206, 146, 40), (40, 120, 84)]): paste(f"vantail{i}", leaf(c, 90 + i), 576 + i * 104, y1)
im = Image.new("RGB", (192, 192), (30, 44, 38)); d = ImageDraw.Draw(im); d.rectangle([3, 3, 188, 188], outline=(140, 98, 56), width=7)
center(d, (20, 16, 172, 46), "MENU DU JOUR", "Bangers", YEL, None, 34)
for k, (a, b) in enumerate((("Thiéboudienne", "1 000"), ("Yassa poulet", "1 000"), ("Mafé", "1 000"), ("Bissap", "100"), ("Café Touba", "100"))): f, _ = fit(d, a, "BarlowSC-SemiBold", 110, 24, 22); d.text((18, 56 + k * 25), a, font=f, fill=WHI); d.text((172, 56 + k * 25), b, font=f, fill=YEL, anchor="ra")
paste("ardoise", im, 992, y1)
im = Image.new("RGB", (144, 192), WHI); d = ImageDraw.Draw(im); d.rectangle([0, 0, 143, 78], fill=TEA); d.ellipse([88, 12, 124, 48], fill=YEL); d.polygon([(0, 78), (46, 34), (88, 78)], fill=(196, 150, 90)); d.polygon([(50, 78), (100, 48), (143, 78)], fill=(170, 122, 74)); d.rectangle([0, 78, 143, 100], fill=RED); center(d, (8, 80, 136, 98), "CALENDRIER", "ArchivoBlack", WHI, None, 20)
for k in range(35): d.text((10 + (k % 7) * 18, 106 + (k // 7) * 16), str(k + 1) if k < 31 else "", font=font("BarlowSC-SemiBold", 14), fill=RED if k % 7 == 6 else BLK)
paste("calendrier", im, 1184, y1)
im = Image.new("RGB", (192, 112), (54, 46, 42)); d = ImageDraw.Draw(im); d.rectangle([4, 4, 187, 107], outline=(170, 130, 70), width=4); [d.line([(14, 18 + k * 9), (92, 18 + k * 9)], fill=(120, 92, 60), width=4) for k in range(9)]; d.rectangle([104, 18, 178, 48], fill=(236, 222, 170)); d.line([(138, 18), (138, 48)], fill=RED, width=3); d.ellipse([106, 58, 140, 92], fill=(210, 196, 160)); d.ellipse([146, 62, 176, 92], fill=(210, 196, 160)); paste("radio", im, 1328, y1)
im = Image.new("RGB", (512, 112), (240, 244, 240)); d = ImageDraw.Draw(im)                                  # poste de santé (croix verte : la croix rouge est un emblème protégé)
d.rectangle([0, 0, 511, 7], fill=GRN); d.rectangle([0, 104, 511, 111], fill=GRN); d.rectangle([41, 20, 63, 92], fill=GRN); d.rectangle([16, 45, 88, 67], fill=GRN)
center(d, (104, 14, 500, 66), "POSTE DE SANTÉ", "ArchivoBlack", (24, 92, 60), None, 50); center(d, (104, 68, 500, 98), "Soins • Pansements • Conseils", "BarlowSC-SemiBold", (60, 70, 66), None, 28)
paste("porte_sante", grime(im, .08, 99), 1536, 1936)

if __name__ == "__main__":
    img.save(f"{OUT}/props_atlas.png"); json.dump(dict(cells=CELLS, signs=groups), open(f"{OUT}/props_atlas.json", "w")); print("atlas", len(CELLS), "cases, y final", y0 + 128)
