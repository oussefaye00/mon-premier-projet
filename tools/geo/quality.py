import pyarrow.parquet as pq, shapely, numpy as np, rasterio, json, collections
from shapely import wkb, STRtree
from pyproj import Transformer
T=Transformer.from_crs(4326,32628,always_xy=True)
def proj(g): return shapely.transform(g, lambda a: np.column_stack(T.transform(a[:,0],a[:,1])))
def load(f,cols): 
    t=pq.read_table(f"overture/{f}.parquet",columns=cols+["geometry"]); d={c:t[c].to_pylist() for c in cols}
    d["g"]=proj(shapely.from_wkb(t["geometry"].to_numpy(zero_copy_only=False))); return d
B=load("buildings_building",["sources","num_floors","height","class","names","subtype"])
src=np.array([s[0]["dataset"] for s in B["sources"]]); g=B["g"]; n=len(g)
# hauteur Google par bâtiment : médiane des pixels dont le centre tombe dans l'emprise
with rasterio.open("raster/ob_dakar_2m.tif") as r:
    H=r.read(1); P=r.read(2); tr=r.transform
from rasterio.features import rasterize
lab=rasterize(((geom,i+1) for i,geom in enumerate(g)),out_shape=H.shape,transform=tr,fill=0,dtype="int32")
f=lab.ravel(); hv=H.ravel(); pv=P.ravel(); m=(f>0)&(pv>0.35)
o=np.argsort(f[m],kind="stable"); ff=f[m][o]; hh=hv[m][o]
u,st=np.unique(ff,return_index=True); en=np.append(st[1:],len(ff))
hb=np.full(n,np.nan); 
for a,s,e in zip(u,st,en): hb[a-1]=np.percentile(hh[s:e],70)
np.save("raster/hb.npy",hb)
print("batiments avec hauteur estimee: %d / %d = %.0f%%"%(np.isfinite(hb).sum(),n,100*np.isfinite(hb).mean()))
fl=np.array([x if x else 0 for x in B["num_floors"]],float); ok=(fl>0)&np.isfinite(hb)
print("controle OSM etages vs Google :",ok.sum(),"batiments")
for k in range(1,16):
    q=ok&(fl==k)
    if q.sum()>2: print(f"  {k:2d} niveaux n={q.sum():3d} hauteur mediane {np.median(hb[q]):5.1f} m  (theorie ~{3.1*k:.0f} m)")
print("  corr",np.corrcoef(fl[ok],hb[ok])[0,1].round(2), "erreur mediane |h-3.1n| =",np.median(abs(hb[ok]-3.1*fl[ok])).round(1),"m")
print("hauteurs OSM renseignees:",[(round(h,0),None if np.isnan(z) else round(float(z),1),(B['names'][i] or {}).get('primary')) for i,(h,z) in enumerate(zip(B['height'],hb)) if h][:21])
D=load("divisions_division_area",["names","subtype","class"])
print(collections.Counter(D["subtype"]))
print([ (D["names"][i]["primary"],D["subtype"][i],round(D["g"][i].area/1e6,2)) for i in range(len(D["g"])) if D["subtype"][i] in("locality","localadmin","county","region","macrohood")][:80])
print([ (D["names"][i]["primary"],D["subtype"][i],round(D["g"][i].area/1e6,2)) for i in range(len(D["g"])) if D["subtype"][i] in("neighborhood","microhood")][:140])
