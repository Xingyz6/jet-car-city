#!/usr/bin/env python3
"""裁掉 PNG 底部/顶部的若干像素（不依赖 PIL）。
用法：python3 tools/crop_png.py 输入.png 输出.png --bottom 90
支持 8 位 RGB / RGBA、非隔行 PNG（Godot 截图就是这个格式）。
"""
import struct
import sys
import zlib


def read_png(path):
    data = open(path, "rb").read()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", "不是 PNG"
    pos = 8
    idat = b""
    w = h = bit = ctype = 0
    while pos < len(data):
        (length,) = struct.unpack(">I", data[pos:pos + 4])
        tag = data[pos + 4:pos + 8]
        payload = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if tag == b"IHDR":
            w, h, bit, ctype, comp, filt, inter = struct.unpack(">IIBBBBB", payload)
            assert bit == 8 and ctype in (2, 6) and inter == 0, "只支持 8 位 RGB/RGBA 非隔行"
        elif tag == b"IDAT":
            idat += payload
        elif tag == b"IEND":
            break
    channels = 3 if ctype == 2 else 4
    raw = zlib.decompress(idat)
    stride = w * channels
    out = bytearray(h * stride)
    prev = bytearray(stride)
    p = 0
    for y in range(h):
        ft = raw[p]
        p += 1
        line = bytearray(raw[p:p + stride])
        p += stride
        if ft == 1:
            for i in range(channels, stride):
                line[i] = (line[i] + line[i - channels]) & 0xFF
        elif ft == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 0xFF
        elif ft == 3:
            for i in range(stride):
                left = line[i - channels] if i >= channels else 0
                line[i] = (line[i] + ((left + prev[i]) >> 1)) & 0xFF
        elif ft == 4:
            for i in range(stride):
                a = line[i - channels] if i >= channels else 0
                b = prev[i]
                c = prev[i - channels] if i >= channels else 0
                pa, pb, pc = abs(b - c), abs(a - c), abs(a + b - 2 * c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                line[i] = (line[i] + pr) & 0xFF
        out[y * stride:(y + 1) * stride] = line
        prev = line
    return w, h, channels, out


def write_png(path, w, h, channels, pixels):
    ctype = 2 if channels == 3 else 6
    stride = w * channels
    raw = b"".join(b"\x00" + bytes(pixels[y * stride:(y + 1) * stride]) for y in range(h))

    def chunk(tag, payload):
        return (struct.pack(">I", len(payload)) + tag + payload
                + struct.pack(">I", zlib.crc32(tag + payload) & 0xFFFFFFFF))

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, ctype, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 6))
    png += chunk(b"IEND", b"")
    open(path, "wb").write(png)


def main():
    args = sys.argv[1:]
    if len(args) < 2:
        print(__doc__)
        return
    src, dst = args[0], args[1]
    bottom = top = 0
    if "--bottom" in args:
        bottom = int(args[args.index("--bottom") + 1])
    if "--top" in args:
        top = int(args[args.index("--top") + 1])
    w, h, ch, px = read_png(src)
    stride = w * ch
    y0 = top
    y1 = h - bottom
    assert y1 > y0
    write_png(dst, w, y1 - y0, ch, px[y0 * stride:y1 * stride])
    print(f"{src} {w}x{h} -> {dst} {w}x{y1 - y0}（裁顶 {top} 底 {bottom}）")


main()
