# DAKAR LIFE

RPG en monde ouvert dans un Dakar construit à partir de données géographiques réelles. Titre de travail.

**État : prototype jouable 0.1.** Un quartier est construit, le Plateau, sur 1,4 × 1,4 km. Le premier chapitre se joue du début à la fin.

| | |
|---|---|
| ![Tata Coumba, devant la gare](docs/images/jeu-tata-coumba.jpg) | ![Le marché Sandaga](docs/images/jeu-sandaga.jpg) |
| ![Au volant du taxi](docs/images/jeu-conduite.jpg) | ![Le Plateau la nuit](docs/images/jeu-nuit.jpg) |
| ![La gare de Dakar](docs/images/jeu-gare.jpg) | ![La carte du jeu](docs/images/jeu-carte.jpg) |

Images prises dans le jeu. Les rues et l'emprise des bâtiments sont réelles ; les façades sont des interprétations.

## Ce qu'on peut faire

- **L'histoire** : trois missions, de l'arrivée en gare à la première page du carnet, avec un vrai choix à la fin.
- **La ville** : marcher, courir, sauter, entrer dans cinq lieux, saluer les passants, faire les courses, changer de tenue.
- **La conduite** : taxi, moto et petite voiture, vue extérieure ou intérieure, au milieu de véhicules qui roulent vraiment.
- **Gagner sa vie** : livraisons de café, clients du taxi, photos des monuments, services rendus dans la rue.
- **Le reste** : carte avec itinéraire, sac, relations, sauvegarde, jour et nuit, météo, commandes tactiles.

## Ce qui n'est pas encore fait

- Aucun essai sur un vrai téléphone : la fluidité reste à mesurer.
- Une seule zone sur les huit prévues, et un seul corps jouable, masculin.
- Les cars rapides, minibus et bus circulent mais ne se conduisent pas.
- Le wolof, les prix et les habitudes du quotidien doivent être relus par un Dakarois.

## Jouer

| Version | Comment l'obtenir |
|---|---|
| Android | `tools/livraison/exporter.sh android` crée `out/dakar-life-0.1.0.apk` (136 Mo) |
| Navigateur | `tools/livraison/exporter.sh web` crée le dossier `out/web`, à publier tel quel |
| Ordinateur | Ouvrir le dossier `game/` avec [Godot 4.8](https://godotengine.org) |

Ces fichiers ne sont pas dans le dépôt : GitHub refuse les fichiers de plus de 100 Mo. L'application porte une signature d'essai ; une vraie clé sera nécessaire pour la publier sur Google Play.

## Documents

| Document | Contenu |
|---|---|
| [1. Recherche](docs/01-recherche.md) | Marché, jeux créés avec l'IA, techniques, droit |
| [2. Références géographiques](docs/02-references-geographiques.md) | Données, fiabilité, première zone, repérage photo |
| [3. Conception du jeu](docs/03-gdd.md) | Histoire, systèmes, interface |
| [4. Architecture](docs/04-architecture.md) | Choix du moteur, budgets, mesures, essais |
| [5. Plan](docs/05-plan.md) | Dix phases, leurs critères et leur état |
| [6. Coûts](docs/06-budget.md) | Publication, ressources, services |
| [Licences](docs/LICENCES.md) | Attributions obligatoires |
