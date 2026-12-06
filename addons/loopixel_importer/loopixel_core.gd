@tool
class_name LoopixelCore
extends RefCounted

## Core Loopixel importer + transparent halo / chroma-key fringe cleaner for Godot 4.
## Works inside EditorPlugin docks, EditorScript (File > Run), and --headless CLI.

const QUAD_DIRS := ["walk_front", "walk_right", "walk_back", "walk_left"]
const DIR_ALIASES := {
	"front": "walk_front",
	"right": "walk_right",
	"back": "walk_back",
	"left": "walk_left",
}


static func find_sibling_atlas(sheet_path: String) -> String:
	var dir := sheet_path.get_base_dir()
	var base := sheet_path.get_file().get_basename()
	var candidates: Array[String] = []
	candidates.append(dir.path_join(base + ".json"))
	if base.begins_with("sprite_"):
		var suffix := base.substr("sprite_".length())
		candidates.append(dir.path_join("atlas_" + suffix + ".json"))
	# Handle <name>_64.png -> <name>_64.json or atlas_64.json
	var parts := base.split("_")
	if parts.size() >= 2:
		var last := parts[parts.size() - 1]
		if last.is_valid_int():
			candidates.append(dir.path_join("atlas_" + last + ".json"))
	candidates.append(dir.path_join("atlas_64.json"))
	for c in candidates:
		if FileAccess.file_exists(c):
			return c
	return ""


static func parse_atlas_json(json_path: String) -> Dictionary:
	var out := {
		"ok": false,
		"error": "",
		"fps": 10.0,
		"loop": true,
		"frame_size": Vector2i.ZERO,
		"animations": {},
		"anim_order": [],
	}
	if json_path.is_empty() or not FileAccess.file_exists(json_path):
		out.error = "Atlas JSON file does not exist: " + json_path
		return out
	var text := FileAccess.get_file_as_string(json_path)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		out.error = "Invalid JSON root object in: " + json_path
		return out

	var meta: Dictionary = parsed.get("meta", {})
	if meta.has("fps"):
		out.fps = float(meta["fps"])
	if meta.has("loop"):
		out.loop = bool(meta["loop"])
	if meta.has("frame_size") and typeof(meta["frame_size"]) == TYPE_DICTIONARY:
		var fs: Dictionary = meta["frame_size"]
		out.frame_size = Vector2i(int(fs.get("w", 0)), int(fs.get("h", 0)))

	# Index frames by filename (supports both TexturePacker/Loopixel array and hash styles)
	var frame_map := {}
	var raw_frames = parsed.get("frames", [])
	if typeof(raw_frames) == TYPE_ARRAY:
		for item in raw_frames:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var fname := str(item.get("filename", ""))
			var fdict: Dictionary = item.get("frame", {})
			frame_map[fname] = {
				"rect": Rect2(int(fdict.get("x", 0)), int(fdict.get("y", 0)), int(fdict.get("w", 0)), int(fdict.get("h", 0))),
				"duration_ms": float(item.get("duration", 100.0)),
			}
	elif typeof(raw_frames) == TYPE_DICTIONARY:
		for fname in raw_frames.keys():
			var item: Dictionary = raw_frames[fname]
			var fdict: Dictionary = item.get("frame", {})
			frame_map[str(fname)] = {
				"rect": Rect2(int(fdict.get("x", 0)), int(fdict.get("y", 0)), int(fdict.get("w", 0)), int(fdict.get("h", 0))),
				"duration_ms": float(item.get("duration", 100.0)),
			}

	var anims := {}
	var anim_order: Array[String] = []

	# Loopixel style: "animations": { "front": ["front_00", ...], ... }
	var raw_anims = parsed.get("animations", null)
	if typeof(raw_anims) == TYPE_DICTIONARY and not raw_anims.is_empty():
		var action_name := str(meta.get("action", "loop"))
		for raw_key in raw_anims.keys():
			var anim_name := str(raw_key)
			if DIR_ALIASES.has(anim_name):
				anim_name = DIR_ALIASES[anim_name]
			elif anim_name == "loop" and not action_name.is_empty():
				anim_name = action_name
			var frame_names: Array = raw_anims[raw_key]
			var list: Array = []
			for fn in frame_names:
				var key := str(fn)
				if frame_map.has(key):
					list.append(frame_map[key])
			if not list.is_empty():
				anims[anim_name] = list
				anim_order.append(anim_name)
	# Aseprite frameTags fallback
	elif meta.has("frameTags") and typeof(meta["frameTags"]) == TYPE_ARRAY and typeof(raw_frames) == TYPE_ARRAY:
		for tag in meta["frameTags"]:
			if typeof(tag) != TYPE_DICTIONARY:
				continue
			var tname := str(tag.get("name", "default"))
			var from_idx := int(tag.get("from", 0))
			var to_idx := int(tag.get("to", -1))
			var list: Array = []
			for idx in range(from_idx, mini(to_idx + 1, raw_frames.size())):
				var item: Dictionary = raw_frames[idx]
				var fdict: Dictionary = item.get("frame", {})
				list.append({
					"rect": Rect2(int(fdict.get("x", 0)), int(fdict.get("y", 0)), int(fdict.get("w", 0)), int(fdict.get("h", 0))),
					"duration_ms": float(item.get("duration", 100.0)),
				})
			if not list.is_empty():
				anims[tname] = list
				anim_order.append(tname)

	if anims.is_empty() and typeof(raw_frames) == TYPE_ARRAY and not raw_frames.is_empty():
		var list: Array = []
		for item in raw_frames:
			var fdict: Dictionary = item.get("frame", {})
			list.append({
				"rect": Rect2(int(fdict.get("x", 0)), int(fdict.get("y", 0)), int(fdict.get("w", 0)), int(fdict.get("h", 0))),
				"duration_ms": float(item.get("duration", 100.0)),
			})
		anims["loop"] = list
		anim_order.append("loop")
	elif anims.is_empty() and not frame_map.is_empty():
		var keys := frame_map.keys()
		keys.sort()
		var list: Array = []
		for k in keys:
			list.append(frame_map[k])
		anims["loop"] = list
		anim_order.append("loop")

	if anims.is_empty():
		out.error = "No animations or frames found in atlas JSON."
		return out

	out.ok = true
	out.animations = anims
	out.anim_order = anim_order
	return out


