#!/usr/bin/env python3
"""Automated test suite for Loopixel Importers & Halo Cleaner (MIT License)."""
from __future__ import annotations

import json
import re
import sys
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[1]
TOOLKIT_DIR = REPO_ROOT / "toolkit"
sys.path.insert(0, str(TOOLKIT_DIR))

import loopixel_toolkit as lt  # noqa: E402

def _find_loopixel_root() -> Path | None:
    for parent in REPO_ROOT.parents:
        if (parent / "public/demo/v2/pirate-sheet-64.png").is_file():
            return parent
    return None


LOOPIXEL_ROOT = _find_loopixel_root()
_SYNTH_TMP: tempfile.TemporaryDirectory[str] | None = None

if LOOPIXEL_ROOT is not None:
    PIRATE_PNG = LOOPIXEL_ROOT / "public/demo/v2/pirate-sheet-64.png"
    PIRATE_ATLAS = LOOPIXEL_ROOT / "public/guides/pygame/atlas_64.json"
    KNIGHT_PNG = LOOPIXEL_ROOT / "work/cc0-1125/knight_heavy_slash/sprite_64.png"
    KNIGHT_ATLAS = LOOPIXEL_ROOT / "work/cc0-1125/knight_heavy_slash/atlas_64.json"
else:
    _SYNTH_TMP = tempfile.TemporaryDirectory()
    _tmp_dir = Path(_SYNTH_TMP.name)
    PIRATE_PNG = _tmp_dir / "pirate-sheet-64.png"
    PIRATE_ATLAS = _tmp_dir / "pirate_atlas_64.json"
    KNIGHT_PNG = _tmp_dir / "knight-slash-64.png"
    KNIGHT_ATLAS = _tmp_dir / "knight_atlas_64.json"

    _quad = np.zeros((256, 512, 4), dtype=np.uint8)
    _quad_frames = []
    for _r, _anim in enumerate(("walk_front", "walk_right", "walk_back", "walk_left")):
        for _c in range(8):
            _quad[_r * 64 + 12 : _r * 64 + 52, _c * 64 + 16 : _c * 64 + 48] = [180, 90, 50, 255]
            _quad_frames.append({"filename": f"{_anim}_{_c}", "frame": {"x": _c * 64, "y": _r * 64, "w": 64, "h": 64}})
    Image.fromarray(_quad, "RGBA").save(PIRATE_PNG)
    PIRATE_ATLAS.write_text(json.dumps({"frames": _quad_frames, "meta": {"fps": 10, "loop": True}}), encoding="utf-8")

    _single = np.zeros((64, 512, 4), dtype=np.uint8)
    _single_frames = []
    for _c in range(8):
        _single[12:52, _c * 64 + 16 : _c * 64 + 48] = [120, 140, 200, 255]
        _single_frames.append({"filename": f"heavy_slash_{_c}", "frame": {"x": _c * 64, "y": 0, "w": 64, "h": 64}})
    Image.fromarray(_single, "RGBA").save(KNIGHT_PNG)
    KNIGHT_ATLAS.write_text(json.dumps({"frames": _single_frames, "meta": {"fps": 10, "loop": True}}), encoding="utf-8")


