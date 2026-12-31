# 4. Moteur et architecture technique

## 4.1 Comparaison des moteurs

| Critère | **Godot 4.8** | Unity 6 | Unreal 5 | Three.js |
|---|---|---|---|---|
| Qualité visuelle sur téléphone milieu de gamme | Bonne | Très bonne | Très bonne, mais lourde | Moyenne |
| Android | Oui, 27,6 Mo mesurés pour le test | Oui | Oui, gros fichiers | Par le navigateur |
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
| Qualité | Trois niveaux, plus un réglage automatique selon la fluidité mesurée |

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
