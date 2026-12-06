---
name: godot-unity-sprite-pipeline
description: Import, clean, slice, and wire pixel-art sprite sheets and JSON atlases (such as Loopixel ZIP exports) into Godot 4 (AnimatedSprite2D SpriteFrames .tres), Unity (Multiple Sprite slicing, Point filter, AnimationClips), Aseprite (Frame Tags), and RPG Maker MV/MZ. Use when a user asks to import a sprite sheet into Godot or Unity, fix blurry pixel art, clean green/magenta/semi-transparent edge halos around sprites, convert a 4-direction walk sheet, or automate a pixel sprite asset pipeline.
---

# Godot / Unity / Aseprite Pixel Sprite Pipeline

Turn raw or exported pixel-art sprite sheets (`sprite_{size}.png` + optional `atlas_{size}.json`) into clean, crisp, engine-ready animations without blurry bilinear filtering, misaligned grid slices, or chroma-key edge halos.

## 1. Quick Inspection & Halo Hygiene Check

Before slicing or importing into an engine, inspect the sprite sheet for:
- **Grid compatibility**: Loopixel sheets are 8 frames wide (`cell = width / 8`, in `32, 48, 64, 96, 128` px) with `1` row (single action) or `4` rows (`front`, `right`, `back`, `left` top-to-bottom).
- **Semi-transparent fringe (`0 < alpha < 255`)**: Causes muddy dark outlines in engines; binarize to `0` or `255`.
- **Chroma-key halo (`green` or `magenta` edge bleed)** and **isolated 1px specks**: Strip from the 2px boundary ring before slicing.

Run the bundled CLI (`scripts/loopixel_toolkit.py`, requires Python 3.9+, `Pillow`, `numpy`):

```bash
python3 scripts/loopixel_toolkit.py inspect path/to/sprite_64.png
```

If `semi_alpha_px`, `g_lean40_px`, `m_lean40_px`, or `isolated_specks` are non-zero:

```bash
python3 scripts/loopixel_toolkit.py clean path/to/sprite_64.png -o path/to/sprite_64_clean.png --chroma auto
```

## 2. Target Engine Workflows

### A. Godot 4 (`AnimatedSprite2D` + `SpriteFrames .tres`)
1. **Option 1 — CLI `.tres` generator** (fastest for agents & headless builds):
   ```bash
   python3 scripts/loopixel_toolkit.py godot path/to/sprite_64.png \
     --atlas path/to/atlas_64.json \
     --res-path res://assets/characters/hero/sprite_64.png \
     -o path/to/godot_project/assets/characters/hero/hero_frames.tres \
     --clean
   ```
2. **Option 2 — Godot Editor Dock Plugin** (`addons/loopixel_importer/`):
   - Enable **Loopixel Sprite Importer & Halo Cleaner** in **Project > Project Settings > Plugins**.
   - Open the **Loopixel** dock (or **Project > Tools > Loopixel: Import Sprite Sheet...**), pick `sprite_64.png` (sibling `atlas_64.json` auto-detects), keep **Clean transparent halo** and **Set Nearest filter** checked, and click **Import & Build SpriteFrames**.
3. **Mandatory Godot Crispness Guard**:
   - Set `texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST` on `AnimatedSprite2D` (or set `ProjectSettings` `rendering/textures/canvas_textures/default_texture_filter = 0`).
   - Do **not** scale `AnimatedSprite2D` by non-integer factors if avoiding mixels.
   - See [references/engine-recipes.md](references/engine-recipes.md) for a ready-to-paste 4-direction GDScript movement controller (`walk_front`, `walk_right`, `walk_back`, `walk_left`).

### B. Unity (`SpriteRenderer` + `Multiple` Slice + `AnimationClip`)
1. Copy `scripts/LoopixelUnityImporter.cs` into your Unity project at `Assets/Editor/LoopixelUnityImporter.cs`.
2. (Optional, for `atlas_*.json` FPS/pivot metadata) Generate the flat Unity manifest beside the PNG:
   ```bash
   python3 scripts/loopixel_toolkit.py unity-manifest path/to/sprite_64.png \
     -o path/to/Assets/Sprites/sprite_64_unity.json
   ```
3. In Unity's Project window, select `sprite_64.png` and click **Tools > Loopixel > Slice & Build Clips**.
4. The script automatically configures:
   - `Texture Type`: `Sprite (2D and UI)`, `Sprite Mode`: `Multiple`
   - `Filter Mode`: `Point (no filter)`, `Compression`: `None`, `Generate Mip Maps`: `false`
   - `Pixels Per Unit`: `cell_size` (e.g., `64` so 1 frame = 1 world unit)
   - Bottom-up `Rect` slices (`unity_y = sheet_h - (y + h)`) + `10 fps` looping `.anim` clips!

### C. Aseprite (Frame Tags & Duration Sync)
1. Install `loopixel-aseprite-importer-v1.0.0.aseprite-extension` (double-click or **Edit > Preferences > Extensions > Add Extension**).
2. Run **File > Import > Loopixel Sheet & Atlas...** to import `sprite_*.png` + `atlas_*.json` into an RGBA sprite with exact cell dimensions, `100ms` (`10 fps`) frame durations, colored Frame Tags (`walk_front`, `walk_right`, `walk_back`, `walk_left`), and optional halo cleanup.
3. For touch-ups on existing sprites, run **Sprite > Clean Transparent Halo (Loopixel)...**.

### D. RPG Maker MV / MZ (`$Character.png`)
RPG Maker uses `3 columns x 4 rows` of `48x48` px (`144x192`) in `down, left, right, up` row order, whereas Loopixel 4-direction sheets use `4 rows x 8 frames` (`front, right, back, left`). Use the `48px` sheet (`sprite_48.png`) to avoid resampling:

```bash
python3 scripts/loopixel_toolkit.py rpgmaker path/to/sprite_48.png -o 'path/to/img/characters/$Hero.png' --frames 0,2,4 --clean
```

## 3. Common Pitfalls to Catch Automatically

- **Blurry pixels**: Always verify `Nearest` (Godot) or `Point (no filter)` + `Uncompressed` (Unity).
- **Upside-down slicing in Unity**: Unity `SpriteMetaData.rect` uses a **bottom-left** origin, whereas `atlas_*.json` uses a **top-left** origin (`y_unity = sheet_height - (y + h)`).
- **4-direction row order mismatch**: Loopixel exports `front, right, back, left` (rows 0..3). RPG Maker expects `down, left, right, up`.
- **Single-direction vs 4-direction**: Loopixel 4-direction mode is for walk cycles (`4 x 8 = 32` frames). Idle, attack, jump, item, and VFX sheets are `1 x 8` frames.

## References

- [references/atlas-schema.md](references/atlas-schema.md) — Exact `atlas_{size}.json` & Loopixel ZIP file contract.
- [references/engine-recipes.md](references/engine-recipes.md) — Godot 4 GDScript 4-dir controller, Unity Animator tips, and Aseprite re-export settings.
