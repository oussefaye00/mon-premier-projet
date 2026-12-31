import pyarrow.parquet as pq, shapely, numpy as np, matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt, matplotlib.patheffects as pe
from matplotlib.collections import PolyCollection, LineCollection
from pyproj import Transformer
T=Transformer.from_crs(4326,32628,always_xy=True); X0,Y0=T.transform(-17.4318,14.6694)
ll=shapely.box(-17.4420,14.6595,-17.4215,14.6790)
def load(f,cols):
    t=pq.read_table(f"overture/{f}.parquet",columns=cols+["geometry"]); g=shapely.from_wkb(t["geometry"].to_numpy(zero_copy_only=False)); ix=np.nonzero(shapely.intersects(g,ll))[0]
    return ix,shapely.transform(g[ix],lambda a: np.column_stack(T.transform(a[:,0],a[:,1]))-np.array([X0,Y0])),{c:[t[c][int(i)].as_py() for i in ix] for c in cols}
fig,ax=plt.subplots(figsize=(12,12)); ax.set_facecolor("#efe3cb"); sea="#0e3a5c"
ix,g,p=load("base_water",["class"])
for q in g:
    for a in shapely.get_parts(q):
        if a.geom_type=="Polygon": ax.fill(*a.exterior.xy,color=sea,zorder=0)
ix,g,p=load("base_land_use",["class"])
for q,c in zip(g,p["class"]):
    if c in("park","garden","grass","village_green"):
        for a in shapely.get_parts(q):
            if a.geom_type=="Polygon": ax.fill(*a.exterior.xy,color="#86ab5c",zorder=1)
ix,g,p=load("transportation_segment",["class","subtype"]); w={"trunk":7,"primary":7,"secondary":5.5,"tertiary":4.5,"residential":3,"unclassified":3,"service":1.4}
ls=[np.array(q.coords) for q,c,s in zip(g,p["class"],p["subtype"]) if s=="road" and c in w]; lw=[w[c] for c,s in zip(p["class"],p["subtype"]) if s=="road" and c in w]
ax.add_collection(LineCollection(ls,linewidths=lw,colors="#ffffff",zorder=2,capstyle="round"))
ix,g,p=load("buildings_building",["names"]); hb=np.load("raster/hb.npy")[ix]; cm=matplotlib.colors.LinearSegmentedColormap.from_list("d",["#f6c667","#e4572e","#7a1f3d","#2b0f2e"])
po=[];co=[]
for q,h in zip(g,hb):
    for a in shapely.get_parts(q): po.append(np.array(a.exterior.coords)); co.append("#cbbfa8" if np.isnan(h) else cm(min(h/45,1)))
ax.add_collection(PolyCollection(po,facecolors=co,edgecolors="#00000033",linewidths=.3,zorder=3))
L={"Place de\nl'Indépendance":(-28,-40),"Gare de Dakar":(-160,686),"Hôtel de Ville":(3,318),"Chambre de\nCommerce":(-150,120),"Affaires\nétrangères":(92,62),"Marché Kermel":(330,85),"Marché Sandaga":(-644,77),"Cathédrale du\nSouvenir africain":(-632,-436),"Siège BCEAO":(597,56),"Gare maritime\n(ferry de Gorée)":(115,513),"Avenue Georges Pompidou":(-390,-48)}
for n,(x,y) in L.items(): ax.text(x,y,n,fontsize=11.5,fontweight="bold",ha="center",va="center",color="white",zorder=9,path_effects=[pe.withStroke(linewidth=4,foreground="#20140a")])
ax.add_patch(plt.Rectangle((-768,-640),1408,1408,fill=False,ec="#0e8f6e",lw=4,zorder=10)); ax.text(-755,742,"Première zone jouable : 1,4 km × 1,4 km",fontsize=14,fontweight="bold",color="#0e8f6e",zorder=11,va="top",path_effects=[pe.withStroke(linewidth=4,foreground="white")])
sm=plt.cm.ScalarMappable(cmap=cm,norm=plt.Normalize(0,45)); cb=fig.colorbar(sm,ax=ax,orientation="horizontal",fraction=.03,pad=.02,aspect=45); cb.set_label("Hauteur estimée par satellite (m), gris = non estimée",fontsize=12)
ax.set_xlim(-900,780);ax.set_ylim(-800,880);ax.set_aspect("equal");ax.set_xticks([]);ax.set_yticks([]);fig.tight_layout(); fig.savefig("/home/user/mon-premier-projet/docs/images/carte-plateau.jpg",dpi=105,pil_kwargs=dict(quality=86))
