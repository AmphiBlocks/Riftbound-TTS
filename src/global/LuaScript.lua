-- Constants
regular_card_scale = 1.42055011
mini_card_scale = 1
card_back = "https://steamusercontent-a.akamaihd.net/ugc/17688218182195221720/C0AEF1C3E0A5694D46C19B17437C2C07790FF943/"
card_back_white = "https://steamusercontent-a.akamaihd.net/ugc/11360156058649621400/9E42514E1839ADB4B820E74D40E4FCB60B480F02/"
card_back_black = "https://steamusercontent-a.akamaihd.net/ugc/10261669853776692125/9796B9F1E68254EFEAC0913340E02D083A076F62/"
card_back_blue = "https://steamusercontent-a.akamaihd.net/ugc/17688218182195221720/C0AEF1C3E0A5694D46C19B17437C2C07790FF943/"

default_card_back_map =
{
  battlefield = card_back_black,
  rune = card_back_white,
  main = card_back_blue,
  default = card_back_blue,
  legends = card_back_black,
  champion = card_back_blue,
}

card_scale_by_player = {
  Red = regular_card_scale,
  Blue = regular_card_scale,
  Green = regular_card_scale,
  Purple = regular_card_scale
}

ui_decklist_state = {}
ui_sleeve_state = {
  Red = {},
  Blue = {},
  Green = {},
  Purple = {}
}
ui_material_deck_sleeve_state = {}
ui_playmat_image_state = {}

local enableAnalytics = true
local analyticsSessionID = 0
local version = "0.50"
local playformat = "UNL-20260331" -- needs to be updated anytime temporary/spoiler card art is replaced with final card art. Suggest updating to new set name.

local analyticsURL = "https://script.google.com/macros/s/AKfycbwtUbAa8yvBJbQqA2WrVl8AyYFZo0WFX2eGhps7HRDFkdl761vmftYOsW3Jah0iIU2D_A/exec"

-- FNV-1a 32-bit hash
function fnv1a_32(str)
    local hash = 0x811c9dc5
    for i = 1, #str do
        hash = bit32.bxor(hash, string.byte(str, i))
        hash = bit32.band(hash * 0x01000193, 0xFFFFFFFF)
    end
    return hash
end

-- Make a clean “reduced” slug: lowercase, dashes for spaces, strip punctuation (incl. '/').
local function toReducedSlug(name)
  local s = (name or ""):lower()
  s = s:gsub("%s+", "-")         -- spaces -> dash
  s = s:gsub("[^%w%-]", "")      -- strip everything that's not [a-z0-9-]
  s = s:gsub("%-+", "-")         -- collapse repeats
  return s
end

function sendAnalytics(eventName, player, extra)
  if version=="dev" then return end
  local sid = player and player.steam_id or ""
  -- anonymize the player's steam id
  local anonID = sid ~= "" and fnv1a_32("cruxisfine" .. sid) or 0
  local payload = {
    mod       = "Riftbound : LGS Table",
    version   = version,
    event     = eventName,
    timestamp = os.time(),
    session   = analyticsSessionID,
    player    = anonID,
    extra     = extra or {},
  }
  local body    = JSON.encode(payload)
  local headers = { ["Content-Type"] = "application/json" }

  WebRequest.custom(
    analyticsURL,      -- url
    "POST",            -- method
    true,              -- download response body
    body,              -- data to send
    headers,           -- headers
    function(req)      -- callback
      if req.is_error or req.response_code >= 400 then
        print(string.format(
          "Analytics ➜ ERROR %s: %s",
          tostring(req.response_code),
          req.error or req.text
        ))
      end
    end
  )
end

local function sanitizePrivateData(data)
  local out = {}

  for k, v in pairs(data or {}) do
    if k == "card_id" or k == "unitcard" or k == "gearcard" then
      -- strip
    else
      out[k] = v
    end
  end

  return out
end

local function getOrCreateNotebook(title, color)
  local tabs = getNotebookTabs()

  for _, t in ipairs(tabs) do
    if t.title == title then
      return t
    end
  end

  local tab = {
    title = title,
    body  = "Replay v1",
    color = color or "Grey"
  }
  addNotebookTab(tab)
  return tab
end

local function appendToNotebook(title, line, color)
  local tab = getOrCreateNotebook(title, "Grey")

  if tab.body ~= "" then
    tab.body = tab.body .. "\n"
  end
  tab.body = tab.body .. line

  editNotebookTab(tab)
end

ReplayLog = {
  seq = 0,
  startTime = os.clock()
}

local function nowMs()
  return math.floor((os.clock() - ReplayLog.startTime) * 1000)
end

local function encodeEvent(evt)
  return JSON.encode(evt)
end

replay_log_enabled = false

function ReplayLog.log(eventType, playerColor, data, visibility)
  if not replay_log_enabled then return end
  ReplayLog.seq = ReplayLog.seq + 1

  local evt = {
    meta = {
      t = nowMs(),
      seq = ReplayLog.seq,
      v = 1,
    },
    type = eventType,
    player = playerColor,
    visibility = visibility or "public",
    data = data or {}
  }

  local encoded = encodeEvent(evt)

  appendToNotebook("Game Log (Global)", encoded, "Grey")

  print(eventType)

  local colors_to_iterate = isFourPlayerMode() and {"Red", "Blue", "Green", "Purple"} or {"Red", "Blue"}

  for _, color in ipairs(colors_to_iterate) do
    local title = "Game Log (" .. color .. ")"

    if evt.visibility == "public" then
      appendToNotebook(title, encoded, color)

    elseif color == playerColor then
      appendToNotebook(title, encoded, color)

    else
      local sanitizedEvt = {
        meta = evt.meta,
        type = evt.type,
        player = evt.player,
        visibility = "private_sanitized",
        data = sanitizePrivateData(evt.data)
      }

      appendToNotebook(title, encodeEvent(sanitizedEvt), color)
    end
  end
end

function onLoad()
  analyticsSessionID = os.time()
  sendAnalytics("load", Player["White"], nil)
  Wait.time(function()
    syncPlaymatModesFromCurrentArt()
  end, 0.5)
  print("Type 'spawn cardname' to spawn a card with that name.")
  print("Type 'tutor cardname' to grab that card out of your deck.")
end

function toggleAnalytics(player,value,index)
  enableAnalytics = not enableAnalytics
  print("Analytics collected? - " .. tostring(enableAnalytics))
end

function onPlayerConect(player_id)
  player_id.promote()
end

function onPlayerDisconnect(player_id)
  sendAnalytics("disconnect", player_id, nil)
end

-- Snappoints
local SMALL_PLAYMAT_WIDTH_PX = 2544
local BIG_PLAYMAT_WIDTH_PX = 3475

local SMALL_LEFT_COL0_X_OFF = 2.9
local SMALL_LEFT_COL_X_OFF = 2.21
local SMALL_LEFT_COL2_X_OFF = 1.62

-- Approximate "three-slice" edge-preserving shift into local mat-space.
-- Tune this if future art adjustments change where edge-anchored zones should land.
local BIG_COL_EDGE_SHIFT = 0.93
local BIG_LEFT_COL0_X_OFF = SMALL_LEFT_COL0_X_OFF + BIG_COL_EDGE_SHIFT
local BIG_LEFT_COL_X_OFF = SMALL_LEFT_COL_X_OFF + BIG_COL_EDGE_SHIFT
local BIG_LEFT_COL2_X_OFF = SMALL_LEFT_COL2_X_OFF + BIG_COL_EDGE_SHIFT

local SMALL_LEFT_MID_COL_X_OFF = 0.425
local BIG_LEFT_MID_COL_X_OFF = SMALL_LEFT_MID_COL_X_OFF + BIG_COL_EDGE_SHIFT

local top_row_z_off = -0.48
local middle_row_z_off = 0.460
local bottom_row_z_off = 1.22

local banish_offset_x = 0.035

local memory_row_z = 0.55

local SMALL_RIGHT_COL0_X_OFF = -SMALL_LEFT_COL0_X_OFF
local SMALL_RIGHT_COL_X_OFF = -SMALL_LEFT_COL_X_OFF
local SMALL_RIGHT_COL2_X_OFF = -SMALL_LEFT_COL2_X_OFF
local SMALL_RIGHT_MID_COL_X_OFF = -SMALL_LEFT_MID_COL_X_OFF

local BIG_RIGHT_COL0_X_OFF = -BIG_LEFT_COL0_X_OFF
local BIG_RIGHT_COL_X_OFF = -BIG_LEFT_COL_X_OFF
local BIG_RIGHT_COL2_X_OFF = -BIG_LEFT_COL2_X_OFF
local BIG_RIGHT_MID_COL_X_OFF = -BIG_LEFT_MID_COL_X_OFF

local deck_position_by_mode = {
  small = {
    main = {SMALL_RIGHT_COL_X_OFF, 0.5, top_row_z_off},
    sideboard = {SMALL_LEFT_COL0_X_OFF, 0.1, bottom_row_z_off},
    battlefield = {SMALL_RIGHT_COL0_X_OFF, 0.1, bottom_row_z_off},
    trash = {SMALL_RIGHT_COL_X_OFF, 0.5, middle_row_z_off},
    rune = {SMALL_LEFT_COL_X_OFF, 0.5, middle_row_z_off},
    legends = {SMALL_LEFT_COL2_X_OFF, 0.5, top_row_z_off},
    champion = {SMALL_LEFT_COL_X_OFF, 0.5, top_row_z_off},
    spawn = {SMALL_RIGHT_COL0_X_OFF, 0, top_row_z_off},
    extra = {SMALL_LEFT_COL0_X_OFF, 0, top_row_z_off},
    material = {SMALL_LEFT_COL_X_OFF, 0.5, top_row_z_off},
    banished = {SMALL_RIGHT_COL_X_OFF + banish_offset_x, 0.5, top_row_z_off},
    token = {SMALL_LEFT_COL0_X_OFF, 0, top_row_z_off},
    generated = {SMALL_LEFT_COL0_X_OFF, 0, top_row_z_off},
    references = {SMALL_LEFT_COL0_X_OFF, 0, top_row_z_off},
    graveyard = {SMALL_RIGHT_COL_X_OFF, 0.5, middle_row_z_off},
    mastery = {SMALL_RIGHT_COL0_X_OFF, 0, top_row_z_off},
  },
  big = {
    main = {BIG_RIGHT_COL_X_OFF, 0.5, top_row_z_off},
    sideboard = {BIG_LEFT_COL0_X_OFF, 0.1, bottom_row_z_off},
    battlefield = {BIG_RIGHT_COL0_X_OFF, 0.1, bottom_row_z_off},
    trash = {BIG_RIGHT_COL_X_OFF, 0.5, middle_row_z_off},
    rune = {BIG_LEFT_COL_X_OFF, 0.5, middle_row_z_off},
    legends = {BIG_LEFT_COL2_X_OFF, 0.5, top_row_z_off},
    champion = {BIG_LEFT_COL_X_OFF, 0.5, top_row_z_off},
    spawn = {BIG_RIGHT_COL0_X_OFF, 0, top_row_z_off},
    extra = {BIG_LEFT_COL0_X_OFF, 0, top_row_z_off},
    material = {BIG_LEFT_COL_X_OFF, 0.5, top_row_z_off},
    banished = {BIG_RIGHT_COL_X_OFF + banish_offset_x, 0.5, top_row_z_off},
    token = {BIG_LEFT_COL0_X_OFF, 0, top_row_z_off},
    generated = {BIG_LEFT_COL0_X_OFF, 0, top_row_z_off},
    references = {BIG_LEFT_COL0_X_OFF, 0, top_row_z_off},
    graveyard = {BIG_RIGHT_COL_X_OFF, 0.5, middle_row_z_off},
    mastery = {BIG_RIGHT_COL0_X_OFF, 0, top_row_z_off},
  }
}

playmat_size_by_color = playmat_size_by_color or {
  Red = "small",
  Blue = "small",
  Green = "small",
  Purple = "small"
}

local playmat_size_url = {
  small = "https://steamusercontent-a.akamaihd.net/ugc/13464931927252746682/1E8607BBAFC08DB6A3EE58ED47C98C091FF093B8/",
  big = "https://steamusercontent-a.akamaihd.net/ugc/16392939827982872150/9C45089B2C176750289C7A403DBD22505BD278CA/"
}

local function normalizePlaymatImageUrl(url)
  local s = tostring(url or ""):lower()
  s = s:gsub("%s+", "")
  s = s:gsub("/+$", "")
  return s
end

local function detectPlaymatModeFromObject(mat)
  if not mat then return nil end
  local custom = mat.getCustomObject() or {}
  local image = normalizePlaymatImageUrl(custom.image)
  if image == "" then return nil end

  local smallUrl = normalizePlaymatImageUrl(playmat_size_url.small)
  local bigUrl = normalizePlaymatImageUrl(playmat_size_url.big)
  if image == smallUrl then return "small" end
  if image == bigUrl then return "big" end

  if image:find("13464931927252746682", 1, true) then return "small" end
  if image:find("16392939827982872150", 1, true) then return "big" end
  return nil
end

function syncPlaymatModesFromCurrentArt()
  for _, color in ipairs({"Red", "Blue", "Green", "Purple"}) do
    local guid = playmats[color]
    local mat = guid and getObjectFromGUID(guid) or nil
    if mat then
      local detected = detectPlaymatModeFromObject(mat)
      if detected then
        playmat_size_by_color[color] = detected
      end
      mat.setSnapPoints({})
      setMatSnapPoints(mat)
    end
  end
end


function dice_colors()
  local colors = {
      Damage      = {r=0.9, g=0.0, b=0.0},
      Prevention  = {r=0.1, g=0.3, b=0.8},
      Buff        = {r=0.0, g=0.0, b=0.0},
      Durability  = {r=0.3, g=0.3, b=0.3},
      Level       = {r=0.6, g=0.1, b=0.6},
      Preparation = {r=0.2, g=0.7, b=0.2},
      Enlighten   = {r=0.7, g=0.4, b=0.1},
      Quest       = {r=0.8, g=0.4, b=0.9},
      Glimmer     = {r=0.5, g=0.4, b=0.9},
      Age         = {r=0.6, g=0.6, b=0.2},
      Lash        = {r=0.2, g=0.2, b=0.8},
      Debuff      = {r=0.8, g=0.2, b=0.4},
      Wither      = {r=0.0, g=0.8, b=0.8},
      Aim         = {r=0.7, g=0.7, b=0.7},
      Refinement  = {r=0.4, g=0.7, b=0.9},
      Charge      = {r=0.8, g=0.6, b=0.9},
      Tactic      = {r=0.6, g=0.7, b=0.8},
      Music       = {r=0.6, g=0.3, b=0.5},
  }
  return colors
end

function dice_types()
    local types = {}
    for k, _ in pairs(dice_colors()) do
        table.insert(types, k)
    end
    return types
end

function token_colors()
  local colors = {
      Distant       = {r=0.9, g=0.7, b=0.7},
      Imbued        = {r=0.0, g=0.7, b=0.0},
      Fostered      = {r=0.3, g=0.3, b=0.3},
      Fracturized   = {r=0.3, g=0.75, b=0.8},
      Suppressed    = {r=0.2, g=0.7, b=0.2},
      Stealth       = {r=0.7, g=0.4, b=0.1},
      Ephemeral     = {r=0.8, g=0.4, b=0.9},
      Used_Up       = {r=0.5, g=0.4, b=0.9},
      Omen          = {r=0.6, g=0.6, b=0.2},
      Frenzy        = {r=0.2, g=0.2, b=0.8},
      Distortion    = {r=0.8, g=0.2, b=0.4},
      Dontwake      = {r=0.0, g=0.8, b=0.8},
      Immortality   = {r=0.7, g=0.7, b=0.7},
      True_Sight    = {r=0.4, g=0.7, b=0.9},
      Spellshroud   = {r=0.8, g=0.6, b=0.9},
      Brewed        = {r=0.6, g=0.7, b=0.8},
      Woh           = {r=0.6, g=0.3, b=0.5},
  }
  return colors
end

QUICK_ACTION_BUTTONS = {
  { label = "Begin Turn",       fn = "Global/beginNewTurnProcedure", },
  { label = "End Turn",         fn = "Global/endTurnProcedure", },
  { label = "Peek 1",           fn = "Global/glimpseQuickAction", },
  { label = "Reveal 1",         fn = "Global/revealQuickAction", },
  { label = "Clear Mat",        fn = "Global/clearPlaymat", },
  { label = "GG Go Next",       fn = "Global/resetToGameStart", },
}

function token_types()
    local types = {}
    for k, _ in pairs(token_colors()) do
        table.insert(types, k)
    end
    return types
end

local function getPlaymatColorByGuid(guid)
  for color, matGuid in pairs(playmats) do
    if matGuid == guid then
      return color
    end
  end
  return nil
end

local function getPlaymatModeByColor(color)
  if not color then return "small" end
  return playmat_size_by_color[color] or "small"
end

local function getDeckPositionsForMat(mat)
  if not mat then return deck_position_by_mode.small end
  local color = getPlaymatColorByGuid(mat.getGUID())
  local mode = getPlaymatModeByColor(color)
  return deck_position_by_mode[mode] or deck_position_by_mode.small
end

local function getDeckPositionForMat(mat, position)
  local positions = getDeckPositionsForMat(mat)
  return positions[position]
end

local function getDeckPositionForColor(player_color, position)
  local mode = getPlaymatModeByColor(player_color)
  local positions = deck_position_by_mode[mode] or deck_position_by_mode.small
  return positions[position]
end


function getSnapPosition (mat, position)
  basic_position = getDeckPositionForMat(mat, position)
  if not basic_position then return nil end
  scale = mat.getScale()
  scaleFactor = scale.z / scale.x

  return {basic_position[1] * scaleFactor, basic_position[2], basic_position[3]}
end

card_rotations = {
  up = {0,0,0},
  right = {0,90,0},
  down = {0,180,0},
  left = {0,270,0}
}

function setMatSnapPoints(mat, scaleFactor)
  local inverseScale = 1 / (scaleFactor or 1)
  local snap_points = {
    {
      position = getSnapPosition(mat, "legends"),
      rotation = card_rotations["up"],
      rotation_snap = true
    },
    {
      position = getSnapPosition(mat, "champion"),
      rotation = card_rotations["up"],
      rotation_snap = true
    },
    {
      position = getSnapPosition(mat, "main"),
      rotation = card_rotations["up"],
      rotation_snap = true
    },
    {
      position = getSnapPosition(mat, "rune"),
      rotation = card_rotations["up"],
      rotation_snap = true
    },
    {
      position = getSnapPosition(mat, "trash"),
      rotation = card_rotations["up"],
      rotation_snap = true
    },
    {
      position = getSnapPosition(mat, "battlefield"),
      rotation = card_rotations["left"],
      rotation_snap = true
    },
    {
      position = getSnapPosition(mat, "sideboard"),
      rotation = card_rotations["left"],
      rotation_snap = true
    }
  }

  local memory_start = -0.975 * inverseScale
  local memory_offset = 0.150 * inverseScale
  local memory_count = 14

  for memory_index = 0, memory_count - 1 do
    local memory_snap_point = {
      position = {
        memory_start + (memory_index * memory_offset),
        0,
        memory_row_z
      },
      rotation = {0, 0, 0},
      rotation_snap = true
    }
    --table.insert(snap_points, memory_snap_point)
  end

  mat.setSnapPoints(snap_points)
  mat.interactable = false
end

function toggleOptionsLayout(player)
  toggleVisibility(player, "options_layout")
  toggleVisibility(player, "menu_layout")
end

function toggleQuickHelp(player)
  toggleVisibility(player, "quick_quick_actions_help")
end

function toggleHelpersLayout(player)
  toggleVisibility(player, "helpers_layout")
  toggleVisibility(player, "menu_layout")
end

function toggleImportLayout(player)
  toggleVisibility(player, "import_layout")
  toggleVisibility(player, "fullscreen_import_container")

  toggleVisibility(player, "menu_layout")
end

function shutImportLayout(player)
  toggleVisibility(player, "import_layout", false)
  toggleVisibility(player, "fullscreen_import_container", false)

  toggleVisibility(player, "menu_layout", true)
end


function toggleMoreLayout(player)
  toggleVisibility(player, "import_sleeve_layout")
end

function veryCool(player)
  log(player.color .. " was noticed by senpai. Very cool!")
end

