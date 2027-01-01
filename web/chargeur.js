// Charge le jeu, puis laisse la ville arriver autour du joueur, dalle par dalle.
{
const $ = id => document.getElementById(id), Mo = n => Math.round(n / 1e6) + ' Mo', pause = ms => new Promise(r => setTimeout(r, ms));
const DEPART = [5, 9];                       // dalle de la gare, où s'ouvre le menu
const BOITE = 20;                            // chaque fichier est un module WebAssembly dont une section porte les données : 20 octets d'en-tête
let plan, moteur, recu = 0, total = 1, enMarche = false;

// Télécharge un fichier en comptant les octets. Une coupure ne casse rien : on réessaie, de plus en plus espacé.
async function prendre(nom, taille, compter = () => {}, sortie = new Uint8Array(taille - BOITE), debut = 0) {
  for (let essai = 0; ; essai++) {
    let n = 0;
    try {
      const r = await fetch(nom);
      if (!r.ok) throw new Error(nom + ' : ' + r.status);
      const flux = r.body.getReader();
      for (;;) {
        const { done, value } = await flux.read();
        if (done) break;
        if (n + value.length > taille) throw new Error(nom + ' : trop long');
        const saut = Math.min(value.length, Math.max(0, BOITE - n));
        sortie.set(value.subarray(saut), debut + n + saut - BOITE); n += value.length; compter(value.length);
      }
      if (n !== taille) throw new Error(nom + ' : incomplet');
      return sortie;
    } catch (e) {
      console.warn(String(e)); compter(-n);
      if (!enMarche && essai > 0) $('mot').textContent = 'Connexion coupée, nouvel essai…';
      await pause(Math.min(15000, 800 * 2 ** essai));
    }
  }
}

// ---------- la ville ----------
// m : vue de loin d'une dalle de 128 m ; n : tout son détail. On ne demande que ce qui entoure le joueur, le plus utile d'abord.
const la = new Set(), enRoute = new Set();
let [ci, cj] = DEPART;
function rang(nom, loin = 4.4, pres = 2.4) {
  const [genre, i, j] = nom.split('_'), d = Math.hypot(i - ci, j - cj);
  return genre === 'n' ? (d > pres ? 99 : d * 2 - .6) : (d > loin ? 99 : d);
}
const chemin = nom => '/tmp/ville/' + nom + '.res';
function suite() {
  while (enMarche && enRoute.size < 4) {
    let nom = null, mieux = 99;
    for (const n in plan.ville) if (!la.has(n) && !enRoute.has(n) && rang(n) < mieux) { nom = n; mieux = rang(n); }
    if (!nom) return;
    enRoute.add(nom);
    prendre('ville/' + nom + '.wasm', plan.ville[nom]).then(b => { moteur.copyToFS(chemin(nom), b.buffer); la.add(nom); enRoute.delete(nom); suite(); });
  }
}
// Le jeu appelle ces deux fonctions : où est le joueur, et quand le menu est prêt.
globalThis.Ville = { at(i, j) { ci = i; cj = j; suite(); }, pret() { $('barre').hidden = true; $('jouer').hidden = false; $('jouer').focus(); } };

// ---------- chargement ----------
function avance(n) {
  recu += n;
  const k = Math.min(100, recu / total * 100);
  $('niveau').style.width = k + '%'; $('barre').setAttribute('aria-valuenow', Math.round(k));
  $('mot').textContent = k < 100 ? `${Mo(recu)} sur ${Mo(total)}` : 'Ouverture de la ville…';
}
const premieres = () => Object.keys(plan.ville).filter(n => rang(n, 3.4, 1.5) < 99);
const poids = () => plan.moteur + plan.jeu.reduce((s, p) => s + p[1], 0) + premieres().reduce((s, n) => s + plan.ville[n], 0);

async function charger() {
  $('charger').hidden = true; $('barre').hidden = false;
  total = poids(); avance(0);
  const jeu = new Uint8Array(plan.jeu.reduce((s, p) => s + p[1] - BOITE, 0)), dalles = premieres(), taches = [];
  let ou = 0, code;
  taches.push(async () => { code = await prendre('moteur.wasm', plan.moteur, avance); });
  for (const [nom, taille] of plan.jeu) { const d = ou; ou += taille - BOITE; taches.push(() => prendre(nom, taille, avance, jeu, d)); }
  const pris = [];
  for (const n of dalles) taches.push(async () => { pris.push([n, await prendre('ville/' + n + '.wasm', plan.ville[n], avance)]); });
  await Promise.all(Array.from({ length: 5 }, async () => { while (taches.length) await taches.shift()(); }));
  // le moteur voyage compressé ; le navigateur le déplie au moment de le lire
  const vrai = globalThis.fetch;
  globalThis.fetch = (u, o) => String(u).endsWith('index.wasm') ? Promise.resolve(new Response(new Blob([code]).stream().pipeThrough(new DecompressionStream('gzip')), { headers: { 'Content-Type': 'application/wasm' } })) : vrai(u, o);
  moteur = new Engine({ canvas: $('jeu'), executable: 'index', args: ['--main-pack', 'index.pck'], canvasResizePolicy: 2, focusCanvas: false, experimentalVK: true, fileSizes: { 'index.wasm': plan.wasm }, onPrintError: (...a) => console.warn(...a) });
  await moteur.init('index');
  moteur.preloadFile(jeu.buffer, 'index.pck');
  for (const [n, b] of pris) { moteur.preloadFile(b.buffer, chemin(n)); la.add(n); }
  await pause(60);                            // laisse l'écran écrire « Ouverture de la ville… » avant le gros du travail
  await moteur.start();
  enMarche = true; suite();
}

function panne(texte) { $('charger').hidden = true; $('barre').hidden = false; $('barre').firstElementChild.hidden = true; $('mot').textContent = texte; }

async function jouer() {
  const doigt = matchMedia('(pointer:coarse)').matches;
  document.body.classList.add('joue'); document.body.classList.toggle('doigt', doigt);
  $('accueil').classList.add('parti'); setTimeout(() => $('accueil').hidden = true, 800);
  $('jeu').focus();
  if (doigt) try { await document.documentElement.requestFullscreen({ navigationUI: 'hide' }); await screen.orientation.lock('landscape'); } catch { /* la page ou le téléphone refuse : l'écran « Tourne ton téléphone » prend le relais */ }
}

$('jouer').onclick = jouer;
$('charger').onclick = () => charger().catch(e => { console.error(e); panne('Le jeu n\'a pas pu démarrer. Recharge la page, ou essaie avec Chrome à jour.'); });
addEventListener('contextmenu', e => e.preventDefault());
if (!/^fr/i.test(navigator.language)) ['W', 'A'].forEach((t, i) => { document.querySelectorAll('.clavier kbd')[i].textContent = t; });   // même pari que le jeu : clavier AZERTY en français seulement
if (Engine.getMissingFeatures({ threads: false }).length || !globalThis.DecompressionStream) panne('Ce navigateur est trop ancien pour afficher le jeu. Essaie avec Chrome à jour, ou installe la version Android.');
else { $('charger').disabled = true; fetch('plan.json').then(r => r.json()).then(p => { plan = p; $('poids').textContent = `${Mo(poids())} à télécharger, Wi-Fi conseillé`; $('charger').disabled = false; }).catch(() => panne('La page ne trouve pas les fichiers du jeu. Recharge-la dans un instant.')); }
}