static func build_grid_spec(sheet_w: int, sheet_h: int, sheet_path: String, cols: int = 8, fps: float = 10.0, loop: bool = true) -> Dictionary:
	var out := {
		"ok": false,
		"error": "",
		"fps": fps,
		"loop": loop,
		"animations": {},
		"anim_order": [],
	}
	if cols <= 0 or sheet_w % cols != 0:
		out.error = "Sheet width %d is not divisible by %d columns." % [sheet_w, cols]
		return out
	var cell_w := int(sheet_w / cols)
	if cell_w <= 0 or sheet_h % cell_w != 0:
		out.error = "Sheet height %d is not a multiple of square cell size %d." % [sheet_h, cell_w]
		return out
	var rows := int(sheet_h / cell_w)
	var base_name := sheet_path.get_file().get_basename()
	var anims := {}
	var anim_order: Array[String] = []
	for r in range(rows):
		var anim_name: String
		if rows == 4:
			anim_name = QUAD_DIRS[r]
		elif rows == 1:
			anim_name = base_name
		else:
			anim_name = "%s_row%d" % [base_name, r]
		var list: Array = []
		for c in range(cols):
			list.append({
				"rect": Rect2(c * cell_w, r * cell_w, cell_w, cell_w),
				"duration_ms": 1000.0 / maxf(fps, 0.1),
			})
		anims[anim_name] = list
		anim_order.append(anim_name)

	out.ok = true
	out.animations = anims
	out.anim_order = anim_order
	return out


