-- usage: lua test_deckcodes.lua <repo root> <vectors.lua>
local root, vecfile = arg[1], arg[2]
dofile(root .. "/tests/lua/compat.lua")
local deck = load_object_script(root .. "/src/objects/7dffc9-riftbound-deck-codes/LuaScript.lua")
local vectors = dofile(vecfile)

local function norm(list)
  local out = {}
  for _, c in ipairs(list or {}) do out[#out + 1] = c.cardCode .. "x" .. c.count end
  table.sort(out)
  return table.concat(out, ",")
end

for _, v in ipairs(vectors) do
  local ok, res = pcall(deck.decode_json, { code = v.code })
  if ok and type(res) == "string" then res = JSON.decode(res) end
  local why
  if not ok then why = "error: " .. tostring(res)
  elseif type(res) ~= "table" then why = "returned " .. tostring(res)
  elseif norm(res.mainDeck) ~= norm(v.main) then why = "main " .. norm(res.mainDeck) .. " ~= " .. norm(v.main)
  elseif norm(res.sideDeck) ~= norm(v.side) then why = "side " .. norm(res.sideDeck) .. " ~= " .. norm(v.side)
  elseif res.chosenChampion ~= v.champ then why = "champ " .. tostring(res.chosenChampion) .. " ~= " .. tostring(v.champ)
  end
  T.ok(why == nil, "decode " .. v.name, why)
end

-- Text that is not a deck code must return nil without throwing, so the importer can
-- fall through to the Pixelborn / text-list formats.
for _, s in ipairs({ "", "OGN-001$OGN-002", "not a deck code!", "aGVsbG8=", "3 Blazing Scorcher" }) do
  local ok, res = pcall(deck.decode_json, { code = s })
  T.ok(ok and res == nil, string.format("non-deck-code %q returns nil", s), "ok=" .. tostring(ok) .. " res=" .. tostring(res))
end

T.done("deck codes")
