# Changelog

## 1.0.0 (2026-12-05)
- Added full Godot 4 AssetLib `EditorPlugin` (`addons/loopixel_importer/`) with Dock UI, `atlas_*.json` + grid import, `AnimatedSprite2D` node creation, `Nearest` texture filter setup, and built-in transparent halo/chroma-fringe cleaner.
- Added Aseprite extension (`aseprite-extension/`) with `File > Import > Loopixel Sheet & Atlas...` and `Sprite > Clean Transparent Halo (Loopixel)...`.
- Added Unity Editor script (`unity-importer/LoopixelUnityImporter.cs`) for automatic `Point` filter, `Multiple` slicing, and `AnimationClip` generation.
- Added Python pipeline CLI (`toolkit/loopixel_toolkit.py`) for `inspect`, `clean`, `godot`, `unity-manifest`, and `rpgmaker`.
- Added `godot-unity-sprite-pipeline` Agent Skill (`skills/godot-unity-sprite-pipeline/`) for `skills.sh`.
