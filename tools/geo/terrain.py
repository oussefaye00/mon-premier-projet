import rasterio, numpy as np
from rasterio.warp import reproject, Resampling
from rasterio.transform import from_origin
from pyproj import Transformer
from scipy import ndimage as nd
T=Transformer.from_crs(4326,32628,always_xy=True)
cx,cy=T.transform(-17.4318,14.6694); print("centre UTM",cx,cy)
R=1100; RES=8; n=int(2*R/RES); tr=from_origin(cx-R,cy+R,RES,RES); d=np.zeros((n,n),"float32")
with rasterio.open("raster/dem.tif") as s: reproject(rasterio.band(s,1),d,dst_transform=tr,dst_crs="EPSG:32628",resampling=Resampling.cubic)
print("DSM brut (avec immeubles) min/med/max",d.min().round(1),np.median(d).round(1),d.max().round(1))
# terrain nu estimé : ouverture morphologique (enlève les immeubles) puis lissage
g=nd.percentile_filter(d,12,size=int(140/RES)); g=nd.gaussian_filter(g,60/RES); print("terrain estime min/med/max",g.min().round(1),np.median(g).round(1),g.max().round(1))
names={"Place Independance":(0,0),"Gare":(10-15,600+5),"Kermel":(490-15,50),"Cathedrale":(-450,-520),"Sandaga":(-460,10),"Palais":(100,-560),"Petite corniche":(330,-370)}
for k,(x,y) in names.items():
    c=int((x+R)/RES); r=int((R-y)/RES); print(f"  {k:20s} brut {d[r,c]:5.1f}  terrain {g[r,c]:5.1f} m")
gy,gx=np.gradient(g,RES); s=np.hypot(gx,gy); print("pente mediane %.1f%% p95 %.1f%% max %.1f%%"%(100*np.median(s),100*np.percentile(s,95),100*s.max()))
np.save("raster/terrain_plateau.npy",g)
