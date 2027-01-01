class_name Wardrobe
extends RefCounted
## Tenues et couleurs. Tissus : 0 jersey, 1 jean, 2 wax « disques », 3 wax « feuillage », 4 losanges, 5 bazin, 6 rayures, 7 carreaux, 9 dentelle.


static func c(h: String) -> Color:
	return Color(h)


const HERO := {skin = Color("553a29"), hair = Color("120f0d"), beard = 0.42}

## La garde-robe du joueur : corps (maillage), couleurs.
static var OUTFITS := {
	jean = {name = "Tee-shirt et jean", body = "hero_jean", look = {top1 = c("e9e4d6"), top2 = c("22386b"), bot1 = c("3d5578"), bot2 = c("22324a"), shoe = c("dedad0"), patterns = Vector3(0, 1, 0), embroidery = 0.0}},
	wax = {name = "Chemisette en wax", body = "hero_chemisette", look = {top1 = c("d9952a"), top2 = c("1c2340"), bot1 = c("2a2a2c"), bot2 = c("151517"), shoe = c("2a2a2c"), patterns = Vector3(2, 0, 0), embroidery = 0.0}},
	sport = {name = "Tenue de sport", body = "hero_sport", look = {top1 = c("f2efe6"), top2 = c("1f7a52"), bot1 = c("1f7a52"), bot2 = c("16573b"), shoe = c("d8472f"), patterns = Vector3(6, 0, 0), embroidery = 0.0}},
	caftan = {name = "Caftan de travail", body = "hero_caftan", look = {top1 = c("2f5f9e"), top2 = c("cfdcea"), bot1 = c("2f5f9e"), bot2 = c("22386b"), shoe = c("3a2a20"), patterns = Vector3(5, 5, 0), embroidery = 1.0}},
	boubou = {name = "Grand boubou en bazin", body = "hero_boubou", look = {top1 = c("e8e2d0"), top2 = c("b88a2c"), bot1 = c("e8e2d0"), bot2 = c("b88a2c"), shoe = c("e6e3dc"), patterns = Vector3(5, 5, 0), embroidery = 1.0}},
}


static func hero_look(id: String) -> Dictionary:
	var l: Dictionary = OUTFITS[id].look.duplicate()
	l.merge(HERO)
	return l
