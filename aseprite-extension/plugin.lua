-- Aseprite Extension Entrypoint (MIT License)
-- Registers File > Import > Loopixel Sheet & Atlas... and Sprite > Clean Transparent Halo (Loopixel)...

local ext_dir = app.fs.filePath(debug.getinfo(1, "S").source:sub(2))

function init(plugin)
  plugin:newCommand{
    id = "LoopixelImportSheet",
    title = "Loopixel Sheet & Atlas...",
    group = "file_import",
    onclick = function()
      local mod = dofile(app.fs.joinPath(ext_dir, "loopixel_import.lua"))
      mod.run()
    end,
  }

  plugin:newCommand{
    id = "LoopixelCleanHalo",
    title = "Clean Transparent Halo (Loopixel)...",
    group = "sprite_color",
    onenabled = function()
      return app.activeSprite ~= nil
    end,
    onclick = function()
      local mod = dofile(app.fs.joinPath(ext_dir, "loopixel_clean_halo.lua"))
      mod.run()
    end,
  }
end

function exit(plugin)
end
