"""Extrait la presqu'île de Dakar depuis Overture Maps (GeoParquet public sur S3), par lectures partielles."""
import io, re, sys, time, json, os
from concurrent.futures import ThreadPoolExecutor
import requests, pyarrow as pa, pyarrow.parquet as pq, pyarrow.compute as pc

BASE = "https://overturemaps-us-west-2.s3.amazonaws.com/"
REL = "2026-12-16.0"
BBOX = (-17.56, 14.63, -17.30, 14.82)   # ouest, sud, est, nord
OUT = "overture"
os.makedirs(OUT, exist_ok=True)
S = requests.Session()
ad = requests.adapters.HTTPAdapter(pool_connections=16, pool_maxsize=16, max_retries=requests.adapters.Retry(total=5, backoff_factor=0.6, status_forcelist=[500,502,503,504]))
S.mount("https://", ad)

def ls(prefix):
    keys, tok = [], None
    while True:
        p = {"list-type": "2", "prefix": prefix}
        if tok: p["continuation-token"] = tok
        t = S.get(BASE, params=p, timeout=60).text
        for m in re.finditer(r"<Key>([^<]+)</Key>.*?<Size>(\d+)</Size>", t, re.S):
            keys.append((m.group(1), int(m.group(2))))
        m = re.search(r"<NextContinuationToken>([^<]+)</NextContinuationToken>", t)
        if not m: return keys
        tok = m.group(1)

class RangeFile(io.RawIOBase):
    def __init__(s, key, size): s.url=BASE+key; s.size=size; s.pos=0; s.cache={}
    def readable(s): return True
    def seekable(s): return True
    def tell(s): return s.pos
    def seek(s, o, w=0):
        s.pos = o if w==0 else s.pos+o if w==1 else s.size+o
        return s.pos
    def read(s, n=-1):
        if n is None or n<0: n=s.size-s.pos
        if n==0: return b""
        r=S.get(s.url, headers={"Range":f"bytes={s.pos}-{min(s.size,s.pos+n)-1}"}, timeout=120); r.raise_for_status()
        s.pos+=len(r.content); return r.content
    def readinto(s,b):
        d=s.read(len(b)); b[:len(d)]=d; return len(d)

def footer(kv):
    key,size=kv
    f=RangeFile(key,size)
    return kv, pq.ParquetFile(f, pre_buffer=False)

def groups(pf):
    md=pf.metadata; hit=[]
    idx={md.schema.column(i).path:i for i in range(md.num_columns)}
    ix=[idx[c] for c in ("bbox.xmin","bbox.xmax","bbox.ymin","bbox.ymax")]
    for g in range(md.num_row_groups):
        st=[md.row_group(g).column(i).statistics for i in ix]
        if any(x is None or not x.has_min_max for x in st): hit.append(g); continue
        if st[0].min<=BBOX[2] and st[1].max>=BBOX[0] and st[2].min<=BBOX[3] and st[3].max>=BBOX[1]: hit.append(g)
    return hit

def fetch(theme, typ):
    t0=time.time(); keys=[k for k in ls(f"release/{REL}/theme={theme}/type={typ}/") if k[0].endswith(".parquet")]
    tabs=[]; nf=0
    with ThreadPoolExecutor(12) as ex:
        for kv,pf in ex.map(footer, keys):
            hs=groups(pf)
            if not hs: continue
            nf+=1
            for g in hs:
                t=pf.read_row_group(g)
                b=t["bbox"].combine_chunks()
                x0,x1,y0,y1=(pc.struct_field(b,n) for n in ("xmin","xmax","ymin","ymax"))
                m=pc.and_(pc.and_(pc.less_equal(x0,BBOX[2]),pc.greater_equal(x1,BBOX[0])),pc.and_(pc.less_equal(y0,BBOX[3]),pc.greater_equal(y1,BBOX[1])))
                t=t.filter(m)
                if t.num_rows: tabs.append(t)
    if not tabs: print(theme,typ,"AUCUNE DONNEE"); return
    t=pa.concat_tables(tabs, promote_options="default")
    pq.write_table(t, f"{OUT}/{theme}_{typ}.parquet")
    print(f"{theme}/{typ}: {t.num_rows} objets, {nf}/{len(keys)} fichiers utiles, {time.time()-t0:.0f}s", flush=True)

for a in sys.argv[1:]:
    fetch(*a.split("/"))
