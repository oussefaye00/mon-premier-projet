"""Icône de DAKAR LIFE (dessin original) : un car rapide de face, avec ses yeux peints, devant le soleil.
python icone.py <dossier de sortie>   → icon.png, launcher.png, adaptive_fg.png, adaptive_bg.png, adaptive_mono.png, icone.svg"""
import math, os, sys, subprocess, json
OUT = sys.argv[1]
NIGHT, DEEP, BLUE, SKY, YELLOW, RED, CREAM, GREEN = "#0e1830", "#14213f", "#1f62b6", "#5fb4ea", "#f9b91d", "#dc3a2c", "#fff3dc", "#2f9e5b"


def rays(cx, cy, r, n, c):
    o = ""
    for i in range(n):
        a, b = 2 * math.pi * i / n, 2 * math.pi * (i + .5) / n
        o += f'<path d="M{cx},{cy}L{cx + r * math.cos(a):.1f},{cy + r * math.sin(a):.1f}L{cx + r * math.cos(b):.1f},{cy + r * math.sin(b):.1f}Z" fill="{c}"/>'
    return o


def back(r=190):
    return f'''<rect width="512" height="512" fill="url(#nuit)"/><g opacity=".22">{rays(256, 300, 520, 18, SKY)}</g>
<circle cx="256" cy="262" r="{r}" fill="{RED}"/><circle cx="256" cy="262" r="{r * .885:.0f}" fill="#ef7a2a"/>'''


def teeth(x0, x1, y, h, w, cols):
    o, x, i = "", x0, 0
    while x < x1 - 1:
        o += f'<path d="M{x},{y + h}L{x + w / 2},{y}L{x + w},{y + h}Z" fill="{cols[i % len(cols)]}"/>'; x += w; i += 1
    return o


def eye(x, y, s):
    lash = "".join(f'<path d="M{x + 40 * math.cos(a):.1f},{y + 40 * math.sin(a):.1f}L{x + 57 * math.cos(a):.1f},{y + 57 * math.sin(a):.1f}" stroke="{NIGHT}" stroke-width="9" stroke-linecap="round"/>' for a in [math.radians(v) for v in (-145, -117, -90, -63, -35)])
    return f'''{lash}<circle cx="{x}" cy="{y}" r="42" fill="{CREAM}" stroke="{NIGHT}" stroke-width="10"/>
<circle cx="{x + s * 5}" cy="{y + 3}" r="23" fill="{BLUE}"/><circle cx="{x + s * 5}" cy="{y + 3}" r="12" fill="{NIGHT}"/><circle cx="{x + s * 5 + 8}" cy="{y - 7}" r="7" fill="#fff"/>'''


def car():
    k = f'stroke="{NIGHT}" stroke-width="12" stroke-linejoin="round"'
    return f'''<rect x="128" y="404" width="56" height="48" rx="14" fill="{NIGHT}"/><rect x="328" y="404" width="56" height="48" rx="14" fill="{NIGHT}"/>
<path d="M150,98h92a14,14 0 0 1 14,14v16h-120v-16a14,14 0 0 1 14,-14z" fill="{RED}" {k}/><path d="M262,84h84a14,14 0 0 1 14,14v30h-112v-30a14,14 0 0 1 14,-14z" fill="{GREEN}" {k}/>
<path d="M134,126h244q22,0 25,24l13,106h-320l13,-106q3,-24 25,-24z" fill="{YELLOW}" {k}/>
<text x="256" y="166" text-anchor="middle" font-family="Titre" font-size="32" letter-spacing="3" fill="{DEEP}">DAKAR</text>
<path d="M143,178h226q8,0 9,8l6,50h-256l6,-50q1,-8 9,-8z" fill="url(#vitre)" {k}/><path d="M256,178v58" stroke="{NIGHT}" stroke-width="9"/>
<path d="M164,232l22,-48h22l-22,48zM292,232l22,-48h12l-22,48z" fill="#fff" opacity=".35"/>
<path d="M98,246h316q12,0 12,14v126h-340v-126q0,-14 12,-14z" fill="{BLUE}" {k}/>
<g>{teeth(96, 416, 254, 20, 20, [RED, CREAM, YELLOW, CREAM])}</g>
{eye(160, 334, 1)}{eye(352, 334, -1)}
<rect x="221" y="300" width="70" height="62" rx="12" fill="{NIGHT}"/><path d="M232,316h48M232,331h48M232,346h48" stroke="{YELLOW}" stroke-width="7" stroke-linecap="round"/>
<rect x="74" y="378" width="364" height="36" rx="16" fill="{CREAM}" {k}/><rect x="216" y="384" width="80" height="24" rx="5" fill="{RED}"/>'''


def svg(body, view="0 0 512 512"):
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="{view}"><defs><linearGradient id="nuit" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{DEEP}"/><stop offset="1" stop-color="{BLUE}"/></linearGradient>
<linearGradient id="vitre" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2b4a86"/><stop offset="1" stop-color="#6aa7dd"/></linearGradient></defs>{body}</svg>'''


fit = lambda s: f'<g transform="translate({256 - 256 * s},{268 - 268 * s}) scale({s})">{car()}</g>'          # zone sûre des icônes adaptatives : 66 %
mono = fit(.64)
for c in (YELLOW, BLUE, RED, GREEN, CREAM, "url(#vitre)", DEEP): mono = mono.replace(f'"{c}"', '"#ffffff"')
jobs = {"icon": (svg(back() + fit(.98)), 512, False), "launcher": (svg(f'<clipPath id="r"><rect width="512" height="512" rx="112"/></clipPath><g clip-path="url(#r)">{back()}{fit(.94)}</g>'), 192, True),
        "adaptive_bg": (svg(back(134)), 432, False), "adaptive_fg": (svg(fit(.64)), 432, True), "adaptive_mono": (svg(mono), 432, True)}
os.makedirs(OUT, exist_ok=True); open(OUT + "/icone.svg", "w").write(jobs["icon"][0])
font = "file://" + os.path.join(os.environ["DAKAR_FONTS"], "LilitaOne.ttf")
js = '''const {chromium}=require('playwright');(async()=>{const J=JSON.parse(require('fs').readFileSync(0));const b=await chromium.launch();
for(const [n,[s,w,t]] of Object.entries(J.jobs)){const p=await b.newPage({viewport:{width:w,height:w}});const f=J.out+'/_'+n+'.html';
require('fs').writeFileSync(f,`<style>@font-face{font-family:Titre;src:url(${J.font})}body{margin:0;background:transparent}svg{display:block;width:${w}px;height:${w}px}</style>`+s);
await p.goto('file://'+f);await p.evaluate(()=>document.fonts.load('32px Titre'));await p.screenshot({path:J.out+'/'+n+'.png',omitBackground:t});require('fs').unlinkSync(f);await p.close()}await b.close()})()'''
subprocess.run(["node", "-e", js], input=json.dumps({"jobs": jobs, "out": os.path.abspath(OUT), "font": font}).encode(), check=True)
