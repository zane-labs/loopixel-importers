@tool
extends EditorScript
## Standalone Loopixel -> Godot 4 SpriteFrames importer (MIT).
## Run via File > Run (Ctrl+Shift+X) if you prefer not to enable the full dock plugin.
## Automatically detects sibling atlas_*.json and cleans transparent halo pixels if enabled.

const Core = preload("res://addons/loopixel_importer/loopixel_core.gd")

const SHEET := "res://sprite_64.png"
const ATLAS := ""  # Leave empty to auto-detect sibling atlas_{size}.json, or set "res://atlas_64.json"
const OUT := "res://sprite_frames.tres"
const FPS := 10.0
const CLEAN_HALO := true


func _run() -> void:
	var final_sheet := SHEET
	if CLEAN_HALO:
		var img := Image.load_from_file(ProjectSettings.globalize_path(SHEET))
		if img != null:
			var res := Core.clean_transparent_halo(img, {"binarize_alpha": true, "chroma_mode": "auto", "remove_specks": true})
			var st: Dictionary = res.stats
			if int(st.semi_alpha_fixed) + int(st.hard_spill_dropped) + int(st.edge_despilled) + int(st.specks_removed) > 0:
				var clean_path := SHEET.get_base_dir().path_join(SHEET.get_file().get_basename() + "_clean.png")
				if (res.image as Image).save_png(ProjectSettings.globalize_path(clean_path)) == OK:
					final_sheet = clean_path
					if Engine.is_editor_hint():
						var fs := EditorInterface.get_resource_filesystem()
						fs.update_file(clean_path)
						fs.reimport_files(PackedStringArray([clean_path]))
					print("Loopixel cleaned halo -> ", clean_path, " stats=", st)

	var tex := ResourceLoader.load(final_sheet, "Texture2D", ResourceLoader.CACHE_MODE_REPLACE) as Texture2D
	if tex == null:
		push_error("Cannot load imported Texture2D resource: " + final_sheet)
		return

	var atlas_path := ATLAS if not ATLAS.is_empty() else Core.find_sibling_atlas(SHEET)
	var spec: Dictionary
	if not atlas_path.is_empty():
		spec = Core.parse_atlas_json(atlas_path)
		if spec.ok:
			spec.fps = FPS
	else:
		spec = Core.build_grid_spec(tex.get_width(), tex.get_height(), final_sheet, 8, FPS, true)

	if not spec.ok:
		push_error(str(spec.error))
		return

	var sf := Core.build_sprite_frames(tex, spec)
	var err := ResourceSaver.save(sf, OUT, ResourceSaver.FLAG_CHANGE_PATH)
	print("Saved ", OUT, " animations=", spec.anim_order, " err=", err)
