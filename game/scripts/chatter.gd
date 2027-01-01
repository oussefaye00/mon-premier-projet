class_name Chatter
extends RefCounted
## Paroles d'ambiance. Le wolof est volontairement limité à des formules très courantes ; à faire relire par un locuteur natif.

const TALKS := [
	["Tu as vu le match hier soir ?", "Ne m'en parle pas, j'ai encore la voix cassée !", "On était tout le quartier devant une seule télé.", "La prochaine fois, je prends la place du fond."],
	["Le bus a encore changé d'arrêt.", "Non, c'est toi qui descends toujours trop tôt.", "Alors demain, je te suis.", "Demain, je pars à six heures, hein."],
	["Nanga def ?", "Maa ngi fi rekk. Et la famille ?", "Tout le monde va bien, on rend grâce.", "Salue-les tous de ma part."],
	["Le train est plein dès sept heures.", "Prends celui de six heures trente.", "À cette heure-là, même le café dort.", "Pas celui de la dame devant la Gare !"],
	["Combien tu as payé ce tissu ?", "Devine.", "Trop cher ! Il fallait m'appeler.", "La prochaine fois, tu marchandes pour moi."],
	["Ils refont encore la rue.", "Depuis que je suis né, ils refont la rue.", "Un jour, elle sera finie.", "Ce jour-là, on fait une fête."],
	["Ma fille a eu son bac.", "Félicitations ! Avec mention ?", "Avec mention, oui.", "Alors c'est toi qui offres le thé."],
	["Tu sens cette odeur ?", "C'est le thiéboudienne de la gargote d'en face.", "On y va avant qu'il n'en reste plus.", "Marche plus vite, alors."],
	["Il paraît que la petite photographie tous les vieux immeubles.", "L'étudiante ? Elle fait bien.", "Quand ils seront tombés, il restera ses photos.", "Et nos histoires."],
	["Le vent tourne, la brume arrive.", "J'ai du linge dehors.", "Cours, alors !", "Trop tard, il est déjà rouge."],
	["Tu as des nouvelles d'Ibou, le taximan ?", "Rien depuis trois jours.", "Ce n'est pas son genre.", "Les gens parlent trop vite, si tu veux mon avis."],
	["Le carnet de la tontine a disparu ?", "C'est ce qu'on raconte.", "Moi, je connais Ibou. Il rendrait dix francs trouvés par terre.", "Alors il faut comprendre ce qui s'est passé."],
]
const VENDOR := {
	fruits = ["Mangues, bien mûres !", "Goûte d'abord, tu paieras après.", "Approche, je te fais un bon prix."],
	tissus = ["Regarde ce wax, touche-le !", "Celui-ci, il a ta couleur.", "Deux mètres, et je t'offre le fil."],
	natte = ["Tout est neuf, tout est propre.", "Prends ton temps, regarde.", "C'est le dernier de cette taille."],
	cafe = ["Café Touba, bien chaud !", "Un petit café pour la route ?", "Le premier de la journée porte chance."],
	kiosque = ["Boissons fraîches, biscuits, crédit !", "Il fait chaud, bois quelque chose.", "Qu'est-ce qu'il te faut ?"],
	cantine = ["Entre voir, regarder ne coûte rien.", "Dis-moi ce que tu cherches, je l'ai sûrement.", "Bois quelque chose, le marché, ça donne soif."],
}
const GREET := ["Maa ngi fi rekk, merci !", "Ça va, et toi ? Et la famille ?", "Bonjour, la paix seulement.", "Ça va bien, on se maintient.", "Bonjour ! Belle journée, hein ?", "Ah, bonjour. Tu cherches quelque chose ?", "Bonjour, bonjour ! On se croise encore."]
const STARTLED := ["Hé ! Doucement !", "Regarde la route !", "Tu veux ma mort, ou quoi ?", "Attention, il y a des enfants ici !", "Ralentis, le frein, ça existe !"]
const BUMP := ["Pardon.", "Oh, excuse-moi.", "Doucement, doucement.", "Pas de souci."]
