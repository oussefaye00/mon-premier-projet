class_name Goods
extends RefCounted
## Objets du sac. Les prix « à valider » sont signalés dans docs/03-gdd.md.

const LIST := {
	cafe = {name = "Café Touba", icon = "coffee", price = 100, energy = 0.14, health = 0.0, text = "Poivré, brûlant, dans un petit gobelet."},
	bissap = {name = "Bissap frais", icon = "water_drop", price = 100, energy = 0.09, health = 0.03, text = "Fleurs d'hibiscus, sucre et menthe."},
	eau = {name = "Sachet d'eau", icon = "water_drop", price = 50, energy = 0.05, health = 0.02, text = "On mord dans le coin et on boit."},
	mangue = {name = "Mangue", icon = "nutrition", price = 150, energy = 0.10, health = 0.06, text = "Sucrée, il en reste toujours entre les dents."},
	orange = {name = "Oranges pelées", icon = "nutrition", price = 100, energy = 0.07, health = 0.04, text = "Trois oranges prêtes à presser dans la bouche."},
	biscuit = {name = "Biscuits", icon = "restaurant", price = 100, energy = 0.08, health = 0.0, text = "Le paquet de l'écolier."},
	arachides = {name = "Arachides grillées", icon = "nutrition", price = 50, energy = 0.06, health = 0.01, text = "Un cornet de papier encore tiède."},
	pansement = {name = "Trousse de soins", icon = "health_and_safety", price = 500, energy = 0.0, health = 0.45, text = "Compresses, désinfectant, bonne volonté."},
	thermos = {name = "Thermos de Tata Coumba", icon = "coffee", mission = true, text = "À porter au Vieux Sarr, Place de l'Indépendance."},
	cles = {name = "Clés du taxi", icon = "key", mission = true, text = "Un porte-clés en cuir, usé par vingt ans de volant."},
	page1 = {name = "Première page du carnet", icon = "receipt_long", mission = true, text = "Des noms, des sommes, et une adresse à la Médina."},
	gobelets = {name = "Cafés à livrer", icon = "coffee", mission = true, text = "Ne cours pas, ça déborde."},
	portefeuille = {name = "Portefeuille trouvé", icon = "wallet", mission = true, text = "Il y a une carte d'étudiant dedans."},
	panier = {name = "Panier de légumes", icon = "shopping_bag", mission = true, text = "À déposer chez la vendeuse de fruits."},
}
const STOCK := {
	fruits = ["mangue", "orange", "arachides"],
	cafe = ["cafe", "arachides"],
	kiosque = ["bissap", "eau", "biscuit", "arachides", "pansement"],
	natte = ["arachides", "eau"],
	cantine = ["eau", "bissap", "biscuit", "arachides", "pansement"],
	tissus = [],
}
