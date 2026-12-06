# Loopixel Sheet & Atlas Importer for Aseprite

Zero-dependency Aseprite Lua extension (`Aseprite 1.2 & 1.3+`) for importing Loopixel sprite sheets and JSON atlases with automatic slicing, Frame Tags, frame timings, and transparent halo cleanup.

## Commands Added

- **File > Import > Loopixel Sheet & Atlas...**
  - Auto-detects sibling `atlas_*.json` when you pick `sprite_*.png` (or falls back to `width / 8` grid slicing).
  - Creates a clean RGBA sprite with exact frame dimensions, `100ms` (`10 fps`) frame durations, and colored Frame Tags (`walk_front`, `walk_right`, `walk_back`, `walk_left` for 4-direction sheets, or action name for 1-row sheets).
  - Optional pre-import halo cleanup strips semi-alpha fringes, green/magenta edge halos, and isolated 1px specks.
- **Sprite > Clean Transparent Halo (Loopixel)...**
  - Cleans alpha fringes and chroma-key edge spill across all frames or the active frame of any open RGBA sprite.

## Installation

1. Double-click `loopixel-aseprite-importer-v1.0.0.aseprite-extension`, **or** open **Edit > Preferences > Extensions > Add Extension** and select the `.aseprite-extension` file.
2. Restart Aseprite (or click **Rescan Scripts**).
