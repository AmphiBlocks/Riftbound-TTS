-- usage: lua test_workshop_fixes.lua <repo root>
-- Regression tests for Steam Workshop bug fixes:
--   1. VEN-T05 Shadow Clone might="0" (+/- might buttons & equip eligibility in 7deec9)
--   2. 3-domain sealed rune layout, counts, and recycle buttons (Global + playmats)
--   3. RAD/LGC/UNL/VEN token spawners, Ekko Empower spawner, UNL-R01..R06 base runes & Dodecarock v5 code
--   4. setPlaymatImage switching from big mat to small preset/custom mat resets snap points (legend zone)

local root = arg[1]
dofile(root .. "/tests/lua/compat.lua")

-- Minimal flat JSON object decoder for card gmNotes (supports strings, numbers, booleans).
local function parse_gm_notes(s)
  if type(s) ~= "string" then return {} end
  local out = {}
  for k, v in s:gmatch('"([^"]+)"%s*:%s*"([^"]*)"') do
    out[k] = v
  end
  for k, v in s:gmatch('"([^"]+)"%s*:%s*(%-?%d+%.?%d*)') do
    if out[k] == nil then out[k] = tonumber(v) end
  end
  for k, v in s:gmatch('"([^"]+)"%s*:%s*(%a+)') do
    if out[k] == nil and (v == "true" or v == "false") then out[k] = (v == "true") end
  end
  return out
end

local function file_exists(path)
  local f = io.open(path, "rb")
  if f then f:close() return true end
  return false
end

local function extract_fn(src, name)
  local pat = "(function " .. name .. "%b().-\nend)"
  local fn = src:match(pat)
  assert(fn, "could not extract function " .. name)
  return fn
end

local deck_mod = load_object_script(root .. "/src/objects/7dffc9-riftbound-deck-codes/LuaScript.lua")
local lib = load_object_script(root .. "/src/objects/c2d323-riftbound-cardlibrary/LuaScript.lua")
local gsrc = readfile(root .. "/src/global/LuaScript.lua"):gsub("!=", "~=")

