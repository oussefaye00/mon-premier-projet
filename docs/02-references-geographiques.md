# 2. Références géographiques et visuelles

![Les huit zones de développement, sur la vraie carte de la presqu'île](images/carte-zones.jpg)

## 2.1 Les données retenues

| Donnée | Source | Date | Licence | Usage dans le jeu |
|---|---|---|---|---|
| Rues, bâtiments, lieux, arbres, lampadaires, arrêts | [Overture Maps](https://docs.overturemaps.org/attribution), qui regroupe OpenStreetMap, Google et Microsoft | Version 2026-12-16 | ODbL (rues, bâtiments), CDLA (lieux) | Tracé de la ville |
| Hauteur des bâtiments | [Google Open Buildings 2.5D](https://sites.research.google/gr/open-buildings/temporal) | Juin 2023 | CC BY 4.0 ou ODbL | Nombre d'étages |
| Relief | [Copernicus GLO-30](https://registry.opendata.aws/copernicus-dem/) | 2021 | Libre avec attribution | Pentes, falaises |

OpenStreetMap est donc bien utilisé, à travers Overture, qui le republie dans un format plus pratique. Les images satellites Sentinel-2 sont aussi accessibles si nous en avons besoin.

## 2.2 Qualité mesurée, commune par commune

| Commune | Bâtiments | dont tracés à la main (OSM) | Hauteur connue | Hauteur médiane | Voies (km) | Rues nommées | Arbres relevés |
|---|--:|--:|--:|--:|--:|--:|--:|
| **Dakar-Plateau** | 6 658 | 20 % | 76 % | 6,8 m | 118 | 57 % | 32 |
| Médina | 6 510 | 58 % | 88 % | 6,1 m | 64 | 70 % | 368 |
| Gueule Tapée-Fass-Colobane | 4 211 | 55 % | 87 % | 6,0 m | 52 | 55 % | 466 |
| Fann-Point E-Amitié | 6 343 | 51 % | 78 % | 5,3 m | 94 | 48 % | 875 |
| Mermoz-Sacré-Cœur | 6 489 | 25 % | 80 % | 6,7 m | 108 | 35 % | 264 |
| Ouakam | 9 890 | 30 % | 88 % | 6,5 m | 146 | 12 % | 152 |
| Ngor (avec Almadies) | 5 989 | 41 % | 77 % | 7,0 m | 83 | 17 % | 44 |
| Yoff | 17 670 | 15 % | 84 % | 7,5 m | 295 | 9 % | 248 |
| Parcelles Assainies | 13 359 | 92 % | 98 % | 7,7 m | 127 | 13 % | 192 |
| Grand Yoff | 12 905 | 23 % | 88 % | 7,7 m | 196 | 14 % | 598 |
| Pikine (Nord, Est, Ouest) | 11 356 | 60 % | 91 % | 6,7 m | 130 | 13 % | 310 |
| Golf Sud (Guédiawaye) | 8 646 | 22 % | 90 % | 7,1 m | 123 | 14 % | 237 |
| Gorée | 341 | 74 % | 73 % | 5,5 m | 0 (île sans voitures) | — | 11 |

**Contrôle de fiabilité des hauteurs.** J'ai comparé les hauteurs satellite aux étages saisis à la main par les contributeurs OpenStreetMap, sur 549 bâtiments. La corrélation est de 0,89 et l'écart médian de 2,7 m. Le satellite surestime les maisons basses (6,4 m pour un seul niveau) : le jeu corrige ce biais avec une courbe d'étalonnage.

## 2.3 Première zone : le Plateau

![Plan réel du Plateau, coloré par hauteur](images/carte-plateau.jpg)

Pourquoi commencer ici :

- C'est la zone la plus reconnaissable : Place de l'Indépendance, Gare, Hôtel de Ville, Kermel, Sandaga, cathédrale.
- La trame de rues est régulière, donc idéale pour mettre au point la circulation.
- Elle contient tout ce que le jeu doit savoir faire : immeubles hauts, petites maisons, jardins, port, mer, pentes.
- Le relief est réel : la Gare est vers 4 m d'altitude, Kermel vers 13 m, la Place vers 19 m, Sandaga vers 25 m, la cathédrale vers 29 m. On monte donc vraiment de la Gare vers la Place (altitudes estimées, immeubles filtrés).

| Lieu | Ce que disent les données | Niveau de fidélité visé |
|---|---|---|
| Place de l'Indépendance | Jardin central de 49 × 205 m, plus un jardin sud de 48 × 47 m | Tracé exact, aménagement interprété |
| Gare de Dakar | Emprise de 1 034 m² face au rond-point | Emprise exacte, façade interprétée |
| Hôtel de Ville | Parc de 116 × 159 m | Emprise exacte, façade interprétée |
| Chambre de Commerce | Emprise de 1 123 m², côté ouest de la Place | Emprise exacte, façade interprétée |
| Marché Kermel | Bâtiment rond, quartier est | Emprise exacte, façade interprétée |
| Marché Sandaga | Parcelle de 5 194 m² | Parcelle exacte ; état actuel à vérifier sur place |
| Cathédrale | Emprise de 1 868 m² | Emprise exacte, façade interprétée |
| Palais présidentiel | Grande parcelle au sud | Mur d'enceinte seulement, jamais accessible |

## 2.4 Ce que le jeu peut affirmer, et ce qu'il ne peut pas

| Élément | Fidèle aux données | Interprété |
|---|:-:|:-:|
| Tracé, nom et sens des rues | ✔ | |
| Emprise au sol des bâtiments | ✔ | |
| Hauteur | ✔ (estimée, ± un étage) | |
| Relief général | ✔ (30 m de résolution, immeubles filtrés) | |
| Côte et port | ✔ | |
| Largeur des rues et des trottoirs | | ✔ selon la catégorie de la voie |
| Façades, couleurs, enseignes | | ✔ |
| Commerces au rez-de-chaussée | | ✔ sauf lieux nommés dans les données |
| Arbres du Plateau | | ✔ (32 relevés seulement) |
| Murs de cour, portes, étals, mobilier de rue | | ✔ inventés |

Le jeu le dit dans sa page « Crédits et sources ». Aucune zone n'est présentée comme une copie exacte. Autre limite connue : quelques emprises des données débordent un peu sur la chaussée ; le jeu les a rognées pour que les voitures passent.

## 2.5 Repères visuels à réunir

La recherche documentaire donne une base ([Afterall](https://www.afterall.org/article/on-the-importance-of-defining-and-conserving-urban-and-architectural-heritage-in-dakar), [CCA](https://www.cca.qc.ca/en/articles/78256/reading-architecture-through-la-noire-de), [Metropolitics](https://metropolitics.org/Dakar-Portrait-of-a-Capital-City.html)) :

- Immeubles modernistes clairs des années 1950-1960, façades répétitives, brise-soleil, claustras de ventilation, balcons ombragés, fenêtres en retrait.
- Édifices coloniaux du début du XXᵉ siècle autour de la Place, dont la Chambre de Commerce ouverte vers 1929.
- Cars rapides peints à la main, jaune et bleu, encore partiellement en service ([Culture Trip](https://theculturetrip.com/articles/dakars-car-rapides-a-symbol-of-the-senegalese-capital)).
- Bus électriques du BRT depuis janvier 2024, minibus AFTU, bus Dakar Dem Dikk ([Sunu BRT](https://en.wikipedia.org/wiki/Sunu_BRT)).

**Liste de repérage photo à Dakar** (une demi-journée suffit, téléphone à la main) :

1. Les quatre côtés de la Place, une photo tous les 20 m, de face.
2. La Gare, l'Hôtel de Ville, Kermel et la cathédrale, sous trois angles.
3. Dix immeubles ordinaires, du trottoir au toit.
4. Trottoirs, bordures, plaques de rue, lampadaires, feux.
5. Taxis, cars rapides, minibus : face, profil, arrière, intérieur, avec accord du chauffeur.
6. Deux minutes de son dans cinq lieux : marché, Place, Gare, bord de mer, rue calme.

Pas de photo de bâtiment militaire ni du Palais ; pas de visage reconnaissable sans accord.

## 2.6 Ce qui est construit dans le prototype

La zone jouable mesure 1,4 × 1,4 km : 2 009 bâtiments, 81 rues nommées, 57 km de files de circulation et 56 km de trottoirs et de passages piétons.

| Lieu | Ce qui est réel | Ce qui est interprété ou inventé |
|---|---|---|
| Gare de Dakar | Emprise et orientation | Façade, parvis, étals |
| Monument « Demba et Dupont » | Place : le rond-point devant la gare | Silhouettes, poses, coiffes et socle : évocation, pas une copie |
| Hôtel de Ville | Emprise, parc | Façade, horloge |
| Chambre de Commerce | Emprise, côté de la Place | Façade |
| Place de l'Indépendance | Tracé des jardins et des rues | Plantations, kiosques, revêtements |
| Marché Kermel | Position, forme ronde, diamètre | Façade, charpente, étals et allées intérieures |
| Marché Sandaga | Parcelle et emprise du bâtiment | Façade inspirée de l'ancien bâtiment néo-soudanais, marché de plein air autour. Son état actuel n'a pas été vérifié |
| Cathédrale | Emprise, orientation | Façade et clochers |
| Atelier de Maïmouna, gargote, boutique, chambre, poste de santé | Rues où ils se trouvent | Les lieux eux-mêmes sont inventés |

**Le monument « Demba et Dupont »** est du sculpteur Paul Ducuing. Il a été inauguré fin 1923, déplacé au cimetière de Bel-Air en 1983, puis réinstallé devant la gare en 2004 ([Au Sénégal, histoire](https://au-senegal.com/l-histoire-de-demba-et-dupont,6908.html), [Au Sénégal, place du Tirailleur](https://au-senegal.com/place-du-tirailleur,2857.html)). Sa lecture fait débat : le geste du soldat français posé sur l'épaule du tirailleur est critiqué comme un symbole colonial ([Cambridge](https://resolve-he.cambridge.org/core/books/decolonizing-heritage/recycling-recognition/BF6518D6DCAFE77201FEFA8E5A40E70C)). Le jeu le montre à sa place, sans commentaire ; à toi de dire si un personnage doit en parler.

**Aucune mosquée** n'apparaît dans les données ouvertes à l'intérieur de la zone. Le jeu n'en a donc pas inventé. À corriger sur place si c'est un oubli des données.

## 2.7 Véhicules : ce que disent les sources

| Véhicule | Sources | Dans le jeu |
|---|---|---|
| Taxi urbain « jaune-noir », enseigne sur le toit | [Le360](https://afrique.le360.ma/societe/senegal-les-jaunes-noirs-ces-vieux-taxis-qui-resistent-aux-vtc_DTDXFEGZZNESZFXQ6DGD44FN5Q/), [LangMedia](https://www.langmedia.fivecolleges.edu/resources/senegal/transportation/taxi-service), [Osiris](https://osiris.sn/justice-bras-de-fer-entre-taxis-jaune-noir-et-plateformes-numeriques-yango.html) | Carrosserie inventée, jaune et noire. **La répartition exacte des deux couleurs reste à valider d'après photo** |
| Car rapide : haut jaune, bas bleu, fleurs, yeux peints | [Senego](https://senego.com/cheikh-diallo-tisse-le-car-rapide-en-metaphore-du-senegal-contemporain_1980931.html), [NPR](https://www.kuer.org/2016-03-20/if-you-think-this-bus-has-an-eye-on-you-youre-right), [Culture Trip](https://theculturetrip.com/articles/dakars-car-rapides-a-symbol-of-the-senegalese-capital) | Modèle et décor originaux, aucun véhicule existant copié |
| Minibus et bus urbains | [Sunu BRT](https://en.wikipedia.org/wiki/Sunu_BRT) | Modèles originaux sans marque |

Ces pages ont été lues à travers les extraits du moteur de recherche : la plupart des sites sont bloqués depuis cet environnement.
