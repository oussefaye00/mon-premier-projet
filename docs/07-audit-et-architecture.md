# 7. Audit et proposition d'architecture

> **À valider avant toute création.** Rien du jeu n'a été modifié, remplacé ou supprimé pour écrire ce document.

## 7.1 Audit

### Ce que contient le projet

| Élément | État constaté |
|---|---|
| Moteur | **Godot 4.8**, environ 11 200 lignes de scripts. **Aucun fichier Unity**, C#, FBX, GLB ou Blender |
| Carte | `game/assets/data/dakar.bin`, 37 Mo, format propre au projet (`DKR1`) |
| Étendue | 50 × 36 km, 10 393 secteurs non vides de 256 m |
| Contenu | 532 875 bâtiments, 151 126 tronçons de rues, 333 617 arbres, relief à 16 m |
| Plateau détaillé | 1,4 × 1,4 km, 121 dalles de 128 m à trois niveaux de détail |
| Véhicules | 11 modèles originaux sans marque, dont taxi, berline, SUV, car rapide, bus et motos. **3 se conduisent** (taxi, compacte, moto) |
| Personnages | Héros avec 5 tenues, passants, marche, course, sprint, saut |
| Déjà en place | Chargement autour du joueur, circulation, passants, BRT, TER, vol, jour et nuit, commandes tactiles, 3 niveaux de qualité |

« La carte » désigne ici la seule présente dans le projet, construite avec des données ouvertes. Si tu possèdes un autre fichier de carte, il n'est pas dans le projet : il faut l'envoyer.

### Le format de la carte

`dakar.bin` se lit sans Godot ; c'est vérifié avec un lecteur indépendant. C'est un en-tête JSON compressé, suivi de blocs compressés d'entiers 32 bits, un par secteur. Un lecteur C# peut donc le charger **sans conversion et sans perte**.

| Repère | Aujourd'hui (Godot) | Dans Unity |
|---|---|---|
| Origine | Place de l'Indépendance, 14,6694° N, 17,4318° O | La même |
| Axes | x est, y haut, **−z nord** | x est, y haut, **+z nord** |
| Conversion | | z changé de signe, sens des triangles inversé |
| Unité | mètre | mètre |

### Les six quartiers, mesurés

| Quartier | Surface | Bâtiments | Rues | Secteurs |
|---|--:|--:|--:|--:|
| Dakar-Plateau | 6,4 km² | 4 502 | 116 km | 85 |
| Médina | 2,3 km² | 6 266 | 67 km | 50 |
| Ouakam | 7,7 km² | 9 680 | 152 km | 111 |
| Grand Yoff | 6,2 km² | 12 615 | 198 km | 110 |
| Parcelles Assainies (commune) | 6,5 km² | 13 208 | 128 km | 76 |
| Almadies (arrondissement) | 48,4 km² | 38 756 | 643 km | 458 |

Dans les données, « Almadies » est un arrondissement qui **contient** Ouakam, entre autres. Il faudra choisir la limite du quartier jouable.

### Les monuments, sans embellir

