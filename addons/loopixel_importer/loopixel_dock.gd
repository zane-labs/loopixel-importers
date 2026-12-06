@tool
extends VBoxContainer

const Core = preload("res://addons/loopixel_importer/loopixel_core.gd")

var editor_interface: EditorInterface = null

var _sheet_edit: LineEdit
var _atlas_edit: LineEdit
var _out_edit: LineEdit
var _fps_spin: SpinBox
var _loop_check: CheckBox
var _clean_check: CheckBox
var _chroma_opt: OptionButton
var _cutoff_spin: SpinBox
var _specks_check: CheckBox
var _nearest_check: CheckBox
var _spawn_check: CheckBox
var _status_label: RichTextLabel
var _file_dialog: EditorFileDialog
var _dialog_target: String = ""


func _ready() -> void:
	custom_minimum_size = Vector2(260, 0)
	_build_ui()


func focus_importer() -> void:
	show()
	if _sheet_edit != null:
		_sheet_edit.grab_focus()


func _build_ui() -> void:
	add_theme_constant_override("separation", 6)

	var header := Label.new()
	header.text = "Loopixel Sprite Importer"
	header.add_theme_font_size_override("font_size", 15)
	add_child(header)

	var sub := Label.new()
	sub.text = "Import sprite_*.png + atlas_*.json into SpriteFrames .tres"
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(sub)

	_sheet_edit = _add_file_row("Sheet PNG:", "res://sprite_64.png", "sheet")
	_atlas_edit = _add_file_row("Atlas JSON (opt):", "", "atlas")
	_out_edit = _add_file_row("Output .tres:", "res://sprite_frames.tres", "out")

	var anim_row := HBoxContainer.new()
	var fps_lbl := Label.new()
	fps_lbl.text = "FPS:"
	anim_row.add_child(fps_lbl)
	_fps_spin = SpinBox.new()
	_fps_spin.min_value = 1.0
	_fps_spin.max_value = 60.0
	_fps_spin.step = 1.0
	_fps_spin.value = 10.0
	anim_row.add_child(_fps_spin)

	_loop_check = CheckBox.new()
	_loop_check.text = "Loop"
	_loop_check.button_pressed = true
	anim_row.add_child(_loop_check)
	add_child(anim_row)

	var sep := HSeparator.new()
	add_child(sep)

	_clean_check = CheckBox.new()
	_clean_check.text = "Clean transparent halo & fringe"
	_clean_check.button_pressed = true
	add_child(_clean_check)

	var clean_row := HBoxContainer.new()
	var ch_lbl := Label.new()
	ch_lbl.text = "Despill:"
	clean_row.add_child(ch_lbl)
	_chroma_opt = OptionButton.new()
	_chroma_opt.add_item("Auto", 0)
	_chroma_opt.add_item("Green", 1)
	_chroma_opt.add_item("Magenta", 2)
	_chroma_opt.add_item("Off", 3)
	clean_row.add_child(_chroma_opt)

	var cut_lbl := Label.new()
	cut_lbl.text = "Alpha:"
	clean_row.add_child(cut_lbl)
	_cutoff_spin = SpinBox.new()
	_cutoff_spin.min_value = 1
	_cutoff_spin.max_value = 254
	_cutoff_spin.value = 128
	clean_row.add_child(_cutoff_spin)
	add_child(clean_row)

	_specks_check = CheckBox.new()
	_specks_check.text = "Remove isolated 1px specks"
	_specks_check.button_pressed = true
	add_child(_specks_check)

	var sep2 := HSeparator.new()
	add_child(sep2)

	_nearest_check = CheckBox.new()
	_nearest_check.text = "Set Nearest filter on node & default"
	_nearest_check.button_pressed = true
	add_child(_nearest_check)

	_spawn_check = CheckBox.new()
	_spawn_check.text = "Add AnimatedSprite2D to active scene"
	_spawn_check.button_pressed = true
	add_child(_spawn_check)

	var import_btn := Button.new()
	import_btn.text = "Import & Build SpriteFrames"
	import_btn.pressed.connect(_on_import_pressed)
	add_child(import_btn)

	_status_label = RichTextLabel.new()
	_status_label.custom_minimum_size = Vector2(0, 110)
	_status_label.fit_content = false
	_status_label.scroll_following = true
	_status_label.text = "Ready. Pick a Loopixel sprite_*.png (atlas_*.json auto-detected)."
	add_child(_status_label)

	_file_dialog = EditorFileDialog.new()
	_file_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	_file_dialog.file_selected.connect(_on_file_selected)
	add_child(_file_dialog)


