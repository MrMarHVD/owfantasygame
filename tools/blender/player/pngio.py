"""Minimal PNG writer for numpy arrays (no bpy needed; runs in Blender's bundled Python)."""
import struct
import zlib

import numpy as np


def write_png(path, pixels):
    """pixels: float array HxWxC (C = 1, 3 or 4) in [0, 1], written as 8-bit."""
    data = np.clip(np.round(pixels * 255.0), 0, 255).astype(np.uint8)
    if data.ndim == 2:
        data = data[:, :, None]
    height, width, channels = data.shape
    colour_type = {1: 0, 3: 2, 4: 6}[channels]
    raw = np.concatenate([np.zeros((height, 1), np.uint8), data.reshape(height, width * channels)], axis=1).tobytes()

    def chunk(tag, payload):
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", zlib.crc32(tag + payload) & 0xFFFFFFFF)

    with open(path, "wb") as out:
        out.write(b"\x89PNG\r\n\x1a\n")
        out.write(chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, colour_type, 0, 0, 0)))
        out.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        out.write(chunk(b"IEND", b""))
