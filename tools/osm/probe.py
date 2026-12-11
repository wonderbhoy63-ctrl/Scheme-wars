import duckdb, os, time
con = duckdb.connect()
con.execute("INSTALL httpfs; LOAD httpfs;")
con.execute("SET s3_region='us-west-2'")
t=time.time()
print(con.execute("""SELECT count(*) FROM read_parquet('s3://overturemaps-us-west-2/release/2026-11-18.0/theme=transportation/type=segment/*', hive_partitioning=1)
 WHERE bbox.xmin > -4.30 AND bbox.xmax < -4.28 AND bbox.ymin > 55.85 AND bbox.ymax < 55.86""").fetchall(), time.time()-t)
