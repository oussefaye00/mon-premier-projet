"""Image de contrôle du plan (revêtements, clôtures, marquage)."""
import pickle, sys, numpy as np, shapely
import matplotlib; matplotlib.use("Agg"); import matplotlib.pyplot as plt
from matplotlib.path import Path; from matplotlib.patches import PathPatch
from shapely.geometry import box
from common import *
P=pickle.load(open(f"{OUT}/plan.pkl","rb")); bl=pickle.load(open(f"{OUT}/ground.pkl","rb"))["blds"]
def flat(g): return [] if g.is_empty else [g] if g.geom_type=="Polygon" else [q for q in g.geoms if q.geom_type=="Polygon"]
def patch(ax,g,**k):
    for q in flat(g):
        v,c=[],[]
        for r in [q.exterior]+list(q.interiors): a=np.array(r.coords)[:,:2]; v.append(a); c+=[Path.MOVETO]+[Path.LINETO]*(len(a)-2)+[Path.CLOSEPOLY]
        ax.add_patch(PathPatch(Path(np.vstack(v),c),lw=0,**k))
bb=[float(x) for x in sys.argv[1:5]]; out=sys.argv[5]
C=dict(asphalt="#4a4a50",service="#6b675f",curb="#ffffff",plaza="#d9d2c0",grass="#7fa65a",dirt="#d8c7a3",quay="#a9a59c",sand="#f0dfae",pavers="#c98f78",slab="#bdb7ab",tiles="#c7b27c")
fig,ax=plt.subplots(figsize=(11,11*(bb[3]-bb[1])/(bb[2]-bb[0])),dpi=110); ax.set_facecolor("#1c5f8a"); b=box(*bb)
for k,g,_ in P["LAY"]: patch(ax,g.intersection(b),fc=C[k])
patch(ax,bl.intersection(b),fc="#8c3f20")
for q,c in P["paint"]:
    if q.intersects(b): patch(ax,q,fc="#ffffff")
for f in P["fences"]:
    if f["line"].intersects(b): a=np.array(f["line"].coords); ax.plot(a[:,0],a[:,1],color="#1030ff",lw=1.6)
ax.set_xlim(bb[0],bb[2]); ax.set_ylim(bb[1],bb[3]); ax.set_xticks([]); ax.set_yticks([]); fig.savefig(out,bbox_inches="tight",pad_inches=0.02)
