class_name Wardrobe
extends RefCounted
## Tenues et couleurs. Tissus : 0 jersey, 1 jean, 2 wax « disques », 3 wax « feuillage », 4 losanges, 5 bazin, 6 rayures, 7 carreaux, 9 dentelle.


static func c(h: String) -> Color:
	return Color(h)


## Les personnages de l'histoire.
static var CAST := {
	ibou = {skin = c("4f3122"), hair = c("8d8982"), beard = 0.55, top1 = c("c9b487"), top2 = c("6d4a32"), bot1 = c("4b4238"), bot2 = c("2d2822"), head1 = c("efe9dc"), head2 = c("c96a2a"), shoe = c("3a2a20"), patterns = Vector3(7, 0, 5)},
	coumba = {skin = c("5d3b29"), hair = c("14110f"), top1 = c("1c7a86"), top2 = c("e3b52b"), head1 = c("e3b52b"), head2 = c("1c7a86"), shoe = c("c9a36a"), patterns = Vector3(3, 0, 3), embroidery = 0.0},
	sarr = {skin = c("42281c"), hair = c("d9d5cc"), beard = 1.0, top1 = c("dfe6ee"), top2 = c("8fa9c4"), bot1 = c("dfe6ee"), bot2 = c("8fa9c4"), head1 = c("f4f1e8"), head2 = c("9cb4cc"), shoe = c("e6e3dc"), patterns = Vector3(5, 5, 5), embroidery = 1.0},
	sokhna = {skin = c("6b4631"), hair = c("0d0b0a"), top1 = c("d8472f"), top2 = c("f2efe6"), bot1 = c("2b3f60"), bot2 = c("1a2740"), head1 = c("d8472f"), shoe = c("f0eee8"), patterns = Vector3(0, 1, 0)},
	maimouna = {skin = c("4f3122"), hair = c("0d0b0a"), top1 = c("7a1f3d"), top2 = c("f0d9a0"), head1 = c("7a1f3d"), head2 = c("f0d9a0"), shoe = c("c9a36a"), patterns = Vector3(4, 0, 4)},
	pape = {skin = c("362017"), hair = c("0d0b0a"), beard = 0.18, top1 = c("e3b52b"), top2 = c("1f7a52"), bot1 = c("55708f"), bot2 = c("2d3d52"), head1 = c("26282c"), head2 = c("26282c"), shoe = c("9c2532"), patterns = Vector3(6, 1, 0)},
}

const HERO := {skin = Color("4f3122"), hair = Color("0f0c0a"), beard = 0.28}

## La garde-robe du joueur : corps (maillage), couleurs, prix, effet sur la première impression.
static var OUTFITS := {
	jean = {name = "Tee-shirt et jean", body = "hero_jean", price = 0, flair = 0, look = {top1 = c("e9e4d6"), top2 = c("22386b"), bot1 = c("3d5578"), bot2 = c("22324a"), shoe = c("dedad0"), patterns = Vector3(0, 1, 0), embroidery = 0.0}},
	wax = {name = "Chemisette en wax", body = "hero_chemisette", price = 9000, flair = 1, look = {top1 = c("d9952a"), top2 = c("1c2340"), bot1 = c("2a2a2c"), bot2 = c("151517"), shoe = c("2a2a2c"), patterns = Vector3(2, 0, 0), embroidery = 0.0}},
	sport = {name = "Tenue de sport", body = "hero_sport", price = 7500, flair = 0, look = {top1 = c("f2efe6"), top2 = c("1f7a52"), bot1 = c("1f7a52"), bot2 = c("16573b"), shoe = c("d8472f"), patterns = Vector3(6, 0, 0), embroidery = 0.0}},
	caftan = {name = "Caftan de travail", body = "hero_caftan", price = 16000, flair = 2, look = {top1 = c("2f5f9e"), top2 = c("cfdcea"), bot1 = c("2f5f9e"), bot2 = c("22386b"), shoe = c("3a2a20"), patterns = Vector3(5, 5, 0), embroidery = 1.0}},
	boubou = {name = "Grand boubou en bazin", body = "hero_boubou", price = 42000, flair = 3, look = {top1 = c("e8e2d0"), top2 = c("b88a2c"), bot1 = c("e8e2d0"), bot2 = c("b88a2c"), shoe = c("e6e3dc"), patterns = Vector3(5, 5, 0), embroidery = 1.0}},
}


static func hero_look(id: String) -> Dictionary:
	var l: Dictionary = OUTFITS[id].look.duplicate()
	l.merge(HERO)
	return l