------------------------------------------------------------------------
-- 1. VEN-T05 Shadow Clone might="0" (+/- might controls & equip)
------------------------------------------------------------------------
do
  local shadow = lib.getTTSParams({ slug = "VEN-T05" })
  local shadowNotes = parse_gm_notes(shadow and shadow.gmNotes)
  T.ok(shadow ~= nil and shadowNotes.might == "0", "VEN-T05 Shadow Clone has might='0'", shadow and shadow.gmNotes)

  local unlSprite = lib.getTTSParams({ slug = "UNL-T07" })
  local unlSpriteNotes = parse_gm_notes(unlSprite and unlSprite.gmNotes)
  T.ok(unlSprite ~= nil and unlSpriteNotes.might == "3", "UNL-T07 Sprite has might='3'", unlSprite and unlSprite.gmNotes)

  -- Wire 7deec9-riftbound-card-menu with minimal TTS/Encoder mocks
  local prop_store = {}
  local enc_mock = {
    getVar = function(k) return k == "version" and "4.4" or nil end,
    call = function(fn, args)
      local g = args.obj and args.obj.getGUID()
      if fn == "APIgetFlip" then return 1
      elseif fn == "APIobjectExists" then return prop_store[g] ~= nil
      elseif fn == "APIencodeObject" then prop_store[g] = { enabled = {}, data = {} }
      elseif fn == "APIobjIsPropEnabled" then return prop_store[g] and prop_store[g].enabled[args.propID] or false
      elseif fn == "APIobjEnableProp" then prop_store[g].enabled[args.propID] = true
      elseif fn == "APIobjGetPropData" then
        prop_store[g] = prop_store[g] or { enabled = {}, data = {} }
        return prop_store[g].data
      elseif fn == "APIobjSetPropData" then
        prop_store[g] = prop_store[g] or { enabled = {}, data = {} }
        for k, v in pairs(args.data) do prop_store[g].data[k] = v end
      elseif fn == "APIrebuildButtons" then
        -- no-op in mock
      end
    end,
  }

  local function make_card(guid, name, gmNotes)
    local buttons = {}
    local ui_xml = ""
    local attachments = {}
    local c = {
      tag = "Card",
      is_face_down = false,
      locked = false,
      getGUID = function() return guid end,
      getName = function() return name end,
      getGMNotes = function() return gmNotes end,
      getVar = function() return nil end,
      getZones = function() return { { guid = "2fad01", getName = function() return "buffbuttonzone" end } } end,
      getPosition = function() return { x = 0, y = 1, z = 0 } end,
      getRotation = function() return { x = 0, y = 0, z = 0 } end,
      getScale = function() return { 1.4, 1, 1.4 } end,
      setPosition = function() end,
      setRotation = function() end,
      setScale = function() end,
      positionToWorld = function(v) return v end,
      getAttachments = function() return attachments end,
      addAttachment = function(a) attachments[#attachments + 1] = a end,
      createButton = function(b) buttons[#buttons + 1] = b end,
      UI = { setXml = function(x) ui_xml = x end },
      _buttons = buttons,
      _getXml = function() return ui_xml end,
    }
    return c
  end

  local vec_mt = {
    __add = function(a, b) return setmetatable({ x = (a.x or a[1]) + (b.x or b[1]), y = (a.y or a[2]) + (b.y or b[2]), z = (a.z or a[3]) + (b.z or b[3]) }, getmetatable(a)) end,
  }
  local function Vector(x, y, z)
    return setmetatable({ x = x, y = y, z = z }, vec_mt)
  end

  local shadowCard = make_card("sc0001", shadow.name, shadow.gmNotes)
  local buffData = lib.getTTSParams({ slug = "OGN-XXX" })
  local buffCard = make_card("bf0001", buffData.name, buffData.gmNotes)
  shadowCard.getPosition = function() return Vector(0, 1, 0) end
  buffCard.getPosition = function() return Vector(0, 1.2, 0) end

  local broadcasts = {}
  local card_menu = load_object_script(root .. "/src/objects/7deec9-riftbound-card-menu/LuaScript.lua", {
    Global = {
      getVar = function(k) return k == "Encoder" and enc_mock or nil end,
      setVar = function() end,
      call = function(fn, arg1)
        if fn == "parseGMNotes" then return parse_gm_notes(arg1) end
      end,
    },
    JSON = { decode = parse_gm_notes },
    Vector = Vector,
    Wait = { condition = function() end, frames = function() end },
    Physics = { cast = function() return { { hit_object = shadowCard } } end },
    broadcastToColor = function(msg) broadcasts[#broadcasts + 1] = msg end,
    broadcastToAll = function() end,
  })

  prop_store["sc0001"] = { enabled = { ["riftbound-card-menu"] = true }, data = {} }
  card_menu.refreshButtons(shadowCard)

  local funcs = {}
  for _, b in ipairs(shadowCard._buttons) do funcs[b.click_function] = true end
  T.ok(funcs.increase_might == true, "7deec9 creates + might button on VEN-T05 Shadow Clone")
  T.ok(funcs.decrease_might == true, "7deec9 creates - might button on VEN-T05 Shadow Clone")
  T.ok(shadowCard._getXml():find(">0</Text>", 1, true) ~= nil, "7deec9 renders initial 0 might overlay on Shadow Clone", shadowCard._getXml())

  card_menu.increase_might(shadowCard, "Red", false)
  T.ok(shadowCard._getXml():find(">1</Text>", 1, true) ~= nil, "7deec9 increase_might updates Shadow Clone might to 1")
  card_menu.decrease_might(shadowCard, "Red", false)
  T.ok(shadowCard._getXml():find(">0</Text>", 1, true) ~= nil, "7deec9 decrease_might returns Shadow Clone might to 0")

  card_menu.equip_to_overlapped_card(buffCard, "Red", false)
  T.ok(#shadowCard.getAttachments() == 1, "7deec9 allows equipping Buff onto VEN-T05 Shadow Clone")
  T.ok(prop_store["sc0001"].data.riftbound_might.gear_might_delta == 1, "7deec9 applies +1 gear_might_delta on Shadow Clone")
end

------------------------------------------------------------------------
-- 2. 3-domain sealed rune layout, counts, and recycle buttons
------------------------------------------------------------------------
do
  -- Verify all 4 playmat templates remain identical and support >4 rune count entries
  local playmat_paths = {
    "src/objects/35894d-red-playmat-template/LuaScript.lua",
    "src/objects/f0607e-blue-playmat-template/LuaScript.lua",
    "src/objects/53ddd0-green-playmat-template/LuaScript.lua",
    "src/objects/a251c2-purple-playmat-template/LuaScript.lua",
  }
  local pm_src = readfile(root .. "/" .. playmat_paths[1])
  for i = 2, #playmat_paths do
    T.ok(readfile(root .. "/" .. playmat_paths[i]) == pm_src, "playmat script parity: " .. playmat_paths[i])
  end

  local last_pm_xml = nil
  local pm_env = load_object_script(root .. "/" .. playmat_paths[1], {
    self = {
      interactable = true,
      UI = {
        setXml = function() end,
        setXmlTable = function(t) last_pm_xml = t end,
      },
    },
  })

  -- Build isolated Global env for rune repositioning + counts + recycle buttons
  local rune_section = assert(gsrc:match("(local colorOrder = %{%}.-function linkToDeckBottom)"))
  rune_section = rune_section:gsub("function linkToDeckBottom$", "")

  local function make_rune_card(guid, name, color_id, rotY)
    local pos = { x = 0, y = 1, z = 0 }
    local rot = { x = 0, y = rotY or 0, z = 0 }
    local buttons = {}
    return {
      tag = "Card",
      getGUID = function() return guid end,
      getName = function() return name end,
      getGMNotes = function() return '{"type":"rune","color_identity":"' .. color_id .. '"}' end,
      getRotation = function() return rot end,
      setPositionSmooth = function(p) pos = p end,
      setRotation = function(r) rot = r end,
      clearButtons = function() buttons = {} end,
      createButton = function(b) buttons[#buttons + 1] = b end,
      UI = { setXml = function() end },
      _pos = function() return pos end,
      _buttons = function() return buttons end,
    }
  end

  local zone_objects = {}
  local recorded_rune_counts = nil
  local red_mat = {
    call = function(fn, params)
      if fn == "InscriptRuneCountsRemote" then
        recorded_rune_counts = params.runeCounts
        pm_env.InscriptRuneCountsRemote(params)
      end
    end,
  }
  local red_zone = {
    getObjects = function() return zone_objects end,
    getPosition = function() return { x = 0, y = 1, z = -20 } end,
    getRotation = function() return { x = 0, y = 0, z = 0 } end,
  }

  local env = setmetatable({
    playerrunezones = { Red = "70b7c0" },
    deck_guid_cache = { Red = {} },
    parseGMNotes = parse_gm_notes,
    cacheDeckGuid = function() end,
    getPlaymat = function() return red_mat end,
    getObjectFromGUID = function(g) return g == "70b7c0" and red_zone or nil end,
    Vector = function(x, y, z) return { x = x, y = y, z = z } end,
    self = {},
  }, { __index = _G })
  assert(load(rune_section, "@global_runes", "t", env))()

  -- 2-domain constructed layout stays at original 4 slots
  local p2, o2 = env.getRunePileLayout(2)
  T.ok(#o2 == 4 and p2.color1_untapped.x == -8.8 and p2.color2_tapped.x == 8.8, "2-domain rune layout keeps exact 4-slot positions")

  -- 3-domain sealed layout: 3 distinct domain colors (untapped) + 2 tapped -> 6 slots, no clamping
  local r_fury1 = make_rune_card("r1", "Fury Rune", "fury", 0)
  local r_calm1 = make_rune_card("r2", "Calm Rune", "calm", 0)
  local r_mind1 = make_rune_card("r3", "Mind Rune", "mind", 0)
  local r_calm2 = make_rune_card("r4", "Calm Rune", "calm", 90)
  local r_mind2 = make_rune_card("r5", "Mind Rune", "mind", 90)
  zone_objects = { { tag = "Tile" }, r_fury1, r_calm1, r_mind1, r_calm2, r_mind2 }

  env.repositionAllRunesInZone("Red")

  local colors = env.getPlayerRuneColors("Red")
  T.ok(#colors == 3, "3-domain sealed tracks all 3 rune colors", #colors)
  T.ok(r_fury1._pos().x < r_calm1._pos().x and r_calm1._pos().x < r_mind1._pos().x,
       "3-domain untapped runes occupy 3 distinct X piles (no color2/color3 stacking)",
       string.format("fury=%.2f calm=%.2f mind=%.2f", r_fury1._pos().x, r_calm1._pos().x, r_mind1._pos().x))
  T.ok(math.abs(r_calm1._pos().x - r_mind1._pos().x) > 3.0, "color2 and color3 untapped piles are well separated")
  T.ok(math.abs(r_calm2._pos().x - r_mind2._pos().x) > 3.0, "color2 and color3 tapped piles are well separated")

  -- Every single pile's top rune gets its own recycle button
  T.ok(#r_fury1._buttons() == 1 and r_fury1._buttons()[1].click_function == "onRecycleRuneClicked", "color1 untapped rune has recycle button")
  T.ok(#r_calm1._buttons() == 1 and r_calm1._buttons()[1].click_function == "onRecycleRuneClicked", "color2 untapped rune has recycle button")
  T.ok(#r_mind1._buttons() == 1 and r_mind1._buttons()[1].click_function == "onRecycleRuneClicked", "color3 untapped rune has recycle button")
  T.ok(#r_calm2._buttons() == 1 and r_calm2._buttons()[1].click_function == "onRecycleRuneClicked", "color2 tapped rune has recycle button")
  T.ok(#r_mind2._buttons() == 1 and r_mind2._buttons()[1].click_function == "onRecycleRuneClicked", "color3 tapped rune has recycle button")

  -- Rune counts emit 6 slots and playmat XML renders all 6 text entries
  T.ok(recorded_rune_counts ~= nil and #recorded_rune_counts == 6, "inscriptRuneCounts emits 6 entries for 3 domains", recorded_rune_counts and #recorded_rune_counts)
  local pm_children = last_pm_xml and last_pm_xml[1] and last_pm_xml[1].children[1].children or {}
  T.ok(#pm_children == 6, "playmat updateRuneCountsUI renders all 6 rune count slots for 3 domains", #pm_children)
end

------------------------------------------------------------------------
-- 3. CardLibrary spawners, Ekko Empower, UNL-R01..R06 & Dodecarock v5 code
------------------------------------------------------------------------
do
  local expected_runes = {
    ["UNL-R01"] = { color = "fury",  art = "UNL-R01a.jpg" },
    ["UNL-R02"] = { color = "calm",  art = "UNL-R02a.jpg" },
    ["UNL-R03"] = { color = "mind",  art = "UNL-R03a.jpg" },
    ["UNL-R04"] = { color = "body",  art = "UNL-R04a.jpg" },
    ["UNL-R05"] = { color = "chaos", art = "UNL-R05a.jpg" },
    ["UNL-R06"] = { color = "order", art = "UNL-R06a.jpg" },
  }
  for slug, spec in pairs(expected_runes) do
    local d = lib.getTTSParams({ slug = slug })
    local n = parse_gm_notes(d and d.gmNotes)
    T.ok(d ~= nil and n.type == "rune" and n.color_identity == spec.color,
         slug .. " resolves as Unleashed " .. spec.color .. " rune")
    T.ok(d and type(d.image) == "string" and d.image:find(spec.art, 1, true) ~= nil
         and file_exists(root .. "/riftbound_jpg/" .. spec.art),
         slug .. " points to existing image " .. spec.art)
  end

  -- Dodecarock's exact v5 deck code decodes via Global and resolves every card
  local decode_fn = extract_fn(gsrc, "DecodeDeckCodeToTables")
  Riftbound_DeckCodes = { call = function(name, params) return deck_mod[name](params) end }
  Global = { getVar = function() return nil end }
  assert(load(decode_fn))()

  local dodecarock = "CUAQIBQCAEAAAACZAECAAAICAMBAKAAAAAWQAOQAL4AGOADUAECQAAQCAICACAAAABKAIAYAAAYAAMYAGUAOEAIBAQAAARICAUAAALAAGEAQIBQAAAADIACNABUQB7YBACMAEAFAAIAQAAIAO4AQGAAAFUBAIAAAJYAM2AICAIBACAAAABJQCBIAAATQCAYBAAAAANABAAAQAQQBAUAAEAYBAAAQA5Y"
  local decoded = DecodeDeckCodeToTables(dodecarock)
  T.ok(type(decoded) == "table" and decoded.version == 5, "Dodecarock v5 deck code decodes via Global")

  local all_codes = {}
  for _, c in ipairs(decoded.mainDeck or {}) do all_codes[#all_codes + 1] = c.cardCode end
  for _, c in ipairs(decoded.sideDeck or {}) do all_codes[#all_codes + 1] = c.cardCode end
  if decoded.chosenChampion then all_codes[#all_codes + 1] = decoded.chosenChampion end

  local missing = {}
  for _, code in ipairs(all_codes) do
    local d = lib.getTTSParams({ slug = code })
    local has_img = false
    if d then
      if type(d.image) == "string" then
        local img_file = d.image:match("riftbound_jpg/([^/]+)$")
        has_img = img_file ~= nil and file_exists(root .. "/riftbound_jpg/" .. img_file)
      else
        has_img = file_exists(root .. "/riftbound_jpg/" .. code .. ".jpg")
      end
    end
    if not d or not has_img then
      missing[#missing + 1] = code
    end
  end
  T.ok(#missing == 0, "all " .. #all_codes .. " cards in Dodecarock's v5 deck resolve with valid images", table.concat(missing, ", "))

  -- Check Ekko Empower spawners + RAD/LGC/UNL/VEN token spawners
  local expected_spawns = {
    ["RAD-139"] = "Empower",
    ["RAD-168"] = "Empower",
    ["RAD-168s"] = "Empower",
    ["RAD-001"] = "Bomb",
    ["RAD-022"] = "Gold;OGN-271;Mech",
    ["RAD-119"] = "Bird",
    ["RAD-141"] = "Bomb",
    ["RAD-169"] = "Bomb",
    ["RAD-SP5"] = "OGN-271",
    ["LGC-214"] = "Scrap",
    ["UNL-018"] = "Gold",
    ["VEN-051"] = "Mech",
    ["VEN-176"] = "OGN-271",
  }
  local card_map = lib.getMap()
  local function spawn_target_exists(token_name)
    if lib.getTTSParams({ slug = token_name }) then return true end
    local q = token_name:lower()
    for _, entry in pairs(card_map) do
      if entry.name and entry.name:lower():find(q, 1, true) then
        return true
      end
    end
    return false
  end
  for slug, want in pairs(expected_spawns) do
    local d = lib.getTTSParams({ slug = slug })
    local n = parse_gm_notes(d and d.gmNotes)
    T.ok(n.spawn == want, slug .. " has spawn='" .. want .. "'", tostring(n.spawn))
    for part in want:gmatch("([^;]+)") do
      T.ok(spawn_target_exists(part), "  spawn target '" .. part .. "' exists in c2d323")
    end
  end
end

------------------------------------------------------------------------
-- 4. setPlaymatImage resets big-mat snap offsets on small preset/custom mats
------------------------------------------------------------------------
do
  -- Extract playmat constants, snap helpers, mode resize helpers, setPlaymatImage, selectPlaymat
  local snap_block = assert(gsrc:match("(%-%- Snappoints.-function setMatSnapPoints%(mat, scaleFactor%).-\nend)"))
  local resize_block = assert(gsrc:match("(local function captureDecksForMatResize.-function toggleBigMat%(player, value, index%).-\nend)"))
  local setimg_block = assert(gsrc:match("(target_playmat_width = 38%.2.-function setPlaymatImage%(player, imageUrl%).-\nend)"))
  local select_block = assert(gsrc:match("(function selectPlaymat%(player, value, id%).-\nend)"))

  local red_mat_scale = { x = 7.5, y = 1.0, z = 7.5 }
  local red_mat_image = "https://steamusercontent-a.akamaihd.net/ugc/16392939827982872150/9C45089B2C176750289C7A403DBD22505BD278CA/"
  local red_mat_snaps = {}
  local red_mat = {
    getGUID = function() return "35894d" end,
    getPosition = function() return { x = 0, y = 0.96, z = -15 } end,
    getScale = function() return { x = red_mat_scale.x, y = red_mat_scale.y, z = red_mat_scale.z } end,
    setScale = function(s) red_mat_scale = { x = s.x or s[1], y = s.y or s[2], z = s.z or s[3] } end,
    getBounds = function() return { size = { x = 38.2, y = 0.2, z = 22.0 } } end,
    getCustomObject = function() return { image = red_mat_image } end,
    setCustomObject = function(c) red_mat_image = c.image end,
    reload = function() end,
    setSnapPoints = function(sp) red_mat_snaps = sp end,
    positionToWorld = function(p) return { x = -(p[1] * red_mat_scale.x), y = 1.0, z = -15 - (p[3] * red_mat_scale.z) } end,
  }
  local champ_zone_pos = { x = -23.54, y = 2.0, z = -11.5 }
  local champ_zone = {
    getPosition = function() return { x = champ_zone_pos.x, y = champ_zone_pos.y, z = champ_zone_pos.z } end,
    setPosition = function(p) champ_zone_pos = { x = p[1], y = p[2], z = p[3] } end,
  }
  local field_scale = { 37.0, 5.0, 6.5 }
  local field_zone = {
    getScale = function() return { x = field_scale[1], y = field_scale[2], z = field_scale[3] } end,
    setScale = function(s) field_scale = s end,
  }
  local moved_panel_dx = 0
  local legend_pos = { x = -19.125, y = 1.1, z = -11.4 }
  local legend_card = {
    isDestroyed = function() return false end,
    getPosition = function() return legend_pos end,
    getRotation = function() return { x = 0, y = 180, z = 0 } end,
    setPosition = function(p) legend_pos = { x = p[1], y = p[2], z = p[3] } end,
    setRotation = function() end,
  }

  local objs = { ["35894d"] = red_mat, ["f19275"] = champ_zone, ["e5fb87"] = field_zone }
  local env = setmetatable({
    playmats = { Red = "35894d" },
    championzones = { Red = "f19275" },
    playerbases = { Red = "e5fb87" },
    initialquickactionpanels = { Red = "3afac6" },
    getObjectFromGUID = function(g) return objs[g] end,
    findPlayerDeckByName = function(_, zone) return zone == "legends" and legend_card or nil end,
    moveObjectX = function(_, dx) moved_panel_dx = moved_panel_dx + dx end,
    Wait = { time = function(fn) fn() end },
    UI = { setAttribute = function() end },
    broadcastToColor = function() end,
    broadcastToAll = function() end,
  }, { __index = _G })

  assert(load(snap_block .. "\n" .. resize_block .. "\n" .. setimg_block .. "\n" .. select_block, "@global_playmat", "t", env))()

  -- Start Red in big mode (matching default 2P save)
  env.syncPlaymatModesFromCurrentArt()
  T.ok(env.playmat_size_by_color.Red == "big", "initial 2P Red playmat detected as big")
  T.ok(math.abs(red_mat_snaps[1].position[1] - 2.55) < 0.001, "big mat legends snap point at x=2.55")

  -- Switching to a small preset playmat ("Annie") resets mode to small and realigns legends snap point
  env.selectPlaymat({ color = "Red" }, nil, "Annie")
  T.ok(env.playmat_size_by_color.Red == "small", "selectPlaymat('Annie') switches playmat_size_by_color.Red to small")
  T.ok(math.abs(red_mat_snaps[1].position[1] - 1.62) < 0.001,
       "small preset mat legends snap point aligns to small offset x=1.62 (not big 2.55)",
       red_mat_snaps[1] and red_mat_snaps[1].position[1])
  T.ok(math.abs(red_mat_snaps[2].position[1] - 2.21) < 0.001, "small preset mat champion snap point aligns to x=2.21")
  T.ok(math.abs(champ_zone_pos.x - (-16.54)) < 0.01, "champion zone shifts inward by 7 units when switching big -> small", champ_zone_pos.x)
  T.ok(field_scale[1] == 23.0, "field trigger shrinks to small width (23.0)", field_scale[1])
  T.ok(moved_panel_dx == -7, "quick action panel shifts inward by -7 when switching big -> small", moved_panel_dx)
  T.ok(math.abs(legend_pos.x - (-12.15)) < 0.01, "existing legend card repositions onto small mat legend zone", legend_pos.x)

  -- Switching back to big playmat via toggleBigMat restores big snap offsets
  env.toggleBigMat({ color = "Red" })
  T.ok(env.playmat_size_by_color.Red == "big", "toggleBigMat switches Red back to big")
  T.ok(math.abs(red_mat_snaps[1].position[1] - 2.55) < 0.001, "toggling back to big restores legends snap point x=2.55")
end

T.done("workshop fixes")
