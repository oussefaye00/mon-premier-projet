import pyarrow.parquet as pq, shapely, numpy as np, json, csv
from pyproj import Transformer
from shapely import STRtree
T=Transformer.from_crs(4326,32628,always_xy=True)
P=lambda g: shapely.transform(g, lambda a: np.column_stack(T.transform(a[:,0],a[:,1])))
def load(f,cols):
    t=pq.read_table(f"overture/{f}.parquet",columns=cols+["geometry"]); d={c:t[c].to_pylist() for c in cols}
    d["g"]=P(shapely.from_wkb(t["geometry"].to_numpy(zero_copy_only=False))); return d
B=load("buildings_building",["sources"]); hb=np.load("raster/hb.npy"); osm=np.array([s[0]["dataset"]=="OpenStreetMap" for s in B["sources"]])
R=load("transportation_segment",["subtype","class","names"]); L=load("places_place",["names"]); N=load("base_land",["class"]); I=load("base_infrastructure",["class"])
D=load("divisions_division_area",["names","subtype"])
bc=shapely.centroid(B["g"]); tb=STRtree(bc); tr=STRtree(R["g"]); tl=STRtree(L["g"]); tn=STRtree(N["g"]); ti=STRtree(I["g"])
land=[g for g,c in zip(N["g"],N["class"])]
rc=np.array([c or "" for c in R["class"]]); rs=np.array(R["subtype"]); rn=np.array([bool(x and x.get("primary")) for x in R["names"]]); nc=np.array(N["class"]); ic=np.array(I["class"])
driv=np.isin(rc,["motorway","trunk","primary","secondary","tertiary","residential","unclassified","service","living_street"])
want=["Commune de Dakar-Plateau","Commune de Médina","Commune de Gueule Tapée-Fass-Colobane","Commune de Fann-Point E-Amitié","Commune de Mermoz-Sacré-Cœur","Commune de Ouakam","Commune de Ngor","Commune de Yoff","Commune de Parcelles Assainies","Commune de Grand Yoff","Commune de Hann Bel-Air","Commune de Grand-Dakar","Commune de HLM","Commune de Gorée","Commune de Pikine Nord","Commune de Pikine Est","Commune de Pikine Ouest","Commune de Guinaw Rail Nord","Commune du Golf Sud","Commune de Sam Notaire","Commune de Wakhinane Nimzatt"]
rows=[]
for w in want:
    i=next((k for k in range(len(D["g"])) if (D["names"][k] or {}).get("primary")==w),None)
    if i is None: print("absent",w); continue
    a=D["g"][i]; b=tb.query(a,"intersects"); r=tr.query(a,"intersects"); r=r[(rs[r]=="road")&driv[r]]
    seg=shapely.intersection(R["g"][r],a); km=shapely.length(seg)/1000
    lam=ti.query(a,"intersects"); tre=tn.query(a,"intersects")
    hh=hb[b]; ha=B["g"][b]; ar=shapely.area(ha)
    rows.append(dict(commune=w.replace("Commune de ","").replace("Commune du ",""),bat=len(b),osm=round(100*osm[b].mean()),haut=round(100*np.isfinite(hh).mean()),h50=round(float(np.nanmedian(hh)),1),h95=round(float(np.nanpercentile(hh,95)),1),hmax=round(float(np.nanmax(hh)),1),bati_ha=round(ar.sum()/1e4),km=round(km.sum(),1),nomme=round(100*(km*rn[r]).sum()/max(km.sum(),1e-9)),lieux=len(tl.query(a,"intersects")),arbres=int((nc[tre]=="tree").sum()),lampadaires=int((ic[lam]=="street_lamp").sum()),arrets=int((ic[lam]=="bus_stop").sum())))
k=list(rows[0]); print(" | ".join(k))
for r in rows: print(" | ".join(str(r[c]) for c in k))
json.dump(rows,open("districts.json","w"),ensure_ascii=False,indent=1)
print("TOTAL presqu'ile: km de voies carrossables", round(shapely.length(R["g"][(rs=="road")&driv]).sum()/1000))
