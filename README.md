# DAKAR LIFE

Monde ouvert dans Dakar et sa banlieue, construit à partir de données géographiques réelles. Titre de travail.

**État : version 0.2.** Toute la région est là, du Plateau à Rufisque et Diamniadio. Pas d'histoire ni de missions : on visite librement, à pied, en véhicule, en BRT, en TER ou en volant.

| | |
|---|---|
| ![Vue du ciel](docs/images/v2-ciel.jpg) | ![Une rue](docs/images/v2-rue.jpg) |
| ![Un monument](docs/images/v2-monument.jpg) | ![La nuit](docs/images/v2-nuit.jpg) |

Images prises dans le jeu. Le tracé des rues et l'emprise des bâtiments viennent de données ouvertes ; **les façades sont des interprétations**.

## Ce qu'on peut faire

- **Visiter** : 234 lieux au choix sur la carte, et toutes les rues entre eux.
- **Voler**, sans jamais mourir : monter, descendre, trois vitesses.
- **Marcher, courir, sprinter**, conduire un taxi, une petite voiture ou une moto.
- **Prendre le BRT et le TER** aux stations.
- **Régler** l'heure, la météo, la foule, la circulation et la qualité d'image.

## Ce qui n'est pas fait

- Aucun essai sur un vrai téléphone : la fluidité reste à mesurer.
- Aucune photo de rue n'a servi : enseignes, couleurs et portes sont inventées.
- Le Plateau (1,4 × 1,4 km) est plus détaillé que le reste de la région.
- Le Monument de la Renaissance est une œuvre protégée : il faut un accord avant une sortie commerciale.

## Jouer

| Version | Comment l'obtenir |
|---|---|
| Android | `tools/livraison/exporter.sh android` crée `out/dakar-life-0.2.0.apk` |
| Navigateur | `tools/livraison/exporter.sh web` crée le dossier `out/web`, à publier tel quel |
| Ordinateur | Ouvrir le dossier `game/` avec [Godot 4.8](https://godotengine.org) |

L'application porte une signature d'essai ; une vraie clé sera nécessaire pour la publier sur Google Play.

## Documents

| Document | Contenu |
|---|---|
| [Architecture](docs/04-architecture.md) | Choix du moteur, la région, budgets, essais |
| [Audit et proposition d'architecture](docs/07-audit-et-architecture.md) | État du projet, choix du moteur, étapes à valider |
| [Références géographiques](docs/02-references-geographiques.md) | Données et fiabilité |
| [Licences](docs/LICENCES.md) | Attributions obligatoires |
| [Recherche](docs/01-recherche.md), [conception](docs/03-gdd.md), [plan](docs/05-plan.md), [coûts](docs/06-budget.md) | Études de la version 0.1, avec l'histoire, abandonnée depuis |
