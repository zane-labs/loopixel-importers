# Loopixel Sprite Importer & Halo Cleaner (Godot 4)

One-click Godot 4 Editor plugin that turns Loopixel sprite sheets (`sprite_*.png`) and JSON atlases (`atlas_*.json`) into ready-to-play `SpriteFrames` `.tres` resources and `AnimatedSprite2D` nodes.

## Features

- **Atlas JSON + Grid Fallback**: Reads `atlas_*.json` (`meta.fps`, `meta.loop`, `frames[]`, `animations{}`) or slices any 8-column Loopixel PNG (`32/48/64/96/128` px) automatically.
- **Built-in Transparent Halo Cleaner**: Optional pre-import pixel pass removes semi-transparent alpha fringes (`0 < alpha < cutoff`), despills green/magenta chroma-key edge halos using clean interior neighbor colors, and strips isolated 1px specks.
- **Crisp Pixel Art Defaults**: Sets `TEXTURE_FILTER_NEAREST` on spawned `AnimatedSprite2D` nodes and updates the project default texture filter to Nearest.
- **Also includes `loopixel_import.gd`**: Standalone `@tool extends EditorScript` (`File > Run`) if you prefer a zero-plugin workflow.

## Installation

1. Copy `addons/loopixel_importer/` into `res://addons/loopixel_importer/` in your Godot 4 project.
2. Open **Project > Project Settings > Plugins** and enable **Loopixel Sprite Importer & Halo Cleaner**.
3. Use the **Loopixel** dock (or **Project > Tools > Loopixel: Import Sprite Sheet...**).