static func clean_transparent_halo(src_img: Image, opts: Dictionary = {}) -> Dictionary:
	var img := src_img.duplicate() as Image
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)

	var w := img.get_width()
	var h := img.get_height()
	var binarize_alpha: bool = bool(opts.get("binarize_alpha", true))
	var alpha_cutoff: int = clampi(int(opts.get("alpha_cutoff", 128)), 1, 254)
	var chroma_mode: String = str(opts.get("chroma_mode", "auto")).to_lower()
	var hard_spill: int = clampi(int(opts.get("hard_spill", 40)), 5, 255)
	var remove_specks: bool = bool(opts.get("remove_specks", true))

	var data: PackedByteArray = img.get_data()
	var semi_alpha_fixed := 0
	var hard_spill_dropped := 0
	var edge_despilled := 0
	var specks_removed := 0

	# Pass 1: Binarize semi-transparent alpha halo pixels to crisp 0 / 255
	if binarize_alpha:
		for idx in range(0, data.size(), 4):
			var a := data[idx + 3]
			if a > 0 and a < 255:
				semi_alpha_fixed += 1
				if a < alpha_cutoff:
					data[idx] = 0
					data[idx + 1] = 0
					data[idx + 2] = 0
					data[idx + 3] = 0
				else:
					data[idx + 3] = 255

	# Helper closure-like indexing via flat arrays
	var total := w * h
	var opaque := PackedByteArray()
	opaque.resize(total)
	for p in range(total):
		opaque[p] = 1 if data[p * 4 + 3] > 0 else 0

	# Detect edge ring (opaque pixels within 2px Chebyshev distance of transparent pixel)
	var inner := PackedByteArray()
	inner.resize(total)
	for y in range(h):
		for x in range(w):
			var p := y * w + x
			if opaque[p] == 0:
				inner[p] = 0
				continue
			var is_inner := 1
			for dy in range(-2, 3):
				var ny := y + dy
				if ny < 0 or ny >= h:
					is_inner = 0
					break
				for dx in range(-2, 3):
					var nx := x + dx
					if nx < 0 or nx >= w or opaque[ny * w + nx] == 0:
						is_inner = 0
						break
				if is_inner == 0:
					break
			inner[p] = is_inner

	# Auto-detect green vs magenta fringe on the edge ring if requested
	var detected_chroma := chroma_mode
	if chroma_mode == "auto":
		var g_hits := 0
		var m_hits := 0
		for p in range(total):
			if opaque[p] == 1 and inner[p] == 0:
				var o := p * 4
				var r := data[o]
				var g := data[o + 1]
				var b := data[o + 2]
				if g - maxi(r, b) > 25:
					g_hits += 1
				elif mini(r, b) - g > 25:
					m_hits += 1
		if g_hits == 0 and m_hits == 0:
			detected_chroma = "off"
		elif g_hits >= m_hits:
			detected_chroma = "green"
		else:
			detected_chroma = "magenta"

	# Pass 2: Edge ring chroma despill & halo drop
	if detected_chroma == "green" or detected_chroma == "magenta":
		var copy_data := data.duplicate()
		for y in range(h):
			for x in range(w):
				var p := y * w + x
				if opaque[p] == 0 or inner[p] == 1:
					continue
				var o := p * 4
				var r := copy_data[o]
				var g := copy_data[o + 1]
				var b := copy_data[o + 2]
				var spill := (g - maxi(r, b)) if detected_chroma == "green" else (mini(r, b) - g)
				if spill <= 0:
					continue
				if spill > hard_spill:
					data[o] = 0
					data[o + 1] = 0
					data[o + 2] = 0
					data[o + 3] = 0
					opaque[p] = 0
					hard_spill_dropped += 1
				else:
					# Purify edge pixel using average of nearby clean interior pixels (7x7 window)
					var sr := 0
					var sg := 0
					var sb := 0
					var cnt := 0
					for dy in range(-3, 4):
						var ny := y + dy
						if ny < 0 or ny >= h:
							continue
						for dx in range(-3, 4):
							var nx := x + dx
							if nx < 0 or nx >= w:
								continue
							var np := ny * w + nx
							if inner[np] == 1:
								var no := np * 4
								var nr := copy_data[no]
								var ng := copy_data[no + 1]
								var nb := copy_data[no + 2]
								var nspill := (ng - maxi(nr, nb)) if detected_chroma == "green" else (mini(nr, nb) - ng)
								if nspill <= 0:
									sr += nr
									sg += ng
									sb += nb
									cnt += 1
					if cnt > 0:
						data[o] = int(round(float(sr) / cnt))
						data[o + 1] = int(round(float(sg) / cnt))
						data[o + 2] = int(round(float(sb) / cnt))
						edge_despilled += 1
					else:
						data[o] = 0
						data[o + 1] = 0
						data[o + 2] = 0
						data[o + 3] = 0
						opaque[p] = 0
						hard_spill_dropped += 1
		# Enclosed chroma-key pockets (armpits / between legs) when subject is not screen-colored
		var inner_cnt := 0
		var inner_band_cnt := 0
		var band_pixels: Array[int] = []
		for p in range(total):
			if opaque[p] == 0:
				continue
			if inner[p] == 1:
				inner_cnt += 1
			var o := p * 4
			var r := data[o]
			var g := data[o + 1]
			var b := data[o + 2]
			var is_pure := (r <= 40 and g >= 215 and b <= 40) if detected_chroma == "green" else (r >= 215 and g <= 40 and b >= 215)
			if is_pure:
				band_pixels.append(p)
				if inner[p] == 1:
					inner_band_cnt += 1
		if not band_pixels.is_empty() and (inner_cnt == 0 or float(inner_band_cnt) / float(maxi(inner_cnt, 1)) < 0.02):
			for p in band_pixels:
				var o := p * 4
				data[o] = 0
				data[o + 1] = 0
				data[o + 2] = 0
				data[o + 3] = 0
				opaque[p] = 0
				hard_spill_dropped += 1

	# Pass 3: Remove isolated 1px foreground specks (no opaque 8-neighbors)
	if remove_specks:
		var snap := opaque.duplicate()
		for y in range(h):
			for x in range(w):
				var p := y * w + x
				if snap[p] == 0:
					continue
				var has_neighbor := false
				for dy in range(-1, 2):
					var ny := y + dy
					if ny < 0 or ny >= h:
						continue
					for dx in range(-1, 2):
						if dx == 0 and dy == 0:
							continue
						var nx := x + dx
						if nx < 0 or nx >= w:
							continue
						if snap[ny * w + nx] == 1:
							has_neighbor = true
							break
					if has_neighbor:
						break
				if not has_neighbor:
					var o := p * 4
					data[o] = 0
					data[o + 1] = 0
					data[o + 2] = 0
					data[o + 3] = 0
					specks_removed += 1

	var cleaned := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)
	return {
		"image": cleaned,
		"stats": {
			"semi_alpha_fixed": semi_alpha_fixed,
			"hard_spill_dropped": hard_spill_dropped,
			"edge_despilled": edge_despilled,
			"specks_removed": specks_removed,
			"detected_chroma": detected_chroma,
		},
	}


static func build_sprite_frames(tex: Texture2D, spec: Dictionary) -> SpriteFrames:
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")
	var fps := float(spec.get("fps", 10.0))
	var is_loop := bool(spec.get("loop", true))
	var base_ms := 1000.0 / maxf(fps, 0.1)
	var anims: Dictionary = spec.get("animations", {})
	var order: Array = spec.get("anim_order", anims.keys())

	for anim_name in order:
		var key := str(anim_name)
		sf.add_animation(key)
		sf.set_animation_speed(key, fps)
		sf.set_animation_loop(key, is_loop)
		var frames_list: Array = anims[anim_name]
		for entry in frames_list:
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = entry["rect"]
			var dur_ms := float(entry.get("duration_ms", base_ms))
			var rel_dur := maxf(0.01, dur_ms / base_ms)
			sf.add_frame(key, at, rel_dur)

	return sf
