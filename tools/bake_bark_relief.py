"""Bake periodic bark relief. Run with uv run --with numpy --with pillow tools/bake_bark_relief.py."""

from pathlib import Path

import numpy as np
from PIL import Image


def bake(source):
    # Integrate OpenGL normal slopes on a wrapping grid. The screened Poisson
    # solve suppresses broad drift from scan lighting and JPEG quantisation.
    # Image rows run down, opposite the normal map's positive Y axis.
    side = 512
    scan = Image.open(source).resize((side, side), Image.Resampling.LANCZOS)
    x, y, z = np.moveaxis(np.asarray(scan, dtype=float) / 127.5 - 1, 2, 0)
    z = np.maximum(z, 0.33)
    ky, kx = np.ogrid[:side, :side]
    freq = np.fft.fftfreq(side) * (2j * np.pi)
    dx, dy = freq[kx], freq[ky]
    divergence = dx * np.fft.fft2(-x / z) + dy * np.fft.fft2(y / z)
    heights = divergence / (dx**2 + dy**2 - (np.pi / 64)**2)
    h = np.fft.ifft2(heights).real
    low, high = np.percentile(h, (0.5, 99.5))
    height = np.clip((h - low) / (high - low), 0, 1)

    # Estimate how much of the sky is hidden by the lips of each fissure.
    # Compare opposing neighbours to keep a slanted plane fully exposed.
    cavity = 0
    for radius in (2, 5, 13, 27):
        around = sum(np.roll(height, r, axis) for axis in (0, 1) for r in (-radius, radius))
        cavity += np.maximum(around * 0.25 - height, 0) / radius

    # Keep the broad slopes separate from the fine original normal scan.
    # R height, G sky visibility, BA ridge normals in OpenGL convention.
    smooth = heights * np.exp(0.5 * 2.3**2 * (dx**2 + dy**2))
    nx = -np.fft.ifft2(smooth * dx).real
    ny = np.fft.ifft2(smooth * dy).real
    length = np.sqrt(1 + nx**2 + ny**2)
    data = np.stack((height, np.exp(-4 * cavity), 0.5 + nx / length, 0.5 + ny / length), axis=2)
    packed = np.rint(np.clip(data, 0, 1) * 255).astype(np.uint8)
    Image.fromarray(packed).save(source.with_name(source.name.replace("NormalGL.jpg", "Relief.png")))


if __name__ == "__main__":
    directory = Path(__file__).resolve().parents[1] / "assets/textures/vegetation"
    for path in sorted(directory.glob("Bark*_NormalGL.jpg")):
        bake(path)
