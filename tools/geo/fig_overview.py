import pyarrow.parquet as pq, shapely, numpy as np, matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.collections import LineCollection
import matplotlib.patheffects as pe
from pyproj import Transformer
from shapely.geometry.polygon import orient
from matplotlib.path import Path
from matplotlib.patches import PathPatch
T=Transformer.from_crs(4326,32628,always_xy=True)
P=lambda g: shapely.transform(g, lambda a: np.column_stack(T.transform(a[:,0],a[:,1])))
def load(f,cols):
    t=pq.read_table(f"overture/{f}.parquet",columns=cols+["geometry"]); d={c:t[c].to_pylist() for c in cols}; d["g"]=P(shapely.from_wkb(t["geometry"].to_numpy(zero_copy_only=False))); return d
SEA="#0e3a5c"; LAND="#efe3cb"
x0,y0=T.transform(-17.545,14.638); x1,y1=T.transform(-17.335,14.800)
fig,ax=plt.subplots(figsize=(13,10.4)); fig.patch.set_facecolor(SEA); ax.set_facecolor(LAND)
ax.add_patch(plt.Rectangle((x0-900,y0-900),x1-x0+1800,y1-y0+1800,fc=LAND,ec="none",zorder=0))
W=load("base_water",["class"])
box=shapely.box(x0-500,y0-500,x1+500,y1+500)
for g in W["g"]:
    for a in shapely.get_parts(shapely.intersection(shapely.make_valid(g),box)):
        if a.geom_type=="Polygon" and a.area>2000:
            a=orient(a); v=[a.exterior]+list(a.interiors); 
            vs=np.concatenate([np.array(r.coords) for r in v]); cs=np.concatenate([[Path.MOVETO]+[Path.LINETO]*(len(r.coords)-2)+[Path.CLOSEPOLY] for r in v])
            ax.add_patch(PathPatch(Path(vs,cs),fc=SEA,ec="none",zorder=1))
D=load("divisions_division_area",["names"]); nm=[(n or {}).get("primary","") for n in D["names"]]
Z=[("1  Plateau","#e4572e",["Commune de Dakar-Plateau"]),("2  Médina\nCorniche","#f2a541",["Commune de Médina","Commune de Gueule Tapée-Fass-Colobane"]),("3  Fann\nPoint E","#3f9c86",["Commune de Fann-Point E-Amitié","Commune de Grand-Dakar","Commune de Mermoz-Sacré-Cœur"]),("4  Ouakam\nMonument","#8b5fbf",["Commune de Ouakam"]),("5  Ngor\nAlmadies","#2f86c1",["Commune de Ngor"]),("6  Yoff","#c94f7c",["Commune de Yoff"]),("7  Parcelles\nGrand Yoff","#5b8c3a",["Commune de Parcelles Assainies","Commune de Grand Yoff","Commune de Patte d'Oie"]),("8  Pikine\nGuédiawaye","#a0632d",["Commune de Pikine Nord","Commune de Pikine Est","Commune de Pikine Ouest","Commune du Golf Sud","Commune de Sam Notaire","Commune de Medina Gounass","Commune de Ndiarème Limamoulaye","Commune de Wakhinane Nimzatt"])]
for lab,col,cs in Z:
    u=shapely.unary_union([D["g"][nm.index(c)] for c in cs if c in nm])
    for a in shapely.get_parts(u):
        if a.geom_type=="Polygon": ax.fill(*a.exterior.xy,fc=col,alpha=.62,zorder=2,ec=col,lw=1.6)
for g in W["g"]:
    for a in shapely.get_parts(shapely.intersection(shapely.make_valid(g),box)):
        if a.geom_type=="Polygon" and a.area>200000:
            a=orient(a); v=[a.exterior]+list(a.interiors); vs=np.concatenate([np.array(r.coords) for r in v]); cs=np.concatenate([[Path.MOVETO]+[Path.LINETO]*(len(r.coords)-2)+[Path.CLOSEPOLY] for r in v]); ax.add_patch(PathPatch(Path(vs,cs),fc=SEA,ec="none",zorder=3))
R=load("transportation_segment",["class","subtype"]); w={"motorway":2.2,"trunk":2.0,"primary":1.6,"secondary":1.1,"tertiary":.7,"residential":.16,"unclassified":.16}
ls=[];lw=[]
for g,c,s in zip(R["g"],R["class"],R["subtype"]):
    if s=="road" and c in w: ls.append(np.array(g.coords)); lw.append(w[c])
ax.add_collection(LineCollection(ls,linewidths=lw,colors="#3a2a1c",zorder=4,alpha=.85))
for lab,col,cs in Z:
    u=shapely.intersection(shapely.unary_union([D["g"][nm.index(c)] for c in cs if c in nm]),box); b=shapely.centroid(u); dx=dy=0
    if lab.startswith("5"): dx,dy=500,250
    if lab.startswith("4"): dx,dy=600,350
    if lab.startswith("1"): dx,dy=-250,-420
    if lab.startswith("6"): dx,dy=600,-300
    ax.text(b.x+dx,b.y+dy,lab,ha="center",va="center",fontsize=15,fontweight="bold",color="white",zorder=9,linespacing=1.05,path_effects=[pe.withStroke(linewidth=4.5,foreground="#20140a")])
for n,(lo,la) in {"Place de l'Indépendance":(-17.4320,14.6695),"Monument de la Renaissance":(-17.4949,14.7222),"Pointe des Almadies":(-17.5325,14.7450),"Île de Gorée":(-17.3985,14.6675),"Île de Ngor":(-17.5155,14.7545),"Soumbédioune":(-17.4625,14.6785)}.items():
    x,y=T.transform(lo,la); ax.plot(x,y,"o",ms=9,mfc="#ffd23f",mec="#20140a",mew=1.4,zorder=10); o={"Pointe des Almadies":(-44,-26),"Monument de la Renaissance":(-14,-24),"Place de l'Indépendance":(14,-4),"Île de Ngor":(-4,12),"Soumbédioune":(-14,-24)}.get(n,(10,-14)); ax.annotate(n,(x,y),xytext=o,ha="right" if n in("Monument de la Renaissance","Soumbédioune","Île de Ngor") else "left",textcoords="offset points",fontsize=12,fontweight="bold",color="white",zorder=11,path_effects=[pe.withStroke(linewidth=3,foreground="#20140a")])
ax.plot([x0+800,x0+2800],[y0+600]*2,color="white",lw=4,zorder=12); ax.text(x0+1800,y0+750,"2 km",color="white",ha="center",fontsize=12,zorder=12)
ax.set_xlim(x0,x1);ax.set_ylim(y0,y1);ax.set_aspect("equal");ax.axis("off");fig.subplots_adjust(0,0,1,1)
fig.savefig("/home/user/mon-premier-projet/docs/images/carte-zones.jpg",dpi=110,pil_kwargs=dict(quality=86))
