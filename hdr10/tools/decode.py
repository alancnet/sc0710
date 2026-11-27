#!/usr/bin/env python3
"""Decode MK.2 capture dumps (8-bit YUYV, 10-bit wire modes 1/2) and report
statistics; optionally write a tonemapped WebP preview.

usage: decode.py KIND FILE [--w 3840 --h 2160 --frame 0 --webp out.webp]
KIND: yuyv | p010 | m1 (rows Y,Y,CbCr, 16-bit LE) | m2 (rows Y,Y,CbCr, packed 10-bit)
"""
import argparse, sys
import numpy as np


def unpack10(buf):
    """4 samples per 5 bytes, LSB first -> uint16 0..1023."""
    b = np.frombuffer(buf, np.uint8).reshape(-1, 5).astype(np.uint16)
    s0 = b[:, 0] | ((b[:, 1] & 0x03) << 8)
    s1 = (b[:, 1] >> 2) | ((b[:, 2] & 0x0f) << 6)
    s2 = (b[:, 2] >> 4) | ((b[:, 3] & 0x3f) << 4)
    s3 = (b[:, 3] >> 6) | (b[:, 4] << 2)
    return np.stack([s0, s1, s2, s3], 1).reshape(-1)


def frame_bytes(kind, w, h):
    return {'yuyv': w * h * 2, 'p010': w * h * 3, 'm1': w * h * 3, 'm2': w * h * 15 // 8}[kind]


def decode(kind, raw, w, h):
    """-> Y (h,w), Cb, Cr (h/2 or h, w/2) as float 10-bit code values."""
    if kind == 'yuyv':
        a = np.frombuffer(raw, np.uint8).reshape(h, w // 2, 4).astype(np.float32) * 4
        Y = np.empty((h, w), np.float32)
        Y[:, 0::2] = a[:, :, 0]
        Y[:, 1::2] = a[:, :, 2]
        return Y, a[:, :, 1], a[:, :, 3]
    if kind == 'p010':
        a = np.frombuffer(raw, '<u2').astype(np.float32) / 64
        C = a[w * h:].reshape(h // 2, w)
        return a[:w * h].reshape(h, w), C[:, 0::2], C[:, 1::2]
    if kind == 'm1':
        rows = np.frombuffer(raw, '<u2').reshape(h // 2, 3, w)
        Y = rows[:, 0:2, :].reshape(h, w).astype(np.float32) / 64
        C = rows[:, 2, :].astype(np.float32) / 64
        return Y, C[:, 0::2], C[:, 1::2]
    if kind == 'm2':
        lb = w * 5 // 4
        rows = np.frombuffer(raw, np.uint8).reshape(h // 2, 3, lb)
        Y = unpack10(rows[:, 0:2, :].tobytes()).reshape(h, w).astype(np.float32)
        C = unpack10(rows[:, 2, :].tobytes()).reshape(h // 2, w).astype(np.float32)
        return Y, C[:, 0::2], C[:, 1::2]
    raise SystemExit('unknown kind')


def pq_eotf(e):
    m1, m2, c1, c2, c3 = 0.1593017578125, 78.84375, 0.8359375, 18.8515625, 18.6875
    ep = np.power(np.clip(e, 0, 1), 1 / m2)
    return 10000 * np.power(np.maximum(ep - c1, 0) / (c2 - c3 * ep), 1 / m1)


def preview(Y, Cb, Cr, path, sdr_white=203.0):
    h, w = Y.shape
    # chroma to full res (nearest)
    Cb = np.repeat(np.repeat(Cb, h // Cb.shape[0], 0), 2, 1)[:h, :w]
    Cr = np.repeat(np.repeat(Cr, h // Cr.shape[0], 0), 2, 1)[:h, :w]
    y = (Y - 64) / 876
    cb = (Cb - 512) / 896
    cr = (Cr - 512) / 896
    # BT.2020 non-constant luminance
    r = y + 1.4746 * cr
    b = y + 1.8814 * cb
    g = (y - 0.2627 * r - 0.0593 * b) / 0.6780
    rgb = np.stack([r, g, b], -1)
    lin = pq_eotf(rgb) / sdr_white  # 1.0 = SDR white
    M = np.array([[1.6605, -0.5876, -0.0728],
                  [-0.1246, 1.1329, -0.0083],
                  [-0.0182, -0.1006, 1.1187]], np.float32)  # 2020 -> 709
    lin = np.clip(lin @ M.T, 0, None)
    lin = lin / (1 + lin / 4.0) * (1 + 1 / 4.0)  # gentle Reinhard, white 1 -> ~1
    srgb = np.where(lin <= 0.0031308, 12.92 * lin, 1.055 * np.power(lin, 1 / 2.4) - 0.055)
    img = (np.clip(srgb, 0, 1) * 255 + 0.5).astype(np.uint8)
    from PIL import Image
    im = Image.fromarray(img)
    if w > 1920:
        im = im.resize((1920, h * 1920 // w), Image.LANCZOS)
    im.save(path, 'WEBP', quality=80)


def stats(name, a):
    ai = a.astype(np.int32)
    lo2 = np.bincount((ai & 3).ravel(), minlength=4) / ai.size
    print(f'{name}: min {ai.min()} max {ai.max()} mean {ai.mean():.1f} '
          f'unique {np.unique(ai).size} low2bits {np.round(lo2, 3).tolist()}')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('kind'); ap.add_argument('file')
    ap.add_argument('--w', type=int, default=3840); ap.add_argument('--h', type=int, default=2160)
    ap.add_argument('--frame', type=int, default=0)
    ap.add_argument('--webp')
    a = ap.parse_args()
    fb = frame_bytes(a.kind, a.w, a.h)
    data = open(a.file, 'rb').read()
    print(f'file {len(data)} bytes = {len(data) / fb:.4f} frames of {fb}')
    raw = data[a.frame * fb:(a.frame + 1) * fb]
    if len(raw) < fb:
        sys.exit('short frame')
    Y, Cb, Cr = decode(a.kind, raw, a.w, a.h)
    stats('Y ', Y); stats('Cb', Cb); stats('Cr', Cr)
    # vertical smoothness check: mean |row diff| luma vs a 1-row shift
    d1 = np.abs(np.diff(Y, axis=0)).mean()
    print(f'Y mean |row-to-row diff| {d1:.2f}, |col diff| {np.abs(np.diff(Y, axis=1)).mean():.2f}')
    if a.webp:
        preview(Y, Cb, Cr, a.webp)
        print('wrote', a.webp)


if __name__ == '__main__':
    main()
