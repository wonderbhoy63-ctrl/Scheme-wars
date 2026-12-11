import pyarrow.fs as fs, time
s3 = fs.S3FileSystem(anonymous=True, region="us-west-2", proxy_options="http://127.0.0.1:41427")
t=time.time()
infos = s3.get_file_info(fs.FileSelector("overturemaps-us-west-2/release/2026-11-18.0/theme=buildings/type=building/"))
print(len(infos), infos[0].path, infos[0].size, time.time()-t)
