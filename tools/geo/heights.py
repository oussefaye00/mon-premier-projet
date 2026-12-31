import json, os, sys, time, numpy as np, rasterio
from rasterio.windows import from_bounds, Window
from rasterio.transform import from_origin
from pyproj import Transformer
from concurrent.futures import ThreadPoolExecutor
os.environ.update(GDAL_DISABLE_READDIR_ON_OPEN="EMPTY_DIR", CPL_VSIL_CURL_ALLOWED_EXTENSIONS=".tif", GDAL_HTTP_MAX_RETRY="5", GDAL_HTTP_RETRY_DELAY="1", CURL_CA_BUNDLE="/root/.ccr/ca-bundle.crt", GDAL_CACHEMAX="1500", GDAL_HTTP_MULTIPLEX="NO", VSI_CACHE="TRUE")
urls=json.load(open("raster/ob_urls.json"))
T=Transformer.from_crs(4326,32628,always_xy=True)
x0,y0=T.transform(-17.545,14.635); x1,y1=T.transform(-17.31,14.805)
RES=2.0
x0=np.floor(x0/RES)*RES; y0=np.floor(y0/RES)*RES; W=int((x1-x0)/RES); H=int((y1-y0)/RES); y1=y0+H*RES; x1=x0+W*RES
print("grille",W,H,"UTM",x0,y0,x1,y1)
out=np.zeros((2,H,W),"float32")
with rasterio.open(urls[4]) as s: print("overviews",s.overviews(2),"blocs",s.block_shapes[0],s.compression)
def job(a):
    u,bx0,by0,bx1,by1=a
    with rasterio.open(u) as s:
        w=from_bounds(bx0,by0,bx1,by1,s.transform)
        sh=(int(round((by1-by0)/RES)),int(round((bx1-bx0)/RES)))
        d=s.read([2,3],window=w,out_shape=(2,*sh),resampling=rasterio.enums.Resampling.average,boundless=False,masked=True).filled(0)
    return bx0,by1,np.nan_to_num(d)
jobs=[]
for u in urls:
    with rasterio.open(u) as s: b=s.bounds
    ax0=max(x0,b.left); ax1=min(x1,b.right); ay0=max(y0,b.bottom); ay1=min(y1,b.top)
    if ax1-ax0<4 or ay1-ay0<4: continue
    st=2048.0
    X=np.arange(ax0,ax1,st); Y=np.arange(ay0,ay1,st)
    for x in X:
        for y in Y: 
            q0=np.ceil(x/RES)*RES; r0=np.ceil(y/RES)*RES; q1=np.floor(min(x+st,ax1)/RES)*RES; r1=np.floor(min(y+st,ay1)/RES)*RES
            if q1-q0>=RES and r1-r0>=RES: jobs.append((u,q0,r0,q1,r1))
print(len(jobs),"blocs"); t=time.time()
with ThreadPoolExecutor(16) as ex:
    for n,(bx0,by1,d) in enumerate(ex.map(job,jobs)):
        c=int(round((bx0-x0)/RES)); r=int(round((y1-by1)/RES)); h,w=d.shape[1:]
        h=min(h,H-r); w=min(w,W-c)
        out[:,r:r+h,c:c+w]=np.maximum(out[:,r:r+h,c:c+w],d[:,:h,:w])
        if n%40==0: print(n,round(time.time()-t),"s",flush=True)
with rasterio.open("raster/ob_dakar_2m.tif","w",driver="GTiff",width=W,height=H,count=2,dtype="float32",crs="EPSG:32628",transform=from_origin(x0,y1,RES,RES),compress="deflate",tiled=True) as o:
    o.write(out); o.descriptions=("hauteur","presence")
h=out[0]; p=out[1]; m=p>0.5
print("fini",round(time.time()-t),"s | hauteur bati: moyenne",h[m].mean().round(1),"p50",np.percentile(h[m],50).round(1),"p95",np.percentile(h[m],95).round(1),"max",h[m].max().round(1), "| surface batie km2", round(m.sum()*4/1e6,1))
