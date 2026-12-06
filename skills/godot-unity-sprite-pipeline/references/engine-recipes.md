# Engine Integration Recipes

## 1. Godot 4: 4-Direction `AnimatedSprite2D` Controller

Attach this script to a `CharacterBody2D` that has an `AnimatedSprite2D` child assigned a Loopixel `SpriteFrames` `.tres` (`walk_front`, `walk_right`, `walk_back`, `walk_left`):

```gdscript
extends CharacterBody2D

@export var speed: float = 120.0
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D

var _last_dir: String = "front"


func _ready() -> void:
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _physics_process(_delta: float) -> void:
	var input := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	velocity = input * speed
	move_and_slide()

	if input.length_squared() > 0.01:
		if absf(input.x) >= absf(input.y):
			_last_dir = "right" if input.x > 0.0 else "left"
		else:
			_last_dir = "front" if input.y > 0.0 else "back"
		var anim := "walk_" + _last_dir
		if sprite.animation != anim or not sprite.is_playing():
			sprite.play(anim)
	else:
		sprite.stop()
		sprite.frame = 0
```

## 2. Unity: 4-Direction Animator Blend Tree Setup

1. Run `Tools > Loopixel > Slice & Build Clips` on `sprite_64.png`.
2. Create an `Animator Controller`, add two `float` parameters `MoveX` and `MoveY`, and a `bool` `IsMoving`.
3. Create a **Blend Tree** (`2D Simple Directional`) for `Walk` with 4 motions:
   - `(0, -1)` -> `sprite_64_walk_front.anim`
   - `(1, 0)` -> `sprite_64_walk_right.anim`
   - `(0, 1)` -> `sprite_64_walk_back.anim`
   - `(-1, 0)` -> `sprite_64_walk_left.anim`
4. Keep `SpriteRenderer` `Draw Mode = Simple` and confirm the texture uses `Filter Mode = Point` and `Compression = None`.

## 3. Aseprite: Re-exporting After Hand Edits

After editing frames in Aseprite using the **Loopixel Sheet & Atlas Importer**:
1. Choose **File > Export Sprite Sheet** (`Ctrl+E`).
2. Under **Layout**: `Sheet Type = By Rows` (if splitting by tag) or `Rows` with `8` columns.
3. Under **Borders**: `Border Padding = 0`, `Spacing = 0`, `Inner Padding = 0`.
4. Under **Output**: check **JSON Data** (`Array` format) and **Frame Tags** so Godot/Unity importers keep exact durations.
