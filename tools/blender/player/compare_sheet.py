"""Side-by-side review sheet: reference photo next to an in-engine render.

Run headless:
  Blender -b --factory-startup --python tools/blender/player/compare_sheet.py -- \
      <reference.jpg> <render.png> <out.png> [height]

Both images are scaled to the same height (default 900 px) and placed left to right.
Used for the self-review of the player head (screenshots/player/compare_*.png).
"""
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pngio import write_png  # noqa: E402


def load_rgb(path):
    image = bpy.data.images.load(path)
    width, height = image.size
    pixels = np.array(image.pixels[:], dtype=np.float32).reshape(height, width, 4)
    return pixels[::-1, :, :3]  # Blender stores rows bottom-up


def resize_to_height(rgb, target_height):
    height, width, _ = rgb.shape
    target_width = max(1, round(width * target_height / height))
    rows = np.clip((np.arange(target_height) + 0.5) * height / target_height, 0, height - 1).astype(int)
    cols = np.clip((np.arange(target_width) + 0.5) * width / target_width, 0, width - 1).astype(int)
    return rgb[rows][:, cols]


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    reference_path, render_path, out_path = args[:3]
    target_height = int(args[3]) if len(args) > 3 else 900
    reference = resize_to_height(load_rgb(reference_path), target_height)
    render = resize_to_height(load_rgb(render_path), target_height)
    gap = np.ones((target_height, 16, 3), dtype=np.float32)
    sheet = np.concatenate([reference, gap, render], axis=1)
    write_png(out_path, sheet)


main()
