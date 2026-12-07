import lzma
import shutil
import sys

if len(sys.argv) != 3:
    raise SystemExit("usage: extract_xz.py <src.xz> <dst>")

src, dst = sys.argv[1], sys.argv[2]
with lzma.open(src, "rb") as f_in, open(dst, "wb") as f_out:
    shutil.copyfileobj(f_in, f_out, length=16 * 1024 * 1024)
print(f"extracted {src} -> {dst}")