playmats = {
    Red    = "35894d",
    Blue   = "f0607e",
    Green  = "53ddd0",
    Purple = "a251c2",
}

bags = {
    Red    = "7fd7f6",
    White   = "421f2d",
    Purple   = "9231d7",
    Blue  = "5ddb44",
}

scorecounters = {
    Red    = "96b1d6",
    Blue   = "96b1d7",
    Green  = "96b1d8",
    Purple = "96b1d9"
}

initialquickactionpanels = {
    Red    = "3afac6",
    Blue   = "e6da45"
}

playerhandzones = {
    Red    = "9e87d8",
    Blue   = "32941e",
    Green = "c6b5a0",
    Purple  = "2c30da"
}

playerglimpsezones = {
    Red    = "7b7b42",
    Blue   = "d45d18",
    Green = "fab8ed",
    Purple  = "6b7af4"
}

playerbattlefield1v1zonesWest = {
  Red = "b30ddd",
  Blue = "edc262"
}

playerbattlefield1v1zonesEast = {
  Red = "b30dde",
  Blue = "71d4a9"
}

playerbattlefieldFFAZonesWest = {
  Red = "ee409d",
  Blue = "ee40dd",
  Green = "ee40bd",
  Purple = "ee40cd"
}

playerbattlefieldFFAZonesEast = {
  Red = "ee409b",
  Blue = "ee40db",
  Green = "ee40bb",
  Purple = "ee40cb"
}

playerbattlefieldFFAZonesCenter = {
  Red = "ee409c",
  Blue = "ee40dc",
  Green = "ee40bc",
  Purple = "ee40cc"
}

playerbases = {
    Red    = "e5fb87",
    Blue   = "1236a0",
    Green  = "5fd0e9",
    Purple = "936992"
}

playerrunezones = {
    Red    = "70b7c0",
    Blue   = "db3661",
    Green  = "980a93",
    Purple = "82dc50"
}

playermaterialdeckzones = {
  Red    = "f19275",
  Blue   = "06c960",
  Green  = "a5b274",
  Purple = "2eb031"
}
championzones = playermaterialdeckzones

notshuffledmarkers = {
  Red = "d80f44",
  Blue = "b5216f",
  Green = "6bfa05",
  Purple = "52ab11"
}

chooseonemarkers = {
  Red = "cdd84e",
  Blue = "650908",
  Green = "2bb427",
  Purple = "7902f4"
}

battlefields1v1 = {
  West = "fa1d96",
  East = "541d5c",
}

battlefieldsFFA = {
  West = "cb8139",
  Center = "7772d5",
  East = "4266ed",
}

function glimpseQuickAction(player, value, index)
  Global.call("glimpse1", player.color)
end

function glimpse1(playerColor)

  local deck = findPlayerDeckByName(playerColor, "main")
  if not deck then return end

  -- 1) Take the top card (index=0) off the deck,
  --    dropping it just above the deck so it spawns in view
  local spawnPos = deck.getPosition() + Vector(0, 2, 0)
  local card = deck.takeObject({
    index    = 0,
    position = spawnPos,
    smooth   = false
  })

  if card then
    Wait.condition(function()
      -- send it to the player’s hand (hand #2 here),
      -- then register it with the Encoder
      card.deal(1, playerColor, 2)
      Encoder.call("APIencodeObject", { obj = card })
      Encoder.call("APIobjEnableProp", { obj = card, propID = "πGlimpse" })

    end, function()
      return not card.spawning
    end)
  end
end

local revealCards = {}


function removeRevealCardPhysics(card)
  if revealCards[card.guid] and revealZoneArrivedCards[card.guid] then
    card.use_gravity = true
    revealCards[card.guid] = nil
    revealZoneArrivedCards[card.guid] = nil
  end
end

function revealQuickAction(player, value, index)
  reveal1(player.color)
end

function reveal1(playerColor)

  local deck = findPlayerDeckByName(playerColor, "main")
  if not deck then return end

  local mat = getPlaymat(playerColor)

  -- 1) Take the top card (index=0) off the deck,
  --    dropping it just above the deck so it spawns in view
  local spawnPos = deck.getPosition() + Vector(0, 2, 0)
  local card = deck.takeObject({
    index    = 0,
    position = spawnPos,
    rotation = mat.getRotation(),
    smooth   = false
  })

  if card then
    Wait.condition(function()
      card.use_gravity = false
      card.drag_selectable = true

      revealCards[card.guid] = os.time()
      repositionRevealLine()
    end, function()
      return not card.spawning
    end)
  end
end


revealZoneArrivedCards = {}

function repositionRevealLine()
    local REVEAL_ZONE_GUID = "fad044"
    local REVEAL_ZONE_WIDTH_X = 16
    local REVEAL_FLOAT_Y_OFFSET = 0.1
    local REVEAL_FLOAT_Z_OFFSET = -0.9
    local CARD_WIDTH_X = 2.5    -- world units, tune once

    local zone = getObjectFromGUID(REVEAL_ZONE_GUID)
    if not zone then return end

    -- count cards
    local timeSortedRevealCards = {}

    local count = 0
    for guid, timestamp in pairs(revealCards) do
        table.insert(timeSortedRevealCards, {
            guid = guid,
            time = timestamp
        })
        count = count + 1
    end
    if count == 0 then return end

    table.sort(timeSortedRevealCards, function(a, b)
        return a.time < b.time
    end)

    local center = zone.getPosition()
    local idealSpacing = CARD_WIDTH_X
    local maxAllowedSpacing = REVEAL_ZONE_WIDTH_X / math.max(count - 1, 1)
    local spacing = math.min(idealSpacing, maxAllowedSpacing)
    local usedWidth = spacing * math.max(count - 1, 0)
    local startX = center.x - (usedWidth / 2)


    for i, entry in ipairs(timeSortedRevealCards) do
        local card = getObjectFromGUID(entry.guid)
        card.use_gravity = false
        card.drag_selectable = true

        card.setPositionSmooth({
            startX + i * spacing,
            center.y + REVEAL_FLOAT_Y_OFFSET*i,
            center.z - REVEAL_FLOAT_Z_OFFSET
        }, false, true)

        Wait.condition( function()
          revealZoneArrivedCards[card.guid] = card
        end, function() return not card.isSmoothMoving() end

        )
    end
end

deckcounts = {
  Red = {12, 60},
  Blue = {12, 60},
  Green = {12, 60},
  Purple = {12, 60}
}

function showSitDownHelp(player, value, id)
  broadcastToColor(
    "Before Importing you have to SIT DOWN. (Click your name in the top right, then click one of the empty player spots at the table)\r\n",
    player.color,
    {1,1,0}
  )
end

function isFourPlayerMode()
    local redMat = getObjectFromGUID(playmats.Red)
    if not redMat then return true end
    local posX = redMat.getPosition().x
    return posX < -10
end

function isStillSwitching()
  local redMat = getObjectFromGUID(playmats.Red)
  if not redMat then return true end
  return redMat.isSmoothMoving()
end

local function captureDecksForMatResize(player_color)
  local byZone = {}
  for _, zone in ipairs({"legends", "champion", "main", "rune", "trash", "battlefield", "sideboard"}) do
    byZone[zone] = findPlayerDeckByName(player_color, zone)
  end
  return byZone
end

local function repositionCapturedDecksForMatResize(player_color, decksByZone)
  local mat = getObjectFromGUID(playmats[player_color])
  if not mat then return end

  for zone, obj in pairs(decksByZone or {}) do
    if obj and not obj.isDestroyed() then
      local localSnap = getSnapPosition(mat, zone)
      if localSnap then
        local worldSnap = mat.positionToWorld(localSnap)
        local oldPos = obj.getPosition()
        local oldRot = obj.getRotation()
        obj.setPosition({worldSnap.x, oldPos.y, worldSnap.z})
        obj.setRotation(oldRot)
      end
    end
  end
end

local function moveQuickActionPanelForMatSizeChange(player_color, old_mode, new_mode)
  local panel_guid = initialquickactionpanels[player_color]
  if not panel_guid then return end
  if old_mode == new_mode then return end

  local delta = 0
  if old_mode == "small" and new_mode == "big" then
    if player_color == "Red" then
      delta = 7
    elseif player_color == "Blue" then
      delta = 7
    end
  elseif old_mode == "big" and new_mode == "small" then
    if player_color == "Red" then
      delta = -7
    elseif player_color == "Blue" then
      delta = -7
    end
  end

  if delta ~= 0 then
    moveObjectX(panel_guid, delta)
  end
end

local function getChampionZoneDeltaForModeChange(old_mode, new_mode)
  if old_mode == new_mode then return 0 end
  if old_mode == "small" and new_mode == "big" then
    return 7
  elseif old_mode == "big" and new_mode == "small" then
    return -7
  end
  return 0
end

local function moveChampionZoneWithMatSize(player_color, world_delta_from_center)
  if world_delta_from_center == 0 then return end
  local champion_zone_guid = championzones[player_color]
  if not champion_zone_guid then return end

  local obj = getObjectFromGUID(champion_zone_guid)
  local mat = getObjectFromGUID(playmats[player_color] or "")
  if not obj or not mat then return end

  local mat_pos = mat.getPosition()
  local pos = obj.getPosition()
  local side_sign = (pos.x >= mat_pos.x) and 1 or -1
  local delta_x = side_sign * world_delta_from_center
  obj.setPosition({pos.x + delta_x, pos.y, pos.z})
end

local FIELD_SCALE_X_SMALL = 23.0
local FIELD_SCALE_X_BIG = 37.0

local function setFieldScaleForMode(player_color, mode)
  local base_guid = playerbases[player_color]
  if not base_guid then return end
  local field = getObjectFromGUID(base_guid)
  if not field then return end

  local target_x = FIELD_SCALE_X_SMALL
  if mode == "big" then
    target_x = FIELD_SCALE_X_BIG
  end

  local s = field.getScale()
  field.setScale({target_x, s.y, s.z})
end

local function applyChampionZoneAndBaseForMatSizeChange(player_color, old_mode, new_mode)
  local champion_zone_guid = championzones[player_color]
  local champion_zone_delta = getChampionZoneDeltaForModeChange(old_mode, new_mode)
  if champion_zone_delta == 0 then return end

  if champion_zone_guid then
    moveChampionZoneWithMatSize(player_color, champion_zone_delta)
  end
  setFieldScaleForMode(player_color, new_mode)
end

local function applyPlaymatSizeForColor(player_color, new_mode, moveDecks)
  if not playmats[player_color] then return end
  if new_mode ~= "small" and new_mode ~= "big" then return end

  local matGuid = playmats[player_color]
  local mat = getObjectFromGUID(matGuid)
  if not mat then return end
  local old_mode = getPlaymatModeByColor(player_color)

  local decksByZone = nil
  if moveDecks then
    decksByZone = captureDecksForMatResize(player_color)
  end

  playmat_size_by_color[player_color] = new_mode
  moveQuickActionPanelForMatSizeChange(player_color, old_mode, new_mode)
  applyChampionZoneAndBaseForMatSizeChange(player_color, old_mode, new_mode)

  local custom = mat.getCustomObject() or {}
  custom.image = playmat_size_url[new_mode]
  mat.setCustomObject(custom)
  mat.reload()

  Wait.time(function()
    local reloaded = getObjectFromGUID(matGuid)
    if not reloaded then return end

    reloaded.setSnapPoints({})
    setMatSnapPoints(reloaded)
    if moveDecks then
      repositionCapturedDecksForMatResize(player_color, decksByZone)
    end
  end, 0.5)
end

local function forceAllPlaymatsToSmall(moveDecks)
  for _, color in ipairs({"Red", "Blue", "Green", "Purple"}) do
    applyPlaymatSizeForColor(color, "small", moveDecks)
  end
end

function toggleBigMat(player, value, index)
    local player_color = player and player.color or nil
    if not player_color or not playmats[player_color] then
      if player and player.color then
        broadcastToColor("Sit in a player seat to toggle playmat size.", player.color, {1, 0.8, 0.2})
      end
      return
    end

    local current_mode = getPlaymatModeByColor(player_color)
    local new_mode = (current_mode == "big") and "small" or "big"
    applyPlaymatSizeForColor(player_color, new_mode, true)
end

function togglePlayerCount()

    if isStillSwitching() then
      print ("Wait for switching to finish first!")
      return
    end


    local currentlyFourPlayer = isFourPlayerMode()
    if not currentlyFourPlayer then
      forceAllPlaymatsToSmall(true)
    end

    local moveDistance = -24
    local moveDistanceLess = -15
    local hideDistance = -196
    local bagDistance = 13
    shouldLock = false

    if currentlyFourPlayer then
      moveDistance = -moveDistance
      moveDistanceLess = -moveDistanceLess
      hideDistance = -hideDistance
      bagDistance = -bagDistance
      shouldLock = true
    end

    print("[INFO] Switching between 2p/4p mode")

    moveObjectX(playmats.Red,   moveDistance)
    moveObjectX(playmats.Blue,  moveDistance)

    moveObjectX(scorecounters.Red, moveDistanceLess)
    moveObjectX(scorecounters.Blue, moveDistanceLess)

    if currentlyFourPlayer then
      moveObjectX(initialquickactionpanels.Red,  moveDistance)
      moveObjectX(initialquickactionpanels.Blue, moveDistance)
    else
      moveObjectToX(initialquickactionpanels.Red,  -2)
      moveObjectToX(initialquickactionpanels.Blue,  2)
    end

    moveObjectX(playerhandzones.Red,  moveDistance)
    moveObjectX(playerhandzones.Blue, moveDistance)
    moveObjectX(playerglimpsezones.Red,  moveDistance)
    moveObjectX(playerglimpsezones.Blue, moveDistance)
    moveObjectX(playerbases.Red,  moveDistance)
    moveObjectX(playerbases.Blue, moveDistance)
    moveObjectX(playerrunezones.Red,  moveDistance)
    moveObjectX(playerrunezones.Blue, moveDistance)
    moveObjectX(playermaterialdeckzones.Red,  moveDistance)
    moveObjectX(playermaterialdeckzones.Blue, moveDistance)

    moveObjectX(bags.Red, bagDistance)
    moveObjectX(bags.Purple, bagDistance)
    moveObjectX(bags.White, -bagDistance)
    moveObjectX(bags.Blue, -bagDistance)

    moveObjectX(battlefields1v1.West,   hideDistance)
    moveObjectX(battlefields1v1.East,   hideDistance)

    moveObjectX(playerbattlefield1v1zonesWest.Red,   hideDistance)
    moveObjectX(playerbattlefield1v1zonesWest.Blue,   hideDistance)
    moveObjectX(playerbattlefield1v1zonesEast.Red,   hideDistance)
    moveObjectX(playerbattlefield1v1zonesEast.Blue,   hideDistance)

    moveObjectX(battlefieldsFFA.West,   -hideDistance)
    moveObjectX(battlefieldsFFA.Center,   -hideDistance)
    moveObjectX(battlefieldsFFA.East,   -hideDistance)

    moveObjectX(playerbattlefieldFFAZonesWest.Red,   -hideDistance)
    moveObjectX(playerbattlefieldFFAZonesWest.Blue,   -hideDistance)
    moveObjectX(playerbattlefieldFFAZonesWest.Green,   -hideDistance)
    moveObjectX(playerbattlefieldFFAZonesWest.Purple,   -hideDistance)

    moveObjectX(playerbattlefieldFFAZonesEast.Red,   -hideDistance)
    moveObjectX(playerbattlefieldFFAZonesEast.Blue,   -hideDistance)
    moveObjectX(playerbattlefieldFFAZonesEast.Green,   -hideDistance)
    moveObjectX(playerbattlefieldFFAZonesEast.Purple,   -hideDistance)

    moveObjectX(playerbattlefieldFFAZonesCenter.Red,   -hideDistance)
    moveObjectX(playerbattlefieldFFAZonesCenter.Blue,   -hideDistance)
    moveObjectX(playerbattlefieldFFAZonesCenter.Green,   -hideDistance)
    moveObjectX(playerbattlefieldFFAZonesCenter.Purple,   -hideDistance)

    moveObjectX(playmats.Green, hideDistance)
    moveObjectX(playmats.Purple, hideDistance)

    safeMoveObjectX(scorecounters.Green, hideDistance)
    safeMoveObjectX(scorecounters.Purple, hideDistance)

    moveObjectX(playerhandzones.Green, hideDistance)
    moveObjectX(playerhandzones.Purple, hideDistance)
    moveObjectX(playerglimpsezones.Green, hideDistance)
    moveObjectX(playerglimpsezones.Purple, hideDistance)
    moveObjectX(playerbases.Green, hideDistance)
    moveObjectX(playerbases.Purple, hideDistance)
    moveObjectX(playerrunezones.Green, hideDistance)
    moveObjectX(playerrunezones.Purple, hideDistance)
    moveObjectX(playermaterialdeckzones.Green, hideDistance)
    moveObjectX(playermaterialdeckzones.Purple, hideDistance)
end

function moveObjectX(guid, deltaX)
    local obj = getObjectFromGUID(guid)
    if not obj then return end

    local pos = obj.getPosition()
    pos.x = pos.x + deltaX
    obj.setPositionSmooth(pos, false, false)
end

function safeMoveObjectX(guid, deltaX)
    local obj = getObjectFromGUID(guid)
    if not obj then return end

    local pos = obj.getPosition()
    pos.x = pos.x + deltaX
    obj.setPosition(pos)
end


function moveObjectToX(guid, targetX)
    local obj = getObjectFromGUID(guid)
    if not obj then return end

    local pos = obj.getPosition()
    pos.x = targetX
    obj.setPositionSmooth(pos)
end

function doneSideboarding(player, value, button_id)
end

function toggleVisibility(player, id, force)
  visibility = Global.UI.getAttribute(id, "visibility")
  visible = visibility:find(player.color) ~= nil
  if (force==visible) then return end
  if visible then
    Global.UI.setAttribute(id, "visibility", visibility:gsub("|" .. player.color, ""))
  else
    Global.UI.setAttribute(id, "visibility", visibility .. "|" .. player.color)
  end
end

function setMainDeckSleeve(player, value)
  ui_sleeve_state[player.steam_id] = ui_sleeve_state[player.steam_id] or {}
  ui_sleeve_state[player.steam_id]["main"] = value
end


function setBattlefieldDeckSleeve(player, value)
  ui_sleeve_state[player.steam_id] = ui_sleeve_state[player.steam_id] or {}
  ui_sleeve_state[player.steam_id]["battlefield"] = value
end

function setRuneDeckSleeve(player, value)
  ui_sleeve_state[player.steam_id] = ui_sleeve_state[player.steam_id] or {}
  ui_sleeve_state[player.steam_id]["rune"] = value
end

target_playmat_width = 38.2

function setPlaymatImage(player, imageUrl)
    local player_color = player.color
    local guid = playmats[player_color]
    local originalObj = getObjectFromGUID(guid)
    if not originalObj then
        print("No playmat found for color: " .. player_color)
        return
    end

    if imageUrl=="" then
      return
    end

    -- Update the image
    local custom = originalObj.getCustomObject()
    custom.image = imageUrl
    originalObj.setCustomObject(custom)
    originalObj.reload()

    -- Wait a bit for reload, then re-fetch by GUID
    Wait.time(function()

            local obj = getObjectFromGUID(guid)
            if not obj then
                print("Waiting for object to reload...")
                return false  -- Try again
            end

            local bounds = obj.getBounds().size
            local actualWidth = bounds.x
            if actualWidth == 0 then
                print("Bounds not ready yet...")
                return false  -- Try again
            end

            -- Rescale X to match target width
            local currentScale = obj.getScale()
            local scaleFactor = target_playmat_width / actualWidth
            obj.setScale({
                x = currentScale.x * scaleFactor,
                y = currentScale.y,
                z = currentScale.z
            })

            setMatSnapPoints(obj, scaleFactor)
            return true  -- Done
    end, 0.5)
end

function setDecklist(player, value)
  ui_decklist_state[player.steam_id] = value
end

-- Decks/Cards
function getSleeves(player)
  if ui_sleeve_state[player.steam_id] then
    return {
      main = ui_sleeve_state[player.steam_id]["main"] or default_card_back_map["main"],
      legends = ui_sleeve_state[player.steam_id]["battlefield"] or default_card_back_map["battlefield"],
      champion = ui_sleeve_state[player.steam_id]["main"] or default_card_back_map["main"],
      rune = ui_sleeve_state[player.steam_id]["rune"] or default_card_back_map["rune"],
      battlefield = ui_sleeve_state[player.steam_id]["battlefield"] or default_card_back_map["battlefield"],
      default = ui_sleeve_state[player.steam_id]["main"] or default_card_back_map["main"]
    }
  end
  return default_card_back_map
