import pyarrow.fs as fs,pyarrow.dataset as ds,pyarrow.compute as pc,pyarrow.parquet as pq,os,sys,time
from urllib.parse import urlparse
p=os.environ.get('HTTPS_PROXY') or os.environ.get('https_proxy');k=dict(anonymous=True,region='us-west-2')
if p:k['proxy_options']=p
from pyarrow.fs import initialize_s3,S3FileSystem
try:f=S3FileSystem(**k)
except TypeError:f=S3FileSystem(**k)
B=(35.13,31.72,35.27,31.85);b=pc.field('bbox')
flt=(pc.field('bbox','xmin')<B[2])&(pc.field('bbox','xmax')>B[0])&(pc.field('bbox','ymin')<B[3])&(pc.field('bbox','ymax')>B[1])
th,ty,cols=sys.argv[1],sys.argv[2],sys.argv[3].split(',');t=time.time()
d=ds.dataset(f'overturemaps-us-west-2/release/2026-12-16.0/theme={th}/type={ty}/',filesystem=f,format='parquet');print(len(d.files),flush=True)
T=d.to_table(filter=flt,columns=cols);pq.write_table(T,ty+'.parquet');print(ty,T.num_rows,round(time.time()-t),flush=True)
