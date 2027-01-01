# 3. Document de conception du jeu (GDD)

> Document de la version 0.1. Depuis la version 0.2, le jeu est un monde ouvert sans histoire ni missions.

**Titre de travail : DAKAR LIFE.** Un jeu mobile nommé « Dakar City Life » existe déjà sur Google Play. Le nom devra être tranché avant toute publication (voir [budget](06-budget.md)).

## 3.1 L'idée en une phrase

Tu arrives à Dakar par le premier train, avec un sac, 5 000 FCFA et l'adresse d'un oncle taximan qui ne répond plus. Pour laver son honneur, tu vas devoir gagner la confiance de la ville, quartier par quartier.

## 3.2 Les cinq piliers

1. **La vraie ville.** Les rues sont celles de Dakar. Un joueur dakarois doit pouvoir rentrer chez lui sans regarder la carte.
2. **La confiance avant l'argent.** On progresse grâce aux gens. L'argent aide, la parole tenue ouvre les portes.
3. **Zéro arme.** La tension vient du temps, de l'argent, des choix et de la route. Le jeu reste accessible à toute la famille.
4. **Le quotidien est un jeu.** Livrer un café Touba, marchander, conduire un taxi, retrouver une pièce perdue : chaque geste a une règle, un risque et une récompense.
5. **Tout ce qui est affiché fonctionne.** Pas de porte qui promet, pas de bouton mort, pas de foule décorative.

## 3.3 L'histoire : « Le carnet »

La tontine (*natt*) des femmes du quartier a disparu : l'argent et le carnet où chaque versement était noté. Tonton Ibou, taximan respecté, transportait la trésorière ce jour-là. Depuis trois jours, il ne répond plus. Le quartier murmure.

Les pages du carnet ont été dispersées. Chacune est chez quelqu'un, dans un quartier différent, et chacune raconte une dette, un service ou un secret. Les retrouver, c'est reconstituer la vérité.

Le carnet est aussi l'outil du joueur : journal des missions, carte, et collection de pages.

| Personnage | Rôle |
|---|---|
| **Le héros** | Prénom et tenues au choix du joueur. Un seul corps, masculin, dans le prototype ; une héroïne est prévue ensuite |
| **Tonton Ibou** | L'oncle taximan disparu |
| **Tata Coumba** | Vend du café Touba devant la Gare, membre de la tontine |
| **Vieux Sarr** | Ancien cheminot, gardien à la Place de l'Indépendance, voit tout |
| **Sokhna** | Étudiante en architecture, photographie les vieux immeubles avant leur démolition |
| **Maïmouna** | Couturière près de Sandaga, détient la première page |
| **Pape** | Apprenti de car rapide, connaît toutes les lignes |

Tous les personnages sont inventés. Une histoire, un chapitre par quartier : le Plateau d'abord, puis la Médina, la Corniche, Ouakam, Ngor, Yoff, les Parcelles, et enfin Pikine et Guédiawaye, où se trouve la vérité.

## 3.4 La boucle de jeu

```
Rencontrer quelqu'un → rendre service → gagner argent + confiance + expérience
        ↑                                              ↓
Nouveau lieu, nouvelle page ← débloquer (véhicule, tenue, prix, quartier)
```

- **Une minute** : traverser, saluer, éviter une voiture, prendre un client.
- **Dix minutes** : une mission complète, ou trois petites courses.
- **Une heure** : une page du carnet et un nouvel endroit.

## 3.5 Les systèmes

**Énergie et santé.** L'énergie baisse en courant et avec les heures. On la remonte en mangeant, en buvant et en dormant. À zéro, on ne court plus. La santé baisse en cas de chute ou de choc. À zéro, on se réveille au poste de santé, avec des frais.

**Argent.** En FCFA. Prix de départ, à ajuster avec toi :

