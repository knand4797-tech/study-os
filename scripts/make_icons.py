"""Creates simple placeholder PWA icons (solid teal with a white block). Stdlib only: python3 scripts/make_icons.py"""
import struct, zlib, os
def png(size, path):
  teal, white = (15, 118, 110), (255, 255, 255)
  lo, hi = size // 4, size - size // 4
  rows = b""
  for y in range(size):
    row = b"\x00"
    for x in range(size):
      row += bytes(white if lo <= x < hi and lo <= y < hi and (x - lo) // max(1, size // 16) % 2 == 0 else teal)
    rows += row
  def chunk(t, d): c = struct.pack(">I", len(d)) + t + d; return c + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
  data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b"")
  open(path, "wb").write(data)
os.makedirs("public", exist_ok=True)
png(192, "public/pwa-192.png"); png(512, "public/pwa-512.png"); print("icons written")