| Monument | Ce qui existe | Modèle 3D trouvé ailleurs |
|---|---|---|
| Palais de la République | Interprétation simplifiée | Aucun trouvé |
| Monument de la Renaissance | **1 112 triangles, silhouette très sommaire : à refaire** | Trois pistes ci-dessous. Œuvre protégée, accord nécessaire |
| Grande Mosquée | Interprétation, 5 746 triangles | Aucun trouvé |
| Massalikoul Djinane | Interprétation, 13 608 triangles | [CGTrader, 18 $](https://cgtrader.com/3d-print-models/miniatures/architecture/massalikoul-djinane-mosque-dakar), licence sans redevance, prévu pour l'impression 3D. Fidélité et poids à contrôler avant achat |
| Gare de Dakar | Interprétation, emprise réelle | Aucun trouvé |
| Place de l'Indépendance | Tracé réel, façades interprétées | Aucun trouvé |

### Modèles de Dakar trouvés sur Sketchfab

Licence lue sur chaque fiche le 1er janvier 2027. **Rien n'a été téléchargé**, et les aperçus n'ont pas pu être vus d'ici : la ressemblance reste à juger.

| Modèle | Auteur | Triangles | Licence | Avis |
|---|---|--:|---|---|
| [Monument de la Renaissance](https://sketchfab.com/3d-models/monument-renaissance-africaine-dakar-c22a9b6705ea4f71989a4ce879a271d2) | gamehubgamehubsenegal | 2 385 564 | CC Attribution | À alléger environ 80 fois |
| [Statue de la Renaissance](https://sketchfab.com/3d-models/statut-de-la-rennaissance-senegal-e7bb88baecbd4f0d9975d949fba5c505) | dobidomb | 682 263 | CC Attribution | À alléger environ 20 fois |
| [African Renaissance Monument Statue](https://sketchfab.com/3d-models/african-renaissance-monument-statue-18cca2596b194a18b6bd7d62d20cf03f) | arshad irfan | 552 931 | Standard (payant) | En réserve |
| [Massalikoul Djinane](https://sketchfab.com/3d-models/massalikoul-djinane-dakar-cea67afa3c6443d282ad2551c8c7cade) | JK3Dstudios | 637 620 | Aucune affichée | Inutilisable sans accord |
| [Car rapide](https://sketchfab.com/3d-models/car-rapide-68e660b63471458885fe4fca26615757) | gamehubgamehubsenegal | 23 222 | CC Attribution | **Poids idéal** |
| [Car rapide (jouet)](https://sketchfab.com/3d-models/car-rapide-3744c62bd5a04b2d94c10cc413bf7f08) | armand_81 | 73 198 | CC Attribution | Jouet numérisé |
| [Car rapide Senegal](https://sketchfab.com/3d-models/car-rapide-senegal-8a9c951ee4064f8bb36bf5285903d04b) | Muhammad-ngom | 428 220 | CC Attribution | À alléger |
| [Taxi sénégalais](https://sketchfab.com/3d-models/taxi-senegal-abb486478e344e59932ee2607c8a5224) | gamehubgamehubsenegal | 19 280 | CC Attribution | **Poids idéal** |
| [Maison des Esclaves](https://sketchfab.com/3d-models/house-of-slaves-ile-de-goree-senegal-e9380cc81f77454c98a7bef4f1f9afb6) | Zamani Project-UCT | 2 520 260 | Aucune affichée | Relevé laser réel, accord à demander |

- **CC Attribution** : usage permis, même commercial, en citant l'auteur. Il faut vérifier que l'auteur est bien le créateur du modèle.
- Cette licence couvre le **modèle**, pas le monument : l'accord pour la statue de la Renaissance reste nécessaire.
- Le téléchargement demande un compte Sketchfab. C'est à toi de le faire, puis de m'envoyer les fichiers.
- Aucun résultat pour le Palais, la Grande Mosquée et la gare.

### Problèmes techniques

1. **Aucun essai sur un vrai téléphone.** Les 30 images par seconde ne sont pas prouvées, quel que soit le moteur.
2. **Trop de triangles** au niveau Équilibré : de 240 000 à 670 000 selon le lieu, pour un budget de 250 000. Ouakam et la Corniche sont les pires.
3. **Façades répétitives** et sans photo réelle ; **aucune villa** reconnaissable.
4. **Le Monument de la Renaissance** n'est pas au niveau demandé.
5. **Quartiers non indépendants** : le jeu charge des secteurs autour du joueur, sans notion de quartier.
6. **Fichiers trop longs** : `region.gd`, `game.gd` et `crowd.gd` dépassent 1 000 lignes ; `game.gd` connaît presque tous les autres modules.

## 7.2 Unity ou Godot

Changer de moteur garde la carte, les textures, les sons et les modèles, après export. Il faut en revanche **réécrire tous les scripts et tous les shaders**, et l'on perd temporairement ce qui marche déjà.

| | Rester sur Godot | Passer à Unity 6 (URP) |
|---|---|---|
| Carte et monuments | Déjà en place | Lecteur C# à écrire |
| Conduite, circulation, passants, interface | Déjà en place | À réécrire |
| Magasin de modèles et d'outils | Plus petit | **Beaucoup plus grand** |
| Ce qu'il te faut | Un téléphone | **Un ordinateur avec Unity et un compte** |
| Essais faits par Claude | Possibles | **Impossibles aujourd'hui** : Unity n'est pas installé ici et demande ta connexion. La licence Personal s'active en se connectant au [Unity Hub](https://docs.unity3d.com/Manual/ManagingYourUnityLicense.html), pas par [activation manuelle](https://docs.unity3d.com/Manual/ManualActivationCmdWin.html) |
| Prix | Gratuit | Gratuit sous [200 000 $ sur douze mois](https://unity.com/legal/editor-terms-of-service/software) |

**Recommandation : rester sur Godot**, sauf si tu as un ordinateur et tiens à travailler toi-même dans Unity. Sans ordinateur, tu ne pourrais ni ouvrir ni essayer le projet Unity, et le code livré ne serait pas vérifié.

Chaque outil demandé a son équivalent :

| Demandé (Unity) | Dans Godot | Aujourd'hui |
|---|---|---|
| LOD | Niveaux de détail par dalle | Fait |
| GPU Instancing | MultiMesh | Fait |
| Texture Atlases | Planches de matières | Fait |
| Addressables | Chargement en arrière-plan, paquets par quartier | Paquets à faire |
| Object Pooling | Listes réutilisées de passants et de voitures | Fait |
| Occlusion Culling | Occluseurs | À faire |
| Éclairage pré-calculé | Carte de lumière du Plateau, ombrage dans les matières | Partiel |
| Physique simplifiée au loin | Collisions à moins de 90 m | Fait |

## 7.3 Architecture proposée

Les modules sont les mêmes dans les deux moteurs. Un module ne connaît que ceux situés **au-dessus** de lui et prévient les autres par des événements.

| Couche | Module | Rôle |
|---|---|---|
| 1. Socle | `Core` | Événements, réglages, sauvegarde, réserves d'objets |
| 2. Carte | `MapData` | Lecture de `dakar.bin` : secteurs, rues, relief. Aucun affichage |
| 3. Monde | `Districts` | Liste des quartiers, chargement et déchargement |
| | `WorldBuild` | Sols, bâtiments, villas, arbres, niveaux de détail |
| | `Landmarks` | Monuments : position réelle, modèle, source, licence |
| 4. Vivant | `Vehicles` | Fiche par véhicule, roues, direction, suspension |
| | `Characters` | Héros, animations, entrée et sortie de véhicule |
| | `Traffic`, `Crowd` | Circulation et passants |
| 5. Joueur | `Camera`, `Input`, `UI` | Caméras, tactile, interface |
| 6. Jeu | `Gameplay` | Règles RP et stationnement, à définir avec toi |

Dans Unity, chaque module serait un dossier avec son propre *Assembly Definition*, pour que le compilateur refuse une dépendance interdite.

### Les quartiers

- **Un quartier est une liste de secteurs de 256 m.** Chaque secteur appartient à un seul quartier : pas de doublon ni de trou aux frontières.
- Le quartier chargé apporte ses monuments, ses façades et ses ambiances. Autour du joueur, seuls les secteurs proches sont fabriqués en détail.
- Le quartier suivant se prépare à 500 m de sa limite ; un quartier se décharge à 800 m. L'écart évite les allers-retours.
- Hors des six quartiers, la carte reste présente en version simple. Rien n'est coupé.

### Deux limites à connaître

- **Éclairage et occlusion pré-calculés** demandent un décor fixe connu d'avance. Ils conviennent aux monuments et aux dalles fabriquées, pas aux bâtiments générés en jeu. Pour ceux-ci : ombrage inclus dans les sommets et façades éloignées simplifiées.
- **Almadies entier** compte 458 secteurs : il ne sera jamais chargé en détail d'un coup.

### Ajouter un modèle (voiture, monument, villa)

Format conseillé : **GLB** (ou FBX), en mètres, roues séparées pour une voiture. Chaque modèle a une fiche : source, auteur, licence, triangles, textures. **Sans licence claire, il n'entre pas dans le jeu.**

| Type | De près | Moyen | Loin |
|---|--:|--:|--:|
| Voiture du joueur | 25 000 triangles | 6 000 | 800 |
| Voiture de circulation | 6 000 | 1 500 | 300 |
| Monument | 30 000 | 8 000 | 1 000 |
| Villa | 5 000 | 1 200 | 100 |

Un modèle de marque réelle (logo, nom) demande l'accord du constructeur : on retire les logos.

### Budget pour un Android milieu de gamme

30 images par seconde, 250 appels de dessin, 250 000 triangles, 900 Mo de mémoire, application sous 200 Mo.

## 7.4 Étapes, une à la fois

| Étape | Contenu | Comment tu la testes | Validée si |
|---|---|---|---|
| **A. Mesure** | Compteur de fluidité et de mémoire à l'écran | Jouer 10 minutes dans trois lieux, envoyer une capture | On connaît les vrais chiffres |
| **B. Quartiers** | Médina puis Plateau chargés et déchargés à part | Passer la limite à pied, en voiture, en volant | Pas de trou ni d'arrêt visible, la mémoire redescend |
| **C. Monuments** | Un monument complet d'abord, d'après des photos dont on a les droits | Comparer image et photo | Tu le reconnais sans légende |
| **D. Véhicules** | Une voiture à toi, intégrée de bout en bout | Conduire, freiner, se garer | Roues, direction, suspension et collisions correctes |
| **E. Villas et façades** | Un pâté de villas aux Almadies | Marcher autour | Pas deux villas identiques côte à côte |
| **F. Personnage** | Monter et descendre de voiture avec animation | Entrer des deux côtés | Aucun passage à travers la portière |
| **G. Optimisation** | Ouakam et la Corniche dans le budget | Refaire l'étape A | 30 images par seconde stables |
| **H. Règles RP** | Stationnement, garage, métiers | À définir avec toi | |

On ne passe à l'étape suivante qu'après ton accord.

## 7.5 Décisions attendues

1. **Moteur** : Godot (recommandé) ou Unity, et as-tu un ordinateur ?
2. **Premier monument** à refaire, et photos que tu as prises toi-même.
3. **Modèles** que tu veux fournir, avec leur lien ou leur licence.
4. **Orientation** : jeu de conduite et de stationnement RP, ou RPG à pied avec des voitures ?
5. **Téléphone** de référence : le modèle exact.
