#!/usr/bin/env python3
"""生成可无缝平铺的大理石贴图（512×512 PNG），给凯旋门用。
用法：python3 tools/make_marble.py [输出路径]
原理：整数波矢的正弦叠加（天然周期平铺）+ |sin| 拉出纹路。
"""
import sys
import zlib
import struct
import numpy as np

N = 512
rng = np.random.default_rng(20261101)

yy, xx = np.mgrid[0:N, 0:N] / float(N)

# 湍流场：整数波矢的正弦叠加，天然周期平铺，用来把直线纹路揉成大理石脉
turb = np.zeros((N, N))
for i in range(12):
    kx = int(rng.integers(-5, 6))
    ky = int(rng.integers(-5, 6))
    if kx == 0 and ky == 0:
        kx = 1
    amp = float(rng.uniform(0.35, 0.9)) / (1.0 + 0.5 * i)
    ph = float(rng.uniform(0.0, 2.0 * np.pi))
    turb += amp * np.sin(2.0 * np.pi * (kx * xx + ky * yy) + ph)


def vein_band(kx, ky, sharp, twist, offset):
    ph = 2.0 * np.pi * (kx * xx + ky * yy) + turb * twist + offset
    return (0.5 + 0.5 * np.sin(ph)) ** sharp


# 主脉（粗、长）+ 次脉（细、另一个方向）+ 极细的碎纹
vein = 0.78 * vein_band(6, 3, 26, 1.0, 0.0)
vein += 0.45 * vein_band(2, 7, 42, 1.7, 2.1)
vein += 0.28 * vein_band(9, -5, 60, 2.4, 4.4)
vein = np.clip(vein, 0.0, 1.0) ** 0.95 * 0.72

base = np.array([0.945, 0.932, 0.905])
dark = np.array([0.800, 0.806, 0.818])
img = base[None, None, :] * (1.0 - vein[..., None]) + dark[None, None, :] * vein[..., None]

# 一点大尺度色差，避免整块死白
warm = 0.02 * np.sin(2.0 * np.pi * (2 * xx + 3 * yy))
img[..., 0] += warm
img[..., 2] -= warm

data = np.clip(img * 255.0, 0, 255).astype(np.uint8)


def write_png(path, arr):
    h, w, _ = arr.shape
    raw = b"".join(b"\x00" + arr[y].tobytes() for y in range(h))

    def chunk(tag, payload):
        c = struct.pack(">I", len(payload)) + tag + payload
        return c + struct.pack(">I", zlib.crc32(tag + payload) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


out = sys.argv[1] if len(sys.argv) > 1 else "assets/tex/marble.png"
import os

os.makedirs(os.path.dirname(out), exist_ok=True)
write_png(out, data)
print("wrote", out, data.shape, "均值", data.reshape(-1, 3).mean(axis=0))
