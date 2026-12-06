#!/usr/bin/env python3
"""Loopixel Sprite Pipeline CLI (MIT License).

Inspects, cleans transparent alpha halos/chroma fringes, slices, and exports
sprite sheets + atlas_*.json for Godot 4, Unity, Aseprite, and RPG Maker MV/MZ.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import sys
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image

QUAD_DIRS = ["walk_front", "walk_right", "walk_back", "walk_left"]
DIR_ALIASES = {
    "front": "walk_front",
    "right": "walk_right",
    "back": "walk_back",
    "left": "walk_left",
}


def _shift(mask: np.ndarray, dy: int, dx: int) -> np.ndarray:
    out = np.zeros_like(mask, dtype=bool)
    h, w = mask.shape
    ys0, ys1 = max(0, dy), min(h, h + dy)
    xs0, xs1 = max(0, dx), min(w, w + dx)
    if ys1 > ys0 and xs1 > xs0:
        out[ys0:ys1, xs0:xs1] = mask[ys0 - dy : ys1 - dy, xs0 - dx : xs1 - dx]
    return out


def _erode(mask: np.ndarray, radius: int) -> np.ndarray:
    out = mask.copy()
    for dy in range(-radius, radius + 1):
        for dx in range(-radius, radius + 1):
            out &= _shift(mask, dy, dx)
    return out


def _spill_amount(rgb: np.ndarray, screen: str) -> np.ndarray:
    q = rgb.astype(np.int16)
    r, g, b = q[..., 0], q[..., 1], q[..., 2]
    if screen == "green":
        return g - np.maximum(r, b)
    return np.minimum(r, b) - g


def _count_isolated_specks(opaque: np.ndarray) -> np.ndarray:
    if not opaque.any():
        return np.zeros_like(opaque, dtype=bool)
    nb = np.zeros(opaque.shape, dtype=np.int16)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            if dy == 0 and dx == 0:
                continue
            nb += _shift(opaque, dy, dx).astype(np.int16)
    return opaque & (nb == 0)


def inspect_rgba(arr: np.ndarray) -> dict[str, Any]:
    rgb = arr[..., :3].astype(np.int16)
    alpha = arr[..., 3]
    opaque = alpha > 0
    semi_alpha = (alpha > 0) & (alpha < 255)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]

    green_band = opaque & (r <= 40) & (g >= 215) & (b <= 40)
    magenta_band = opaque & (r >= 215) & (g <= 40) & (b >= 215)
    g_lean40 = opaque & ((g - np.maximum(r, b)) > 40)
    m_lean40 = opaque & ((np.minimum(r, b) - g) > 40)
    specks = _count_isolated_specks(opaque)

    h, w = alpha.shape
    opaque_pixels = arr[opaque]
    unique_rgb = int(len(np.unique(opaque_pixels[:, :3].reshape(-1, 3), axis=0))) if len(opaque_pixels) else 0

    return {
        "width": int(w),
        "height": int(h),
        "opaque_px": int(opaque.sum()),
        "semi_alpha_px": int(semi_alpha.sum()),
        "green_band_px": int(green_band.sum()),
        "magenta_band_px": int(magenta_band.sum()),
        "g_lean40_px": int(g_lean40.sum()),
        "m_lean40_px": int(m_lean40.sum()),
        "isolated_specks": int(specks.sum()),
        "unique_colors": unique_rgb,
    }


def clean_transparent_halo(
    arr: np.ndarray,
    *,
    binarize_alpha: bool = True,
    alpha_cutoff: int = 128,
    chroma_mode: str = "auto",
    hard_spill: int = 40,
    remove_specks: bool = True,
) -> tuple[np.ndarray, dict[str, Any]]:
    out = arr.copy()
    semi_fixed = 0
    dropped = 0
    despilled = 0
    specks_removed = 0

    alpha = out[..., 3]
    if binarize_alpha:
        semi_mask = (alpha > 0) & (alpha < 255)
        semi_fixed = int(semi_mask.sum())
        drop_semi = (alpha > 0) & (alpha < alpha_cutoff)
        keep_semi = alpha >= alpha_cutoff
        out[drop_semi] = 0
        out[keep_semi, 3] = 255

    opaque = out[..., 3] > 0
    inner = _erode(opaque, 2)
    ring = opaque & ~inner

    detected = chroma_mode.lower()
    if detected == "auto":
        g_hits = int((ring & (_spill_amount(out[..., :3], "green") > 25)).sum())
        m_hits = int((ring & (_spill_amount(out[..., :3], "magenta") > 25)).sum())
        if g_hits == 0 and m_hits == 0:
            detected = "off"
        elif g_hits >= m_hits:
            detected = "green"
        else:
            detected = "magenta"

    if detected in ("green", "magenta"):
        rgb = out[..., :3]
        sp = _spill_amount(rgb, detected)
        bad = ring & (sp > 0)
        drop_mask = bad & (sp > hard_spill)
        fix_mask = bad & ~drop_mask

        if fix_mask.any():
            ref = inner & (_spill_amount(rgb, detected) <= 0)
            wgt = ref.astype(np.float64)
            pad = 3
            cs = np.pad(rgb.astype(np.float64) * wgt[..., None], ((pad + 1, pad), (pad + 1, pad), (0, 0)))
            cw = np.pad(wgt, ((pad + 1, pad), (pad + 1, pad)))
            cs = cs.cumsum(0).cumsum(1)
            cw = cw.cumsum(0).cumsum(1)
            h, w = opaque.shape
            k = 2 * pad + 1
            s_win = cs[k : k + h, k : k + w] - cs[0:h, k : k + w] - cs[k : k + h, 0:w] + cs[0:h, 0:w]
            c_win = cw[k : k + h, k : k + w] - cw[0:h, k : k + w] - cw[k : k + h, 0:w] + cw[0:h, 0:w]
            has_ref = fix_mask & (c_win > 0)
            despilled = int(has_ref.sum())
            if despilled:
                out[..., :3][has_ref] = np.round(s_win[has_ref] / c_win[has_ref][:, None]).astype(np.uint8)
            drop_mask = drop_mask | (fix_mask & ~has_ref)

        dropped = int(drop_mask.sum())
        if dropped:
            out[drop_mask] = 0

        # Enclosed chroma-key pockets (e.g. armpit / between legs): if subject itself
        # is not screen-colored (<2% interior pixels), strip residual pure screen-band pixels.
        opaque_now = out[..., 3] > 0
        rgb_now = out[..., :3].astype(np.int16)
        r_c, g_c, b_c = rgb_now[..., 0], rgb_now[..., 1], rgb_now[..., 2]
        if detected == "green":
            pure_band = opaque_now & (r_c <= 40) & (g_c >= 215) & (b_c <= 40)
        else:
            pure_band = opaque_now & (r_c >= 215) & (g_c <= 40) & (b_c >= 215)
        inner_cnt = int(inner.sum())
        inner_band_cnt = int((pure_band & inner).sum())
        if inner_cnt == 0 or (inner_band_cnt / max(inner_cnt, 1)) < 0.02:
            pocket_cnt = int(pure_band.sum())
            if pocket_cnt:
                out[pure_band] = 0
                dropped += pocket_cnt

    if remove_specks:
        specks = _count_isolated_specks(out[..., 3] > 0)
        specks_removed = int(specks.sum())
        if specks_removed:
            out[specks] = 0

    return out, {
        "semi_alpha_fixed": semi_fixed,
        "hard_spill_dropped": dropped,
        "edge_despilled": despilled,
        "specks_removed": specks_removed,
        "detected_chroma": detected,
    }


def find_sibling_atlas(sheet_path: Path) -> Path | None:
    stem = sheet_path.stem
    candidates = [sheet_path.with_suffix(".json")]
    if stem.startswith("sprite_"):
        suffix = stem[len("sprite_") :]
        candidates.append(sheet_path.parent / f"atlas_{suffix}.json")
    parts = stem.split("_")
    if len(parts) >= 2 and parts[-1].isdigit():
        candidates.append(sheet_path.parent / f"atlas_{parts[-1]}.json")
    candidates.append(sheet_path.parent / "atlas_64.json")
    for cand in candidates:
        if cand.is_file():
            return cand
    return None


def resolve_spec(
    sheet_path: Path,
    sheet_w: int,
    sheet_h: int,
    atlas_path: Path | None = None,
    cols: int = 8,
    fps_override: float | None = None,
) -> dict[str, Any]:
    if atlas_path is not None and atlas_path.is_file():
        data = json.loads(atlas_path.read_text(encoding="utf-8"))
        meta = data.get("meta", {})
        fps = float(fps_override if fps_override is not None else meta.get("fps", 10.0))
        loop = bool(meta.get("loop", True))
        raw_frames = data.get("frames", [])
        frame_map: dict[str, dict[str, Any]] = {}
        if isinstance(raw_frames, list):
            for item in raw_frames:
                fname = str(item.get("filename", ""))
                f = item.get("frame", {})
                frame_map[fname] = {
                    "x": int(f.get("x", 0)),
                    "y": int(f.get("y", 0)),
                    "w": int(f.get("w", 64)),
                    "h": int(f.get("h", 64)),
                    "duration_ms": float(item.get("duration", 1000.0 / max(fps, 0.1))),
                }
        elif isinstance(raw_frames, dict):
            for fname, item in raw_frames.items():
                f = item.get("frame", {})
                frame_map[str(fname)] = {
                    "x": int(f.get("x", 0)),
                    "y": int(f.get("y", 0)),
                    "w": int(f.get("w", 64)),
                    "h": int(f.get("h", 64)),
                    "duration_ms": float(item.get("duration", 1000.0 / max(fps, 0.1))),
                }

        animations: dict[str, list[dict[str, Any]]] = {}
        raw_anims = data.get("animations", {})
        action_name = str(meta.get("action") or sheet_path.stem)
        if isinstance(raw_anims, dict) and raw_anims:
            for k, names in raw_anims.items():
                anim_name = DIR_ALIASES.get(k, action_name if k == "loop" else k)
                animations[anim_name] = [frame_map[n] for n in names if n in frame_map]
        elif isinstance(raw_frames, list) and raw_frames:
            animations[action_name] = [frame_map[str(item.get("filename", ""))] for item in raw_frames]

        first_frame = next(iter(frame_map.values()))
        return {
            "fps": fps,
            "loop": loop,
            "cell_w": int(meta.get("frame_size", {}).get("w", first_frame["w"])),
            "cell_h": int(meta.get("frame_size", {}).get("h", first_frame["h"])),
            "animations": animations,
            "source": str(atlas_path),
        }

    if cols <= 0 or sheet_w % cols != 0:
        raise ValueError(f"Sheet width {sheet_w} is not divisible by {cols} columns")
    cell = sheet_w // cols
    if cell <= 0 or sheet_h % cell != 0:
        raise ValueError(f"Sheet height {sheet_h} is not a multiple of square cell {cell}")
    rows = sheet_h // cell
    fps = float(fps_override if fps_override is not None else 10.0)
    dur_ms = 1000.0 / max(fps, 0.1)
    animations = {}
    for r in range(rows):
        if rows == 4:
            name = QUAD_DIRS[r]
        elif rows == 1:
            name = sheet_path.stem
        else:
            name = f"{sheet_path.stem}_row{r}"
        animations[name] = [
            {"x": c * cell, "y": r * cell, "w": cell, "h": cell, "duration_ms": dur_ms}
            for c in range(cols)
        ]
    return {
        "fps": fps,
        "loop": True,
        "cell_w": cell,
        "cell_h": cell,
        "animations": animations,
        "source": "grid",
    }


def _short_id(seed: str) -> str:
    return hashlib.sha1(seed.encode("utf-8")).hexdigest()[:5]


def write_godot_tres(spec: dict[str, Any], out_path: Path, res_path: str) -> None:
    ext_id = f"1_{_short_id(res_path)}"
    sub_blocks: list[str] = []
    anim_blocks: list[str] = []

    fps = float(spec["fps"])
    base_ms = 1000.0 / max(fps, 0.1)
    loop_str = "true" if spec.get("loop", True) else "false"

    for anim_name, frames in spec["animations"].items():
        frame_entries: list[str] = []
        for idx, fr in enumerate(frames):
            sub_id = f"AtlasTexture_{_short_id(f'{anim_name}:{idx}:{fr}')}"
            sub_blocks.append(
                f'[sub_resource type="AtlasTexture" id="{sub_id}"]\n'
                f'atlas = ExtResource("{ext_id}")\n'
                f'region = Rect2({fr["x"]}, {fr["y"]}, {fr["w"]}, {fr["h"]})\n'
            )
            rel_dur = round(max(0.01, fr["duration_ms"] / base_ms), 4)
            frame_entries.append(
                '{\n'
                f'"duration": {rel_dur},\n'
                f'"texture": SubResource("{sub_id}")\n'
                '}'
            )
        anim_blocks.append(
            '{\n'
            f'"frames": [{", ".join(frame_entries)}],\n'
            f'"loop": {loop_str},\n'
            f'"name": &"{anim_name}",\n'
            f'"speed": {fps}\n'
            '}'
        )

    lines = [
        '[gd_resource type="SpriteFrames" format=3]\n',
        f'[ext_resource type="Texture2D" path="{res_path}" id="{ext_id}"]\n',
        *sub_blocks,
        "[resource]",
        f'animations = [{", ".join(anim_blocks)}]\n',
    ]
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text("\n".join(lines), encoding="utf-8")


def write_unity_manifest(spec: dict[str, Any], sheet_w: int, sheet_h: int, out_path: Path, png_name: str) -> None:
    sprites = []
    animations = []
    for anim_name, frames in spec["animations"].items():
        names = []
        for idx, fr in enumerate(frames):
            sname = f"{anim_name}_{idx:02d}"
            unity_y = sheet_h - (fr["y"] + fr["h"])
            sprites.append({
                "name": sname,
                "rect": {"x": fr["x"], "y": unity_y, "w": fr["w"], "h": fr["h"]},
                "pivot": {"x": 0.5, "y": 0.0 if "walk" in anim_name else 0.5},
            })
            names.append(sname)
        animations.append({
            "name": anim_name,
            "fps": spec["fps"],
            "loop": bool(spec.get("loop", True)),
            "sprites": names,
        })
    payload = {
        "schema": "loopixel-unity-manifest-v1",
        "image": png_name,
        "sheetSize": {"w": sheet_w, "h": sheet_h},
        "pixelsPerUnit": spec["cell_w"],
        "filterMode": "Point",
        "compression": "Uncompressed",
        "sprites": sprites,
        "animations": animations,
    }
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")


def convert_rpgmaker(arr: np.ndarray, out_path: Path, indices: tuple[int, int, int] = (0, 2, 4)) -> None:
    h, w, _ = arr.shape
    if w % 8 != 0:
        raise ValueError(f"Sheet width {w} is not divisible by 8")
    cell = w // 8
    if h != cell * 4:
        raise ValueError(f"RPG Maker conversion requires a 4-direction sheet (4 x 8), got {w}x{h}")
    if any(i < 0 or i >= 8 for i in indices):
        raise ValueError(f"Frame indices must be within 0..7, got {indices}")

    # Loopixel row order: 0=front, 1=right, 2=back, 3=left -> RPG Maker: down(0), left(3), right(1), up(2)
    row_order = [0, 3, 1, 2]
    src_img = Image.fromarray(arr, "RGBA")
    canvas = Image.new("RGBA", (144, 192), (0, 0, 0, 0))
    for out_row, src_row in enumerate(row_order):
        for out_col, src_col in enumerate(indices):
            box = (src_col * cell, src_row * cell, (src_col + 1) * cell, (src_row + 1) * cell)
            tile = src_img.crop(box)
            if cell != 48:
                tile = tile.resize((48, 48), Image.Resampling.NEAREST)
            canvas.paste(tile, (out_col * 48, out_row * 48))
    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path, "PNG", optimize=True)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Loopixel Sprite Pipeline CLI (MIT)")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_insp = sub.add_parser("inspect", help="Inspect PNG alpha/chroma hygiene and grid dimensions")
    p_insp.add_argument("sheet", type=Path)
    p_insp.add_argument("--atlas", type=Path, default=None)

    p_clean = sub.add_parser("clean", help="Clean semi-alpha fringes, chroma halos, and 1px specks")
    p_clean.add_argument("sheet", type=Path)
    p_clean.add_argument("-o", "--out", type=Path, required=True)
    p_clean.add_argument("--chroma", choices=["auto", "green", "magenta", "off"], default="auto")
    p_clean.add_argument("--alpha-cutoff", type=int, default=128)
    p_clean.add_argument("--hard-spill", type=int, default=40)
    p_clean.add_argument("--no-specks", action="store_true")

    p_godot = sub.add_parser("godot", help="Generate Godot 4 SpriteFrames .tres (with optional halo cleanup)")
    p_godot.add_argument("sheet", type=Path)
    p_godot.add_argument("-o", "--out", type=Path, required=True)
    p_godot.add_argument("--atlas", type=Path, default=None)
    p_godot.add_argument("--res-path", default=None)
    p_godot.add_argument("--cols", type=int, default=8)
    p_godot.add_argument("--fps", type=float, default=None)
    p_godot.add_argument("--clean", action="store_true")
    p_godot.add_argument("--clean-out", type=Path, default=None)

    p_unity = sub.add_parser("unity-manifest", help="Generate Unity Sprite Editor slice + AnimationClip manifest JSON")
    p_unity.add_argument("sheet", type=Path)
    p_unity.add_argument("-o", "--out", type=Path, required=True)
    p_unity.add_argument("--atlas", type=Path, default=None)
    p_unity.add_argument("--cols", type=int, default=8)
    p_unity.add_argument("--fps", type=float, default=None)

    p_rpg = sub.add_parser("rpgmaker", help="Convert 4-direction sheet to RPG Maker MV/MZ 3x4 48px PNG")
    p_rpg.add_argument("sheet", type=Path)
    p_rpg.add_argument("-o", "--out", type=Path, required=True)
    p_rpg.add_argument("--frames", default="0,2,4")
    p_rpg.add_argument("--clean", action="store_true")

    args = parser.parse_args(argv)
    img = Image.open(args.sheet).convert("RGBA")
    arr = np.asarray(img, dtype=np.uint8)
    h, w, _ = arr.shape

    if args.cmd == "inspect":
        atlas = args.atlas or find_sibling_atlas(args.sheet)
        spec = resolve_spec(args.sheet, w, h, atlas)
        report = inspect_rgba(arr)
        report["cell_size"] = spec["cell_w"]
        report["animations"] = {k: len(v) for k, v in spec["animations"].items()}
        report["fps"] = spec["fps"]
        report["atlas_source"] = spec["source"]
        print(json.dumps(report, indent=2))
        return 0

    if args.cmd == "clean":
        before = inspect_rgba(arr)
        cleaned, stats = clean_transparent_halo(
            arr,
            binarize_alpha=True,
            alpha_cutoff=args.alpha_cutoff,
            chroma_mode=args.chroma,
            hard_spill=args.hard_spill,
            remove_specks=not args.no_specks,
        )
        args.out.parent.mkdir(parents=True, exist_ok=True)
        Image.fromarray(cleaned, "RGBA").save(args.out, "PNG", optimize=True)
        after = inspect_rgba(cleaned)
        print(json.dumps({"out": str(args.out), "stats": stats, "before": before, "after": after}, indent=2))
        return 0

    if args.cmd == "godot":
        final_png = args.sheet
        clean_stats = None
        if args.clean:
            cleaned, clean_stats = clean_transparent_halo(arr)
            target_png = args.clean_out or args.sheet.with_name(f"{args.sheet.stem}_clean.png")
            target_png.parent.mkdir(parents=True, exist_ok=True)
            Image.fromarray(cleaned, "RGBA").save(target_png, "PNG", optimize=True)
            final_png = target_png
        atlas = args.atlas or find_sibling_atlas(args.sheet)
        spec = resolve_spec(final_png, w, h, atlas, cols=args.cols, fps_override=args.fps)
        res_path = args.res_path or f"res://{final_png.name}"
        write_godot_tres(spec, args.out, res_path)
        print(json.dumps({"tres": str(args.out), "res_path": res_path, "animations": list(spec["animations"].keys()), "clean_stats": clean_stats}, indent=2))
        return 0

    if args.cmd == "unity-manifest":
        atlas = args.atlas or find_sibling_atlas(args.sheet)
        spec = resolve_spec(args.sheet, w, h, atlas, cols=args.cols, fps_override=args.fps)
        write_unity_manifest(spec, w, h, args.out, args.sheet.name)
        print(json.dumps({"manifest": str(args.out), "sprites": sum(len(v) for v in spec["animations"].values())}, indent=2))
        return 0

    if args.cmd == "rpgmaker":
        work_arr = arr
        if args.clean:
            work_arr, _ = clean_transparent_halo(arr)
        idxs = tuple(int(x.strip()) for x in args.frames.split(","))
        if len(idxs) != 3:
            raise ValueError("--frames must have exactly 3 comma-separated indices")
        convert_rpgmaker(work_arr, args.out, idxs)  # type: ignore[arg-type]
        print(json.dumps({"out": str(args.out), "frames": idxs}, indent=2))
        return 0

    return 1


if __name__ == "__main__":
    sys.exit(main())
