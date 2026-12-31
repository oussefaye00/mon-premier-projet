"""Ordre des couches du tableau de textures de façade. Partagé par la fabrication des textures et celle des bâtiments."""
NAMES = [
    # murs et fenêtres d'étage (3,2 x 3,1 m)
    "blank", "stain", "shut_closed", "shut_open", "shut_mix", "slide", "slide_grille", "grille", "naco", "bath",
    "door_wood", "door_alu", "claustra_circle", "claustra_diamond", "claustra_grid", "brise_v", "brise_h", "brise_egg",
    "col_closed", "col_open", "glass_a", "glass_b", "ribbon", "acp", "block_open", "block_blank", "loggia", "loggia_arch",
    # rez-de-chaussée (3,2 x 3,9 m)
    "g_roller", "g_roller2", "g_boutique", "g_epicerie", "g_tissus", "g_phone", "g_vitrine", "g_resto", "g_pharma", "g_door", "g_garage",
    "g_wood", "g_col_door", "g_arcade", "g_poster", "g_mural1", "g_mural2", "g_office", "g_hangar", "corrugated",
    # toits, soubassements, clôtures
    "r_flat", "r_tile", "r_metal", "plinth", "fence", "gate", "parapet", "party",
]
F = {n: i for i, n in enumerate(NAMES)}

# teintes de mur relevées comme plausibles pour le Plateau (interprétation) : couleur sRGB, poids
WALLS = [((244, 238, 224), 16), ((236, 224, 196), 14), ((228, 206, 164), 10), ((214, 184, 136), 6), ((240, 226, 176), 7), ((232, 196, 160), 6), ((224, 172, 148), 5),
         ((206, 214, 206), 5), ((190, 210, 214), 5), ((178, 200, 186), 4), ((222, 222, 220), 12), ((200, 196, 188), 7), ((250, 248, 242), 12), ((196, 142, 104), 3), ((172, 190, 208), 3)]
# couleurs d'accent : volets, portes, rideaux métalliques (même liste dans facade.gdshader)
ACCENTS = [(36, 84, 140), (30, 108, 96), (92, 58, 36), (232, 232, 226), (24, 116, 156), (66, 98, 58), (120, 38, 32), (120, 124, 126), (44, 62, 84), (196, 150, 46), (150, 104, 66), (60, 140, 120)]