end

function getCardScale(player)
  return card_scale_by_player[player.steam_id] or regular_card_scale
end

function getDeckBag(name, deck, player)
  local colorRGB = Color.fromString(player.color)
  return {
    Name = "Infinite_Bag",
    Transform = {
      scaleX = 1,
      scaleY = 1,
      scaleZ = 1,
      rotX = 0,
      rotY = 0,
      rotZ = 0
    },
    ColorDiffuse = {
      r = colorRGB.r,
      g = colorRGB.g,
      b = colorRGB.b
    },
    Nickname = name,
    ContainedObjects = {deck}
  }
end

global_offset = 0

function getCustomCard(image, sleeve)
  return {
    FaceURL = image,
    BackURL = sleeve,
    NumWidth = 1,
    NumHeight = 1,
    BackIsHidden = true,
    UniqueBack = false,
    Type = 0
  }
end

local function trimSpaces(str)
    if str == nil then
      return ""
    end
    return str:gsub("^%s+", ""):gsub("%s+$", "")
end

local function to_slug(s)
  if not s or s == "" then return "" end
  s = trimSpaces(s:lower())
  s = s:gsub("%s+", "-")
  s = s:gsub("[',]", "")
  s = s:gsub("[^%w%-]+", "-")
  s = s:gsub("%-+", "-")
  s = s:gsub("^%-+", ""):gsub("%-+$", "")
  return s
end