class TestLoopixelToolkit(unittest.TestCase):
    def test_real_quad_sheet_and_atlas_to_godot_tres(self) -> None:
        self.assertTrue(PIRATE_PNG.is_file(), f"Missing fixture: {PIRATE_PNG}")
        self.assertTrue(PIRATE_ATLAS.is_file(), f"Missing fixture: {PIRATE_ATLAS}")
        img = Image.open(PIRATE_PNG).convert("RGBA")
        spec = lt.resolve_spec(PIRATE_PNG, img.width, img.height, PIRATE_ATLAS)
        self.assertEqual(spec["cell_w"], 64)
        self.assertEqual(list(spec["animations"].keys()), ["walk_front", "walk_right", "walk_back", "walk_left"])
        for anim, frames in spec["animations"].items():
            self.assertEqual(len(frames), 8, f"{anim} should have 8 frames")

        with tempfile.TemporaryDirectory() as tmp:
            tres = Path(tmp) / "pirate_frames.tres"
            lt.write_godot_tres(spec, tres, "res://pirate-sheet-64.png")
            txt = tres.read_text(encoding="utf-8")
            self.assertIn('[gd_resource type="SpriteFrames" format=3]', txt)
            self.assertIn('path="res://pirate-sheet-64.png"', txt)
            self.assertEqual(len(re.findall(r'\[sub_resource type="AtlasTexture"', txt)), 32)
            for anim in ("walk_front", "walk_right", "walk_back", "walk_left"):
                self.assertIn(f'&"{anim}"', txt)
            self.assertIn('"loop": true,', txt)
            self.assertIn("Rect2(448, 192, 64, 64)", txt)

    def test_real_single_sheet_to_unity_manifest_bottom_up_y(self) -> None:
        self.assertTrue(KNIGHT_PNG.is_file(), f"Missing fixture: {KNIGHT_PNG}")
        img = Image.open(KNIGHT_PNG).convert("RGBA")
        spec = lt.resolve_spec(KNIGHT_PNG, img.width, img.height, KNIGHT_ATLAS)
        self.assertEqual(spec["cell_w"], 64)
        with tempfile.TemporaryDirectory() as tmp:
            man_path = Path(tmp) / "knight_unity.json"
            lt.write_unity_manifest(spec, img.width, img.height, man_path, KNIGHT_PNG.name)
            payload = json.loads(man_path.read_text(encoding="utf-8"))
            self.assertEqual(payload["pixelsPerUnit"], 64)
            self.assertEqual(payload["filterMode"], "Point")
            self.assertEqual(len(payload["sprites"]), 8)
            self.assertEqual(payload["sprites"][0]["rect"], {"x": 0, "y": 0, "w": 64, "h": 64})
            self.assertEqual(payload["sprites"][7]["rect"], {"x": 448, "y": 0, "w": 64, "h": 64})

    def test_halo_cleaner_strips_semi_alpha_chroma_and_specks(self) -> None:
        base = np.asarray(Image.open(PIRATE_PNG).convert("RGBA"), dtype=np.uint8)
        dirty = base.copy()
        alpha = dirty[..., 3] > 0

        # Inject magenta halo on 1px outer transparent neighbors, semi-alpha on edges, and isolated 1px specks
        edge_outside = (
            lt._shift(alpha, 1, 0) | lt._shift(alpha, -1, 0) | lt._shift(alpha, 0, 1) | lt._shift(alpha, 0, -1)
        ) & ~alpha
        ys, xs = np.where(edge_outside)
        self.assertGreater(len(ys), 50)
        # Hard magenta spill + semi-transparent fringe
        dirty[ys[::2], xs[::2]] = [245, 20, 245, 220]
        dirty[ys[1::2], xs[1::2]] = [160, 40, 160, 90]
        # Floating 1px specks in empty corners
        dirty[2, 2] = [255, 0, 255, 255]
        dirty[3, 60] = [30, 255, 30, 255]

        before = lt.inspect_rgba(dirty)
        self.assertGreater(before["semi_alpha_px"], 0)
        self.assertGreater(before["magenta_band_px"], 0)
        self.assertGreater(before["isolated_specks"], 0)

        cleaned, stats = lt.clean_transparent_halo(dirty, chroma_mode="auto")
        after = lt.inspect_rgba(cleaned)
        self.assertEqual(after["semi_alpha_px"], 0)
        self.assertEqual(after["magenta_band_px"], 0)
        self.assertEqual(after["green_band_px"], 0)
        self.assertEqual(after["isolated_specks"], 0)
        self.assertEqual(stats["detected_chroma"], "magenta")

        # Interior subject pixels must remain untouched
        interior = lt._erode(alpha, 3)
        self.assertTrue(np.array_equal(cleaned[interior], base[interior]))

    def test_green_despill_cleaner(self) -> None:
        base = np.asarray(Image.open(KNIGHT_PNG).convert("RGBA"), dtype=np.uint8)
        dirty = base.copy()
        alpha = dirty[..., 3] > 0
        edge_outside = (
            lt._shift(alpha, 1, 0) | lt._shift(alpha, -1, 0) | lt._shift(alpha, 0, 1) | lt._shift(alpha, 0, -1)
        ) & ~alpha
        ys, xs = np.where(edge_outside)
        dirty[ys, xs] = [20, 245, 20, 200]
        dirty[1, 1] = [10, 240, 10, 255]

        cleaned, stats = lt.clean_transparent_halo(dirty, chroma_mode="auto")
        after = lt.inspect_rgba(cleaned)
        self.assertEqual(stats["detected_chroma"], "green")
        self.assertEqual(after["semi_alpha_px"], 0)
        self.assertEqual(after["green_band_px"], 0)
        self.assertEqual(after["g_lean40_px"], 0)
        self.assertEqual(after["isolated_specks"], 0)

    def test_rpgmaker_conversion_dimensions_and_alpha(self) -> None:
        arr = np.asarray(Image.open(PIRATE_PNG).convert("RGBA"), dtype=np.uint8)
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / "$Pirate.png"
            lt.convert_rpgmaker(arr, out, (0, 2, 4))
            res = Image.open(out)
            self.assertEqual(res.size, (144, 192))
            self.assertEqual(res.mode, "RGBA")
            stats = lt.inspect_rgba(np.asarray(res, dtype=np.uint8))
            self.assertEqual(stats["semi_alpha_px"], 0)

    def test_repo_packaging_and_skill_frontmatter(self) -> None:
        self.assertTrue((REPO_ROOT / "addons/loopixel_importer/plugin.cfg").is_file())
        self.assertTrue((REPO_ROOT / "addons/loopixel_importer/icon.png").is_file())
        self.assertTrue((REPO_ROOT / "aseprite-extension/package.json").is_file())
        pkg = json.loads((REPO_ROOT / "aseprite-extension/package.json").read_text(encoding="utf-8"))
        self.assertEqual(pkg["license"], "MIT")
        skill_md = (REPO_ROOT / "skills/godot-unity-sprite-pipeline/SKILL.md").read_text(encoding="utf-8")
        self.assertTrue(skill_md.startswith("---\nname: godot-unity-sprite-pipeline\n"))
        self.assertIn("godot-unity-sprite-pipeline", skill_md)


if __name__ == "__main__":
    unittest.main()
