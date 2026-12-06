# Loopixel Atlas JSON & ZIP File Contract

## ZIP Archive Contents

Every Loopixel export ZIP contains all five square pixel sizes (`32`, `48`, `64`, `96`, `128` px):

```text
README.txt
sprite_{32,48,64,96,128}.png        # 8 frames/row; 1 row (single) or 4 rows (quad walk)
atlas_{32,48,64,96,128}.json        # TexturePacker/Aseprite array-style frame & animation map
anim_{size}.gif                     # Transparent looping GIF at 10 fps (quad: anim_{size}_{dir}.gif)
frames_{size}/                      # Individual transparent PNGs: main_00..07 or {dir}_00..07
```

## `atlas_{size}.json` Schema

```json
{
  "meta": {
    "app": "loopixel",
    "version": "2.0",
    "image": "sprite_64.png",
    "format": "RGBA8888",
    "size": { "w": 512, "h": 256 },
    "frame_size": { "w": 64, "h": 64 },
    "fps": 10,
    "loop": true,
    "mode": "quad",
    "action": "walk",
    "anchor": "quad_torso_lock",
    "palette": ["#0d0b0a", "..."]
  },
  "frames": [
    {
      "filename": "front_00",
      "frame": { "x": 0, "y": 0, "w": 64, "h": 64 },
      "rotated": false,
      "trimmed": false,
      "spriteSourceSize": { "x": 0, "y": 0, "w": 64, "h": 64 },
      "sourceSize": { "w": 64, "h": 64 },
      "duration": 100
    }
  ],
  "animations": {
    "front": ["front_00", "front_01", "front_02", "front_03", "front_04", "front_05", "front_06", "front_07"],
    "right": ["right_00", "..."],
    "back":  ["back_00", "..."],
    "left":  ["left_00", "..."]
  }
}
```

## Row Order & Cell Invariants

- **Padding / Margin / Trim / Rotation**: Always `0` / `false`. Sheet width is always `8 * frame_size`.
- **Single-direction (`mode: "single"`)**: `1 row x 8 frames`. `animations` has `"loop": ["main_00", ..., "main_07"]`.
- **4-direction (`mode: "quad"`)**: `4 rows x 8 frames`. Top-to-bottom row order is always:
  - Row `0`: `front` (camera-facing / down)
  - Row `1`: `right`
  - Row `2`: `back` (away from camera / up)
  - Row `3`: `left`
- **Palette**: Locked to at most 24 colors per size, with binary `0` / `255` alpha.
