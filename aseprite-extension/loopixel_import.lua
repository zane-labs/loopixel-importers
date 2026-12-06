-- Loopixel Sheet & Atlas Importer module for Aseprite (MIT License)
-- Invoked via File > Import > Loopixel Sheet & Atlas... from plugin.lua.

local script_dir = app.fs.filePath(debug.getinfo(1, "S").source:sub(2))
local lib = dofile(app.fs.joinPath(script_dir, "loopixel_halo_lib.lua"))

local M = {}

local DIR_NAMES = { "walk_front", "walk_right", "walk_back", "walk_left" }
local DIR_ALIASES = {
  front = "walk_front",
  right = "walk_right",
  back  = "walk_back",
  left  = "walk_left",
}
local TAG_COLORS = {
  walk_front = Color{ r = 184, g = 255, b = 60,  a = 255 },
  walk_right = Color{ r = 90,  g = 200, b = 255, a = 255 },
  walk_back  = Color{ r = 255, g = 190, b = 80,  a = 255 },
  walk_left  = Color{ r = 200, g = 140, b = 255, a = 255 },
}

local function find_sibling_atlas(sheet_path)
  if not sheet_path or sheet_path == "" then return "" end
  local dir = app.fs.filePath(sheet_path)
  local title = app.fs.fileTitle(sheet_path)
  local candidates = {
    app.fs.joinPath(dir, title .. ".json"),
  }
  local suffix = title:match("^sprite_(.+)$")
  if suffix then
    table.insert(candidates, app.fs.joinPath(dir, "atlas_" .. suffix .. ".json"))
  end
  local size_num = title:match("_(%d+)$")
  if size_num then
    table.insert(candidates, app.fs.joinPath(dir, "atlas_" .. size_num .. ".json"))
  end
  table.insert(candidates, app.fs.joinPath(dir, "atlas_64.json"))
  for _, p in ipairs(candidates) do
    if app.fs.isFile(p) then return p end
  end
  return ""
end