func _add_file_row(label_text: String, default_val: String, target_key: String) -> LineEdit:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(96, 0)
	row.add_child(lbl)

	var edit := LineEdit.new()
	edit.text = default_val
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(edit)

	var btn := Button.new()
	btn.text = "..."
	btn.pressed.connect(func(): _open_picker(target_key))
	row.add_child(btn)

	add_child(row)
	return edit


func _open_picker(target_key: String) -> void:
	_dialog_target = target_key
	_file_dialog.clear_filters()
	if target_key == "sheet":
		_file_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
		_file_dialog.add_filter("*.png", "PNG Sprite Sheet")
	elif target_key == "atlas":
		_file_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
		_file_dialog.add_filter("*.json", "Atlas JSON")
	else:
		_file_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
		_file_dialog.add_filter("*.tres", "Godot SpriteFrames")
	_file_dialog.popup_centered_ratio(0.6)


func _on_file_selected(path: String) -> void:
	if _dialog_target == "sheet":
		_sheet_edit.text = path
		var sibling := Core.find_sibling_atlas(path)
		if not sibling.is_empty():
			_atlas_edit.text = sibling
			var parsed := Core.parse_atlas_json(sibling)
			if parsed.ok:
				_fps_spin.value = float(parsed.fps)
				_loop_check.button_pressed = bool(parsed.loop)
		_out_edit.text = path.get_base_dir().path_join(path.get_file().get_basename() + "_frames.tres")
	elif _dialog_target == "atlas":
		_atlas_edit.text = path
		var parsed := Core.parse_atlas_json(path)
		if parsed.ok:
			_fps_spin.value = float(parsed.fps)
			_loop_check.button_pressed = bool(parsed.loop)
	elif _dialog_target == "out":
		_out_edit.text = path


