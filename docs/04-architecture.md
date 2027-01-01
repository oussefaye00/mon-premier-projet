# 4. Moteur et architecture technique

## 4.1 Comparaison des moteurs

| Critère | **Godot 4.8** | Unity 6 | Unreal 5 | Three.js |
|---|---|---|---|---|
| Qualité visuelle sur téléphone milieu de gamme | Bonne | Très bonne | Très bonne, mais lourde | Moyenne |
| Android | Oui, 27,6 Mo mesurés pour un projet vide | Oui | Oui, gros fichiers | Par le navigateur |
| Jouable dans un navigateur | Oui, testé | Oui | Non | Oui, son point fort |
| Grand monde | Chargement par morceaux à construire | Outils fournis | Outils les plus avancés | Tout à construire |
| Coût | 0, sans limite de revenus | Gratuit sous 200 000 $ de revenus, puis [abonnement](https://unity.com/products/pricing-updates) | Gratuit, puis [5 % au-delà de 1 M$](https://www.unrealengine.com/license) par jeu | 0 |
| Propriété | Code ouvert (MIT), le jeu t'appartient | Licence qui peut changer | Licence qui peut changer | Code ouvert (MIT) |
| Peut être construit et testé ici | **Oui, vérifié** | Non : activation de licence | Non : trop lourd | Oui |

Une idée reçue à écarter : Nanite et Lumen font la réputation d'Unreal, mais [Nanite n'est pas pris en charge par le rendu mobile](https://developer.arm.com/community/arm-community-blogs/b/mobile-graphics-and-gaming-blog/posts/mali-and-unreal-engine-s-nanite-enabling-the-future-of-mobile-graphics) et [Lumen reste expérimental](https://dev.epicgames.com/documentation/en-us/unreal-engine/using-lumen-global-illumination-on-mobile-in-unreal-engine), réservé aux Android haut de gamme. L'avantage d'Unreal fond donc sur notre cible.

## 4.2 Recommandation : Godot 4.8

1. **Un seul projet, deux sorties** : une application Android et une version navigateur pour montrer le jeu par un simple lien.
2. **Aucun coût ni redevance**, ce qui compte pour un premier projet.
3. **Projet en fichiers texte** : je peux le construire, le tester et le corriger automatiquement, étape par étape.
4. **Rendu Vulkan sur Android** avec niveaux de détail, distances de visibilité, occlusion et chargement en arrière-plan.

**Ce que tu perds** : les personnages et décors photoréalistes prêts à l'emploi d'Unreal, et la grande boutique de ressources d'Unity. Si le jeu trouvait un financement et une équipe, le choix pourrait être rediscuté. Les données de la ville, elles, sont indépendantes du moteur.

### Ce que j'ai testé, pas seulement lu

| Test | Résultat |
|---|---|
| 1 472 vrais bâtiments du Plateau affichés | 71 appels de dessin, 20 318 triangles, construits en 205 ms |
| Export navigateur | Fonctionne, environ 3 s de chargement, moteur de 9,6 Mo compressé |
| Export Android 64 bits | Fichier APK de 27,6 Mo, signature vérifiée |
| Sur un vrai téléphone | **Pas encore testé** : impossible depuis mon environnement, à faire par toi |

Ces essais ont servi à choisir le moteur. Les mesures du prototype lui-même sont au [4.9](#49-ce-que-le-prototype-mesure-aujourdhui).

## 4.3 Téléphone de référence et budgets

Cible : Samsung Galaxy A07 (Helio G99, 4 à 8 Go de mémoire, écran 720 × 1600), un téléphone courant et abordable. Objectif : 30 images par seconde, stables.

| Ressource | Budget par image |
|---|--:|
| Appels de dessin | 250 |
| Triangles | 250 000 |
| Mémoire du jeu | 900 Mo |
| Véhicules animés | 40 |
| Passants animés | 80 |
| Taille de l'application | moins de 200 Mo |

## 4.4 De la donnée à la rue

```
Données ouvertes            Fabrication (une fois)             Jeu (en continu)
Overture / OSM  ─┐
Open Buildings  ─┼─► découpe en dalles de 128 m ─► fichiers ─► chargement des dalles
Copernicus      ─┘    sol, trottoirs, bâtiments,    compacts    proches, déchargement
                      graphe des rues, carte                    des dalles lointaines
```

- **Une seule source de vérité** : le graphe des rues sert à la chaussée, aux trottoirs, au marquage, aux voitures, aux passants, au GPS et à la mini-carte. Rien ne peut se contredire.
- **Jamais toute la ville en mémoire** : seules les dalles autour du joueur existent. Trois niveaux de détail : proche (portes, balcons, enseignes), moyen (façades), lointain (silhouettes).
- **Reproductible** : les scripts sont dans `tools/`. On peut régénérer une zone quand OpenStreetMap s'améliore.

## 4.5 Les modules du jeu

| Module | Choix technique |
|---|---|
| Sol | Polygones réels découpés, trottoirs surélevés avec bordures, relief réel |
| Bâtiments | Murs découpés en modules de façade (fenêtres, balcons, claustras, vitrines), une matière par dalle, fenêtres allumées la nuit |
| Détails | Climatiseurs, réservoirs, paraboles, auvents : regroupés, visibles de près seulement |
| Personnage | Squelette animé, animation calée sur la distance parcourue (donc pas de pieds qui glissent) |
| Passants | Foule dessinée par lots, même règle distance / pas, trajets sur les trottoirs réels |
| Voiture du joueur | Suspension à quatre rayons, adhérence, transfert de charge |
| Circulation | Files réelles, sens uniques, distances de sécurité, feux, priorités |
| Missions | Décrites dans des fichiers de données, exécutées par un moteur de missions unique |
| Sauvegarde | Fichier local avec numéro de version |
| Qualité | Trois niveaux (Économie, Équilibré, Élevé), plus un réglage automatique selon la fluidité mesurée |

## 4.6 Contrôles automatiques

À chaque étape, un robot lance le jeu et vérifie : aucune erreur, budgets respectés, glissement des pieds sous un seuil, voitures sur leur file, missions terminables du début à la fin, sauvegarde relue à l'identique, captures d'écran.

## 4.7 Risques

| Risque | Parade |
|---|---|
| Fluidité sur vrai téléphone inconnue | Test réel dès le prototype, qualité automatique |
| Façades trop répétitives | Repérage photo, puis modules propres à chaque quartier |
| Données fausses par endroits | Corrections manuelles gardées à part, réappliquées à chaque régénération |
| Projet trop grand | Une zone finie avant la suivante |
| Navigateur mobile limité | Version allégée ; l'application Android reste la cible principale |

## 4.8 Comment c'est fait dans le prototype

**Deux rendus, une seule image.** Le téléphone utilise Vulkan, avec OpenGL en secours ; le navigateur utilise WebGL 2. Le moteur ne mélange pas les couleurs de la même façon dans les deux cas. Les matières de la ville corrigent cet écart (`game/shaders/color.gdshaderinc`, `sunlight.gdshaderinc`) : une façade garde la même teinte partout.

**La ville arrive par morceaux.** Chaque dalle de 128 m existe en trois versions : proche (portes, balcons, étals, collisions), moyenne (façades) et lointaine (silhouettes). Selon la qualité, 15 à 20 dalles sur 121 sont en mémoire. Le chargement se fait en arrière-plan. Si le joueur va plus vite que le chargement, le jeu attend une fraction de seconde au lieu de le laisser tomber dans le vide.

**Dans le navigateur**, le moteur et le début du jeu sont téléchargés d'abord (environ 83 Mo), puis chaque quartier quand on s'en approche (`web/chargeur.js`, `tools/livraison/assembler.py`). Certains hébergeurs refusent les types de fichiers inconnus : les données voyagent donc dans des modules WebAssembly valides, dont une section privée porte le contenu.

**Les passants et les voitures** lisent le même graphe de rues. Une file de circulation connaît sa vitesse, ses croisements, ses priorités et ses arrêts. Un passant suit les trottoirs, traverse aux passages, s'arrête, discute, salue et s'écarte. Ils naissent hors du regard, répartis selon la longueur des trottoirs, jamais en paquet.

**Les ronds-points ont leurs propres règles.** Les deux ronds-points du Plateau sont repérés dans le réseau. Qui tourne a la priorité, qui arrive attend une place, et personne ne s'engage sans sortie libre. Un véhicule rend son droit de passage dès que son arrière a quitté le croisement.

**Les voitures garées sont solides**, pour le joueur, pour son véhicule et pour la caméra. Celles qui auraient mordu sur une voie, un trottoir ou un virage ont été retirées (`game/tools/ungarer.gd`). Là où une emprise des données ouvertes déborde sur la rue, la voie s'écarte du mur de quelques décimètres (`game/tools/ecarter.gd`).

**La nuit reste lisible.** La clarté baisse régulièrement du coucher du soleil à la nuit. Les lampadaires s'allument au crépuscule, la ville éclaire les nuages, et chaque véhicule pose ses phares sur la chaussée. Ce sont des lumières peintes, pas des lampes calculées une par une : elles coûtent très peu au téléphone.

**Les pieds ne glissent pas.** L'animation avance selon la distance réellement parcourue : 0,9 cm de glissement au maximum, mesuré sur le héros et les passants.

**La météo a un ordre.** Les nuages montent, le vent se lève, puis la pluie tombe ; les flaques restent après l'averse. Le premier matin d'une partie est toujours beau.

**La qualité automatique** mesure la fluidité pendant six secondes, ignore les chargements, et ne change de niveau qu'après deux mesures lentes de suite. Elle baisse d'abord les effets, puis la finesse de l'image.

## 4.9 Ce que le prototype mesure aujourd'hui

Mesures faites sur la version du 1er janvier 2027, sans carte graphique, donc **sans chiffre de fluidité fiable**. Seul un essai sur un vrai téléphone donnera les images par seconde.

| Mesure | Budget | Économie | Équilibré |
|---|--:|--:|--:|
| Appels de dessin, à pied dans six lieux | 250 | 165 à 180 | 217 à 248 |
| Triangles, à pied dans six lieux | 250 000 | 177 000 à 226 000 | 264 000 à 418 000 |
| Mémoire du jeu (hors textures et maillages) | | 190 Mo | 191 Mo |
| Textures et maillages | | 167 Mo | 174 Mo |

- **À surveiller** : au niveau Équilibré, le budget de triangles est dépassé presque partout. Le niveau Économie le respecte. Les téléphones à huit cœurs démarrent en Équilibré et descendent seuls si l'image ralentit. C'est le premier point à vérifier sur un vrai appareil.
- **Circulation**, huit minutes par lieu avec 28 véhicules et 48 passants :

| Lieu | Vitesse moyenne | Plus long arrêt |
|---|--:|--:|
| Rue Colbert, le long de la Place de l'Indépendance | 21,9 km/h | 15 s |
| Rue Aristide Le Dantec, près de Kermel | 20,3 km/h | 18 s |
| Rue El Hadji Amadou Assane Ndoye | 17,7 km/h | 16 s |
| Allée Léon Delmas, au nord de la Place | 17,5 km/h | 38 s |
| Avenue du Président Lamine Gueye | 17,3 km/h | 68 s |
| Place des Tirailleurs, rond-point de la gare | 10,8 km/h | 58 s |
| Place Washington (douze minutes) | 8,8 à 12,3 km/h | 72 à 90 s |

  Il n'y a plus de blocage définitif. La Place Washington reste **trop chargée** : deux files y attendent plus d'une minute. C'est le prochain réglage de circulation.
- **Application Android** : 136 Mo, signature vérifiée, aucune autre permission que le vibreur.
- **Version navigateur** : 120 Mo au total, dont 83 Mo avant de jouer.

## 4.10 Refaire la ville, le jeu et les tests

| Besoin | Commande |
|---|---|
| Données ouvertes de Dakar | `tools/geo/README.md` |
| Plan, sol, bâtiments, façades | `tools/bake/` : `plan.py`, `street.py`, `graph.py`, `maps_zone.py`, `run_tiles.sh` |
| Repères, halle de Kermel, monument de la gare | `tools/bake/landmarks.py`, `tools/bake/halle.py`, `tools/chars/statue.py` |
| Rues et trottoirs après une modification | `tools/refaire_reseau.sh` |
| Personnages, tenues, portraits | `tools/chars/`, `game/tools/portraits.gd` |
| Véhicules | `tools/vehicles/` |
| Sons et musique | `tools/audio/effets.py`, `tools/audio/musique.py` |
| Icône | `tools/icone/icone.py` |
| Versions Android et navigateur | `tools/livraison/exporter.sh android web` |

Les essais se lancent depuis `game/`, avec un joueur automatique et un dossier de sauvegarde séparé.

| Essai | Ce qu'il vérifie |
|---|---|
| `tests/tournee.gd -- part parts` | Les 234 lieux de la carte : on arrive debout, sur le sol, dégagé |
| `tests/banlieue.gd -- 0 à 3` | Médina, Guédiawaye, Pikine, Rufisque : passants, voitures, marche, course, vol, conduite |
| `tests/boutons.gd` | Chaque bouton de chaque page a un effet |
| `tests/circulation.gd`, `tests/voies.gd` | Circulation et voies dégagées du Plateau |
| `tests/sons.gd` | Chaque son demandé existe |

Exemple : `godot --headless --path . --fixed-fps 60 -s res://tests/banlieue.gd -- 2`

## 4.11 La région entière (version 0.2)

La région mesure 50 × 36 km, découpée en secteurs de 256 m dans un seul fichier, `game/assets/data/dakar.bin` (37 Mo). Le jeu ne lit que les secteurs voisins du joueur.

| Contenu | Nombre |
|---|--:|
| Bâtiments | environ 533 000 |
| Rues et chemins | 151 126 |
| Arbres | 333 765 |

- **Proche** : murs avec fenêtres et portes, trottoirs, voitures, passants. **Loin** : volumes simplifiés, pour voir la ville jusqu'à l'horizon en vol.
- **Hauteurs** : connues pour 60 % des bâtiments, estimées pour les autres.
- **Contradictions** : 292 bâtiments posés en travers d'une rue dans les données ont été retirés, la rue l'emporte.
- **Routes de circulation** : un réseau de 520 m est construit autour du joueur et suit ses déplacements.
- **Fabrication** : `tools/region/`, dans l'ordre `routes.py`, `lignes.py`, `objets.py`, `monuments.py`, `villes.py`, `assembler.py`, puis `game/tools/bake_tiles.gd`.

Les sections 4.8 et 4.9 décrivent la version 0.1, limitée au Plateau.
