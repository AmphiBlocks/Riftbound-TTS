-- usage: lua test_end_to_end.lua <repo root> <vectors.lua>
-- Deck code -> 7dffc9 decode_json -> Global DecodeDeckCodeToTables -> c2d323 getTTSParams,
-- the same path importResolvedDeckText/getCardData use in TTS, plus an image for every card.
local root, vecfile = arg[1], arg[2]
dofile(root .. "/tests/lua/compat.lua")
local deck = load_object_script(root .. "/src/objects/7dffc9-riftbound-deck-codes/LuaScript.lua")
local lib = load_object_script(root .. "/src/objects/c2d323-riftbound-cardlibrary/LuaScript.lua")
local vectors = dofile(vecfile)

-- Global's decoder, wired to the real deck-code object (JSON passthrough).
local gsrc = readfile(root .. "/src/global/LuaScript.lua")
local fn = assert(gsrc:match("(function DecodeDeckCodeToTables%(code%).-\nend)"))
-- Global does `mod.call("decode_json", { code = code })` (TTS Object.call).
Riftbound_DeckCodes = { call = function(name, params) return deck[name](params) end }
Global = { getVar = function() return nil end }
assert(load(fn))()

local function exists(path)
  local f = io.open(path, "rb")
  if f then f:close() return true end
  return false
end

local wanted = {
  ["SP mixed 001/SP1/SP2"] = true,
  ["SP VEN-SP1 x3"] = true,
  ["LGC-029 x1"] = true,
  ["LGC + VEN-SP1 + RAD-SP5 champion deck"] = true,
  ["LGC rune + high count"] = true,
}
local seen = 0
for _, v in ipairs(vectors) do
  if wanted[v.name] then
    seen = seen + 1
    local decoded = DecodeDeckCodeToTables(v.code)
    T.ok(type(decoded) == "table", "import " .. v.name .. " decodes via Global")
    if type(decoded) == "table" then
      local cards = {}
      for _, c in ipairs(decoded.mainDeck or {}) do cards[#cards + 1] = c.cardCode end
      for _, c in ipairs(decoded.sideDeck or {}) do cards[#cards + 1] = c.cardCode end
      if decoded.chosenChampion then cards[#cards + 1] = decoded.chosenChampion end
      for _, code in ipairs(cards) do
        local data = lib.getTTSParams({ slug = code })
        T.ok(type(data) == "table" and data.name ~= nil, "  " .. code .. " resolves in card library",
             data and "" or "getTTSParams returned nil")
        T.ok(exists(root .. "/riftbound_jpg/" .. code .. ".jpg"), "  " .. code .. " has riftbound_jpg/" .. code .. ".jpg")
      end
    end
  end
end
T.ok(seen == 5, "all end-to-end vectors present in fixtures", seen)
T.done("end to end")
