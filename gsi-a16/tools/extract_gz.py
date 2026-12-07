import gzip
import shutil
import sys

if len(sys.argv) != 3:
    raise SystemExit("usage: extract_gz.py <src.gz> <dst>")

src, dst = sys.argv[1], sys.argv[2]
with gzip.open(src, "rb") as f_in, open(dst, "wb") as f_out:
    shutil.copyfileobj(f_in, f_out, length=16 * 1024 * 1024)
print(f"extracted {src} -> {dst}")
