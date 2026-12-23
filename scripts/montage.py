#!/usr/bin/env python3
"""Tile phone screenshots into one labelled image: montage.py <out.png> <shot.png>..."""
import sys
from pathlib import Path

from PIL import Image, ImageDraw

W, H, LABEL = 375, 812, 30


def main():
    files = sys.argv[2:]
    cols = min(6, len(files))
    rows = (len(files) + cols - 1) // cols
    out = Image.new('RGB', (cols * (W + 10), rows * (H + LABEL)), (255, 0, 255))
    draw = ImageDraw.Draw(out)
    for i, f in enumerate(files):
        x, y = (i % cols) * (W + 10), (i // cols) * (H + LABEL)
        out.paste(Image.open(f).convert('RGB').resize((W, H)), (x, y + LABEL))
        draw.rectangle([x, y, x + W, y + LABEL], fill=(0, 0, 0))
        draw.text((x + 8, y + 8), Path(f).stem, fill=(255, 255, 255))
    out.save(sys.argv[1])


if __name__ == '__main__':
    main()
