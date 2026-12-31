# 1. Résultats de la recherche

Recherche menée le 31 décembre 2026. Chaque point indique d'où il vient. Trois niveaux de confiance :

- **Mesuré** : je l'ai calculé moi-même sur les données téléchargées.
- **Source** : lu dans un extrait de la source citée.
- **À vérifier** : une seule source, source secondaire, ou page que je n'ai pas pu ouvrir (le réseau de cet environnement bloque la plupart des sites ; j'ai travaillé sur les extraits du moteur de recherche).

## Ce qu'il faut retenir

1. **La densité compte plus que la taille.** Les critiques de GTA VI saluent d'abord un monde dense et réactif, pas une carte géante. DAKAR LIFE doit donc réussir un quartier vivant avant d'en ajouter un deuxième.
2. **Les clones de GTA faits avec l'IA échouent toujours aux mêmes endroits** : ville générique, chute des images par seconde quand le monde grandit, personnages mal animés, problèmes juridiques. Notre méthode est construite contre ces quatre échecs.
3. **Dakar est très bien cartographiée.** 318 896 bâtiments et 4 154 km de voies carrossables sont disponibles librement sur la presqu'île et ses environs.
4. **Le téléphone de référence existe** : le Samsung Galaxy A07 4G, cité comme l'Android le plus vendu au monde au premier trimestre 2026 et très présent en Afrique. Si le jeu tourne bien dessus, il touche le vrai public.
5. **Le nom « DAKAR LIFE » est risqué.** Un jeu Android appelé « Dakar City Life » existe déjà sur Google Play, avec l'identifiant `com.dakarlife.jeu`. Voir plus bas.

## 1.1 Tendances des mondes ouverts