func _on_import_pressed() -> void:
	var sheet_path := _sheet_edit.text.strip_edges()
	var atlas_path := _atlas_edit.text.strip_edges()
	var out_path := _out_edit.text.strip_edges()

	if sheet_path.is_empty() or not FileAccess.file_exists(sheet_path):
		_log("[color=red]Sheet not found:[/color] " + sheet_path)
		return
	if out_path.is_empty():
		out_path = sheet_path.get_base_dir().path_join(sheet_path.get_file().get_basename() + "_frames.tres")
		_out_edit.text = out_path

	if atlas_path.is_empty():
		atlas_path = Core.find_sibling_atlas(sheet_path)
		if not atlas_path.is_empty():
			_atlas_edit.text = atlas_path
			var auto_parsed := Core.parse_atlas_json(atlas_path)
			if auto_parsed.ok:
				_fps_spin.value = float(auto_parsed.fps)
				_loop_check.button_pressed = bool(auto_parsed.loop)

	var final_sheet_path := sheet_path
	if _clean_check.button_pressed:
		var abs_in := ProjectSettings.globalize_path(sheet_path)
		var img := Image.load_from_file(abs_in)
		if img == null:
			_log("[color=red]Failed to read image:[/color] " + sheet_path)
			return
		var chroma_idx := _chroma_opt.selected
		var chroma_modes := ["auto", "green", "magenta", "off"]
		var clean_res := Core.clean_transparent_halo(img, {
			"binarize_alpha": true,
			"alpha_cutoff": int(_cutoff_spin.value),
			"chroma_mode": chroma_modes[clampi(chroma_idx, 0, 3)],
			"remove_specks": _specks_check.button_pressed,
		})
		var st: Dictionary = clean_res.stats
		var changed := (
			int(st.semi_alpha_fixed) > 0
			or int(st.hard_spill_dropped) > 0
			or int(st.edge_despilled) > 0
			or int(st.specks_removed) > 0
		)
		if changed:
			var clean_path := sheet_path.get_base_dir().path_join(sheet_path.get_file().get_basename() + "_clean.png")
			var save_err := (clean_res.image as Image).save_png(ProjectSettings.globalize_path(clean_path))
			if save_err == OK:
				final_sheet_path = clean_path
				if editor_interface != null:
					var fs := editor_interface.get_resource_filesystem()
					fs.update_file(clean_path)
					fs.reimport_files(PackedStringArray([clean_path]))
				_log("Cleaned halo -> %s (semi:%d drop:%d despill:%d specks:%d chroma:%s)" % [
					clean_path, st.semi_alpha_fixed, st.hard_spill_dropped, st.edge_despilled, st.specks_removed, st.detected_chroma
				])
		else:
			_log("Halo check clean (0 fringe/halo pixels found).")

	var tex := ResourceLoader.load(final_sheet_path, "Texture2D", ResourceLoader.CACHE_MODE_REPLACE) as Texture2D
	if tex == null:
		_log("[color=red]Cannot load imported texture resource:[/color] " + final_sheet_path)
		return

	var spec: Dictionary
	if not atlas_path.is_empty() and FileAccess.file_exists(atlas_path):
		spec = Core.parse_atlas_json(atlas_path)
		if spec.ok:
			spec.fps = float(_fps_spin.value)
			spec.loop = _loop_check.button_pressed
	else:
		spec = Core.build_grid_spec(tex.get_width(), tex.get_height(), final_sheet_path, 8, float(_fps_spin.value), _loop_check.button_pressed)

	if not spec.ok:
		_log("[color=red]Slice error:[/color] " + str(spec.error))
		return

	var sf := Core.build_sprite_frames(tex, spec)
	var err := ResourceSaver.save(sf, out_path, ResourceSaver.FLAG_CHANGE_PATH)
	if err != OK:
		_log("[color=red]Failed to save .tres (err %d):[/color] %s" % [err, out_path])
		return
	var saved_sf := ResourceLoader.load(out_path, "SpriteFrames", ResourceLoader.CACHE_MODE_REPLACE) as SpriteFrames
	if saved_sf != null:
		sf = saved_sf

	if _nearest_check.button_pressed:
		ProjectSettings.set_setting("rendering/textures/canvas_textures/default_texture_filter", 0)
		ProjectSettings.save()

	if _spawn_check.button_pressed and editor_interface != null:
		var root := editor_interface.get_edited_scene_root()
		if root != null:
			var sprite := AnimatedSprite2D.new()
			sprite.name = sheet_path.get_file().get_basename().to_pascal_case()
			sprite.sprite_frames = sf
			if _nearest_check.button_pressed:
				sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			var first_anim := str(spec.anim_order[0]) if not spec.anim_order.is_empty() else "default"
			sprite.animation = first_anim
			sprite.autoplay = first_anim
			root.add_child(sprite)
			sprite.owner = root
			_log("Added AnimatedSprite2D '%s' to scene (anim=%s, Nearest=%s)." % [sprite.name, first_anim, str(_nearest_check.button_pressed)])

	if editor_interface != null:
		editor_interface.get_resource_filesystem().update_file(out_path)
	_log("[color=green]Saved SpriteFrames:[/color] %s (%s)" % [out_path, ", ".join(PackedStringArray(spec.anim_order))])


func _log(msg: String) -> void:
	if _status_label != null:
		_status_label.append_text(msg + "\n")
