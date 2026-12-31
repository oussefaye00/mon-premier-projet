# Extraction des données de Dakar

Ordre d'exécution, dans un dossier de travail vide (environ 1 Go) :

1. `overture_fetch.py transportation/segment buildings/building base/water base/land_use base/infrastructure places/place divisions/division_area` : rues, bâtiments, lieux (Overture Maps, version 2026-12-16).
2. `heights.py` : hauteur et présence des bâtiments (Google Open Buildings 2.5D, 2 m).
3. `terrain.py` : relief sans immeubles (Copernicus GLO-30).
4. `quality.py`, `districts.py` : contrôles et statistiques par commune.
5. `fig_overview.py`, `fig_plateau.py` : cartes des documents.

Dépendances : `numpy pandas pyarrow shapely pyproj rasterio scipy matplotlib pillow requests`.
Repère du jeu : origine 14.6694° N, 17.4318° O (Place de l'Indépendance), projection UTM 28N, 1 unité = 1 mètre.