local function randomGUID()
    local chars = '0123456789abcdef'
    local res = {}
    for i=1,6 do
        local rand = math.random(#chars)
        res[#res+1] = chars:sub(rand, rand)
    end
    return table.concat(res)
end

extraDecks = {
    references = {},
    token = {},
    generated = {},
    mastery = {}
}
shouldSpawnExtraDecks=false

function spawnDeck(name, cards, player, as_bag)
    if name == "references" or name == "token" or name == "generated" or name == "mastery" then
        for _, card in ipairs(cards) do
            table.insert(extraDecks[name], card)
            shouldSpawnExtraDecks=true
        end
        return -- Delay spawning until all are gathered
    end

    if name == "extra" then
        local combined = {}
        for _, group in pairs(extraDecks) do
            for _, card in ipairs(group) do
                table.insert(combined, card)
            end
        end
        cards = combined
    end

    local playmatGUID = playmats[player.color]
    if(playmatGUID==nil) then
      playmatGUID = playmats["Red"]
    end
    local playmat = getObjectFromGUID(playmatGUID)
    local rotation = playmat.getRotation()
    local position = playmat.positionToWorld(getSnapPosition(playmat, name))
    local bounds = playmat.getBounds()

    local deck = getDeck(name, cards, player)
    if as_bag or name == "extra" then
        deck = getDeckBag(name, deck, player)
    end

    deck.Transform = deck.Transform or {}
    deck.Transform.posX = position.x
    deck.Transform.posY = playmat.getPosition().y + bounds.size.y + bounds.offset.y + 1
    deck.Transform.posZ = position.z
    deck.Transform.rotY = rotation.y
    if (name=="battlefield") or (name=="sideboard") then
      deck.Transform.rotY = deck.Transform.rotY + 270
    end

    local spawned = spawnObjectData({data = deck})
    if spawned and player and player.color then
      cacheDeckGuid(player.color, name, spawned)
    end
    return spawned
end

function tableContains(table, value)
  for i = 1,#table do
    if (table[i]:lower() == value) then
      return true
    end
  end
  return false
end

function DecodeDeckCodeToTables(code)
  local mod = Riftbound_DeckCodes or Global.getVar("Riftbound_DeckCodes")
  if not mod then
    return nil
  end
  -- decode_json returns nil (or errors) for text that isn't a deck code;
  -- return nil so importResolvedDeckText falls through to the other formats
  local ok, json = pcall(mod.call, "decode_json", { code = code })
  if not ok or type(json) ~= "string" then
    return nil
  end
  local decoded = JSON.decode(json)
  if type(decoded) ~= "table" then
    return nil
  end
  return decoded
end

-- Pixelborn-style deck decode for TTS (base64 + '$' delimited card codes)

local b64chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

local function base64_decode(data)
    data = (data or ""):gsub("%s+", "")
    local t = {}
    local bit = bit32

    local function val(c)
        local i = b64chars:find(c, 1, true)
        return i and (i - 1) or nil
    end

    local buffer = 0
    local bits = 0

    for i = 1, #data do
        local c = data:sub(i, i)
        if c ~= "=" then
            local v = val(c)
            if v == nil then
                error("Invalid base64 character: " .. tostring(c))
            end

            buffer = bit.lshift(buffer, 6) + v
            bits = bits + 6

            while bits >= 8 do
                bits = bits - 8
                local byte = bit.band(bit.rshift(buffer, bits), 0xFF)
                t[#t + 1] = string.char(byte)
            end
        end
    end

    return table.concat(t)
end

local function split_dollar(s)
    local out = {}
    local start = 1
    while true do
        local p = s:find("%$", start)
        if not p then
            out[#out + 1] = s:sub(start)
            break
        end
        out[#out + 1] = s:sub(start, p - 1)
        start = p + 1
    end
    return out
end

local function normalize_code(entry)
    entry = (entry or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if entry == "" then return nil end

    -- DotGG starred cards: SFD-236-STAR -> SFD-236s
    entry = entry:gsub("%-STAR$", "s")

    -- Strip trailing numeric variant ONLY if there is another dash before it
    -- SFD-241-1 -> SFD-241
    -- OGN-274   -> unchanged
    entry = entry:gsub("^(.-%-%d+)%-%d+$", "%1")

    return entry
end



local function count_entries(entries)
    local counts = {}
    local order = {}

    for _, raw in ipairs(entries) do
        local code = normalize_code(raw)
        if code then
            if not counts[code] then
                counts[code] = 1
                order[#order + 1] = code
            else
                counts[code] = counts[code] + 1
            end
        end
    end

    local deck = {}
    for _, code in ipairs(order) do
        deck[#deck + 1] = { cardCode = code, count = counts[code] }
    end
    return deck
end

function DecodePixelbornDeckToTable(code_b64)
    local ok, result = pcall(function()
        local decoded = base64_decode(code_b64)
        if type(decoded) ~= "string" or decoded == "" then
            error("Invalid base64 decode")
        end

        local parts = split_dollar(decoded)
        if type(parts) ~= "table" or #parts == 0 then
            error("No card entries")
        end

        local mainDeck = count_entries(parts)
        if not mainDeck or #mainDeck == 0 then
            error("No valid cards parsed")
        end

        return mainDeck
    end)

    if not ok then
        return nil
    end

    return result
end

-- Debuggable DotGG decoder.
-- Returns: { { cardCode=..., count=... }, ... } on success, or nil on failure.
-- Requires: JSON.decode, and your normalize_code(entry) function.

function DecodeDotGGDeckToTable(deck_text, debug)
    local ok, result = pcall(function()

        if type(deck_text) ~= "string" or deck_text == "" then
            error("Empty deck text")
        end

        local decoded = JSON.decode(deck_text)

        if type(decoded) ~= "table" then
            error("Invalid JSON (not a table)")
        end

        local boards = decoded.boards

        if type(boards) ~= "table" then
            error("No 'boards' field found")
        end
        if type(boards[1]) ~= "table" then
            error("No boards[1] table found")
        end

        local mainBoard = boards[1]

        -- Count how many entries are in the board, and show a sample
        local n = 0
        local sample = {}
        for k,v in pairs(mainBoard) do
            n = n + 1
            if #sample < 10 then
                sample[#sample+1] = tostring(k) .. "=" .. tostring(v)
            end
        end

        local deck = {}
        local bad = { missingCount = 0, badCount = 0, badCode = 0 }
        local anyStar = false

        for rawCode, rawCount in pairs(mainBoard) do
            local codeBefore = tostring(rawCode)
            local code = normalize_code(rawCode)

            if codeBefore:find("%-STAR$") then
                anyStar = true
            end

            local count = tonumber(rawCount)

            if not code then
                bad.badCode = bad.badCode + 1
            elseif not count then
                bad.missingCount = bad.missingCount + 1
            elseif count <= 0 then
                bad.badCount = bad.badCount + 1
            else
                deck[#deck + 1] = { cardCode = code, count = count }
            end
        end
        if #deck == 0 then
            error("No valid cards parsed from boards[1]")
        end

        return deck
    end)

    if not ok then
        return nil
    end

    return result
end



function importResolvedDeckText(player, deck_text, source)
    if not deck_text or deck_text == "" then
        broadcastToColor("Failed to extract deck code from URL.", player.color, {1,0,0})
        return
    end

    local analyticdata = {}

    if source then
      analyticdata["source"]=source
    end

    -- Riftbound deck code
    local decoded = DecodeDeckCodeToTables(deck_text)
    if decoded then
        analyticdata["format"] = "Deck Code"
        sendAnalytics("importDeck", player, analyticdata)
        ReplayLog.log("IMPORT_DECK", player.color,
          { analyticdata = analyticdata, deck_text = deck_text },
          "private")
        if spawnRiftboundDecks(player, decoded.mainDeck, decoded.sideDeck, decoded.chosenChampion) then
            finalizeImport(player)
        end
        return
    end

    -- Pixelborn
    local pixelled = DecodePixelbornDeckToTable(deck_text)
    if pixelled then
        analyticdata["format"] = "Pixelborn Code"
        sendAnalytics("importDeck", player, analyticdata)
        ReplayLog.log("IMPORT_DECK", player.color,
          { analyticdata = analyticdata, deck_text = deck_text },
          "private")
        if spawnRiftboundDecks(player, pixelled, nil) then
            finalizeImport(player)
        end
        return
    end

    local dotGGed = DecodeDotGGDeckToTable(deck_text)
    if dotGGed then
      analyticdata["format"] = "DotGG Code"
      sendAnalytics("importDeck", player, analyticdata)
      ReplayLog.log("IMPORT_DECK", player.color,
        { analyticdata = analyticdata, deck_text = deck_text },
        "private")
      if spawnRiftboundDecks(player, dotGGed, nil) then
          finalizeImport(player)
      end
      return
    end

    -- TTS ID fallback
    local lib = Riftbound_CardLibrary or Global.getVar("Riftbound_CardLibrary")
    if not lib then
        print("ERROR: Riftbound_CardLibrary not set on Global")
        return
    end

    local ok, ttsMap = pcall(lib.call, "getTTSMap")
    if not ok or not ttsMap then
        print("ERROR: Failed to get TTS map")
        return
    end


    local CardIDs = {}
    local failed = {}

    for id in deck_text:gmatch("%S+") do
        if ttsMap[id] then
            table.insert(CardIDs, { cardCode = ttsMap[id], count = 1 })
        else
            table.insert(failed, id)
        end
    end

    if #failed > 0 then
        broadcastToColor(
            "If you are trying to use Overnumbered cards, use Piltover Archive's DECK CODE.Failed to load card IDs: " .. table.concat(failed, ", "),
            player.color,
            {1,0,0}
        )
    end

    if #CardIDs == 0 then
        broadcastToColor("No valid IDs!", player.color, {1,0,0})
        return
    end

    analyticdata["format"] = "TTS Code"
    sendAnalytics("importDeck", player, analyticdata)
    ReplayLog.log("IMPORT_DECK", player.color,
      { analyticdata = analyticdata, deck_text = deck_text },
      "private")
    if spawnRiftboundDecks(player, CardIDs, nil) then
        finalizeImport(player)
    end
end


function fetchDeckCodeFromURL(site, url, pattern, callback)
    WebRequest.get(url, function(req)
        if req.is_error or not req.text then
            print("[" .. site .. "] Web request failed:", req.error)
            callback(nil)
            return
        end

        if not pattern or pattern == "" then
            callback(req.text)
            return
        end

        local result = req.text:match(pattern)
        if not result then
            print("[" .. site .. "] Pattern not found")
            callback(nil)
            return
        end

        callback(result)
    end)
end


function importRiftboundDeckFromPlaymatRemote(params)
  for color, mat in pairs(playmats) do
    if mat == params.playmat.guid then

      params.player.changeColor(color)
      importRiftboundDeck(Player[color], nil, nil, params.deck_text)
    end
  end
end

function importRiftboundDeck(player, value, index, deck_text)
    local deck_text = deck_text or trimSpaces(ui_decklist_state[player.steam_id] or "")
    if deck_text == "" then
        broadcastToColor("Paste Deck Code Or TTS Code!", player.color, {1,0,0})
        return
    end

    -- URL paths (async)
    if deck_text:find("piltoverarchive.com") then
        fetchDeckCodeFromURL("piltover", deck_text, 'href="[^"]-/deckbuilder%?code=([^"&]+)"', function(resolved)
            importResolvedDeckText(player, resolved, "Piltover Archive")
        end)
        return
    end

    if deck_text:find("riftmana.com") then
        fetchDeckCodeFromURL("riftmana", deck_text, '<textarea[^>]*class="deckBuilderDeckCodeTextarea"[^>]*>%s*([A-Z0-9]+)%s*</textarea>', function(resolved)
            importResolvedDeckText(player, resolved, "Riftmana")
        end)
        return
    end

    if deck_text:find("riftbound.gg") then
        local slug = deck_text:match("riftbound%.gg/decks/([^/]+)/?")
        if not slug then return end
        local api_url = "https://api.dotgg.gg/cgfw/getdeck?game=riftbound&slug=" .. slug .. "&mode=boards"
        fetchDeckCodeFromURL("dotGG", api_url, '', function(resolved)
            importResolvedDeckText(player, resolved, "DotGG")
        end)
        return
    end

    -- Non-URL path (sync)
    importResolvedDeckText(player, deck_text, "Direct Paste")
end

function finalizeImport(player)
    writeResetSnapshotToPlaymat(player.color)
    shutImportLayout(player)
    local mat = getPlaymat(player.color)
    mat.call("ImportFinished", {})
end

local function addInvalidCard(invalidCards, section, cardCode, count)
    invalidCards[#invalidCards + 1] = {
        section = section,
        cardCode = tostring(cardCode or "UNKNOWN"),
        count = tonumber(count) or 0,
    }
end

local function formatInvalidCardSummary(invalidCards, limit)
    local parts = {}
    local maxItems = limit or 6

    for i, entry in ipairs(invalidCards) do
        if i > maxItems then
            break
        end

        local prefix = entry.section and ("[" .. entry.section .. "] ") or ""
        parts[#parts + 1] = prefix .. tostring(entry.count or 0) .. "x " .. tostring(entry.cardCode or "UNKNOWN")
    end

    if #invalidCards > maxItems then
        parts[#parts + 1] = "... +" .. tostring(#invalidCards - maxItems) .. " more"
    end

    return table.concat(parts, ", ")
end

local function reportInvalidCards(player, invalidCards)
    if not invalidCards or #invalidCards == 0 then
        return
    end

    local summary = formatInvalidCardSummary(invalidCards, 6)
    broadcastToColor(
        "Skipped invalid card codes during import: " .. summary,
        player.color,
        {1, 0.45, 0.15}
    )
    print("Skipped invalid card codes during import for " .. tostring(player.color) .. ": " .. summary)
end

local function resolveDeckEntries(cardEntries, section, invalidCards)
    local resolved = {}

    for _, cardEntry in ipairs(cardEntries or {}) do
        local cardID = cardEntry.cardCode
        local count = tonumber(cardEntry.count) or 0

        if cardID and count > 0 then
            local card = getCardData(cardID, true)
            if card then
                resolved[#resolved + 1] = {
                    cardCode = cardID,
                    count = count,
                    card = card,
                    data = parseGMNotes(card.gmNotes),
                }
            else
                addInvalidCard(invalidCards, section, cardID, count)
            end
        end
    end

    return resolved
end

function spawnRiftboundDecks(player, mainCardIDs, sideCardIDs, chosenChampionID)
    local playmat = getObjectFromGUID(playmats[player.color])
    if not playmat then
        broadcastToColor("Playmat not found!", player.color, {1,0,0})
        return false
    end

    local mainCards = {}
    local sideboardCards = {}
    local championCards = {}  -- Max 1 card
    local legends = {}
    local runeCards = {}
    local battlefieldCards = {}

    local legendName = nil
    local championSlotFilled = false

    local standardDeckSize = 40
    local invalidCards = {}
    local resolvedMainCardIDs = resolveDeckEntries(mainCardIDs, "main", invalidCards)
    local resolvedSideCardIDs = resolveDeckEntries(sideCardIDs, "side", invalidCards)

    for _, cardEntry in ipairs(resolvedMainCardIDs) do
      -- Capture legend name (first legend wins)
      local data = cardEntry.data or {}
      if data.type=="legend" and data.signature_key and not legendName then
        legendName = data.signature_key:lower()
      end
    end

    local championKeys = championKeys or {}

    for _, cardEntry in ipairs(resolvedMainCardIDs) do
        local cardID = cardEntry.cardCode
        local count = cardEntry.count
        local card = cardEntry.card
        local data = cardEntry.data

        if card then
          for i = 1, count do
            local cardType = data.type and data.type:lower() or ""

            if cardType == "legend" and #legends == 0 then
              table.insert(legends, card)

            elseif cardType == "legend" then
              table.insert(mainCards, card)

            elseif cardType == "rune" then
              table.insert(runeCards, card)

            elseif cardType == "battlefield" then
              table.insert(battlefieldCards, card)

            elseif (#mainCards + #championCards) >= standardDeckSize then
              table.insert(sideboardCards, card)

            elseif
              legendName
              and data.signature_key
              and data.signature_key:lower() == legendName
              and not championKeys[card.name]
              and not (chosenChampionID and chosenChampionID~=cardID)
              and (#mainCards + #championCards) < standardDeckSize
            then
              table.insert(championCards, card)
              championKeys[card.name] = true
            else
              table.insert(mainCards, card)
            end
          end
        end
    end
    if sideCardIDs then
      for _, cardEntry in ipairs(resolvedSideCardIDs) do
          local count = cardEntry.count
          local card = cardEntry.card
          for _ = 1, count do
            table.insert(sideboardCards, card)
          end
      end
    end

    if chosenChampionID and not getCardData(chosenChampionID, true) then
        addInvalidCard(invalidCards, "champion", chosenChampionID, 1)
    end

    reportInvalidCards(player, invalidCards)

    if #mainCards == 0 and #runeCards == 0 and #battlefieldCards == 0 and #sideboardCards == 0 and #championCards == 0 and #legends == 0 then
        broadcastToColor("Deck import failed: no valid cards could be resolved.", player.color, {1,0,0})
        return false
    end

    local mainDeck = nil
    if #mainCards > 0 then
        local mainDeck = spawnDeck("main", mainCards, player, false)
        placeNotShuffledMarker(mainDeck, player)
    end
    if #runeCards > 0 then
        local runeDeck = spawnDeck("rune", runeCards, player, false)
        runeDeck.randomize()
    end
    if #battlefieldCards > 0 then
        spawnDeck("battlefield", battlefieldCards, player, false)
    end
    if #sideboardCards > 0 then
        spawnDeck("sideboard", sideboardCards, player, false)
    end
    if #championCards > 0 then
        local championDeck = spawnDeck("champion", championCards, player, false)
        if #championCards > 1 then
            placeChooseOneMarker(championDeck, player)
        end
    end
    if #legends > 0 then
        spawnDeck("legends", legends, player, false)
    end

    broadcastToColor(
        "Riftbound imported! Main:"..#mainCards.." Side:"..#sideboardCards.." Champ:"..#championCards,
        player.color, {0,0.8,0}
    )

    return true
end

-- CARD LOOKUP: Use standalone library
function getCardData(slug, quiet)
    if not Riftbound_CardLibrary then
        print("ERROR: Riftbound_CardLibrary not found!")
        return nil
    end
    local success, result = pcall(Riftbound_CardLibrary.call, "getTTSParams", { slug = slug })
    if success and result then
        return {
            name = result.name or "Unknown",
            description = result.description or "",
            image = result.image or "https://raw.githubusercontent.com/AmphiBlocks/Riftbound-TTS/main/riftbound_jpg/".. slug ..".jpg",
            gmNotes = result.gmNotes or "[]",
            slug = slug
        }
    else
        if not quiet then
          print("Failed to get card: " .. slug .. " | Error: " .. tostring(result))
        end
        return nil
    end
end

-- Parse gmNotes JSON
function parseGMNotes(gmNotes)
    local success, data = pcall(JSON.decode, gmNotes)
    return success and data or {}
end

-- Vector helper
function vecSum(v1, v2)
    return { x = v1.x + v2[1], y = v1.y + v2[2], z = v1.z + v2[3] }
end

function getDeck(name, cards, player)
    global_offset = (global_offset % 30) + 1

    local sleeve_mapping = getSleeves(player)

    local sleeve = sleeve_mapping[name] or sleeve_mapping["default"]
    local card_scale = getCardScale(player)

    local deckOffset = global_offset * 1000

    local deck_ids       = {}
    local custom_deck    = {}
    local contained_objs = {}

    local idx = 1
    for _, card in ipairs(cards) do
        local cardstomake = (card.quantity == 0 and 1) or (card.quantity or 1)

        for i = 1, cardstomake do
            local orientation = (card.orientation or ""):lower()
            local frontSide, backSide = nil, nil
            local hasOrientations = (type(card.orientations) == "table" and #card.orientations > 0)
            local isMultiState = false

            if hasOrientations then
                isMultiState = true
                local oppositeNeeded = (orientation == "front") and "back"
                    or (orientation == "back") and "front"
                    or nil

                if oppositeNeeded then
                    for b, alt in ipairs(card.orientations) do
                        if (alt.orientation==nil) or (type(alt.orientation) == "string"
                          and alt.orientation:lower() == oppositeNeeded) then
                            backSide = alt
                            break
                        end
                    end
                end
            end

            local hasTypes = (type(card.types) == "table" and #(card.types) > 0)
            if hasTypes then
              if tableContains(card.types, "regalia") or tableContains(card.types, "champion") then
                sleeve = material_sleeves
              else
                sleeve = main_sleeves
              end
            end

            if orientation == "front" and backSide then
                frontSide = card

            elseif orientation == "back" and backSide then
                -- the user put the back side in their deck so we'll just flip it for them
                frontSide = backSide
                backSide  = card
            end

            if isMultiState then
                local frontKey    = (deckOffset + idx)
                local backKey     = frontKey + 1
                local frontBackKey= backKey + 1
                local frontID     = frontKey * 100
                local backID      = backKey * 100
                local frontBackID = frontBackKey * 100

                table.insert(deck_ids, frontID)


                local frontURL = frontSide.image or card_back
                local backURL  = backSide.image  or card_back

                -- This section is to work around a bug in TTS
                local altBackURL

                if backURL:find("shoutatyourdecks.com/images/") then
                    altBackURL = backURL:gsub("https://[^/]+/images/", "https://api.gatcg.com/cards/images/")
                elseif backURL:find("api.gatcg.com/cards/images/") then
                    altBackURL = backURL:gsub("https://api.gatcg.com/cards/images/", "https://shoutatyourdecks.com/images/")
                else
                    altBackURL = backURL
                end

                custom_deck[tostring(frontKey)] = {
                    FaceURL      = frontURL .. "?format="..playformat,
                    BackURL      = sleeve,
                    NumWidth     = 1,
                    NumHeight    = 1,
                    BackIsHidden = true,
                    HideWhenFaceDown = true,
                    UniqueBack   = false,
                    Type         = 0
                }
                custom_deck[tostring(backKey)] = {
                    FaceURL      = altBackURL,
                    BackURL      = sleeve,
                    NumWidth     = 1,
                    NumHeight    = 1,
                    BackIsHidden = true,
                    HideWhenFaceDown = true,
                    UniqueBack   = false,
                    Type         = 0
                }
                custom_deck[tostring(frontBackKey)] = {
                    FaceURL      = frontURL,
                    BackURL      = backURL,
                    NumWidth     = 1,
                    NumHeight    = 1,
                    BackIsHidden = false,
                    HideWhenFaceDown = false,
                    UniqueBack   = false,
                    Type         = 0
                }

                table.insert(contained_objs, {
                    GUID = randomGUID(),
                    Name = "CardCustom",
                    Transform = { scaleX = card_scale, scaleY = 1, scaleZ = card_scale },
                    Nickname = frontSide.name or "(NoName)",
                    CardID   = frontID,
                    HideWhenFaceDown = true,
                    CustomDeck = {
                        [tostring(frontKey)] = custom_deck[tostring(frontKey)]
                    },
                    States = {
                        ["2"] = {
                            GUID = randomGUID(),
                            Name = "CardCustom",
                            Transform = { scaleX = card_scale, scaleY = 1, scaleZ = card_scale },
                            Nickname = backSide.name or "(NoName)",
                            CardID   = backID,
                            HideWhenFaceDown = true,
                            CustomDeck = {
                                [tostring(backKey)] = custom_deck[tostring(backKey)]
                            }
                        },
                        ["3"] = {
                            GUID = randomGUID(),
                            Name = "CardCustom",
                            Transform = { scaleX = card_scale, scaleY = 1, scaleZ = card_scale },
                            Nickname = frontSide.name .. " / " .. backSide.name or "(NoName)",
                            CardID   = frontBackID,
                            HideWhenFaceDown = false,
                            CustomDeck = {
                                [tostring(frontBackKey)] = custom_deck[tostring(frontBackKey)]
                            }
                        }
                    }
                })
                idx = idx + 3
            else
                local singleKey = deckOffset + idx
                local singleID  = singleKey * 100

                table.insert(deck_ids, singleID)

                local faceUrl = card.image or card_back

                custom_deck[tostring(singleKey)] = {
                    FaceURL      = faceUrl .. "?format="..playformat,
                    BackURL      = sleeve,
                    NumWidth     = 1,
                    NumHeight    = 1,
                    BackIsHidden = true,
                    HideWhenFaceDown = true,
                    UniqueBack   = false,
                    Type         = 0
                }

                table.insert(contained_objs, {
                    GUID = randomGUID(),
                    Name = "CardCustom",
                    Description = card.description,
                    GMNotes = card.gmNotes,
                    Transform = { scaleX = card_scale, scaleY = 1, scaleZ = card_scale },
                    Nickname = card.name,
                    CardID   = singleID,
                    HideWhenFaceDown = true,
                    CustomDeck = {
                        [tostring(singleKey)] = custom_deck[tostring(singleKey)]
                    }
                })
                idx = idx + 1
            end
        end
    end

    if #contained_objs == 1 then
        contained_objs[1].Transform.rotZ = 180
        return contained_objs[1]
    else
        return {
            GUID = randomGUID(),
            Name = "Deck",
            Transform = {
                rotX = 360, rotY = 180, rotZ = 180,
                scaleX = card_scale, scaleY = 1, scaleZ = card_scale
            },
            Nickname = name,
            DeckIDs = deck_ids,
            CustomDeck = custom_deck,
            ContainedObjects = contained_objs
        }
    end
end

function placeNotShuffledMarker(obj, player)
  if obj then
    local markerGUID = notshuffledmarkers[player.color]
    local marker = getObjectFromGUID(markerGUID)
    if marker then
      local playmatGUID = playmats[player.color]
      local playmat = getObjectFromGUID(playmatGUID)

      if playmat then
        local rot = playmat.getRotation()
        marker.setRotation(rot)
        if(rot.y>90) then
          marker.setPosition(obj.getPosition() + Vector(6, 0, 0))
        else
          marker.setPosition(obj.getPosition() + Vector(-6, 0, 0))
        end
      end

      marker.setName("Not Shuffled Marker")
      marker.setVar("ownerColor", player.color)
    end
  end
end

function placeChooseOneMarker(obj, player)
  if obj then
    local markerGUID = chooseonemarkers[player.color]
    local marker = getObjectFromGUID(markerGUID)
    if marker then
      local playmatGUID = playmats[player.color]
      local playmat = getObjectFromGUID(playmatGUID)

      if playmat then
        local rot = playmat.getRotation()
        marker.setRotation(rot)
        if(rot.y<90) then
          marker.setPosition(obj.getPosition() + Vector(4, 0, 0))
        else
          marker.setPosition(obj.getPosition() + Vector(-4, 0, 0))
        end
      end

      marker.setName("Choose One Marker")
      marker.setVar("ownerColor", player.color)
    end
  end
end


function importDeck(player, value, index)
    local deck_text = ui_decklist_state[player.steam_id]
    deck_text = trimSpaces(deck_text)

    if deck_text == "" then
        broadcastToColor("No Decklist URL provided!", player.color, {255,0,0})
        return
    end

    if deck_text:match("^{") then
      local json = JSON.decode(deck_text)
      if json then
          if json.error == nil then
              SpawnDeckFromJson(json, player, value, index)
              writeResetSnapshotToPlaymat(player.color)
              return
          end
      end
    end

    if importDeckFromURL(deck_text, player, value, index) then
        return
    end    -- deck_text:match("^https?://")

    broadcastToColor("Invalid deck input! Provide a valid JSON decklist or a URL.", player.color, {255,0,0})
end

function importDeckFromURL(deck_url, player, value, index)

  if deck_url ~= nil and deck_url:len() > 0 then
    if deck_url:sub(1, 5) ~= "https" then
      deck_url = "https://" .. deck_url
    end

    -- Silvie
    if deck_url:find("silvie.org") ~= nil or deck_url:find("silv.ie") then
        if deck_url:find("format=json") == nil then
            if deck_url:find("?") == nil then
              deck_url = deck_url .. "?format=json"
            else
              deck_url = deck_url .. "&format=json"
            end
        end
        sendAnalytics("importDeck", player, { site = "silvie.org" })
    elseif deck_url:find("shoutatyourdecks.com") ~= nil then
        deck_url = deck_url:gsub("/decks/", "/api/")
        sendAnalytics("importDeck", player, { site = "shoutatyourdecks.com" })
    elseif deck_url:find("silvie.gg") ~= nil then
        deck_url = deck_url:gsub("silvie.gg/decklist%?deck=", "build.silvie.gg/deck/")
        deck_url = deck_url:gsub("silvie.gg/decklist/", "build.silvie.gg/deck/")
        sendAnalytics("importDeck", player, { site = "silvie.gg" })
    elseif deck_url:find("jsonblob.com") ~= nil then
        deck_url = deck_url:gsub("jsonblob.com/", "jsonblob.com/api/jsonBlob/")
        sendAnalytics("importDeck", player, { site = "jsonblob.com" })
    elseif deck_url:find("tcgarchitect.com") ~= nil then
        deck_url = deck_url:gsub("tcgarchitect.com/grand%-archive/decks/", "api.tcgarchitect.com/tts/grand-archive/deck/")
        deck_url = deck_url:gsub("tcgarchitect.com/grand%-archive/tournaments/decklists/", "api.tcgarchitect.com/tts/grand-archive/tournament-deck/")
        sendAnalytics("importDeck", player, { site = "tcgarchitect.com" })
    elseif deck_url:find("fractalofin.site") ~= nil then
        local event_id, player_id,suffix
        local patterns = {
            { pattern = "/player/(%d+).html#deck_(%d+)", swap = true, suffix=""  }, -- player page
            { pattern = "#deck_(%d+)_(%d+)",             swap = false, suffix="" }, -- card/archetype page
            { pattern = "/%w+/(%d+).html#deck_(%d+)_topcut",    swap = false, suffix="_topcut" },  -- event page
            { pattern = "/%w+/(%d+).html#deck_(%d+)",    swap = false, suffix="" },  -- event page
        }

        for _, entry in ipairs(patterns) do
            local first, second = deck_url:match(entry.pattern)
            if first and second then
                player_id = entry.swap and tonumber(first) or tonumber(second)
                event_id = entry.swap and tonumber(second) or tonumber(first)
                suffix = entry.suffix
                break
            end
        end

        if event_id and player_id then
            deck_url = "https://fractalofin.site/tts/event_" .. event_id .. "/" .. player_id .. suffix .. ".json"
        else
            broadcastToColor("Invalid Fractalofin URL format!", player.color, {255,0,0})
            return
        end
        sendAnalytics("importDeck", player, { site = "fractalofin.site" })
    else
        broadcastToColor("Invalid Decklist URL!", player.color, {255,0,0})
        return false
    end

    WebRequest.get(deck_url, function(req)
      if req.is_error then
        log(req.error)
      else
        json = JSON.decode(req.text)
        if json.error ~= nil then
          log(json.error)
          if json.error == "silvie/bad-request" then
            broadcastToColor("Invalid Silvie.org Decklist!", player.color, {255,0,0})
          else
            broadcastToColor("Unknown Error :(", player.color, {255,0,0})
          end
          return false
        else
          -- Generate Cards
          for deck, cards in pairs(json.cards) do
            if #cards > 0 then
              local obj = spawnDeck(deck, cards, player, index=="import_deck_bag")
              -- temporarily disabled
              placeNotShuffledMarker(obj, player)
            end
          end
          if shouldSpawnExtraDecks then
            spawnDeck("extra", {}, player, true)
          end
          extraDecks = {
              references = {},
              token = {},
              generated = {},
              mastery = {}
          }
          shouldSpawnExtraDecks=false
          local mainDeck = findPlayerDeckByName(player.color, "main")
          deckcounts[player.color][2] = math.max(60, #mainDeck.getObjects())
          writeResetSnapshotToPlaymat(player.color)
          shutImportLayout(player)
        end
      end
    end)
    return true
  end
end



function spawnDeckRemote(payload)
    deck = SpawnDeckFromJson(payload.json, payload.player, 0, 0)
    if (payload.locationOverride) then deck.setPosition(payload.locationOverride) end
    if (payload.rotationOverride) then deck.setRotation(payload.rotationOverride) end
    return deck
end

function SpawnDeckFromJson(json, player, value, index)
  for deck, cards in pairs(json.cards) do
    if #cards > 0 then
      return spawnDeck(deck, cards, player, index=="import_deck_bag")
    end
  end
end


cameraPositions2P = {
    Red    = { position = Vector(0, -2.5, -1), rotation = {x = 45, y = 0, z = 0} },
    Blue   = { position = Vector(0, -2.5, 1), rotation = {x = 45, y = 180, z = 0} },
}

cameraPositions4P = {
    Red    = { position = Vector(-20, -2.5, -1), rotation = {x = 45, y = 0, z = 0} },
    Blue   = { position = Vector(-20, -2.5, 1), rotation = {x = 45, y = 180, z = 0} },
    Green  = { position = Vector(20, -2.5, -1), rotation = {x = 45, y = 0, z = 0} },
    Purple = { position = Vector(20, -2.5, 1), rotation = {x = 45, y = 180, z = 0} }
}

function resetCamera(player, value, index)
    local player_color = player.color
    cameraPositions = cameraPositions2P
    if isFourPlayerMode() then
      cameraPositions = cameraPositions4P
    end

    local camData = cameraPositions[player_color]
    if camData then
        local player = nil
        for _, p in pairs(Player.getPlayers()) do
            if p.color == player_color then
                player = p
                break
            end
        end
        if not player then
            return
        end

        player.lookAt({
            position = camData.position,
            pitch = camData.rotation.x,
            yaw = camData.rotation.y,
            roll = camData.rotation.z
        })
    end
end

-- ================= BANISH QUEUE + REORGANIZE =================

banishQueue   = banishQueue   or {}
isBanishBusy  = isBanishBusy  or false

local function getRuneZone(color)
  return getObjectFromGUID(playerrunezones[color])
end

function getPlaymat(color)
  return getObjectFromGUID(playmats[color])
end

local function getRuneCards(zone)
  local t = {}
  for _, o in ipairs(zone.getObjects() or {}) do
    if o.tag == "Card" then table.insert(t, o) end
  end
  return t
end

local function zoneHasDecks(zone)
  for _, o in ipairs(zone.getObjects() or {}) do
    if o.tag == "Deck" then return true end
  end
  return false
end

local function objectIsInZone(obj, zone)
  for _, o in ipairs(zone.getObjects() or {}) do
    if o == obj then return true end
  end
  return false
end

-- Wait until: (a) no Decks remain in the zone and (b) all cards are not smooth-moving
local function waitRunesCalm(zone, cb)
  Wait.condition(cb, function()
    if zoneHasDecks(zone) then return false end
    for _, c in ipairs(getRuneCards(zone)) do
      if c.isSmoothMoving() then return false end
    end
    return true
  end)
end

-- Only reorganize when there WERE stacks
local function reorganizeMemoryZoneOnly(color, done)
  local zone = getRuneZone(color)
  if not zone then if done then done() end return end

  local hadDecks = zoneHasDecks(zone)
  if not hadDecks then
    if done then done() end
    return
  end

  splitDecksInZone(zone)

  -- brief delay for spawned singles, then lay out evenly and wait until calm
  Wait.time(function()
    local memPos      = zone.getPosition()
    local memoryCards = getRuneCards(zone)
    reorganizeMemoryForTotal(memoryCards, memPos, #memoryCards)

    waitRunesCalm(zone, function()
      if done then done() end
    end)
  end, 0.2)
end


function performBanishRoulette(cardsInMemory, targetCard, onDone)
  local cfg = banishAnim or {
    enabled     = true,
    totalTime   = 0.6,
    flashTime   = 0.12,
    perStepMin  = 0.04,
    perStepMax  = 0.12,
    maxCards    = 30,
    colorAll    = {1.0, 0.9, 0.2},  -- yellow
    colorOut    = {1.0, 0.35, 0.35},-- red
    colorTarget = {0.35, 1.0, 0.55} -- green
  }

  if not cfg.enabled or #cardsInMemory <= 1 or #cardsInMemory > cfg.maxCards then
    if onDone then onDone() end
    return
  end

  -- Build elimination order (all non-targets, shuffled)
  local pool = {}
  for _, c in ipairs(cardsInMemory) do if c ~= targetCard then table.insert(pool, c) end end
  for i = #pool, 2, -1 do local j = math.random(i); pool[i], pool[j] = pool[j], pool[i] end

  local flashT  = cfg.flashTime or 0.12
  local steps   = #pool
  local budget  = math.max(0, (cfg.totalTime or 0.6) - flashT)
  local perStep = (steps > 0) and (budget / steps) or 0
  perStep       = math.max(cfg.perStepMin or 0.04, math.min(cfg.perStepMax or 0.12, perStep))
  local keepAll = flashT + steps * perStep + 0.25  -- keep yellow long enough to cover eliminations

  -- Stage A: keep EVERYONE yellow for the whole sequence
  for _, c in ipairs(cardsInMemory) do
    if c and not c.isDestroyed() then c.highlightOn(cfg.colorAll, keepAll) end
  end

  -- Stage B: elimination — flash red then turn OFF each non-target
  Wait.time(function()
    for idx, c in ipairs(pool) do
      Wait.time(function()
        if c and not c.isDestroyed() then
          local pulse = math.max(0.06, perStep * 0.6)
          c.highlightOn(cfg.colorOut, pulse)
          Wait.time(function()
            if c and not c.isDestroyed() then c.highlightOff() end
          end, pulse)
        end
      end, (idx - 1) * perStep)
    end

    -- Stage C: crown the target, then finish
    Wait.time(function()
      if targetCard and not targetCard.isDestroyed() then
        -- If target was kept yellow, overwrite with a short green crown
        targetCard.highlightOn(cfg.colorTarget, 0.8)
      end
      if onDone then onDone() end
    end, steps * perStep + 0.02)

  end, flashT)
end


-- Actually move the selected card to banish
local function banishCardToZone(color, card)
  local mat = getPlaymat(color)
  if not (mat and card) then return end
  local banishedLocal = getDeckPositionForMat(mat, "banished")
  if not banishedLocal then return end
  local banishPos = mat.positionToWorld(banishedLocal)
  card.setPositionSmooth(banishPos)
  card.setRotationSmooth(card_rotations["left"])
end

-- Process a single queued banish request
local function processNextBanish()
  if isBanishBusy then return end
  if #banishQueue == 0 then return end

  -- lock first to avoid races from multiple callers
  isBanishBusy = true
  local job = table.remove(banishQueue, 1)
  if not job then isBanishBusy = false; return end

  local color = job.color
  local zone  = getRuneZone(color)
  if not zone then isBanishBusy = false; processNextBanish(); return end

  -- if there are stacks, split & re-layout; otherwise skip straight to pick
  local function afterReady()
    local cards = getRuneCards(zone)
    if #cards == 0 then
      isBanishBusy = false
      processNextBanish()
      return
    end
    local target = cards[math.random(#cards)]
    performBanishRoulette(cards, target, function()
      banishCardToZone(color, target)
      isBanishBusy = false
      processNextBanish()
    end)
  end

  if zoneHasDecks(zone) then
    reorganizeMemoryZoneOnly(color, afterReady)
  else
    -- no decks; optionally ensure nothing is still moving
    Wait.condition(afterReady, function()
      for _, c in ipairs(getRuneCards(zone)) do
        if c.isSmoothMoving() then return false end
      end
      return true
    end)
  end
end

-- Call this instead of the old banishOneMemoryCard body
function banishOneMemoryCard(player, value, index)
  table.insert(banishQueue, { color = player.color })
  processNextBanish()
end


function clearPlaymat(player, value, index)
    local playmat = getObjectFromGUID(playmats[player.color])
    if not playmat then return end
    clearFieldAndHand(player, value, index)
    resetPlayerScore(player, value, index)
    clearSideboardAndExtra(player, value, index)
    resetPlayerRuneManagement(player.color)
end

function findPlayerZoneByNameRemote(packet)
  return findPlayerZoneByName(packet[1], packet[2])
end

function findPlayerZoneByName(player_color, name_fragment)
  local playmat = getObjectFromGUID(playmats[player_color])
  if not playmat then return end

  local snap_offset = getSnapPosition(playmat, name_fragment:lower())

  if not snap_offset then return nil end  -- unknown type

  local targetPos = playmat.positionToWorld(snap_offset)

  return targetPos
end

function appropriateRotationForPlayer(player_color)
    local playmat = getObjectFromGUID(playmats[player_color])
    if not playmat then return end
    return playmat.getRotation()
end

function findPlayerZoneLocationByName(player_color, name_fragment)
    local playmat = getObjectFromGUID(playmats[player_color])
    if not playmat then return end
    local localPos = getDeckPositionForColor(player_color, name_fragment)
    if not localPos then return nil end
    return playmat.positionToWorld(localPos)
end

function findPlayerDeckByNameRemote(packet)
  return findPlayerDeckByName(packet[1], packet[2])
end

deck_guid_cache = deck_guid_cache or {
  Red = {},
  Blue = {},
  Green = {},
  Purple = {}
}

function normalizeDeckName(name_fragment)
  if not name_fragment then return nil end
  return tostring(name_fragment):lower()
end

function cacheDeckGuid(player_color, deck_name, obj)
  local key = normalizeDeckName(deck_name)
  if not key or not deck_guid_cache[player_color] then return end

  if obj and obj.getGUID and (obj.tag == "Deck" or obj.tag == "Card") then
    deck_guid_cache[player_color][key] = obj.getGUID()
  else
    deck_guid_cache[player_color][key] = nil
  end
end

function getCachedDeckByName(player_color, name_fragment)
  local key = normalizeDeckName(name_fragment)
  local cache = deck_guid_cache[player_color]
  if not key or not cache then return nil end

  local guid = cache[key]
  if not guid then return nil end

  local obj = getObjectFromGUID(guid)
  if not obj or (obj.tag ~= "Deck" and obj.tag ~= "Card") then
    cache[key] = nil
    return nil
  end

  local minBound, maxBound = getPlaymatBounds(player_color)
  if not isPointInBounds(obj.getPosition(), minBound, maxBound) then
    cache[key] = nil
    return nil
  end

  return obj
end

function findPlayerDeckByName(player_color, name_fragment)
    local playmat = getObjectFromGUID(playmats[player_color])
    if not playmat then return end

    local cached = getCachedDeckByName(player_color, name_fragment)
    if cached then
      return cached
    end

    local minBound, maxBound = getPlaymatBounds(player_color)

    -- Try first by name matching
    for _, obj in ipairs(getAllObjects()) do
        local pos = obj.getPosition()
        if obj.tag == "Deck"
        and obj.getName():lower():find(name_fragment:lower())
        and isPointInBounds(pos, minBound, maxBound) then
            cacheDeckGuid(player_color, name_fragment, obj)
            return obj
        end
    end

    -- If no deck with matching name, fallback to position check

    local snap_offset = getSnapPosition(playmat, name_fragment:lower())
    if not snap_offset then return nil end  -- unknown type

    local targetPos = playmat.positionToWorld(snap_offset)

    -- Find closest deck to the expected snap point
    local bestDeck = nil
    local bestDist = 1 -- usually like 0.3ish

    for _, obj in ipairs(getAllObjects()) do
        if obj.tag == "Deck" or obj.tag == "Card" then
            local dist = (obj.getPosition() - targetPos):magnitude()
            if dist < bestDist then
                bestDeck = obj
                bestDist = dist
            end
        end
    end

    if bestDeck then
      cacheDeckGuid(player_color, name_fragment, bestDeck)
    end
    return bestDeck
end

local function getVisibleDeckEntry(deck)
  local list = deck.getObjects() or {}
  if #list == 0 then return nil end

  local pick, maxIndex = list[1], (list[1].index or -1)
  for _, e in ipairs(list) do
    local idx = e.index or -1
    if idx > maxIndex then
      pick, maxIndex = e, idx
    end
  end
  return pick or list[#list]
end

function sendMarkerAway(player_color, markertype)
  local markerGUID = markertype[player_color]
  local marker = getObjectFromGUID(markerGUID)
  local markerPos = marker.getPosition()
  if not marker then return end

  if (marker.getPosition().x>-100) then
    marker.setPosition(marker.getPosition() + Vector(-200, 0, 0))
  end
end


function onObjectRandomize(object, player_color)
    if object.tag ~= "Deck" then return end

    sendMarkerAway(player_color, notshuffledmarkers)

    local mainDeck = findPlayerDeckByName(player_color, "main")
end

local function isCardFaceDown(card)
  if not card then return false end
  local rot = card.getRotation()
  return rot.z > 90 and rot.z < 270
end

function onObjectLeaveZone(zone, obj)
  if not obj or obj.tag ~= "Card" then return end
  removeRevealCardPhysics(obj)

  local data = parseGMNotes(obj.getGMNotes())

  if zone.tag=="Hand" then
    for _, color in ipairs({"Red", "Blue", "Green", "Purple"}) do
      if zone.guid == playerhandzones[color] then
        -- determine if it's face up or face down before we log private or public
        ReplayLog.log("CARD_LEAVES_HAND", color,
          { guid = obj.guid,
            card_id = data.slug},
          hidden and "private" or "public")
      end
    end
  end
end

function onObjectLeaveContainer(container, leavingObject)
    local cardName      = (leavingObject.getName() or ""):lower()
    local containerName = (container.getName()     or ""):lower()

    if leavingObject.tag == "Card" then
      local data = parseGMNotes(leavingObject.getGMNotes())
      if data and data.type == "battlefield" then
        leavingObject.alt_view_angle = {0, 180, -90}
      elseif data and data.type=="rune" then
        ReplayLog.log("CHANNEL_RUNE", player_color,
          { guid = leavingObject.guid,
            card_id = data.slug},
          "public")
      elseif data and container.getName()=="main" then
        for _, color in ipairs({"Red", "Blue", "Green", "Purple"}) do
          if container == findPlayerDeckByName(color, "main") then
          ReplayLog.log("CARD_LEAVES_CONTAINER", color,
            { guid = leavingObject.guid,
              deck = container.getName(),
              card_id = data.slug},
            "private")
          end
        end
      end

    end

    if container ~= nil and container.tag == "Deck" then
      for _, color in ipairs({"Red", "Blue", "Green", "Purple"}) do
        local minBoundChampion, maxBoundChampion = getBoundsOfDeckZone (color, "champion")
        if isPointInBounds(container.getPosition(), minBoundChampion, maxBoundChampion) then
          if container and container.tag == "Card" or #container.GetObjects()<=1  then
            sendMarkerAway(color, chooseonemarkers)
          end
        end
      end
      Wait.frames(function()
        applyStackCounter(container)
      end, 1)
      local isFaceUp = container.getRotation().z<90
      if isFaceUp then
        local visibledeckentry = getVisibleDeckEntry(container)
        if visibledeckentry ~= nil then
          local slugoverride = toReducedSlug(visibledeckentry.name)
          inscriptCardRulesText(container, slugoverride)
        end
      end
    end
end

function getHomogeneousDeckCount(deck)
  if not deck or deck.tag ~= "Deck" then return nil end

  local objects = deck.getObjects()
  if not objects or #objects == 0 then return nil end

  local firstSlug = nil

  for _, entry in ipairs(objects) do
    local notes = entry.gm_notes or entry.GMNotes
    if not notes or notes == "" then return nil end

    local data = parseGMNotes(notes)
    if not data or not data.slug then return nil end

    if not firstSlug then
      firstSlug = data.slug
    elseif data.slug ~= firstSlug then
      return nil
    end
  end

  return #objects
end

function applyStackCounter(deck)
  if not deck or deck.isDestroyed() then return end
  local enc = Global.getVar("Encoder")
  if not enc then return end

  local count = getHomogeneousDeckCount(deck)

  if count then
    enc.call("APIencodeObject", { obj = deck })
    enc.call("APIobjEnableProp", {
      obj = deck,
      propID = "πCounter"
    })

    enc.call("APIobjSetValueData", {
      obj = deck,
      valueID = "picounter",
      data = { picounter = count }
    })

    enc.call("APIrebuildButtons", { obj = deck })
  else
    -- Ordinary mixed decks do not need Encoder state. Only clean up a counter
    -- if this deck was already encoded as a homogeneous stack.
    if enc.call("APIobjectExists", { obj = deck })
       and enc.call("APIobjIsPropEnabled", { obj = deck, propID = "πCounter" }) then
      enc.call("APIobjDisableProp", {
        obj = deck,
        propID = "πCounter"
      })
      enc.call("APIrebuildButtons", { obj = deck })
    end
  end
end


function onObjectEnterContainer(container, enteringObject)
  if not container or container.tag ~= "Deck" then return end
  Wait.frames(function()
    applyStackCounter(container)
  end, 1)
  if not enteringObject or enteringObject.tag ~= "Card" then return end
  removeRevealCardPhysics(enteringObject)

  -- NOTE - need to deal with combining two decks if the player puts new cards on their main deck
  -- NOTE - need to deal with the player sliding the card under if it's a single card
  -- NOTE - need to deal with combining two decks if the player puts new cards in the empty spot then puts their main deck back on top
end

local function resetCardIdFromNotesAndName(notes, name)
  local data = parseGMNotes(notes or "")
  if data and data.slug and data.slug ~= "" then return data.slug end
  if data and data.uuid and data.uuid ~= "" then return data.uuid end

  local fallback = to_slug(name or "")
  if fallback ~= "" then return fallback end
  return nil
end

local function bumpCardSet(out, id, count)
  if not id then return end
  local n = tonumber(count) or 0
  if n <= 0 then return end
  out[id] = (out[id] or 0) + n
end

local function accumulateCardSetFromObject(obj, out)
  if not obj then return end

  if obj.tag == "Deck" then
    for _, entry in ipairs(obj.getObjects() or {}) do
      local notes = entry.gm_notes or entry.GMNotes or ""
      local name = entry.nickname or entry.name or ""
      local id = resetCardIdFromNotesAndName(notes, name)
      bumpCardSet(out, id, 1)
    end
  elseif obj.tag == "Card" then
    local id = resetCardIdFromNotesAndName(obj.getGMNotes(), obj.getName())
    bumpCardSet(out, id, 1)
  end
end

local function accumulateCardSetFromZone(player_color, zone_name, out)
  local minBound, maxBound = getBoundsOfDeckZone(player_color, zone_name)
  if not minBound then return end

  for _, obj in ipairs(getAllObjects()) do
    if (obj.tag == "Deck" or obj.tag == "Card")
      and isPointInBounds(obj.getPosition(), minBound, maxBound)
    then
      accumulateCardSetFromObject(obj, out)
    end
  end
end

local function copyCardSet(src)
  local out = {}
  for id, count in pairs(src or {}) do
    local n = tonumber(count) or 0
    if n > 0 then
      out[id] = n
    end
  end
  return out
end

local function addCardSetInto(target, addition)
  for id, count in pairs(addition or {}) do
    local n = tonumber(count) or 0
    if n > 0 then
      target[id] = (target[id] or 0) + n
    end
  end
end

local function subtractCardSet(minuend, subtrahend)
  local out = {}
  for id, count in pairs(minuend or {}) do
    local remaining = (tonumber(count) or 0) - (subtrahend and (tonumber(subtrahend[id]) or 0) or 0)
    if remaining > 0 then
      out[id] = remaining
    end
  end
  return out
end

local function isCardSetEmpty(set)
  for _, _ in pairs(set or {}) do
    return false
  end
  return true
end

local function toSpawnCardsFromCardSet(set)
  local cards = {}
  local missing = {}

  for id, count in pairs(set or {}) do
    local n = tonumber(count) or 0
    if n > 0 then
      local card = getCardData(id, true)
      if card then
        card.quantity = n
        table.insert(cards, card)
      else
        table.insert(missing, id)
      end
    end
  end

  if #missing > 0 then
    print("Could not resolve " .. tostring(#missing) .. " cards for GG Go Next reset: " .. table.concat(missing, ", "))
  end

  return cards
end

function makeResetSnapshotForPlayer(player_color)
  local mainSet = {}
  local sideboardSet = {}
  local runeSet = {}
  local championSet = {}

  accumulateCardSetFromZone(player_color, "main", mainSet)
  accumulateCardSetFromZone(player_color, "sideboard", sideboardSet)
  accumulateCardSetFromZone(player_color, "rune", runeSet)
  accumulateCardSetFromZone(player_color, "champion", championSet)

  local mainPool = copyCardSet(mainSet)
  addCardSetInto(mainPool, sideboardSet)

  return {
    version = 1,
    main_pool = mainPool,
    original_sideboard = sideboardSet,
    rune = runeSet,
    champion = championSet
  }
end

function writeResetSnapshotToPlaymat(player_color)
  local playmat = getPlaymat(player_color)
  if not playmat then return false end
  playmat.setGMNotes(JSON.encode(makeResetSnapshotForPlayer(player_color)))
  return true
end

local function readResetSnapshotFromPlaymat(player_color)
  local playmat = getPlaymat(player_color)
  if not playmat then return nil end

  local notes = playmat.getGMNotes()
  if not notes or notes == "" then return nil end

  local ok, decoded = pcall(JSON.decode, notes)
  if not ok or type(decoded) ~= "table" then return nil end
  return decoded
end

function computeResetDecksFromSnapshot(player_color)
  local snapshot = readResetSnapshotFromPlaymat(player_color)
  if not snapshot then return nil end

  local liveSideboard = {}
  accumulateCardSetFromZone(player_color, "sideboard", liveSideboard)

  local sideboardReference = liveSideboard
  if isCardSetEmpty(sideboardReference) then
    sideboardReference = snapshot.original_sideboard or {}
  end

  local mainSet = subtractCardSet(snapshot.main_pool or {}, sideboardReference)

  return {
    main = toSpawnCardsFromCardSet(mainSet),
    rune = toSpawnCardsFromCardSet(snapshot.rune or {}),
    champion = toSpawnCardsFromCardSet(snapshot.champion or {})
  }
end

lastResetTimes = {
  Red = 0,
  Blue = 0,
  Green = 0,
  Purple = 0
}

rebounceProtectionTime = 60

function resetToGameStart(player, value, index)
    local player_color = player.color

    local now = os.time()
    if lastResetTimes[player_color] and now - lastResetTimes[player_color] > rebounceProtectionTime then
      sendAnalytics("GG Go Next", player)
      lastResetTimes[player_color] = now
    end

    local reset_decks = computeResetDecksFromSnapshot(player_color)
    if not reset_decks then
      broadcastToColor("No imported deck snapshot found. Import a deck first.", player_color, {1, 0, 0})
      return
    end

    resetPlayerScore(player, value, index)

    clearFieldAndHand(
      player,
      value,
      index,
      { legend = "skip", battlefield = "skip" },
      { preserveSideboard = true }
    )

    local championDeck = nil
    if #reset_decks["champion"] > 0 then
      championDeck = spawnDeck("champion", reset_decks["champion"], player, false)
    end
    if championDeck and championDeck.tag == "Deck" and #reset_decks["champion"] > 1 then
      placeChooseOneMarker(championDeck, player)
    else
      sendMarkerAway(player_color, chooseonemarkers)
    end

    local mainDeck = nil
    if #reset_decks["main"] > 0 then
      mainDeck = spawnDeck("main", reset_decks["main"], player, false)
      if mainDeck then
        placeNotShuffledMarker(mainDeck, player)
      end
    end

    local runeDeck = nil
    if #reset_decks["rune"] > 0 then
      runeDeck = spawnDeck("rune", reset_decks["rune"], player, false)
      if runeDeck and runeDeck.tag == "Deck" then
        runeDeck.randomize()
      end
    end

    performResetFlourish(player, mainDeck, "https://steamusercontent-a.akamaihd.net/ugc/15583394731495481827/DD36C15EBA6223D088BFD2782B9CC5747A9AF5C1/")
    performResetFlourish(player, runeDeck, "https://steamusercontent-a.akamaihd.net/ugc/10421432526134290630/67E6A533DC249862B62893D9D9612D85867DC67D/")

    resetPlayerRuneManagement(player_color)
end

function performResetFlourish(player, deck, sleeve_url)
    if not deck or deck.tag ~= "Deck" then return end

    local count = #deck.getObjects()
    if count < 3 then return end

    local center = deck.getPosition()
    local radius = 5
    local fixedCount = 12
    local angleStep = (2 * math.pi) / fixedCount

    local total = math.min(count, 30)
    local cardsToAnimate = total - 2
    local animDuration = 0.5
    local delayPerCard = animDuration / cardsToAnimate

    for i = 1, cardsToAnimate do
        local angle = angleStep * i
        local offset = Vector(math.cos(angle) * radius, 2, math.sin(angle) * radius)
        local delay = (i - 1) * delayPerCard

        Wait.time(function()
            local ghost = spawnObject({
                type = "Card",
                position = center + offset,
                rotation = {0, 0, 180},
                scale = {0.95, 0.95, 0.95},
                sound = false

            })

            if ghost then
                ghost.setCustomObject({
                  face = sleeve_url,
                  back = sleeve_url
                })

                ghost.setLock(true)
                ghost.setName("Flourish")
                ghost.setDescription("")
                ghost.setVar('noencode', true)

                Wait.time(function()
                    ghost.setPositionSmooth(center + Vector(0, 2 + i * 0.1, 0), false, true)
                end, 0.2)

                Wait.time(function()
                    if ghost then ghost.destruct() end
                end, 1.0)
            end
        end, delay)
    end
end

local function getObjectCardTypeForSkip(obj)
  if not obj then return nil end

  if obj.tag == "Card" then
    local data = parseGMNotes(obj.getGMNotes())
    return data and data.type
  end

  if obj.tag == "Deck" then
    local entries = obj.getObjects()
    if entries and #entries > 0 then
      local notes = entries[1].gm_notes or entries[1].GMNotes or ""
      local data = parseGMNotes(notes)
      return data and data.type
    end
  end

  return nil
end

function destroyEverythingInZone(zone, skiptypes, preservedGuids)
  if zone then
    for _, obj in ipairs(getAllObjects()) do
      if objectIsInZone(obj, zone) then
        local tag = obj.tag
        if (not preservedGuids or not preservedGuids[obj.guid])
          and (tag == "Card" or tag == "Dice" or tag == "Chip" or tag == "Token" or tag == "Deck" or tag == "GoPiece")
        then
          local type = getObjectCardTypeForSkip(obj)
          if (skiptypes and skiptypes[type]) then
            -- skip
          else
            obj.destroy()
          end
        end
      end
    end
  end
end

function clearFieldAndHand(player, value, index, skiptypes, options)
  local player_color = player.color
  local playmat = getObjectFromGUID(playmats[player_color])
  if not playmat then return end

  options = options or {}
  local preservedGuids = {}
  if options.preserveSideboard then
    local sideMin, sideMax = getBoundsOfDeckZone(player_color, "sideboard")
    if sideMin then
      for _, obj in ipairs(getAllObjects()) do
        if isPointInBounds(obj.getPosition(), sideMin, sideMax) then
          preservedGuids[obj.guid] = true
        end
      end
    end
  end

  local minBound, maxBound = getPlaymatBounds(player_color)
  destroyEverythingInBounds(player, minBound, maxBound, skiptypes, preservedGuids)

  destroyEverythingInZone(getObjectFromGUID(playerbattlefield1v1zonesWest[player_color]), skiptypes, preservedGuids)
  destroyEverythingInZone(getObjectFromGUID(playerbattlefield1v1zonesEast[player_color]), skiptypes, preservedGuids)
  destroyEverythingInZone(getObjectFromGUID(playerbattlefieldFFAZonesWest[player_color]), skiptypes, preservedGuids)
  destroyEverythingInZone(getObjectFromGUID(playerbattlefieldFFAZonesEast[player_color]), skiptypes, preservedGuids)
  destroyEverythingInZone(getObjectFromGUID(playerbattlefieldFFAZonesCenter[player_color]), skiptypes, preservedGuids)

  sendMarkerAway(player_color, notshuffledmarkers)
  sendMarkerAway(player_color, chooseonemarkers)

  -- destroy anything in *all* of their hand zones (hand 1 and hand 2)
  local p = Player[player_color]
  for handIdx = 1, p.getHandCount() do
    for _, obj in ipairs(p.getHandObjects(handIdx) or {}) do
      obj.destruct()
    end
  end
end

function resetPlayerScore(player, value, index)
  scorecounter = getObjectFromGUID(scorecounters[player.color])
  if scorecounter then
    scorecounter.call("reset_val", { })
  end
end

function getBoundsOfDeckZone (player_color, zoneName)
  local playmat = getObjectFromGUID(playmats[player_color])
  local localPos = getSnapPosition(playmat, zoneName)

  if playmat and localPos then

      local worldPos = playmat.positionToWorld(localPos)

      local halfSizeX = 2.0
      local halfSizeY = 2.0
      local halfSizeZ = 2.0

      local minBound = Vector(worldPos.x - halfSizeX, worldPos.y - halfSizeY, worldPos.z - halfSizeZ)
      local maxBound = Vector(worldPos.x + halfSizeX, worldPos.y + halfSizeY, worldPos.z + halfSizeZ)

      return minBound, maxBound

  end
end

function clearSideboardAndExtra(player, value, index)
  local additional_zones_to_clear = {
    "sideboard", "battlefield"
  }
  for _, zoneName in ipairs(additional_zones_to_clear) do
      local minBound, maxBound = getBoundsOfDeckZone( player.color, zoneName )
      if minBound then
        destroyEverythingInBounds(player, minBound, maxBound)
      end
  end
end

local function hasTag(obj, tag)
  for _, t in ipairs(obj.getTags()) do
    if t == tag then return true end
  end
  return false
end

function destroyEverythingInBounds(player, minBound, maxBound, skiptypes, preservedGuids)
  -- Iterate through all objects and delete only cards, dice, and tokens
  for _, obj in ipairs(getAllObjects()) do

      local pos = obj.getPosition()
      local tag = obj.tag
      local isStatusToken = hasTag(obj, "StatusToken")
      -- Check if the object is inside the playmat's area
      if isPointInBounds(pos, minBound, maxBound)
        and (not preservedGuids or not preservedGuids[obj.guid])
      then
          -- Delete only specific object types
          if isStatusToken or tag == "Card" or tag == "Dice" or tag == "Chip" or tag == "Infinite" or tag == "Token" or tag == "Deck" or tag == "GoPiece" then
            local type = getObjectCardTypeForSkip(obj)
            if (skiptypes and skiptypes[type]) then
              local playmat = getObjectFromGUID(playmats[player.color])
              if playmat and (tag == "Card" or tag == "Deck") then
                wakeUpOneObject(playmat, obj)
              end
            else
              obj.destroy()
            end
          end
      end
  end
end

function getPlaymatBounds(color)
  local mat    = getObjectFromGUID(playmats[color])
  local b, c   = mat.getBounds(), mat.getPosition()
  local hx, hy, hz = b.size.x/2, 50, b.size.z/2
  return Vector(c.x - hx, c.y - hy, c.z - hz), Vector(c.x + hx, c.y + hy, c.z + hz)
end

function wakeUpThingsInZone(zone, playmat)
  if zone and playmat then
    for _, obj in ipairs(zone.getObjects()) do
      if obj.tag == "Deck" then
        wakeUpOneObject(playmat, obj)
      elseif obj.tag == "Card" then
        local data = parseGMNotes(obj.getGMNotes())
        if data and data.type == "battlefield" then

        else
          wakeUpOneObject(playmat, obj)
        end
      end
    end
  end
end

function endTurnProcedure(player, value, index)
    -- make sure Turns is on
    Turns.enable = true

    -- advance to next player in turn order
    local nextColor = Turns.getNextTurnColor()
    if nextColor then
        Turns.turn_color = nextColor
    end
end

function beginNewTurnProcedure(player, value, index)
  local runezone = getObjectFromGUID(playerrunezones[player.color])
  local playmat = getObjectFromGUID(playmats[player.color])
  if isFourPlayerMode() then
    local battlefieldzonewest = getObjectFromGUID(playerbattlefieldFFAZonesWest[player.color])
    wakeUpThingsInZone(battlefieldzonewest, playmat)
    local battlefieldzoneeast = getObjectFromGUID(playerbattlefieldFFAZonesEast[player.color])
    wakeUpThingsInZone(battlefieldzoneeast, playmat)
    local battlefieldzonecenter = getObjectFromGUID(playerbattlefieldFFAZonesCenter[player.color])
    wakeUpThingsInZone(battlefieldzonecenter, playmat)
  else
    local battlefieldzone = getObjectFromGUID(playerbattlefield1v1zonesWest[player.color])
    wakeUpThingsInZone(battlefieldzone, playmat)
    local battlefieldzone = getObjectFromGUID(playerbattlefield1v1zonesEast[player.color])
    wakeUpThingsInZone(battlefieldzone, playmat)
  end
  local lastrotatingobject = wakeUpEverythingOnPlaymat(player, value, index)

  local runeCard = nil
  local runeCard2 = nil
  local runeCard3 = nil

  -- Detect if this is the player's first turn (rune zone has exactly 1 object, the Rune Deck bag/deck)
  local isplayersfirstturn = runezone and #runezone.getObjects() == 1

  local num_other_players = 0
  local num_other_with_runes = 0

  if isplayersfirstturn then
    for _, color in ipairs({"Red", "Blue", "Green", "Purple"}) do
      if color ~= player.color then
        local mainDeck = findPlayerDeckByName(color, "main")
        if mainDeck or Player[color].seated then
          num_other_players = num_other_players + 1
        end
        local rz = getObjectFromGUID(playerrunezones[color])
        if rz then

          local has_rune_card = false
          for _, obj in ipairs(rz.getObjects()) do
            if obj.tag == "Card" then
              has_rune_card = true
              break
            end
          end
          if has_rune_card then
            num_other_with_runes = num_other_with_runes + 1
          end
        end
      end
    end
  end

  Wait.condition(
    function()

      -- Draw a card unless this is the first player's first turn in a multiplayer game
      -- (skip draw only for the very first player overall)
      if not isFourPlayerMode() or not (isplayersfirstturn and num_other_with_runes == 0) then
        drawOneCard(player, value, index)
      end

      runeCard = channelOneRune(player, value, index, false)
      if not runeCard then return end

      Wait.condition(
        function()
          --repositionAllRunesInZone(player.color)
          runeCard2 = channelOneRune(player, value, index, true)

          Wait.condition(
            function()
              repositionAllRunesInZone(player.color)

              -- Channel a third rune if this is the last player's first turn
              -- (all other existing players have already channeled runes)
              if isplayersfirstturn and num_other_with_runes == num_other_players and num_other_players > 0 then
                runeCard3 = channelOneRune(player, value, index, true)
                Wait.condition(
                  function()
                    repositionAllRunesInZone(player.color)
                  end,
                  function()
                    return runeCard3 == nil or not runeCard3.isSmoothMoving()
                  end
                )
              end
            end,
            function()
              return runeCard2 == nil or not runeCard2.isSmoothMoving()
            end
          )
        end,
        function()
          return runeCard == nil or not runeCard.isSmoothMoving()
        end
      )
    end,
    function()
      return lastrotatingobject == nil or not lastrotatingobject.isSmoothMoving()
    end
  )
end

function drawOneCard(player, value, index)
    player_color = player.color
    local mainDeck = findPlayerDeckByName(player_color, "main")
    if not mainDeck then
        broadcastToColor("No Main Deck found!", player_color, {1,0,0})
        return
    end

    local deckObjs = mainDeck.getObjects()
    if #deckObjs == 0 then
        broadcastToColor("Main Deck empty!", player_color, {1,0,0})
        return
    end
    mainDeck.deal(1, player.color, 1)
end

function channelOneRune(player, value, index, offset)
    local player_color = player.color
    local targetposition = getObjectFromGUID(playerrunezones[player_color]).getPosition()
    local targetrotation = getObjectFromGUID(playerrunezones[player_color]).getRotation()
    targetrotation.y=180-targetrotation.y
    if (offset) then
      targetposition.x = targetposition.x + 4
    else
      targetposition.x = targetposition.x - 4
    end

    local runeDeck = findPlayerDeckByName(player_color, "rune")
    cardTaken = nil

    if runeDeck then
      if runeDeck.tag == "Deck" then

        if not runeDeck then
            broadcastToColor("No Rune Deck found!", player_color, {1,0,0})
            return cardTaken
        end

        local deckObjs = runeDeck.getObjects()
        if #deckObjs == 0 then
            broadcastToColor("Rune Deck empty!", player_color, {1,0,0})
            return cardTaken
        end

        cardTaken = runeDeck.takeObject({
            index = 0,  -- Top card
            position = targetposition,
            flip = true
        })
        return cardTaken
      elseif runeDeck.tag == "Card" then
        runeDeck.setPositionSmooth(targetposition, false, true)
        runeDeck.setRotationSmooth(targetrotation, false, true)
        cardTaken = runeDeck
      end
    end
    return cardTaken
end

function wakeUpOneObject(playmat, obj)
  local rot = obj.getRotation()
  local isFaceDown = rot.z > 90 and rot.z < 270

  local newRot = {
      x = playmat.getRotation().x,
      y = playmat.getRotation().y,
      z = isFaceDown and 180 or 0
  }

  local delta = math.abs(obj.getRotation().y-newRot.y)
  obj.setRotationSmooth(newRot)
  return (delta>45)
end

function wakeUpEverythingOnPlaymat(player, value, index)
    local playmat = getObjectFromGUID(playmats[player.color])
    if not playmat then return end

    local minBound, maxBound = getPlaymatBounds (player.color)
    local lastrotatingobject = nil

    for _, obj in ipairs(getAllObjects()) do
        if obj.tag == "Card" or obj.tag == "Deck" then
            local pos = obj.getPosition()

            if isPointInBounds(pos, minBound, maxBound) then
              local moving = wakeUpOneObject(playmat, obj)
              if moving then
                lastrotatingobject = obj
              end
            end
        end
    end
    return lastrotatingobject
end

function isPointInBounds(point, minBound, maxBound)

  return point.x >= minBound.x and point.x <= maxBound.x and
     point.y >= minBound.y and point.y <= maxBound.y and
     point.z >= minBound.z and point.z <= maxBound.z
end

function wakeUpEverythingInBounds(minBound, maxBound, relativeObject)

end



-- Helper: split any Deck in the zone into single cards, laid out in a line
function splitDecksInZone(zone)
    local pos = zone.getPosition()
    for _, obj in ipairs(zone.getObjects()) do
        if obj.tag == "Deck" then
            local contents = obj.getObjects() or {}
            local n        = #contents
            if n > 0 then
                local spacing = 0.6                       -- distance between cards
                local startX  = pos.x - spacing*(n-1)/2  -- center the line
                for i = 1, n do
                    local x = startX + (i-1)*spacing
                    obj.takeObject({
                        index    = 1,
                        position = { 4*x, pos.y + 2, pos.z+0.5 },
                        smooth   = false
                    })
                end
            end
            obj.destruct()
        end
    end
end

function reserveAndReorganizeMemory(player, value, index)
    -- 1) get the memory zone
    local memZone = getObjectFromGUID(playerrunezones[player.color])
    if not memZone then
        log("Memory Zone for " .. player.color .. " is nil.")
        return
    end

    -- 2) split any decks into cards
    splitDecksInZone(memZone)

    -- 3) wait a moment for those new cards to appear
    Wait.time(function()
        local memPos = memZone.getPosition()

        -- 4) gather all cards now in memory
        local memoryCards = {}
        for _, o in ipairs(memZone.getObjects()) do
            if o.tag == "Card" then
                table.insert(memoryCards, o)
            end
        end
        local memCount = #memoryCards

        -- 5) find face-down cards in hand
        local handZone = getObjectFromGUID(playerhandzones[player.color])
        if not handZone then
            log("Hand Zone for " .. player.color .. " is nil.")
            return
        end
        local cardsToMove = {}
        for _, c in ipairs(handZone.getObjects() or {}) do
            if c.tag == "Card" and math.abs(c.getRotation().z) > 90 then
                table.insert(cardsToMove, c)
            end
        end
        local handCount = #cardsToMove

        -- 6) compute total and reorganize existing memory
        local totalCount = memCount + handCount
        reorganizeMemoryForTotal(memoryCards, memPos, totalCount)

        -- 7) if no new cards, we’re done
        if handCount == 0 then
            return
        end

        -- 8) otherwise wait a bit more, then move the new cards in place
        Wait.time(function()
            for i, card in ipairs(cardsToMove) do
                local offset   = memCount + (i - 1)
                local finalPos = getMemoryPosition(memPos, offset, totalCount)

                -- quick mid-air reposition
                local cp = card.getPosition()
                card.setPosition({
                    x = (cp.x + finalPos.x) / 2,
                    y = (cp.y + finalPos.y + 40) / 2,
                    z = (cp.z + finalPos.z) / 2,
                })
                card.setPositionSmooth(finalPos)
            end
        end, 0.5)

    end, 0.2)
end


-------------------------------------------------------------------------------
-- Helper: Reorganize existing memory cards for a future total
-------------------------------------------------------------------------------
function reorganizeMemoryForTotal(cardsInMemory, memPos, futureTotal)
    if #cardsInMemory == 0 then return end

    local spacingSign = (memPos.z < 0) and 1 or -1

    table.sort(cardsInMemory, function(a, b)
      return a.getPosition().x*spacingSign < b.getPosition().x*spacingSign
    end)

    local baseCount = 7
    local baseSpacing = 3.2
    local ySpacing = 0.05
    local maxWidth = (baseCount - 1) * baseSpacing


    local effectiveSpacing
    if futureTotal <= baseCount then
        effectiveSpacing = baseSpacing * spacingSign
    else
        effectiveSpacing = (maxWidth / (futureTotal - 1)) * spacingSign
    end

    -- same centered layout logic
    local startOffset = (futureTotal - 1) / 2
    local initial = memPos.x - startOffset * effectiveSpacing
    local yPos = memPos.y + 1
    local zPos = memPos.z

    for i, card in ipairs(cardsInMemory) do
        local offset = (i - 1)
        local finalPos = {
            x = initial + offset * effectiveSpacing,
            y = yPos + offset * ySpacing,
            z = zPos
        }
        card.setPositionSmooth(finalPos)
    end
end

-------------------------------------------------------------------------------
-- Helper: Calculate final position for a new card offset
-------------------------------------------------------------------------------
function getMemoryPosition(memPos, offset, futureTotal)
    local baseCount = 7
    local baseSpacing = 3.2
    local maxWidth = (baseCount - 1) * baseSpacing
    local spacingSign = (memPos.z < 0) and 1 or -1

    local effectiveSpacing
    if futureTotal <= baseCount then
        effectiveSpacing = baseSpacing * spacingSign
    else
        effectiveSpacing = (maxWidth / (futureTotal - 1)) * spacingSign
    end

    local startOffset = (futureTotal - 1) / 2
    local initialX = memPos.x - startOffset * effectiveSpacing
    return {
        x = initialX + offset * effectiveSpacing,
        y = memPos.y + 2,
        z = memPos.z
    }
end


function recollectMemory(player, value, index)

  local memoryGuid = playerrunezones[player.color]
  local memoryZone = getObjectFromGUID(memoryGuid)

  if memoryZone == nil then log("Memory Zone for player " .. player.color ..  " is nil.") return end


  if (memoryZone.getObjects()) ~= nil then
    for _,item in ipairs(memoryZone.getObjects()) do
      if item.tag == "Card" then
        item.deal(1,player.color)
      elseif item.tag == "Deck" then
        item.deal(99, player.color)
      end
    end
  end

end

-- Wait until the object is stable, optionally switch to newState, then call thenFn (if provided).
function waitToSwitchState(obj, newState, thenFn)
  if not obj or obj.isDestroyed() then return end

  local function stable()
    return obj and not obj.isDestroyed()
       and not obj.isSmoothMoving()
       and not obj.spawning
  end

  local function afterSettled()
    if thenFn then thenFn() end
  end

  local cur = obj.getStateId()
  if cur == newState then
    -- Already in desired state; just wait for stability
    Wait.condition(afterSettled, stable)
    return
  end

  if cur ~= -1 then
    -- Switch state, then wait for it to finish
    obj.setState(newState)
    Wait.condition(afterSettled, function()
      return stable() and obj.getStateId() == newState
    end)
  else
    -- No alt states; just wait for stability and continue
    Wait.condition(afterSettled, stable)
  end
end


function getLastStateIndex(obj)
  local states = obj.getStates()
  if states ~= nil then
    return #states+1
  end
  return 1
end

cachedCardJson = {}
allowPullFromIndex = true

local function getVisibleDeckEntry(deck)
  local list = deck.getObjects() or {}
  if #list == 0 then return nil end

  local pick, maxIndex = list[1], (list[1].index or -1)
  for _, e in ipairs(list) do
    local idx = e.index or -1
    if idx > maxIndex then
      pick, maxIndex = e, idx
    end
  end
  return pick or list[#list]
end

local function subjectCardName(obj)
  if not obj then return nil end
  if obj.tag == "Card" then
    return obj.getName()
  elseif obj.tag == "Deck" then
    local entry = getVisibleDeckEntry(obj)
    if entry then
      -- entry.nickname is usually the printed title; fall back to name
      return entry.nickname or entry.name
    end
  end
  return nil
end

local function subjectCardName(obj)
  local name = obj.getName() or ""
  local front, back = name:match("^%s*(.-)%s*/%s*(.-)%s*$")
  if not front then
    return name -- single-sided (or already a clean name)
  end
  -- In your table: z ~ 0 => face-down, z ~ 180 => face-up
  local isFaceDown = (math.abs(obj.getRotation().z) > 90)
  return isFaceDown and back or front
end

function inscriptCardRulesText(obj, slugoverride)
end

-- Rune color map (from your card library)
local colorOrder = {}  -- Auto-filled on first drop
local pilePositions = {
    color1_untapped = {x = -8.8, y = 0.2, z = 1.25},
    color1_tapped   = {x = -2.9, y = 0.2, z = 1.25},
    color2_untapped = {x =  2.9, y = 0.2, z = 1.25},
    color2_tapped   = {x =  8.8, y = 0.2, z = 1.25}
}

function onObjectDrop(player_color, obj)
  if not obj then return end
  removeRevealCardPhysics(obj)

  -- Ignore UI
  if obj.getName() == "Quick Actions Panel" then return end

  local pos = obj.getPosition()

  if obj.tag == "Card" or obj.tag == "Deck" then
    local data = parseGMNotes(obj.getGMNotes())
    local runezone = playerrunezones[player_color]

    if data and data.type == "rune" and runezone
       and objectIsInZone(obj, getObjectFromGUID(runezone)) then
      repositionAllRunesInZone(player_color)
      return
    end

    for _, o in ipairs(getAllObjects()) do
      if o.getName() == "Quick Actions Panel" and o.tag == "Card" then
        local target = o.positionToWorld({-2.7,0,0})
        target.y, pos.y = 0, 0
        if (pos - target):magnitude() < 3.3 then
          handleBottomDeck(obj, player_color)
          return
        end
      end
    end
  end

  ------------------------------------------------------------------
  -- Auto-rename decks dropped in main deck area
  ------------------------------------------------------------------
  if obj.tag == "Deck" then
    local minB, maxB = getBoundsOfDeckZone(player_color, "main")
    if minB then
      local pos = obj.getPosition()
      if isPointInBounds(pos, minB, maxB) then
        local name = obj.getName()
        if not name:lower():find("main") then
          obj.setName(name .. "main")
        end
        cacheDeckGuid(player_color, "main", obj)
      end
    end
    return
  end

  -- CARD ONLY FROM HERE
  if obj.tag ~= "Card" then return end

  local data = parseGMNotes(obj.getGMNotes())
  if not data then return end

  local hidden = isCardFaceDown(obj)
  local guid   = obj.guid


--------------------------------------------------
  -- DECKS (snap-based, intent-driven)
  --------------------------------------------------
  local playmat = getPlaymat(player_color)
  if not playmat then return end
  local flatpos = vector(pos.x, 0, pos.z)

  for _, target_deck in ipairs({"main","rune","trash"}) do
    local world = playmat.positionToWorld(getSnapPosition(playmat, target_deck))
    world = vector(world[1], 0, world[3])
    if (flatpos - world):magnitude() < 1.5 then
      ReplayLog.log("CARD_ENTER_DECK", player_color,
        { guid = guid, card_id = hidden, deck=target_deck and nil or data.slug },
        hidden and "private" or "public")
      return
    end
  end
  --------------------------------------------------
  -- BASE (bounds-based, per player color)
  --------------------------------------------------
  playerbase = getObjectFromGUID(playerbases[player_color])
  if playerbase and objectIsInZone(obj, playerbase) then
    ReplayLog.log("CARD_DROPPED_BASE", player_color,
      { guid = guid, card_id = data.slug },
      hidden and "private" or "public")
    return
  end

  local hits = Physics.cast({
    origin       = pos + vector(0,3,0),
    direction    = {0,-1,0},
    max_distance = 5,
    type         = 1, -- ray
  })

  local battlefield_location = nil
  local battlefield_list = isFourPlayerMode() and battlefieldsFFA or battlefields1v1

  for _, hit in pairs(hits) do
    local hitObj = hit.hit_object
    if hitObj and hitObj.tag == "Tile" then
      for location, bf_guid in pairs(battlefield_list) do
        if bf_guid == hitObj.guid then
          battlefield_location = location
        end
      end
    end
  end

  if battlefield_location then
    ReplayLog.log("CARD_DROPPED_BATTLEFIELD", player_color,
      { guid = guid, card_id = data.slug, location = battlefield_location },
      hidden and "private" or "public")
    return
  end


end




function onObjectEnterZone(zone, obj)
  if not obj or obj.tag ~= "Card" then return end

  local data = parseGMNotes(obj.getGMNotes())
  if not data then return end

  local hidden = isCardFaceDown(obj)



  local colors_to_iterate = isFourPlayerMode() and {"Red", "Blue", "Green", "Purple"} or {"Red", "Blue"}

  for _, color in ipairs(colors_to_iterate) do
    if zone.guid == playerhandzones[color] then
      ReplayLog.log("CARD_ENTERS_HAND", color,
        { guid = obj.guid, card_id = data.slug, hidden = hidden },
        "private")
    elseif zone.guid == playerglimpsezones[color] then
      ReplayLog.log("CARD_ENTERS_PEEK", color,
        { guid = obj.guid, card_id = data.slug },
        "private")
    end
  end
end

function onAdjustScoreRemote(params)
  onAdjustScore(params.player_color, params.new_score)
end

function onAdjustScore(player_color, new_score)
  ReplayLog.log("ADJUST_SCORE", player_color,
    { new_score = new_score },
    "public")
end

function onAdjustMightRemote(params)
  onAdjustMight(params.obj, params.total_might)
end

function onAdjustMight(obj, total_might)
  local data = parseGMNotes(obj.getGMNotes())
  ReplayLog.log("ADJUST_MIGHT", player_color,
    { guid = obj.guid, card_id = data.slug, total_might=total_might,
      tapped=isTapped },
    "public")
end

function onEquipGearRemote(params)
  onEquipGear(params.unit_object, params.gear_object, params.player_color)
end

function onEquipGear(unit_object, gear_object, player_color)
  local unit_data = parseGMNotes(unit_object.getGMNotes())
  local gear_data = parseGMNotes(gear_object.getGMNotes())
  ReplayLog.log("GEAR_EQUIPPED", player_color,
    { unit_guid = unit_object.guid, gear_guid = gear_object.guid,
      unit_card_id = unit_data.slug, gear_card_id = gear_data.slug,
      tapped=isTapped },
    "public")
end

function onObjectRotate(rotated_object, spin, flip, player_color, old_spin, old_flip)
    if rotated_object.tag ~= "Card" or rotated_object.getName() == "Quick Actions Panel"  then return end

    local data = parseGMNotes(rotated_object.getGMNotes())

    local isHidden = flip==180
    local isTapped = not ((old_spin > 45) and math.abs(old_spin - 180) > 45)

    if(flip~=old_flip)then
      if(isHidden)then
        ReplayLog.log("CARD_FLIPPED_DOWN", player_color,
          { guid = rotated_object.guid, card_id = data.slug, hidden = isHidden },
          "public")
      else
        ReplayLog.log("CARD_FLIPPED_UP", player_color,
          { guid = rotated_object.guid, card_id = data.slug, hidden = isHidden },
          "public")
      end
    end
    if(spin~=old_spin)then
      ReplayLog.log("CARD_ROTATED", player_color,
        { guid = rotated_object.guid, card_id = data.slug, tapped=isTapped },
        isHidden and "private" or "public")
    end

    local type = data and data.type
    if type ~= "rune" then return end

    local fieldGUID    = playerbases[player_color]
    local runezoneGUID = playerrunezones[player_color]
    if not fieldGUID or not runezoneGUID then return end
    if not objectIsInZone(rotated_object, getObjectFromGUID(runezoneGUID)) then return end

    -- tell the repositioner which rune changed, and what its intended state is
    repositionAllRunesInZone(player_color, rotated_object, isTapped)
end

-- 0 / 180 / 360 = UNTAPPED
-- 90 / 270      = TAPPED
-- ±45° threshold around each
function isRotationTapped(rotY, debugLabel)
    if (rotY > 45 and rotY < 135) or (rotY > 225 and rotY < 315) then
      return true
    end
    return false
end

local RUNE_COUNT_COLORS = {
  fury  = { text = "#E26A6A", outline = "#9C3E3E" }, -- soft crimson
  mind  = { text = "#6A8FE2", outline = "#3E5A9C" }, -- muted sapphire
  calm  = { text = "#6FCF9B", outline = "#3E8A63" }, -- gentle jade
  body  = { text = "#E2A36A", outline = "#9C6A3E" }, -- warm amber
  order = { text = "#E2D26A", outline = "#9C8F3E" }, -- pale gold
  chaos = { text = "#B58AE6", outline = "#6E4A9C" }, -- soft violet
}

local RUNE_PILE_ORDER = {
  "color1_untapped","color1_tapped",
  "color2_untapped","color2_tapped",
}

-- tappedRune: the rune that was just rotated (may be nil)
-- tappedState: boolean, true=tapped, false=untapped (only relevant if tappedRune is non-nil)
function repositionAllRunesInZone(player_color, tappedRune, tappedState)
    local runeZone = getObjectFromGUID(playerrunezones[player_color])
    if not runeZone then return end

    local allObjects = runeZone.getObjects()

    -- If cached rune deck points at a rune card currently in the zone, clear cache.
    -- This prevents recycling logic from treating a face-up single rune as the rune deck.
    local cachedRuneGuid = nil
    if deck_guid_cache[player_color] then
      cachedRuneGuid = deck_guid_cache[player_color]["rune"]
    end
    if cachedRuneGuid then
      for _, obj in ipairs(allObjects) do
        if obj.tag == "Card" and obj.getGUID and obj.getGUID() == cachedRuneGuid then
          local data = parseGMNotes(obj.getGMNotes())
          if data and data.type == "rune" then
            cacheDeckGuid(player_color, "rune", nil)
            break
          end
        end
      end
    end

    -- For preserving pile order
    if not runePileOrder[player_color] then runePileOrder[player_color] = {} end
    local pileMap = runePileOrder[player_color]
    playerRunesByPile[player_color] = {}
    local runesByPile = playerRunesByPile[player_color]


    if (#allObjects<3) then -- just the playmat and one rune, so let's reset the colors
      resetPlayerRuneManagement(player_color)
    end

    -- Categorize runes
    for _, obj in ipairs(allObjects) do
        if obj.tag == "Card" then
            local data = parseGMNotes(obj.getGMNotes())
            if data and data.type == "rune" then
                local color_identity = data.color_identity
                local color = normalizeRuneColor(color_identity)
                local colorIdx = getColorIndex(player_color, color)
                if colorIdx > 2 then
                  colorIdx = 2
                end
                local isTapped
                if tappedRune and obj == tappedRune then
                    -- override: trust the state from onObjectRotate
                    isTapped = tappedState and true or false
                else
                    -- fallback: infer from rotation
                    local rotY = obj.getRotation().y
                    isTapped = isRotationTapped(rotY, "rune "..obj.getName())
                end

                local pileKey = "color" .. colorIdx .. (isTapped and "_tapped" or "_untapped")
                runesByPile[pileKey] = runesByPile[pileKey] or {}
                pileMap[pileKey] = pileMap[pileKey] or {}

                -- Update order tracking: if new rune not in list, add it at the end
                local guid = obj.getGUID()
                local found = false
                for _, g in ipairs(pileMap[pileKey]) do
                    if g == guid then found = true break end
                end
                if not found then
                    table.insert(pileMap[pileKey], guid)
                end

                -- Store object reference
                runesByPile[pileKey][guid] = obj
            end
        end
    end

    local zonePos = runeZone.getPosition()
    local zoneRot = runeZone.getRotation()

    local rotationIsFlipped = zoneRot.y>90 and zoneRot.y<270

    local rotationMultiplier = rotationIsFlipped and -1 or 1

    local baseY       = 1.00
    local fanStepX    = -0.75 * rotationMultiplier  -- how much to fan along X
    local fanStepZ    = 0.4 * rotationMultiplier  -- how much to fan along Z
    local heightStep  = 0.08   -- how much higher each step on the positive side

    local runeCounts = {}

    for pileKey, runeDict in pairs(runesByPile) do
    local posOffset = pilePositions[pileKey]
    if posOffset then
        local orderedGUIDs = pileMap[pileKey] or {}
        local runes = {}
        -- Build rune list in proper order, remove invalid GUIDs
        local validGUIDs = {}
        for _, guid in ipairs(orderedGUIDs) do
            local rune = runeDict[guid]
            if rune then
                table.insert(runes, rune)
                table.insert(validGUIDs, guid)  -- still valid
            end
        end
        pileMap[pileKey] = validGUIDs  -- cleanup dead refs

        -- ensure tappedRune goes last
        if tappedRune then
            for i, r in ipairs(runes) do
                if r == tappedRune then
                    table.remove(runes, i)
                    table.insert(runes, r)
                    break
                end
            end
        end

        updateRuneRecycleButtons(player_color, runes)

        local baseX = zonePos.x + posOffset.x * rotationMultiplier
        local baseZ = zonePos.z + posOffset.z * rotationMultiplier

        local n = #runes
        local center = (n + 1) / 2
        local pileIsTapped = (pileKey:match("_tapped") ~= nil)

        for i, rune in ipairs(runes) do
            local idxOffset = (i - center)

            local finalPos = {
                x = baseX + idxOffset * fanStepX,
                y = baseY + i * heightStep,
                z = baseZ + idxOffset * fanStepZ
            }

            rune.setPositionSmooth(finalPos, false, true)

            local yaw = zoneRot.y + (pileIsTapped and 270 or 180)

            rune.setRotation(Vector(zoneRot.x, yaw, zoneRot.z))
        end
    end

    inscriptRuneCounts(player_color)

  end
end

function inscriptRuneCounts(player_color)
    local runeCounts = {}
    local runesByPile = playerRunesByPile[player_color] or {}

    -- compute total runes across all piles
    local totalRunes = 0
    for _, pile in pairs(runesByPile) do
        for _ in pairs(pile) do
            totalRunes = totalRunes + 1
        end
    end

    for _, pileKey in ipairs(RUNE_PILE_ORDER) do
        local colorIdx  = tonumber(pileKey:match("color(%d+)"))
        local colorName = getPlayerRuneColors(player_color)[colorIdx]
        local palette   = RUNE_COUNT_COLORS[colorName]

        local count = 0
        if runesByPile[pileKey] then
            for _ in pairs(runesByPile[pileKey]) do
                count = count + 1
            end
        end

        table.insert(runeCounts, {
            count         = ((count > 0)and(totalRunes > 4)) and count or " ",  -- ← blank instead of 0
            text_color    = palette and palette.text or "#FFFFFF",
            outline_color = palette and palette.outline or "#FFFFFF",
        })
    end

    local playmat = getPlaymat(player_color)
    playmat.call("InscriptRuneCountsRemote", {
        runeCounts = runeCounts,
    })
end

-- Helper: Normalize rune color
function normalizeRuneColor(color_identity)
    if not color_identity then return "unknown" end
    return color_identity:lower():match("^%s*([^,%s]+)") or "unknown"
end

runeColorOrder = {}

runePileOrder = {}

runePileCounts = {}
playerRunesByPile = {}

function getPlayerRuneColors(player_color)
    if not runeColorOrder[player_color] then
        runeColorOrder[player_color] = {}
    end
    return runeColorOrder[player_color]
end

function resetPlayerRuneManagement(player_color)
    runeColorOrder[player_color] = {}
    runePileOrder[player_color] = {}
    runePileCounts[player_color] = {}
    playerRunesByPile[player_color] = {}
    inscriptRuneCounts(player_color)
end

function getColorIndex(player_color, color)
    local playerColors = getPlayerRuneColors(player_color)
    for i, c in ipairs(playerColors) do
        if c == color then return i end
    end
    -- Auto-assign
    table.insert(playerColors, color)
    return #playerColors
end

local function getDeckTypeFromTopCard(deck)
    local objects = deck.getObjects()
    if not objects or #objects == 0 then
        return "main"
    end

    -- Top card = last entry
    local topCard = objects[1]
    local data = parseGMNotes(topCard.gm_notes)

    if data and data.type == "rune" then
        return "rune"
    end

    return "main"
end

function handleBottomDeckRemote(packet)
  handleBottomDeck(packet[1], packet[2])
end

function isFaceDown(obj)
  local rot = obj.getRotation()
  local isFaceDown = rot.z > 90 and rot.z < 270
  return isFaceDown
end

function handleBottomDeck(droppedObject, player_color)
    repositionAllRunesInZone(player_color)
    local deck_name = "main"

    if droppedObject.tag == "Deck" then
        deck_name = getDeckTypeFromTopCard(droppedObject)
        for _, card in ipairs(droppedObject.getObjects()) do
          local data = parseGMNotes(card.gm_notes)
          if data then
            ReplayLog.log("CARD_RECYCLE", player_color,
              { guid = card.guid, card_id = data.slug },
              "public")

            if data.type == "rune" then
              deck_name = "rune"
            end
          end
        end
    else
        local data = parseGMNotes(droppedObject.getGMNotes())
        if data then
          ReplayLog.log("CARD_RECYCLE", player_color,
            { guid = droppedObject.guid,
              card_id = data.slug},
            "public")
          if data.type == "rune" then
            deck_name = "rune"
          end
        end
    end
    local deck = findPlayerDeckByName(player_color, deck_name)
    -- If lookup resolves to the same object being recycled, treat as no deck present.
    -- This can happen with single runes in big-mat mode and causes self-jitter.
    if deck and droppedObject and deck.getGUID and droppedObject.getGUID and deck.getGUID() == droppedObject.getGUID() then
        deck = nil
    end
    local recycled_position = nil
    if deck then
        recycled_position = deck.getPosition()
    else
        recycled_position = findPlayerZoneLocationByName(player_color, deck_name)
        broadcastToColor("Cannot find your ".. deck_name .." deck - starting a new one!", player_color, {.8,.8,.8})
    end



    local targetRotation = nil
    if deck then
        targetRotation = deck.getRotation()
    else
        targetRotation = getPlaymat(player_color).getRotation()
        targetRotation.z = 180
    end

    local liftedPos = Vector(recycled_position.x, 4, recycled_position.z)
    local lowerPos = Vector(recycled_position.x, 3, recycled_position.z)

    if deck then
      -- Step 1: Lock and Lift the deck
      deck.setLock(true)
      --deck.interactable=false
      deck.setPositionSmooth(liftedPos, false, true)
    end

    local nm = droppedObject.getName()

    Wait.time(function()
        if droppedObject and droppedObject.tag == "Deck" then
          droppedObject.randomize()
        end
        droppedObject.setRotationSmooth(targetRotation, false, true)
        droppedObject.setPositionSmooth(Vector(recycled_position.x, 2, recycled_position.z), false, true)

        Wait.condition(function()
            Wait.time(function()
              if deck then
                  -- Step 3: Move deck back down
                  deck.setLock(false)
                  deck.setPositionSmooth(recycled_position, true, true)

                  -- Step 4: After short delay, unlock the deck
                  Wait.condition(function()
                      Wait.condition(function()
                          local newDeck = findPlayerDeckByName(player_color, "main")
                          if newDeck then
                              local name = newDeck.getName()
                              if not name:lower():find("main") then
                                  newDeck.setName(name .. "main")
                              end
                              cacheDeckGuid(player_color, "main", newDeck)
                          end
                      end, function () return not(droppedObject and deck)end)
                  end, function () return not deck.isSmoothMoving() end)
              end
            end, 0.5)
        end, function () return not (droppedObject and droppedObject.isSmoothMoving()) end)
    end, 0.1)
end



local recycleXmlUI = [[
<Panel
    id="recycleRunePanel"
    position="100 -150 -100"
    width="120"
    height="120"
    scale="0.45 0.45 0.45"
    rotation="180 180 0"
>
    <!-- Visible recycle icon -->
    <Image
        image="]] .. "https://steamusercontent-a.akamaihd.net/ugc/15915881332567971029/2E5286DB61D68505EB444F1574CE9B84A4EF7370/" .. [["
        preserveAspect="true"
        color="white"
    />
</Panel>
]]

local RUNE_COLORS = {
  ["Fury Rune"]  = {1.00, 0.42, 0.42}, -- soft crimson
  ["Mind Rune"]  = {0.42, 0.56, 0.89}, -- muted sapphire
  ["Calm Rune"]  = {0.44, 0.81, 0.61}, -- gentle jade
  ["Body Rune"]  = {0.89, 0.64, 0.42}, -- warm amber
  ["Order Rune"] = {0.89, 0.82, 0.42}, -- pale gold
  ["Chaos Rune"] = {0.71, 0.54, 0.90}, -- soft violet
}

function onRecycleRuneClicked(clicked_rune, player_color, alt_click)
  if alt_click or not clicked_rune then return end
  broadcastToAll(player_color .. " recycled ".. clicked_rune.getName(), RUNE_COLORS[clicked_rune.getName()])
  handleBottomDeck(clicked_rune, player_color)

  -- Rebuild piles AFTER the move settles
  Wait.time(function()
      repositionAllRunesInZone(player_color)
  end, 0.3)
end

function updateRuneRecycleButtons(player_color, runesInOrder)
    -- Clear buttons on all runes in this pile
    for _, rune in ipairs(runesInOrder) do
        rune.clearButtons()
        rune.UI.setXml("")
    end

    -- Add button only to top rune
    local topRune = runesInOrder[#runesInOrder]
    if not topRune then return end

    topRune.createButton({
        label          = "R",
        click_function = "onRecycleRuneClicked",
        function_owner = self,
        position       = {-1, 0.3, -1.45},
        rotation       = {0, 0, 0},
        width          = 500,
        height         = 500,
        font_size      = 400,
        color          = {0.15, 0.15, 0.15, 0.01},
        font_color     = {1, 1, 1, 1},
        tooltip        = "Recycle rune",
    })
    topRune.UI.setXml(recycleXmlUI)
end

function linkToDeckBottom(obj, player_color, alt)
    local cards = {}
    local decks = {}
    local seen = {}

    local function addRecycleCandidate(candidate)
        if not candidate or candidate.isDestroyed() then return end
        if not candidate.getGUID then return end

        local guid = candidate.getGUID()
        if not guid or seen[guid] then return end

        if candidate.tag == "Card" then
            candidate.use_gravity = true
            table.insert(cards, candidate)
            seen[guid] = true
        elseif candidate.tag == "Deck" then
            candidate.use_gravity = true
            table.insert(decks, candidate)
            seen[guid] = true
        end
    end

    -- Collect cards directly
    for guid, _ in pairs(revealCards) do
        addRecycleCandidate(getObjectFromGUID(guid))
    end

    -- Also include anything currently in the peek zone (hand 2 / glimpse zone).
    local glimpseGuid = playerglimpsezones[player_color]
    if glimpseGuid then
        local glimpseZone = getObjectFromGUID(glimpseGuid)
        if glimpseZone and glimpseZone.getObjects then
            local zoneObjects = glimpseZone.getObjects() or {}
            for _, zoneObject in ipairs(zoneObjects) do
                addRecycleCandidate(zoneObject)
            end
        end
    end

    if #cards == 0 and #decks == 0 then
        broadcastToColor(
            "Drop cards here to send them to the bottom of your main deck!",
            player_color,
            {255,0,0}
        )
        return
    end

    -- Clear reveal tracking immediately
    revealCards = {}
    revealZoneArrivedCards = {}

    -- Group them like pressing G (works for 1 or many)
    local grouped = {}
    if #cards > 0 then
      grouped = group(cards)
    end

    local handledGroupedDeck = false
    for _, revealCleanupObject in ipairs(decks) do
      handledGroupedDeck = true
      revealCleanupObject.use_gravity = false
      Wait.frames(function()
          revealCleanupObject.use_gravity = true
          handleBottomDeck(revealCleanupObject, player_color)
      end, 100)
    end

    for _, revealCleanupObject in ipairs(grouped) do
      handledGroupedDeck = true
      revealCleanupObject.use_gravity = false
      Wait.frames(function()
          revealCleanupObject.use_gravity = true
          handleBottomDeck(revealCleanupObject, player_color)
      end, 100)
    end
    if not handledGroupedDeck then
      -- Failed to group Reveal cards, cards are put to bottom individually
      for _, card in ipairs(cards) do
          handleBottomDeck(card, player_color)
      end
    end
end

local function split_on_slash(name)
  local left, right = name:match("^(.-)%s*/%s*(.+)$")
  return left and trimSpaces(left) or trimSpaces(name), right and trimSpaces(right) or nil
end

function selectPlaymat(player, value, id)
  local playmatURLs = {
          ["Black L2P"] = "https://steamusercontent-a.akamaihd.net/ugc/13464931927252746682/1E8607BBAFC08DB6A3EE58ED47C98C091FF093B8/",
          ["Annie"] = "https://steamusercontent-a.akamaihd.net/ugc/10667298690503202213/9E6516EF30D0735C454C278877616084FAD4CB23/",
          ["Garen"] = "https://steamusercontent-a.akamaihd.net/ugc/17173828141960066498/536566AA8E9405C569D4CBFF5B35F13869F6C1AF/",
          ["Kaisa"] = "https://steamusercontent-a.akamaihd.net/ugc/13197435846164283101/0AF0BF8A71C21CD9F564ADE2027B3A86801FBAE5/",
          ["Lux"] = "https://steamusercontent-a.akamaihd.net/ugc/16121468295904191785/E0F5255EA50697EFD827AECA8F2F9F4EF869D60E/",
          ["Sivir"] = "https://steamusercontent-a.akamaihd.net/ugc/12471663842005817322/551AC1D92C2B343EE14DC01C61F8BE0F60311208/",
          ["Teemo"] = "https://steamusercontent-a.akamaihd.net/ugc/12746141895995053426/8ACB99C527D8DD1A642481EBF342C8DC4A6B3D11/",
          ["Miss Fortune"] = "https://steamusercontent-a.akamaihd.net/ugc/10614267249531241702/BF16E5184B15729037804E17B49F29C1F18BB784/",
          ["Azir"] = "https://steamusercontent-a.akamaihd.net/ugc/13891395535637251510/C389C24EFF45051A9A018CFC7A7AF5896BA57D9D/",
          ["Viktor"] = "https://steamusercontent-a.akamaihd.net/ugc/13241164620197739608/5D41D005EEE0BB645B41164AFF33E45513AF2927/",
          ["KDAAhri"] = "https://steamusercontent-a.akamaihd.net/ugc/16423960532685119503/86D083C183E85DA15A94D1C724051B28AD502EA6/",

      }

      local name = tostring(id)
      local url = playmatURLs[name]
      if url then
          UI.setAttribute("playmat_input", "text", url)
          setPlaymatImage(player, url)
      else
          broadcastToAll("Unknown playmat: " .. name, {1,0,0})
      end
  end

local function setObjectCardScale(obj, scale)
  if not obj or obj.isDestroyed() then return end
  if obj.tag ~= "Card" and obj.tag ~= "Deck" then return end

  local s = obj.getScale()
  obj.setScale({ scale, s.y, scale })
end

local function rescaleCardsInDeckPositionsForPlayer(player)
  local scale = card_scale_by_player[player.steam_id]
  if not scale then return end

  local positions = deck_position_by_mode.small
  for deckName, _ in pairs(positions) do
    local obj = findPlayerDeckByName(player.color, deckName)
    if obj then
      setObjectCardScale(obj, scale)
    end
  end
end

local function getAllBattlefieldZonesForPlayer(color)
  local zones = {}

  local function add(zoneTable)
    if zoneTable and zoneTable[color] then
      local z = getObjectFromGUID(zoneTable[color])
      if z then table.insert(zones, z) end
    end
  end

  add(playerbattlefield1v1zonesWest)
  add(playerbattlefield1v1zonesEast)
  add(playerbattlefieldFFAZonesWest)
  add(playerbattlefieldFFAZonesEast)
  add(playerbattlefieldFFAZonesCenter)
  add(playerhandzones)
  add(playerglimpsezones)

  return zones
end

local function rescaleCardsInLooseZonesForPlayer(player)
  local scale = card_scale_by_player[player.steam_id]
  if not scale then return end

  local minBound, maxBound = getPlaymatBounds(player.color)
  local battlefieldZones = getAllBattlefieldZonesForPlayer(player.color)

  for _, obj in ipairs(getAllObjects()) do
    if obj.tag == "Card" or obj.tag == "Deck" then
      local pos = obj.getPosition()

      -- On playmat
      if isPointInBounds(pos, minBound, maxBound) then
        setObjectCardScale(obj, scale)
      end

      -- In battlefield zones
      for _, zone in ipairs(battlefieldZones) do
        if objectIsInZone(obj, zone) then
          setObjectCardScale(obj, scale)
          break
        end
      end
    end
  end
end

function toggleMiniCards(player, value, index)
  if value and card_scale_by_player[player.steam_id] ~= mini_card_scale then
    card_scale_by_player[player.steam_id] = mini_card_scale
  else
    card_scale_by_player[player.steam_id] = regular_card_scale
  end
  rescaleCardsInDeckPositionsForPlayer(player)
  rescaleCardsInLooseZonesForPlayer(player)
end

lastSleeveType = 0

function selectSleeve(player, value, id)
  local sleeveURLs = {
          ["Ahri"] = "https://steamusercontent-a.akamaihd.net/ugc/11767779140149303569/269D15ACCCA2272CEAC5F6B96724EC876F89648B/",
          ["Annie"] = "https://steamusercontent-a.akamaihd.net/ugc/17345936801799494998/E0F9A50D72B0D618FA842BEC7A08B2B8092444F4/",
          ["Garen"] = "https://steamusercontent-a.akamaihd.net/ugc/15624552861989742606/C9966874A98A2819028948E19EC160E8B8F190A8/",
          ["Jinx"] = "https://steamusercontent-a.akamaihd.net/ugc/12869347630212120992/A9C1611641BC46698D95A0B8D6B70224C93CF0A7/",
          ["Kaisa"] = "https://steamusercontent-a.akamaihd.net/ugc/10455744582926772132/783694DF2E0D1550527A631F60AA0754E936DAD1/",
          ["Katarina"] = "https://steamusercontent-a.akamaihd.net/ugc/9311580774364883617/11CF72C87B021B734B25EBFD0659864B37F8881E/",
          ["Lux"] = "https://steamusercontent-a.akamaihd.net/ugc/14554312028412297825/F59DB9AB592EECC411764C62C1208BAEFB51C243/",
          ["MissFortune"] = "https://steamusercontent-a.akamaihd.net/ugc/11582177796210393312/03D6F449E5A7F3EF509089D2A3A081C8C5B31E8D/",
          ["Sivir"] = "https://steamusercontent-a.akamaihd.net/ugc/17593964027477610815/724D9D2317B46B1A9B2B0ACFCEC62D8251CCE105/",
          ["Teemo"] = "https://steamusercontent-a.akamaihd.net/ugc/10308471603864957900/BDEEAE55B7F2B0B97ED384DE9AC022B2AD0D9947/",
          ["Volibear"] = "https://steamusercontent-a.akamaihd.net/ugc/10492787311417741355/ECD591C72014289E5F3B88B626927C8197C85D85/",
          ["Yone"] = "https://steamusercontent-a.akamaihd.net/ugc/12807229855579378891/F991911B0DC632F94D3A7937B0FCBC54977EF584/",
      }

      local name = tostring(id)
      local url = sleeveURLs[name]
      if url then
          if lastSleeveType == 0 then
              UI.setAttribute("sleeve_input", "text", url)
              setMainDeckSleeve(player, url)
              lastSleeveType = 1
          elseif lastSleeveType == 1 then
              UI.setAttribute("rune_deck_sleeve_input", "text", url)
              setRuneDeckSleeve(player, url)
              lastSleeveType = 2
          else
              UI.setAttribute("battlefield_deck_sleeve_input", "text", url)
              setBattlefieldDeckSleeve(player, url)
              lastSleeveType = 0
          end
          lastSleeveInputWasMain = not lastSleeveInputWasMain
      else
          broadcastToAll("Unknown sleeve: " .. name, {1,0,0})
      end
  end

  -- ---------- helpers ----------
  local function urlencode(s)
    return (tostring(s):gsub("\n", "\r\n"):gsub("([^%w _%-%.~])", function(c)
      return string.format("%%%02X", string.byte(c))
    end):gsub(" ", "%%20"))
  end

  local function clean(s)
    s = (s or ""):lower()
    s = s:gsub("[%p]", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    return s
  end

  -- rank:
  -- 1 = exact match
  -- 2 = exact word match (earlier word wins)
  -- 3 = word startswith (earlier word wins)
  -- 4 = contains (earlier position wins)
  -- else = 100

  local function rankName(name, q)
      local n = clean(name)
      local qn = clean(q)

      if n == qn then
          return 1
      end

      local qlen = #qn

      -- Scan words with positions
      local wordIndex = 0
      for startPos, word in n:gmatch("()(%S+)") do
          wordIndex = wordIndex + 1

          if word == qn then
              -- Rank 2, bias earlier words
              return 2 + wordIndex * 0.001
          end

          if word:sub(1, qlen) == qn then
              -- Rank 3, bias earlier words
              return 3 + wordIndex * 0.001
          end
      end

      -- Contains fallback (plain find, earliest position wins)
      local pos = n:find(qn, 1, true)
      if pos then
          return 4 + pos * 0.001
      end

      return 100
  end

-- reduced tools slug from TITLE (left side of '/', slugified)
local function reducedSlugFromTitle(name)
  name = name or ""
  -- take only the left side before a slash (if any)
  local left = name:match("^(.-)%s*/%s*.+$") or name
  left = left:lower()

  -- handle possessives like "revenant’s" / "revenant's" → "revenants"
  left = left:gsub("['’]s", "s")

  -- drop leftover apostrophes/backticks (straight or curly)
  left = left:gsub("[‘’´`']", "")

  -- spaces → hyphen
  left = left:gsub("%s+", "-")

  -- turn any remaining non-alnum, non-hyphen chars into hyphen
  left = left:gsub("[^%w%-]+", "-")

  -- collapse multiple hyphens and trim edges
  left = left:gsub("%-+", "-"):gsub("^%-+", ""):gsub("%-+$", "")

  return left
end

local function spawnFromToolsSlug(slug, player)
    local cardData = getCardData(slug, true)
    if not cardData then
      if player then
        player.broadcast("Could not spawn missing card: " .. tostring(slug), {1,0.3,0.3})
      end
      print("Failed to spawn missing card slug: " .. tostring(slug))
      return false
    end

    local text = JSON.encode(cardData)
    local blob = '{"cards":{"spawn":[' .. text .. ']}}'
    local ok, json = pcall(JSON.decode, blob)
    local locationOverride = player.GetPointerPosition()
    local rotationOverride = {0, player.GetPointerRotation(), 0}
    locationOverride.y = locationOverride.y+1
    if ok and json then
      local deck = Global.call("spawnDeckRemote", { json = json, player = player, locationOverride = locationOverride, rotationOverride = rotationOverride })
      return deck
    end
    if player then
      player.broadcast("Could not spawn card: " .. tostring(slug), {1,0.3,0.3})
    end
    return false
end




function RipBoosterPack(params)
  local collationlib = Riftbound_CollationLibrary or Global.getVar("Riftbound_CollationLibrary")
  if not collationlib then
    local player = Player[params.player_color]
    if player then
      broadcastToColor("Booster collation library is not loaded yet.", player.color, {1, 0.3, 0.3})
    end
    print("ERROR: Riftbound_CollationLibrary not loaded")
    return
  end

  local ok, pack_contents = pcall(collationlib.call, "GeneratePack", params.setcode)
  if not ok or not pack_contents then
    local player = Player[params.player_color]
    if player then
      broadcastToColor("Failed to generate booster pack for " .. tostring(params.setcode), player.color, {1, 0.3, 0.3})
    end
    print("ERROR: GeneratePack failed for " .. tostring(params.setcode) .. " | " .. tostring(pack_contents))
    return
  end

  local spawn_list = {}

  for _, card_id in ipairs(pack_contents) do
    table.insert(spawn_list, getCardData(card_id))
  end

  local blob = {
    cards = {
      spawn = spawn_list
    }
  }

  local player = Player[params.player_color]
  local locationOverride = player.GetPointerPosition()
  local rotationOverride = {180, 180+player.GetPointerRotation(), 0}
  locationOverride.y = locationOverride.y + 1

  Global.call("spawnDeckRemote", {
    json = blob,
    player = player,
    locationOverride = locationOverride,
    rotationOverride = rotationOverride
  })
  params.object.destroy()
end


-- cache of { {slug=..., name=...}, ... }
Riftbound_NameIndex = Riftbound_NameIndex or nil

local function buildRiftboundNameIndex()
    local lib = Riftbound_CardLibrary or Global.getVar("Riftbound_CardLibrary")
    if not lib then
        print("ERROR: Riftbound_CardLibrary not set on Global")
        return false
    end

    local ok, cardMap = pcall(lib.call, "getMap")
    if not ok or not cardMap then
        print("ERROR: getMap() failed on Riftbound_CardLibrary")
        return false
    end

    local index = {}
    for slug, data in pairs(cardMap) do
        table.insert(index, {
            slug = slug,
            name = (data and data.name) or ""
        })
    end

    Riftbound_NameIndex = index
    print("Riftbound name index built with " .. tostring(#index) .. " entries.")
    return true
end

function spawnFromNameFragmentRemote(payload)
  return spawnFromNameFragment(payload.nameFragment, payload.player_color)
end

function spawnFromNameFragment(nameFragment, player_color)
  cardFromSlug = getCardData(nameFragment, true)
  if cardFromSlug then
    Player[player_color].broadcast("Spawning: " .. cardFromSlug.name .. " [" .. nameFragment .. "]", {0.6,1,0.6})
    return spawnFromToolsSlug(nameFragment, Player[player_color])
  end
  if not Riftbound_NameIndex then
      if not buildRiftboundNameIndex() then
          Player[player_color].broadcast("Spawn not ready (library error).", {1,0.3,0.3})
          return false
      end
  end

  local initialEntry = {name="NA"}
  local bestEntry = initialEntry
  local bestRank = rankName(initialEntry.name, nameFragment)


  for _, entry in ipairs(Riftbound_NameIndex) do
      local name = entry.name or ""
      if name ~= "" then
          local r = rankName(name, nameFragment)
          if not bestRank or r < bestRank or (r == bestRank and string.len(name) < string.len(bestEntry.name)) then
              bestRank = r
              bestEntry = entry
          end
      end
  end

  if bestEntry == initialEntry then
      Player[player_color].broadcast("No results for: " .. nameFragment, {1,0.9,0})
      return false
  end

  local slug = bestEntry.slug
  local name = bestEntry.name or slug

  Player[player_color].broadcast("Spawning: " .. name .. " [" .. slug .. "]", {0.6,1,0.6})
  local spawned_object = spawnFromToolsSlug(slug, Player[player_color])
  if spawned_object then
    ReplayLog.log("CARD_SPAWNED", player_color,
      { guid = spawned_object.guid,
        card_id = slug },
      "public")
    local menu_provider = Riftbound_CardMenu or Global.getVar("Riftbound_CardMenu")
    Wait.condition(
      function () menu_provider.call("init_card", spawned_object) end,
      function() return not spawned_object.spawning end
    )
  end
  return spawned_object
end

function tutorFromDeckByNameFragment(nameFragment, player)
    local deck = findPlayerDeckByName(player.color, "main")
    if not deck or deck.tag ~= "Deck" then
        player.broadcast("No main deck found.", {1,0.4,0.4})
        return false
    end

    local objects = deck.getObjects()
    if not objects or #objects == 0 then
        player.broadcast("Your deck is empty.", {1,0.4,0.4})
        return false
    end

    local bestIdx = nil
    local bestRank = nil
    local bestName = nil

    for i, entry in ipairs(objects) do
        local name = entry.nickname or entry.name or ""
        if name ~= "" then
            local r = rankName(name, nameFragment)
            if not bestRank or r < bestRank or (r == bestRank and #name < #bestName) then
                bestRank = r
                bestIdx = i
                bestName = name
            end
        end
    end

    if not bestIdx then
        player.broadcast("No match in deck for: " .. nameFragment, {1,0.9,0})
        return false
    end

    local rotationTarget = player.GetPointerRotation()

    -- Pull the card (visibly from deck)
    local taken = deck.takeObject({
        index    = bestIdx - 1, -- TTS uses 0-based indexing
        position = deck.getPosition() + Vector(0, 2.0, 0), -- lift from deck first
        rotation = {180, rotationTarget+180, 0},
        smooth   = true,
    })

    if not taken then
        player.broadcast("Failed to tutor card.", {1,0.3,0.3})
        return false
    end

    -- Immediately hide information
    --taken.setRotation({0, 180, 0}) -- face-down
    taken.setVelocity({0,0,0})
    taken.setAngularVelocity({0,0,0})

    -- Move to cursor after a short moment (keeps visual continuity)
    Wait.frames(function()
        if not taken then return end
        taken.setPositionSmooth(player.getPointerPosition() + Vector(0, 1.5, 0))
    end, 5)

    -- Private confirmation
    player.broadcast(
        "Tutored a card to your cursor.",
        {0.6, 1, 0.6}
    )

    -- Public anonymized broadcast
    for _, p in pairs(Player.getPlayers()) do
        if p.color ~= player.color then
            p.broadcast(
                player.steam_name .. " tutored a card.",
                {0.8, 0.8, 0.8}
            )
        end
    end

    return taken
end

function onChat(message, player)
    local m = (message or ""):lower()

    if m:sub(1,6) == "spawn " then
        local query = message:sub(7):match("^%s*(.-)%s*$")
        if query ~= "" and getPlaymat(player.color) then
            spawnFromNameFragment(query, player.color)
        end
        return false
    end

    if m:sub(1,6) == "tutor " then
        local query = message:sub(7):match("^%s*(.-)%s*$")
        if query == "" then
            player.broadcast("Usage: tutor <card name>", {1,0.9,0})
            return false
        end
        tutorFromDeckByNameFragment(query, player)
        return false
    end
end

function onPlayerChangeColor(player_color)
    Wait.time(function()
        resetCamera(player_color)
    end, 0.5) -- Delay allows default camera animation to complete
end

hotkey_table =
{
  [1] = banishOneMemoryCard,
  [2] = reserveAndReorganizeMemory,
  [3] = wakeUpEverythingOnPlaymat,
  [4] = revealRandomMemoryCard,
  [5] = glimpseQuickAction,
  [9] = resetCamera,
  [10] = recollectMemory,
}


function onScriptingButtonUp(index, player_color)
    local player = Player[player_color]
    functionToDo = hotkey_table[index]
    if(functionToDo) then
        functionToDo(player, index, index)
    end
end