| Article | Prix en jeu | Origine |
|---|--:|---|
| Café Touba | 100 F | [Dakaractu : 50 ou 100 F](https://www.dakaractu.com/Marche-Colobane-Les-secrets-de-fabrication-du-cafe-Touba-en-plusieurs-etapes_a217286.html) |
| Sachet de bissap | 100 F | À valider |
| Thiéboudienne en gargote | 1 000 F | À valider |
| Course de taxi au Plateau | 1 000 à 2 500 F, se négocie | À valider |

**Confiance.** Une jauge par personnage important, plus un niveau de réputation général (dans le prototype ; une jauge par quartier viendra avec le deuxième quartier) : *Inconnu*, *Visage connu*, *Personne de parole*, *Enfant du quartier*. Elle monte avec les services rendus et les politesses, elle baisse avec les accidents, les retards et les promesses non tenues. Elle change les prix, les dialogues et les missions proposées.

**Progression.** Quatre compétences qui montent quand on les pratique : *Marche* (endurance), *Volant* (adhérence, pourboires), *Tchatche* (marchandage), *Débrouille* (nombre d'objets portés, récompenses).

**Dialogues.** Choix réels avec conséquences. Saluer d'abord compte : au Sénégal, on ne demande rien sans avoir salué. Les phrases en wolof sont courtes, traduites, et devront être relues par toi ou un locuteur natif.

**Véhicules.** Le taxi d'Ibou, puis une moto et une petite voiture en location. Cars rapides, minibus et bus circulent, mais ne se conduisent pas encore. Conduite avec accélération, frein, frein à main, marche arrière, klaxon, caméra extérieure et intérieure, rétroviseurs.

**Ville vivante.** Circulation qui respecte les sens uniques et les priorités, passants qui marchent, s'arrêtent et réagissent, marchés, boutiques avec horaires, conversations à la volée. Événements calmes : portefeuille perdu à rendre, touriste égaré, panier à porter, averse. Prévus plus tard : panne de voiture, coupure de courant.

**Temps.** Une journée dure 48 minutes. Le soleil suit la vraie latitude de Dakar. Météo : ciel clair, brume d'harmattan, nuages, pluie en saison.

**Sauvegarde.** Automatique à chaque étape de mission et en dormant, plus manuelle dans le menu.

## 3.6 Interface

- **Menu principal** : Nouvelle partie, Continuer, Paramètres, Crédits et sources, Quitter (Android seulement).
- **En jeu** : mini-carte, énergie, santé, argent, heure, objectif avec distance, bouton d'action qui change selon le contexte.
- **Carnet** : missions, carte complète avec position et lieux, sac, tenues, relations.
- **Tactile** : joystick à gauche, regard à droite, gros boutons sous le pouce. Pédales au volant. Taille réglable.
- **Identité** : jaune, bleu, blanc et rouge des cars rapides peints à la main, sans copier un véhicule existant.

## 3.7 Son

Musique originale : kora et percussions de synthèse, tempo selon l'heure et la situation. Sons de rue par lieu : port, marché, Place, bord de mer. Aucun morceau protégé. L'appel à la prière ne sera pas imité par synthèse : s'il est présent un jour, ce sera un vrai enregistrement, avec accord.

## 3.8 Limites volontaires

- Pas d'armes, pas de vol de voiture, pas de drogue.
- Pas de personne réelle, pas de marque réelle, pas de parti ni de confrérie nommés comme acteurs de l'histoire.
- Palais présidentiel, camps militaires : visibles de loin, jamais accessibles.
- **Monument de la Renaissance** : œuvre récente et protégée. Pas de copie fidèle sans autorisation de l'ayant droit.

## 3.9 Contenu du prototype (première version jouable)

| Élément | Contenu |
|---|---|
| Zone | Plateau, 1,4 × 1,4 km, tracé réel |
| Mission 1 | **Le train du matin** : sortir de la Gare, rencontrer Tata Coumba, porter le thermos au Vieux Sarr |
| Mission 2 | **Les clés du taxi** : obtenir les clés auprès de Pape, retrouver le taxi de l'oncle, prendre Sokhna devant l'Hôtel de Ville et la conduire à la Cathédrale sans la secouer |
| Mission 3 | **La page déchirée** : interroger les vendeurs de Kermel, trouver l'atelier de Maïmouna face à Sandaga, et choisir : payer 25 000 F, demander trois jours de délai, ou marchander si l'on a assez de réputation |
| Mission secondaire | **Quarante-deux et huit** : photographier huit lieux pour Sokhna, notés selon le cadrage et la lumière |
| Activités | Courses de taxi avec jauge de confort, livraisons de café qui refroidit, événements de rue, location d'une moto ou d'une voiture |
| Lieux où l'on entre | Chambre, gargote, atelier, boutique, halle de Kermel |
| Systèmes | Marche, course, saut, conduite, circulation, passants, dialogues, argent, confiance, sac, tenues, sauvegarde, jour/nuit, météo, carte |
