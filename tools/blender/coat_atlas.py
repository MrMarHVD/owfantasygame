"""Generate the shared cutout atlas. Run via python3 tools/blender/coat_atlas.py."""
import math
import random
import struct
import zlib
from pathlib import Path


def chunk(name, data):
    return struct.pack('>I', len(data)) + name + data + struct.pack('>I', zlib.crc32(name + data))


def atlas():
    # First three columns are straight, swept and irregular locks. The last is crimped wool.
    rng = random.Random(127)
    pixels = bytearray(512 * 256 * 4)
    for col in range(4):
        for i in range(12):
            x = (i + rng.random()) / 12
            height = rng.uniform(.67, .99)
            phase = rng.random() * math.tau
            bend = rng.uniform(-.13, .13)
            pigment = rng.uniform(.58, 1)
            for row in range(int(height * 256)):
                t = row / 256
                w = (.5 - t / 2)
                crimp = (col + 1) * .007 if col != 3 else .13
                center = .5 + w * (2*x - 1 + bend * t + crimp * math.sin(t * (27 if col == 3 else 7) + phase))
                radius = 128 * (.046 if col == 3 else .039) * (1 - (t/height)**1.85)
                for k in range(max(1, int(128*center - radius)), min(127, int(128*center + radius + 1))):
                    strength = max(0, min(1, radius - abs(k - 128 * center) + .5))
                    p = ((255-row) * 512 + 128 * col + k) * 4
                    if strength * 255 > pixels[p+3]:
                        pixels[p:p+4] = bytes([int(255*pigment)] * 3 + [int(strength * 255)])
    image = b''.join(b'\x00' + pixels[i:i+2048] for i in range(0, len(pixels), 2048))
    return (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>2I5B', 512, 256, 8, 6, 0, 0, 0))
            + chunk(b'IDAT', zlib.compress(image)) + chunk(b'IEND', b''))


if __name__ == '__main__':
    (Path(__file__).resolve().parents[2] / 'assets/shaders/coat_locks.png').write_bytes(atlas())
