-- Loopixel shared pure-Lua helpers: minimal JSON decoder + transparent halo/fringe cleaner.
-- Works on Aseprite 1.2 & 1.3+ without external Lua libraries (MIT License).

local M = {}

----------------------------------------------------------------------
-- Minimal pure-Lua JSON decoder (fallback when Aseprite global `json` is absent)
----------------------------------------------------------------------
local function skip_ws(s, i)
  while i <= #s do
    local b = string.byte(s, i)
    if b == 32 or b == 9 or b == 10 or b == 13 then
      i = i + 1
    else
      break
    end
  end
  return i
end

local parse_val

local function parse_str(s, i)
  i = i + 1
  local out = {}
  while i <= #s do
    local c = string.sub(s, i, i)
    if c == '"' then
      return table.concat(out), i + 1
    elseif c == '\\' then
      local n = string.sub(s, i + 1, i + 1)
      if n == '"' or n == '\\' or n == '/' then
        out[#out + 1] = n; i = i + 2
      elseif n == 'b' then out[#out + 1] = '\b'; i = i + 2
      elseif n == 'f' then out[#out + 1] = '\f'; i = i + 2
      elseif n == 'n' then out[#out + 1] = '\n'; i = i + 2
      elseif n == 'r' then out[#out + 1] = '\r'; i = i + 2
      elseif n == 't' then out[#out + 1] = '\t'; i = i + 2
      elseif n == 'u' then
        local hex = string.sub(s, i + 2, i + 5)
        local cp = tonumber(hex, 16) or 63
        if utf8 and utf8.char then
          out[#out + 1] = utf8.char(cp)
        else
          out[#out + 1] = string.char(cp < 128 and cp or 63)
        end
        i = i + 6
      else
        out[#out + 1] = n; i = i + 2
      end
    else
      out[#out + 1] = c
      i = i + 1
    end
  end
  error("Unterminated JSON string")
end

local function parse_num(s, i)
  local start = i
  while i <= #s do
    local c = string.sub(s, i, i)
    if string.match(c, "[0-9eE%+%-%.]") then
      i = i + 1
    else
      break
    end
  end
  local num = tonumber(string.sub(s, start, i - 1))
  if not num then error("Invalid JSON number at " .. start) end
  return num, i
end

local function parse_arr(s, i)
  i = skip_ws(s, i + 1)
  local arr = {}
  if string.sub(s, i, i) == ']' then return arr, i + 1 end
  while i <= #s do
    local v
    v, i = parse_val(s, i)
    arr[#arr + 1] = v
    i = skip_ws(s, i)
    local sep = string.sub(s, i, i)
    if sep == ']' then return arr, i + 1 end
    if sep ~= ',' then error("Expected ',' or ']' in array at " .. i) end
    i = skip_ws(s, i + 1)
  end
  error("Unterminated JSON array")
end

local function parse_obj(s, i)
  i = skip_ws(s, i + 1)
  local obj = {}
  if string.sub(s, i, i) == '}' then return obj, i + 1 end
  while i <= #s do
    if string.sub(s, i, i) ~= '"' then error("Expected string key at " .. i) end
    local k, v
    k, i = parse_str(s, i)
    i = skip_ws(s, i)
    if string.sub(s, i, i) ~= ':' then error("Expected ':' at " .. i) end
    i = skip_ws(s, i + 1)
    v, i = parse_val(s, i)
    obj[k] = v
    i = skip_ws(s, i)
    local sep = string.sub(s, i, i)
    if sep == '}' then return obj, i + 1 end
    if sep ~= ',' then error("Expected ',' or '}' in object at " .. i) end
    i = skip_ws(s, i + 1)
  end
  error("Unterminated JSON object")
end

parse_val = function(s, i)
  i = skip_ws(s, i)
  local c = string.sub(s, i, i)
  if c == '"' then return parse_str(s, i)
  elseif c == '{' then return parse_obj(s, i)
  elseif c == '[' then return parse_arr(s, i)
  elseif c == 't' and string.sub(s, i, i + 3) == "true" then return true, i + 4
  elseif c == 'f' and string.sub(s, i, i + 4) == "false" then return false, i + 5
  elseif c == 'n' and string.sub(s, i, i + 3) == "null" then return nil, i + 4
  else return parse_num(s, i) end
end

function M.decode_json(str)
  if _G.json and _G.json.decode then
    local ok, res = pcall(_G.json.decode, str)
    if ok and type(res) == "table" then return res end
  end
  local res = parse_val(str, 1)
  return res
end

----------------------------------------------------------------------
-- Transparent Halo & Chroma-Key Fringe Cleaner on an Aseprite RGBA Image
----------------------------------------------------------------------
function M.clean_image_halo(img, opts)
  opts = opts or {}
  local w, h = img.width, img.height
  local binarize = (opts.binarize_alpha ~= false)
  local cutoff = opts.alpha_cutoff or 128
  local chroma = string.lower(opts.chroma_mode or "auto")
  local hard_spill = opts.hard_spill or 40
  local remove_specks = (opts.remove_specks ~= false)

  local pc = app.pixelColor
  local rgba = pc.rgba
  local rgbaR, rgbaG, rgbaB, rgbaA = pc.rgbaR, pc.rgbaG, pc.rgbaB, pc.rgbaA

  local n = w * h
  local R, G, B, A = {}, {}, {}, {}
  local semi_fixed, dropped, despilled, specks = 0, 0, 0, 0

  for y = 0, h - 1 do
    local row_off = y * w
    for x = 0, w - 1 do
      local p = row_off + x + 1
      local px = img:getPixel(x, y)
      local r, g, b, a = rgbaR(px), rgbaG(px), rgbaB(px), rgbaA(px)
      if binarize and a > 0 and a < 255 then
        semi_fixed = semi_fixed + 1
        if a < cutoff then
          r, g, b, a = 0, 0, 0, 0
        else
          a = 255
        end
      end
      R[p], G[p], B[p], A[p] = r, g, b, a
    end
  end

  -- Compute 2px interior mask
  local inner = {}
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      local p = y * w + x + 1
      if A[p] == 0 then
        inner[p] = false
      else
        local ok = true
        for dy = -2, 2 do
          local ny = y + dy
          if ny < 0 or ny >= h then ok = false; break end
          for dx = -2, 2 do
            local nx = x + dx
            if nx < 0 or nx >= w or A[ny * w + nx + 1] == 0 then
              ok = false; break
            end
          end
          if not ok then break end
        end
        inner[p] = ok
      end
    end
  end

  local detected = chroma
  if chroma == "auto" then
    local gh, mh = 0, 0
    for p = 1, n do
      if A[p] > 0 and not inner[p] then
        local r, g, b = R[p], G[p], B[p]
        if g - math.max(r, b) > 25 then gh = gh + 1
        elseif math.min(r, b) - g > 25 then mh = mh + 1 end
      end
    end
    if gh == 0 and mh == 0 then detected = "off"
    elseif gh >= mh then detected = "green"
    else detected = "magenta" end
  end

  if detected == "green" or detected == "magenta" then
    local oR, oG, oB, oA = {}, {}, {}, {}
    for p = 1, n do
      oR[p], oG[p], oB[p], oA[p] = R[p], G[p], B[p], A[p]
    end
    for y = 0, h - 1 do
      for x = 0, w - 1 do
        local p = y * w + x + 1
        if oA[p] > 0 and not inner[p] then
          local r, g, b = oR[p], oG[p], oB[p]
          local sp = (detected == "green") and (g - math.max(r, b)) or (math.min(r, b) - g)
          if sp > 0 then
            if sp > hard_spill then
              R[p], G[p], B[p], A[p] = 0, 0, 0, 0
              dropped = dropped + 1
            else
              local sr, sg, sb, cnt = 0, 0, 0, 0
              for dy = -3, 3 do
                local ny = y + dy
                if ny >= 0 and ny < h then
                  for dx = -3, 3 do
                    local nx = x + dx
                    if nx >= 0 and nx < w then
                      local np = ny * w + nx + 1
                      if inner[np] then
                        local nr, ng, nb = oR[np], oG[np], oB[np]
                        local nsp = (detected == "green") and (ng - math.max(nr, nb)) or (math.min(nr, nb) - ng)
                        if nsp <= 0 then
                          sr, sg, sb, cnt = sr + nr, sg + ng, sb + nb, cnt + 1
                        end
                      end
                    end
                  end
                end
              end
              if cnt > 0 then
                R[p] = math.floor(sr / cnt + 0.5)
                G[p] = math.floor(sg / cnt + 0.5)
                B[p] = math.floor(sb / cnt + 0.5)
                despilled = despilled + 1
              else
                R[p], G[p], B[p], A[p] = 0, 0, 0, 0
                dropped = dropped + 1
              end
            end
          end
        end
      end
    end
    local inner_cnt, inner_band_cnt = 0, 0
    local band_list = {}
    for p = 1, n do
      if A[p] > 0 then
        if inner[p] then inner_cnt = inner_cnt + 1 end
        local r, g, b = R[p], G[p], B[p]
        local is_pure
        if detected == "green" then
          is_pure = (r <= 40 and g >= 215 and b <= 40)
        else
          is_pure = (r >= 215 and g <= 40 and b >= 215)
        end
        if is_pure then
          band_list[#band_list + 1] = p
          if inner[p] then inner_band_cnt = inner_band_cnt + 1 end
        end
      end
    end
    if #band_list > 0 and (inner_cnt == 0 or (inner_band_cnt / math.max(inner_cnt, 1)) < 0.02) then
      for _, p in ipairs(band_list) do
        R[p], G[p], B[p], A[p] = 0, 0, 0, 0
        dropped = dropped + 1
      end
    end
  end

  if remove_specks then
    local snapA = {}
    for p = 1, n do snapA[p] = A[p] end
    for y = 0, h - 1 do
      for x = 0, w - 1 do
        local p = y * w + x + 1
        if snapA[p] > 0 then
          local has_nb = false
          for dy = -1, 1 do
            local ny = y + dy
            if ny >= 0 and ny < h then
              for dx = -1, 1 do
                if not (dx == 0 and dy == 0) then
                  local nx = x + dx
                  if nx >= 0 and nx < w and snapA[ny * w + nx + 1] > 0 then
                    has_nb = true; break
                  end
                end
              end
              if has_nb then break end
            end
          end
          if not has_nb then
            R[p], G[p], B[p], A[p] = 0, 0, 0, 0
            specks = specks + 1
          end
        end
      end
    end
  end

  for y = 0, h - 1 do
    local row_off = y * w
    for x = 0, w - 1 do
      local p = row_off + x + 1
      img:putPixel(x, y, rgba(R[p], G[p], B[p], A[p]))
    end
  end

  return {
    semi_alpha_fixed = semi_fixed,
    hard_spill_dropped = dropped,
    edge_despilled = despilled,
    specks_removed = specks,
    detected_chroma = detected,
  }
end

return M