local function read_file(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local data = f:read("*a")
  f:close()
  return data
end

local function build_spec_from_atlas(atlas_path, sheet_path, fallback_fps)
  local raw = read_file(atlas_path)
  if not raw then return nil, "Cannot read atlas JSON: " .. atlas_path end
  local ok, parsed = pcall(lib.decode_json, raw)
  if not ok or type(parsed) ~= "table" then
    return nil, "Failed to parse JSON: " .. tostring(parsed)
  end

  local meta = parsed.meta or {}
  local fps = tonumber(meta.fps) or fallback_fps
  local default_dur_ms = 1000.0 / math.max(fps, 0.1)

  local frame_map = {}
  local ordered_hash_keys = {}
  local raw_frames = parsed.frames or {}
  if #raw_frames > 0 then
    for _, item in ipairs(raw_frames) do
      if item.filename and item.frame then
        frame_map[item.filename] = {
          x = item.frame.x or 0,
          y = item.frame.y or 0,
          w = item.frame.w or 64,
          h = item.frame.h or 64,
          duration_s = (tonumber(item.duration) or default_dur_ms) / 1000.0,
        }
      end
    end
  else
    for k, item in pairs(raw_frames) do
      if item.frame then
        table.insert(ordered_hash_keys, k)
        frame_map[k] = {
          x = item.frame.x or 0,
          y = item.frame.y or 0,
          w = item.frame.w or 64,
          h = item.frame.h or 64,
          duration_s = (tonumber(item.duration) or default_dur_ms) / 1000.0,
        }
      end
    end
    table.sort(ordered_hash_keys)
  end

  local slices = {}
  local tags = {}
  local cell_w, cell_h = 0, 0
  if meta.frame_size then
    cell_w = meta.frame_size.w or 0
    cell_h = meta.frame_size.h or 0
  end

  local anims = parsed.animations
  if type(anims) == "table" and next(anims) ~= nil then
    local preferred_order = { "front", "right", "back", "left", "loop" }
    local seen = {}
    local ordered_keys = {}
    for _, pk in ipairs(preferred_order) do
      if anims[pk] then
        table.insert(ordered_keys, pk)
        seen[pk] = true
      end
    end
    for k, _ in pairs(anims) do
      if not seen[k] then table.insert(ordered_keys, k) end
    end

    local action_name = (meta.action and meta.action ~= "") and meta.action or app.fs.fileTitle(sheet_path)
    for _, raw_key in ipairs(ordered_keys) do
      local anim_name = DIR_ALIASES[raw_key] or (raw_key == "loop" and action_name or raw_key)
      local names = anims[raw_key]
      local start_idx = #slices + 1
      for _, fname in ipairs(names) do
        local fr = frame_map[fname]
        if fr then
          table.insert(slices, fr)
          if cell_w == 0 then cell_w, cell_h = fr.w, fr.h end
        end
      end
      local end_idx = #slices
      if end_idx >= start_idx then
        table.insert(tags, { name = anim_name, from = start_idx, to = end_idx })
      end
    end
  elseif #raw_frames > 0 then
    for _, item in ipairs(raw_frames) do
      local f = item.frame
      table.insert(slices, {
        x = f.x or 0, y = f.y or 0, w = f.w or 64, h = f.h or 64,
        duration_s = (tonumber(item.duration) or default_dur_ms) / 1000.0,
      })
      if cell_w == 0 then cell_w, cell_h = f.w or 64, f.h or 64 end
    end
    table.insert(tags, { name = app.fs.fileTitle(sheet_path), from = 1, to = #slices })
  elseif #ordered_hash_keys > 0 then
    for _, k in ipairs(ordered_hash_keys) do
      local fr = frame_map[k]
      table.insert(slices, fr)
      if cell_w == 0 then cell_w, cell_h = fr.w, fr.h end
    end
    table.insert(tags, { name = app.fs.fileTitle(sheet_path), from = 1, to = #slices })
  end

  if #slices == 0 then
    return nil, "No frames resolved from atlas JSON."
  end
  return { cell_w = cell_w, cell_h = cell_h, slices = slices, tags = tags, fps = fps }
end

local function build_spec_from_grid(sheet_w, sheet_h, sheet_path, cols, fps)
  if cols <= 0 or sheet_w % cols ~= 0 then
    return nil, string.format("Sheet width (%d) is not divisible by %d columns.", sheet_w, cols)
  end
  local cell = math.floor(sheet_w / cols)
  if cell <= 0 or sheet_h % cell ~= 0 then
    return nil, string.format("Sheet height (%d) is not divisible by %dpx frame size.", sheet_h, cell)
  end
  local rows = math.floor(sheet_h / cell)
  local dur_s = 1.0 / math.max(fps, 0.1)
  local slices = {}
  local tags = {}
  local base_name = app.fs.fileTitle(sheet_path)
  for r = 0, rows - 1 do
    local tname
    if rows == 4 then
      tname = DIR_NAMES[r + 1]
    elseif rows == 1 then
      tname = base_name
    else
      tname = string.format("%s_row%d", base_name, r)
    end
    local start_idx = #slices + 1
    for c = 0, cols - 1 do
      table.insert(slices, { x = c * cell, y = r * cell, w = cell, h = cell, duration_s = dur_s })
    end
    table.insert(tags, { name = tname, from = start_idx, to = #slices })
  end
  return { cell_w = cell, cell_h = cell, slices = slices, tags = tags, fps = fps }
end

local function load_rgba_image(sheet_path)
  local img = Image{ fromFile = sheet_path }
  if not img then return nil end
  if img.colorMode == ColorMode.RGBA then
    return img
  end
  local prev_active = app.activeSprite
  local tmp_spr = Sprite{ fromFile = sheet_path }
  if not tmp_spr then return nil end
  app.activeSprite = tmp_spr
  app.command.ChangePixelFormat{ format = "rgba" }
  local rgba_img = tmp_spr.cels[1].image:clone()
  tmp_spr:close()
  if prev_active then
    app.activeSprite = prev_active
  end
  return rgba_img
end

function M.run()
  local dlg = Dialog{ title = "Loopixel Sheet & Atlas Importer" }
  dlg:file{
    id = "sheet",
    label = "Sprite Sheet PNG:",
    title = "Select Loopixel Sprite Sheet PNG",
    open = true,
    filetypes = { "png" },
    onchange = function()
      local s = dlg.data.sheet
      local sib = find_sibling_atlas(s)
      if sib ~= "" then
        dlg:modify{ id = "atlas", filename = sib }
      end
    end,
  }
  dlg:file{
    id = "atlas",
    label = "Atlas JSON (opt):",
    title = "Select atlas_*.json (Optional)",
    open = true,
    filetypes = { "json" },
  }
  dlg:number{ id = "cols", label = "Fallback Grid Cols:", text = "8", decimals = 0 }
  dlg:number{ id = "fps", label = "Fallback FPS:", text = "10", decimals = 1 }
  dlg:separator{ text = "Transparent Halo Cleaner" }
  dlg:check{ id = "clean_halo", label = "Clean semi-alpha halo & chroma fringe", selected = true }
  dlg:combobox{ id = "chroma", label = "Chroma Despill:", option = "Auto", options = { "Auto", "Green", "Magenta", "Off" } }
  dlg:number{ id = "cutoff", label = "Alpha Cutoff (1-254):", text = "128", decimals = 0 }
  dlg:check{ id = "specks", label = "Remove isolated 1px specks", selected = true }
  dlg:button{ id = "ok", text = "Import Sheet", focus = true }
  dlg:button{ id = "cancel", text = "Cancel" }
  dlg:show()

  local data = dlg.data
  if not data.ok then return end

  local sheet_path = data.sheet or ""
  if sheet_path == "" or not app.fs.isFile(sheet_path) then
    app.alert("Please select a valid PNG sprite sheet.")
    return
  end

  local sheet_img = load_rgba_image(sheet_path)
  if not sheet_img then
    app.alert("Failed to load image: " .. sheet_path)
    return
  end

  local clean_stats = nil
  if data.clean_halo then
    clean_stats = lib.clean_image_halo(sheet_img, {
      binarize_alpha = true,
      alpha_cutoff = math.max(1, math.min(254, tonumber(data.cutoff) or 128)),
      chroma_mode = data.chroma or "Auto",
      remove_specks = data.specks,
    })
  end

  local atlas_path = data.atlas or ""
  if atlas_path == "" then atlas_path = find_sibling_atlas(sheet_path) end

  local spec, err
  if atlas_path ~= "" and app.fs.isFile(atlas_path) then
    spec, err = build_spec_from_atlas(atlas_path, sheet_path, tonumber(data.fps) or 10)
  else
    spec, err = build_spec_from_grid(sheet_img.width, sheet_img.height, sheet_path, math.max(1, tonumber(data.cols) or 8), tonumber(data.fps) or 10)
  end

  if not spec then
    app.alert("Import failed: " .. tostring(err))
    return
  end

  local spr = Sprite(spec.cell_w, spec.cell_h, ColorMode.RGBA)
  spr.filename = app.fs.fileTitle(sheet_path) .. ".aseprite"
  app.activeSprite = spr

  app.transaction("Import Loopixel Sheet", function()
    local layer = spr.layers[1]

    for i = 2, #spec.slices do
      spr:newEmptyFrame(i)
    end

    for i, sl in ipairs(spec.slices) do
      local fr_img = Image(spec.cell_w, spec.cell_h, ColorMode.RGBA)
      fr_img:drawImage(sheet_img, Point(-sl.x, -sl.y))
      local cel = layer:cel(i)
      if cel then
        cel.image = fr_img
      else
        spr:newCel(layer, i, fr_img, Point(0, 0))
      end
      spr.frames[i].duration = sl.duration_s
    end

    for _, tg in ipairs(spec.tags) do
      local tag = spr:newTag(tg.from, tg.to)
      tag.name = tg.name
      tag.aniDir = AniDir.FORWARD
      if TAG_COLORS[tg.name] then
        tag.color = TAG_COLORS[tg.name]
      end
    end
  end)

  app.refresh()
  if clean_stats then
    app.alert(string.format(
      "Imported %d frames (%dx%d). Halo cleaner (%s): semi-alpha=%d, dropped=%d, despilled=%d, specks=%d.",
      #spec.slices, spec.cell_w, spec.cell_h, clean_stats.detected_chroma,
      clean_stats.semi_alpha_fixed, clean_stats.hard_spill_dropped,
      clean_stats.edge_despilled, clean_stats.specks_removed
    ))
  end
end

return M
