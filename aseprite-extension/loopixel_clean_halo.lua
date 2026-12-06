-- Standalone Aseprite command module: Clean Transparent Halo & Chroma Fringe on current sprite/layer (MIT)
local script_dir = app.fs.filePath(debug.getinfo(1, "S").source:sub(2))
local lib = dofile(app.fs.joinPath(script_dir, "loopixel_halo_lib.lua"))

local M = {}

function M.run()
  local spr = app.activeSprite
  if not spr then
    app.alert("Open a sprite first.")
    return
  end
  if spr.colorMode ~= ColorMode.RGBA then
    app.alert("Convert sprite to RGBA (Sprite > Color Mode > RGB Color) before cleaning alpha halos.")
    return
  end

  local dlg = Dialog{ title = "Loopixel: Clean Transparent Halo" }
  dlg:combobox{ id = "chroma", label = "Chroma Despill:", option = "Auto", options = { "Auto", "Green", "Magenta", "Off" } }
  dlg:number{ id = "cutoff", label = "Alpha Cutoff (1-254):", text = "128", decimals = 0 }
  dlg:check{ id = "specks", label = "Remove isolated 1px specks", selected = true }
  dlg:check{ id = "all_frames", label = "Process all frames on active layer", selected = true }
  dlg:button{ id = "ok", text = "Clean", focus = true }
  dlg:button{ id = "cancel", text = "Cancel" }
  dlg:show()

  local data = dlg.data
  if not data.ok then return end

  local layer = app.activeLayer or spr.layers[1]
  local totals = { semi = 0, drop = 0, despill = 0, specks = 0 }

  app.transaction("Clean Transparent Halo (Loopixel)", function()
    local targets = {}
    if data.all_frames then
      for i = 1, #spr.frames do table.insert(targets, i) end
    else
      table.insert(targets, app.activeFrame.frameNumber)
    end

    for _, fnum in ipairs(targets) do
      local cel = layer:cel(fnum)
      if cel and cel.image then
        local copy = cel.image:clone()
        local st = lib.clean_image_halo(copy, {
          binarize_alpha = true,
          alpha_cutoff = math.max(1, math.min(254, tonumber(data.cutoff) or 128)),
          chroma_mode = data.chroma or "Auto",
          remove_specks = data.specks,
        })
        cel.image = copy
        totals.semi = totals.semi + st.semi_alpha_fixed
        totals.drop = totals.drop + st.hard_spill_dropped
        totals.despill = totals.despill + st.edge_despilled
        totals.specks = totals.specks + st.specks_removed
      end
    end
  end)

  app.refresh()
  app.alert(string.format(
    "Halo cleanup complete: semi-alpha=%d, dropped=%d, despilled=%d, 1px specks=%d.",
    totals.semi, totals.drop, totals.despill, totals.specks
  ))
end

return M