| Constat | Conséquence pour DAKAR LIFE | Confiance |
|---|---|---|
| GTA VI est sorti fin 2026. Les tests parlent du monde le plus dense et dynamique du genre, de plus de 1 000 rencontres et de passants sans clones visibles ([Destructoid](https://www.destructoid.com/reviews/grand-theft-auto-6-review/), [Vice](https://www.vice.com/en/article/gta-6-review/), [Wccftech](https://wccftech.com/review/grand-theft-auto-vi-review-ps5pro/amp/)) | Investir dans les rencontres et la variété des passants plutôt que dans la surface | Source |
| Il est verrouillé à 30 images/s sur console ([Wccftech](https://wccftech.com/review/grand-theft-auto-vi-review-ps5pro/amp/)) | 30 images/s stables est un objectif honnête sur téléphone d'entrée de gamme | Source |
| Aucune IA générative confirmée dans les dialogues de GTA VI ; tout repose sur l'écriture et des systèmes scriptés | Écrire de vrais dialogues, avec des locuteurs wolof | Source |
| GTA V affiche une colline lointaine entière en un seul appel de dessin ([A. Courrèges](https://www.adriancourreges.com/blog/2015/11/02/gta-v-graphics-study/)) | Regrouper les quartiers lointains en maillages simplifiés | Source |
| 38 % des studios interrogés par Unity en 2026 déclarent faire des mondes ouverts ([Unity](https://unity.com/resources/gaming-report)) | Le genre est encombré : c'est l'identité dakaroise qui distingue le jeu | Source |

## 1.2 Jeux créés avec l'aide de l'IA

| Projet | Ce qui s'est passé | Leçon appliquée |
|---|---|---|
| **GT-Caliber**, Ziwen Xu ([récit sur X](https://x.com/ziwenxu_/status/2067317975992979476), [GTABoom](https://www.gtaboom.com/someone-is-trying-to-vibe-code-a-gta-6-clone-with-ai-agents-before-rockstar-ships-the-real-one-0838)) | Clone de GTA VI par agents IA. Los Angeles au lieu de la Floride, environ 1 image/s quand le monde a grandi, passage de Godot à Unreal en plein projet, premier PNJ « sans animations ». Démonté puis refait en jeu original pour raisons juridiques. | Géographie issue de données réelles, budget de performance vérifié à chaque étape, univers original dès le départ |
| **Vibe City** ([récit](https://www.aiformortals.co/blog/i-spent-100-hours-trying-to-remake-gta-6)) | 100 heures d'agents, environ 7 600 $ au total. Les agents validaient leur propre travail défectueux. | Aucune correction n'est validée sans capture d'écran avant/après |
| **San Francisco**, Harpreet Sahota ([récit](https://harpreetsahota.substack.com/p/grand-theft-gpu-san-silicon), [tutoriel](https://dev.to/harpreetsahota/build-a-gta-style-browser-game-with-claude-code-and-nexus-auto-2g0f)) | Ville réelle à partir d'OpenStreetMap. Trottoirs et marquages décalés, car chaque système devinait la largeur des rues. Un graphe routier unique a tout réglé. | Une seule source de vérité pour les rues : chaussée, trottoirs, circulation et piétons lisent le même graphe |
| **OpenCity** ([GitHub](https://github.com/Klemens-Wien/opencity)) | Prototype Godot 4.7 libre : marche, conduite, circulation, piétons. | Godot convient au genre. Projet étudié, aucun code repris |
| **Open World JAX** ([GitHub](https://github.com/kenclarkz/open-world-jax-)) | Jacksonville réelle dans Godot, chargée par tuiles de 500 m. | Le chargement par tuiles fonctionne ; 500 m est trop gros pour un téléphone, nous prenons 128 m |
| **Taipei Rush**, **The Great Taxi Assignment**, jeu de livraison de Leo ([liste](https://github.com/3d-printer-ad5m/awesome-ai-built-games)) | Petits jeux Three.js, une seule idée bien finie. | Un concept simple et terminé plaît plus qu'un clone inachevé |

## 1.3 Concurrence directe sur Dakar

| Jeu | Ce que c'est | Notre différence |
|---|---|---|
| **Dakar City Life** ([Google Play](https://play.google.com/store/apps/details?id=com.dakarlife.jeu), [site](https://dakarcitylife.com/)) | Simulation de vie en 3D, multijoueur, « monde ouvert inspiré » de Dakar. Plus de 5 000 téléchargements. | Vraies rues, vrai relief, histoire écrite |
| **Hyperhoods** ([page Dakar](https://hyperhoods.com/dakar)) | Jeu de navigateur générique sur OpenStreetMap, disponible pour beaucoup de villes. Conduite libre et police. | Ambiance, personnages et missions propres à Dakar |
| **Cross Dakar City**, **Da'karapid** ([Osiris](https://osiris.sn/Cross-Dakar-City-un-nouveau-jeu.html), [App Store](https://apps.apple.com/app/dakarapid/id1048670597)) | Petits jeux d'arcade sénégalais. | Autre genre |

> **Le nom.** « DAKAR LIFE » est très proche de « Dakar City Life », déjà publié sur la même boutique. Risques : confusion des joueurs, réclamation, refus de publication. Il faut décider **avant** toute publication : vérifier l'antériorité à l'OAPI, contacter l'éditeur ou choisir un nom distinctif. Le prototype garde DAKAR LIFE comme titre de travail.

## 1.4 Déplacement, conduite, caméra, interaction

- **Pieds qui glissent.** La cause est toujours la même : la vitesse de déplacement ne correspond pas à celle de l'animation ([Unreal Forums](https://forums.unrealengine.com/t/anything-i-can-do-to-stop-foot-sliding/94496)). La meilleure solution publiée adapte l'amplitude de la foulée à la vitesse ([SIGGRAPH 2021](https://history.siggraph.org/wp-content/uploads/2022/06/2021-Talks-Heuvel_The-Right-Foot-in-the-Wrong-Place.pdf)). **Règle retenue** : l'animation avance selon la distance réellement parcourue, et un test automatique mesure le glissement.
- **Conduite.** La documentation de Godot dit elle-même que son véhicule intégré n'est pas fait pour une physique réaliste ([doc](https://docs.godotengine.org/en/stable/classes/class_vehiclebody3d.html)). **Décision** : suspension maison à quatre rayons, avec adhérence réglable.
- **Caméra.** La référence est « 50 Camera Mistakes » de John Nesky ([GDC Vault](https://gdcvault.com/play/1020460/50-Camera)) : respecter l'intention du joueur, ne jamais traverser un mur, regarder un peu en avant en voiture.

## 1.5 Mobile

| Fait | Confiance |
|---|---|
| Galaxy A07 4G : Helio G99, Mali-G57 MC2, écran 720 × 1600, 4 à 8 Go de mémoire ([GSMArena](https://www.gsmarena.com/samsung_galaxy_a07-14066.php)) | Source |
| Au Sénégal, sur le trafic web de septembre 2026 : Samsung environ 34 %, Apple 23 %, Tecno 22 % ([StatCounter](https://gs.statcounter.com/vendor-market-share/mobile-tablet/senegal)) | Source, les pages divergent |
| Arm conseille de rester à quelques centaines d'appels de dessin par image ([Arm](https://developer.arm.com/community/arm-community-blogs/b/mobile-graphics-and-gaming-blog/posts/mali-performance-5-an-application-s-performance-responsibilities)) | Source ancienne |
| Budget d'entrée de gamme cité pour Mali-G52 : environ 250 appels et 250 000 triangles ([PerfGuard](https://getperfguard.com/tutorials/mobile-performance)) | À vérifier |
| L'occlusion culling aide surtout le moteur « Mobile » de Godot ; en espace ouvert, ce sont les niveaux de détail qui comptent ([doc Godot](https://docs.godotengine.org/en/stable/tutorials/3d/occlusion_culling.html)) | Source officielle |
| Google Play : 200 Mo pour le module de base, 1,5 Go par paquet de ressources, inscription à 25 $ ([Google](https://support.google.com/googleplay/android-developer/answer/9859372)) | Source officielle |
| La vérification des développeurs Android a démarré dans 4 pays en septembre 2026 et s'étend au monde en 2027 ([Android Developers](https://android-developers.googleblog.com/2026/06/android-developer-verification.html)) | Source officielle |

## 1.6 Droit

| Sujet | Situation | Action |
|---|---|---|
| **Cartes OpenStreetMap (ODbL)** | Un jeu dont la carte est transformée en maillages est généralement considéré comme une « œuvre produite » : il peut être commercial, à condition d'afficher l'attribution ([FAQ OSMF](https://osmfoundation.org/wiki/Licence_and_Legal_FAQ)) | Attribution dans le jeu ; scripts d'extraction conservés pour fournir la base dérivée si on nous la demande |
| **Monument de la Renaissance et œuvres récentes** | Pas de liberté de panorama commerciale au Sénégal : l'article 46 de la loi 2008-09 exclut l'usage commercial quand l'œuvre est le sujet principal ([Commons](https://commons.wikimedia.org/wiki/Commons:Copyright_rules_by_territory/Senegal)). Je n'ai pas pu lire le texte officiel. | Ne pas modéliser fidèlement le Monument sans accord. Consulter la SODAV avant la zone 4 |
| **Marques réelles** (banques, hôtels, véhicules) | Non libres | Enseignes et véhicules inventés |
| **Musique** | — | Bande-son originale uniquement |

## 1.7 Ce que je n'ai pas pu vérifier

- Géo Sénégal (`geosenegal.gouv.sn`) est inaccessible depuis cet environnement. À consulter depuis Dakar.
- Aucune photo de rue n'a pu être ouverte ici. Les façades du prototype sont donc des **interprétations**, pas des copies. Une séance de repérage photo à Dakar est la meilleure amélioration possible (voir le plan).
- Les performances annoncées sont calculées. Elles devront être mesurées sur un vrai téléphone.
