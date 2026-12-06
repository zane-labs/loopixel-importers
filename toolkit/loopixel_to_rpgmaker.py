#!/usr/bin/env python3
"""Convert a Loopixel 4-direction walk sheet (4 rows x 8 frames) into an RPG Maker MV/MZ 3x4 sheet.
Preserves compatibility with the standalone loopixel_to_rpgmaker.py entrypoint (MIT License).
"""
from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np
from PIL import Image

from loopixel_toolkit import clean_transparent_halo, convert_rpgmaker


def main() -> None:
    parser = argparse.ArgumentParser(description="Convert Loopixel 4-dir sheet to RPG Maker MV/MZ 3x4 layout")
    parser.add_argument("input", type=Path, help="Path to 4-direction sprite_*.png")
    parser.add_argument("output", type=Path, help="Output PNG path (prefix with $ for single character)")
    parser.add_argument("--frames", default="0,2,4", help="Three frame indices from 0..7 (default 0,2,4)")
    parser.add_argument("--clean", action="store_true", help="Run transparent halo cleanup before packing")
    args = parser.parse_args()

    arr = np.asarray(Image.open(args.input).convert("RGBA"), dtype=np.uint8)
    if args.clean:
        arr, stats = clean_transparent_halo(arr)
        print(f"Cleaned halo: {stats}")
    idxs = tuple(int(x.strip()) for x in args.frames.split(","))
    if len(idxs) != 3:
        raise SystemExit("--frames must specify 3 indices, e.g. 0,2,4")
    convert_rpgmaker(arr, args.output, idxs)  # type: ignore[arg-type]
    print(f"Wrote {args.output} (144x192, 3x4 48px frames {idxs})")


if __name__ == "__main__":
    main()
