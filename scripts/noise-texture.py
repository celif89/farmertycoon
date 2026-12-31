#!/usr/bin/env python3
"""Tekstura szumu dla shaderów widoku Godota: godot/assets/textures/noise.png (256×256, bezszwowa).
R – miękkie plamy (kępy łąki, nierówny tynk), G – drobne ziarno, B – źdźbła trawy (krótkie kreski).
Uruchom tylko, gdy zmieniasz wzór:  python3 scripts/noise-texture.py   (wymaga numpy i Pillow)
"""
import os

import numpy as np
from PIL import Image

N = 256
rng = np.random.default_rng(7)


def band(lo, hi, power):
    """Bezszwowy szum: losowe widmo w paśmie częstotliwości lo..hi (im wyższa częstotliwość, tym słabiej)."""
    f = np.fft.fftfreq(N) * N
    r = np.hypot(*np.meshgrid(f, f))
    amp = np.where((r >= lo) & (r <= hi), np.maximum(r, 1) ** -power, 0)
    x = np.fft.ifft2(amp * np.exp(2j * np.pi * rng.random((N, N)))).real
    # wyrównany histogram – każdy odcień równie częsty (łatwe progi w shaderze)
    ranks = x.ravel().argsort().argsort().reshape(N, N)
    return ranks / (N * N - 1)


def blades():
    """Krótkie, prawie pionowe kreski z jaśniejszym czubkiem, zawijane na brzegach."""
    img = np.full((N, N), 0.45)
    for _ in range(2600):
        x, y = rng.random(2) * N
        length, lean, tone = rng.uniform(7, 17), rng.uniform(-0.35, 0.35), rng.uniform(-0.3, 0.3)
        for t in np.linspace(0, 1, int(length * 2)):
            px, py = int(x + lean * length * t) % N, int(y - length * t) % N
            img[py, px] = np.clip(0.42 + tone + 0.25 * t, 0, 1)
    return img


out = np.dstack([band(2, 24, 1.7), band(12, 110, 0.6), blades()])
path = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'godot', 'assets', 'textures', 'noise.png')
Image.fromarray((out * 255).round().astype(np.uint8)).save(path, optimize=True)
print(path, os.path.getsize(path) // 1024, 'KB')
