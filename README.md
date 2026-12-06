# Loopixel Importers, Halo Cleaner & Sprite Pipeline Skill

Free, MIT-licensed importers, transparent-halo cleaner, and AI coding-agent skill for bringing pixel-art sprite sheets and JSON atlases (`sprite_*.png` + `atlas_*.json`, e.g. from [Loopixel](https://loopixel.com)) into **Godot 4**, **Aseprite**, **Unity**, and **RPG Maker MV/MZ**.

## What is inside

| Component | Path | Purpose |
|---|---|---|
| **Godot 4 AssetLib Plugin** | `addons/loopixel_importer/` | Editor Dock + `Project > Tools` command. One-click `SpriteFrames` `.tres` + `AnimatedSprite2D` creation from `atlas_*.json` or 8-col grid, `Nearest` filter enforcement, and built-in transparent halo/fringe cleaner. |
| **Aseprite Extension** | `aseprite-extension/` | `File > Import > Loopixel Sheet & Atlas...` + `Sprite > Clean Transparent Halo (Loopixel)...`. Zero-dependency Lua plugin that slices frames pixel-perfectly, applies 100ms frame durations, and builds colored Frame Tags (`walk_front`, `walk_right`, `walk_back`, `walk_left`). |
| **Unity Editor Importer** | `unity-importer/` | `Tools > Loopixel > Slice & Build Clips`. Sets `Sprite (Multiple)`, `FilterMode.Point`, `Uncompressed`, `PPU = cell_size`, bottom-up sprite rects, and 10 fps `.anim` clips. |
| **Python Pipeline CLI** | `toolkit/` | `loopixel_toolkit.py` + `loopixel_to_rpgmaker.py`. Inspect alpha/chroma hygiene, strip semi-transparent fringes & green/magenta halos, and emit Godot `.tres`, Unity manifests, or RPG Maker `$Char.png`. |
| **Agent Skill (`skills.sh`)** | `skills/godot-unity-sprite-pipeline/` | Drop-in skill for Claude Code, Codex, Cursor, Antigravity, and OpenCode (`npx skills add zane-labs/loopixel-importers --skill godot-unity-sprite-pipeline`). |

## Quick Start

### Godot 4 Plugin
1. Copy `addons/loopixel_importer/` into your Godot project's `res://addons/`.
2. Enable **Loopixel Sprite Importer & Halo Cleaner** in **Project > Project Settings > Plugins**.
3. Open the **Loopixel** dock, pick your `sprite_64.png` (sibling `atlas_64.json` is auto-detected), and click **Import & Build SpriteFrames**.

### Aseprite Extension
1. Double-click `loopixel-aseprite-importer-v1.0.0.aseprite-extension` (or install via **Edit > Preferences > Extensions > Add Extension**).
2. Run **File > Import > Loopixel Sheet & Atlas...**.

### Python CLI
```bash
python3 -m pip install pillow numpy
python3 toolkit/loopixel_toolkit.py inspect sprite_64.png
python3 toolkit/loopixel_toolkit.py godot sprite_64.png -o hero_frames.tres --clean
```

### Agent Skill (`skills.sh`)
```bash
npx skills add zane-labs/loopixel-importers --skill godot-unity-sprite-pipeline
```

## License

MIT — Copyright 2026 Zane (Loopixel).
