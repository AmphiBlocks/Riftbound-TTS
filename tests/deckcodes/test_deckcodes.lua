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

local function norm_list(list)
  if list == nil then return "nil" end
  return table.concat(list, ",")
end

-- Independent Base32 encoder/decoder for hand-built wire-format tests.
local B32 = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"
local B32_INV = {}
for i = 1, #B32 do B32_INV[B32:byte(i)] = i - 1 end

local function bytesToBase32(bytes)
  local out, buf, bits = {}, 0, 0
  for i = 1, #bytes do
    buf = bit32.bor(bit32.lshift(buf, 8), bytes[i])
    bits = bits + 8
    while bits >= 5 do
      bits = bits - 5
      local idx = bit32.band(bit32.rshift(buf, bits), 0x1F)
      out[#out + 1] = B32:sub(idx + 1, idx + 1)
    end
  end
  if bits > 0 then
    local idx = bit32.band(bit32.lshift(buf, 5 - bits), 0x1F)
    out[#out + 1] = B32:sub(idx + 1, idx + 1)
  end
  return table.concat(out)
end

local function base32ToBytes(str)
  local out, buf, bits = {}, 0, 0
  for i = 1, #str do
    local v = assert(B32_INV[str:byte(i)], "invalid base32 char")
    buf = bit32.bor(bit32.lshift(buf, 5), v)
    bits = bits + 5
    while bits >= 8 do
      bits = bits - 8
      out[#out + 1] = bit32.band(bit32.rshift(buf, bits), 0xFF)
    end
  end
  return out
end

local function versionOf(code)
  return bit32.band(base32ToBytes(code)[1], 0x0F)
end

local function prefixBitOf(code)
  return base32ToBytes(code)[2]
end

local function oneCard(cardCode, count)
  return { { cardCode = cardCode, count = count or 1 } }
end

local function assert_throws(fn, pattern, label)
  local ok, err = pcall(fn)
  local why
  if ok then
    why = "expected error matching " .. pattern .. " but succeeded"
  elseif not tostring(err):find(pattern, 1, false) then
    why = "error " .. tostring(err) .. " did not match " .. pattern
  end
  T.ok(why == nil, label, why)
end

---------------------------------------------------------------------
-- Fixture vectors (upstream golden v3/v4, golden-v6, and oracle)
---------------------------------------------------------------------
for _, v in ipairs(vectors) do
  local ok, res = pcall(deck.decode_json, { code = v.code })
  if ok and type(res) == "string" then res = JSON.decode(res) end
  local why
  if not ok then why = "error: " .. tostring(res)
  elseif type(res) ~= "table" then why = "returned " .. tostring(res)
  elseif norm(res.mainDeck) ~= norm(v.main) then why = "main " .. norm(res.mainDeck) .. " ~= " .. norm(v.main)
  elseif norm(res.sideDeck) ~= norm(v.side) then why = "side " .. norm(res.sideDeck) .. " ~= " .. norm(v.side)
  elseif res.chosenChampion ~= v.champ then why = "champ " .. tostring(res.chosenChampion) .. " ~= " .. tostring(v.champ)
  elseif norm_list(res.additionalLegends) ~= norm_list(v.legends) then
    why = "legends " .. norm_list(res.additionalLegends) .. " ~= " .. norm_list(v.legends)
  end
  T.ok(why == nil, "decode " .. v.name, why)

  -- Verify encoding stays byte-identical to every golden & oracle vector.
  local src = v.input or {
    mainDeck = v.main,
    sideboard = v.side,
    chosenChampion = v.champ,
    additionalLegends = v.legends,
  }
  local eok, encoded = pcall(deck.encode, src.mainDeck, src.sideboard, src.chosenChampion, src.additionalLegends)
  local ewhy
  if not eok then ewhy = "error: " .. tostring(encoded)
  elseif encoded ~= v.code then ewhy = "encoded " .. tostring(encoded) .. " ~= " .. tostring(v.code)
  end
  T.ok(ewhy == nil, "encode byte-identical " .. v.name, ewhy)
end

-- Text that is not a deck code must return nil without throwing, so the importer can
-- fall through to the Pixelborn / text-list formats.
for _, s in ipairs({ "", "OGN-001$OGN-002", "not a deck code!", "aGVsbG8=", "3 Blazing Scorcher" }) do
  local ok, res = pcall(deck.decode_json, { code = s })
  T.ok(ok and res == nil, string.format("non-deck-code %q returns nil", s), "ok=" .. tostring(ok) .. " res=" .. tostring(res))
end

---------------------------------------------------------------------
-- c variant (id 4)
---------------------------------------------------------------------
do
  local expected_map = { [""] = 0, a = 1, s = 2, ["*"] = 2, b = 3, c = 4 }
  local vm = deck.DeckCodes.VARIANT_MAP
  local map_ok, map_why = true, nil
  for k, v in pairs(expected_map) do
    if vm[k] ~= v then
      map_ok = false
      map_why = string.format("VARIANT_MAP[%q] = %s, expected %d", k, tostring(vm[k]), v)
      break
    end
  end
  if map_ok then
    for k, v in pairs(vm) do
      if expected_map[k] == nil then
        map_ok = false
        map_why = string.format("unexpected key VARIANT_MAP[%q] = %s", tostring(k), tostring(v))
        break
      end
    end
  end
  T.ok(map_ok, "c variant: VARIANT_MAP has c=4 without renumbering existing ids", map_why)
end

do
  -- Hand-built v3 body: counts 12..2 empty, count 1 -> 1 group of 1 card
  -- (set 0 = OGN, variant 4 = c, number 12), empty sideboard, no champion.
  local bytes = { bit32.bor(bit32.lshift(1, 4), 3) }
  for _ = 1, 11 do bytes[#bytes + 1] = 0 end
  for _, b in ipairs({ 1, 1, 0, 4, 12, 0, 0, 0, 0 }) do bytes[#bytes + 1] = b end
  local expected = bytesToBase32(bytes)
  local actual = deck.encode(oneCard("OGN-012c", 1))
  T.ok(actual == expected, "c variant: written as variant byte 4 on the wire",
       actual ~= expected and (actual .. " ~= " .. expected) or nil)
end

do
  local main = {
    { cardCode = "OGN-007c", count = 3 },
    { cardCode = "OGN-007", count = 2 },
    { cardCode = "SFD-015c", count = 1 },
  }
  local code = deck.encode(main)
  local d = deck.decode(code)
  T.ok(versionOf(code) == 3 and norm(d.mainDeck) == norm(main),
       "c variant: normal cards round-trip in main deck (v3)",
       "v=" .. versionOf(code) .. " main=" .. norm(d.mainDeck))
end

do
  local main = {
    { cardCode = "SFD-R01c", count = 7 },
    { cardCode = "SFD-R02c", count = 5 },
    { cardCode = "SFD-R01", count = 2 },
    { cardCode = "OGN-007", count = 3 },
  }
  local code = deck.encode(main)
  local d = deck.decode(code)
  T.ok(versionOf(code) == 4 and norm(d.mainDeck) == norm(main),
       "c variant: rune cards (SFD-R01c) round-trip in main deck (v4)",
       "v=" .. versionOf(code) .. " main=" .. norm(d.mainDeck))
end

do
  local main = oneCard("OGN-007", 3)
  local side = {
    { cardCode = "OGN-022c", count = 2 },
    { cardCode = "SFD-R03c", count = 1 },
  }
  local d = deck.decode(deck.encode(main, side))
  T.ok(norm(d.mainDeck) == norm(main) and norm(d.sideDeck) == norm(side)
       and d.chosenChampion == nil and d.additionalLegends == nil,
       "c variant: normal and rune cards round-trip in sideboard")
end

do
  local main = oneCard("OGN-007", 3)
  local d1 = deck.decode(deck.encode(main, {}, "OGN-103c"))
  local d2 = deck.decode(deck.encode(main, {}, "SFD-R01c"))
  T.ok(d1.chosenChampion == "OGN-103c" and d2.chosenChampion == "SFD-R01c",
       "c variant: chosen champion round-trips (normal and rune)",
       tostring(d1.chosenChampion) .. " / " .. tostring(d2.chosenChampion))
end

do
  local main = oneCard("OGN-004", 3)
  local legends = { "OGN-292c", "SFD-R02c", "OGN-280" }
  local code = deck.encode(main, {}, "OGN-009c", legends)
  local d = deck.decode(code)
  T.ok(versionOf(code) == 6 and prefixBitOf(code) == 1
       and norm(d.mainDeck) == norm(main)
       and norm(d.sideDeck) == ""
       and d.chosenChampion == "OGN-009c"
       and norm_list(d.additionalLegends) == norm_list(legends),
       "c variant: additional legends round-trip in order (v6)",
       "v=" .. versionOf(code) .. " p=" .. prefixBitOf(code)
       .. " champ=" .. tostring(d.chosenChampion)
       .. " legends=" .. norm_list(d.additionalLegends))
end

do
  local main = {
    { cardCode = "VEN-097c", count = 20 },
    { cardCode = "VEN-SP1c", count = 1 },
  }
  local code = deck.encode(main)
  local d = deck.decode(code)
  T.ok(versionOf(code) == 5 and norm(d.mainDeck) == norm(main),
       "c variant: high-copy and SP cards keep suffix (v5)",
       "v=" .. versionOf(code) .. " main=" .. norm(d.mainDeck))
end

do
  local code = deck.encode({
    { cardCode = "OGN-007c", count = 1 },
    { cardCode = "OGN-008*", count = 1 },
  })
  local dStar = deck.decode(code, { signedSuffix = "*" })
  local dDefault = deck.decode(code)
  local wantStar = norm({ { cardCode = "OGN-007c", count = 1 }, { cardCode = "OGN-008*", count = 1 } })
  local wantDef = norm({ { cardCode = "OGN-007c", count = 1 }, { cardCode = "OGN-008s", count = 1 } })
  T.ok(norm(dStar.mainDeck) == wantStar and norm(dDefault.mainDeck) == wantDef,
       "c variant: signedSuffix leaves c untouched",
       "star=" .. norm(dStar.mainDeck) .. " def=" .. norm(dDefault.mainDeck))
end

assert_throws(function()
  deck.encode(oneCard("OGN-007d", 1))
end, "Unknown variant", "encode unknown variant 'd' throws")

---------------------------------------------------------------------
-- Unknown variant bytes throw rather than degrading to base
-- (shifted from byte 4 to byte 5 now that c = 4 is valid)
---------------------------------------------------------------------
do
  local FUTURE = 5

  local function v3WithVariant(variant)
    local b = { bit32.bor(bit32.lshift(1, 4), 3) }
    for _ = 1, 11 do b[#b + 1] = 0 end
    for _, x in ipairs({ 1, 1, 0, variant, 12, 0, 0, 0, 0 }) do b[#b + 1] = x end
    return bytesToBase32(b)
  end

  local function v5WithVariant(variant)
    return bytesToBase32({
      bit32.bor(bit32.lshift(1, 4), 5),
      0,                -- prefixFlag = 0 (unflagged)
      1, 1, 1, 1, 0, variant, 12,
      0,                -- empty sideboard
      0,                -- no champion
    })
  end

  local function v5FlaggedWithVariant(variant)
    return bytesToBase32({
      bit32.bor(bit32.lshift(1, 4), 5),
      1,                -- prefixFlag = 1 (flagged)
      1, 1, 1, 1, 0, variant, 0x00, 12,
      0,                -- empty sideboard
      0,                -- no champion
    })
  end

  local function v5SideboardWithVariant(variant)
    return bytesToBase32({
      bit32.bor(bit32.lshift(1, 4), 5),
      0,
      1, 1, 1, 1, 0, 0, 12, -- valid main card
      1, 1, 1, 1, 0, variant, 22, -- sideboard card with variant
      0,
    })
  end

  local function v5ChampionWithVariant(variant)
    return bytesToBase32({
      bit32.bor(bit32.lshift(1, 4), 5),
      0,
      1, 1, 1, 1, 0, 0, 12,
      0,
      1, 0, variant, 12, -- champion present
    })
  end

  local function v6LegendWithVariant(variant)
    return bytesToBase32({
      bit32.bor(bit32.lshift(1, 4), 6),
      0,
      1, 1, 1, 1, 0, 0, 12,
      0,
      0,
      1, 0, variant, 12, -- 1 additional legend
    })
  end

  assert_throws(function() deck.decode(v3WithVariant(FUTURE)) end,
    "Unknown variant code: 5", "unknown variant byte 5: v3 main deck throws")
  assert_throws(function() deck.decode(v5WithVariant(FUTURE)) end,
    "Unknown variant code: 5", "unknown variant byte 5: v5 sparse unflagged throws")
  assert_throws(function() deck.decode(v5FlaggedWithVariant(FUTURE)) end,
    "Unknown variant code: 5", "unknown variant byte 5: v5 sparse flagged throws")
  assert_throws(function() deck.decode(v5SideboardWithVariant(FUTURE)) end,
    "Unknown variant code: 5", "unknown variant byte 5: v5 sideboard throws")
  assert_throws(function() deck.decode(v5ChampionWithVariant(FUTURE)) end,
    "Unknown variant code in champion: 5", "unknown variant byte 5: champion trailer throws")
  assert_throws(function() deck.decode(v6LegendWithVariant(FUTURE)) end,
    "Unknown variant code in additional legend: 5", "unknown variant byte 5: v6 legends block throws")

  local known = {
    [0] = "OGN-012",
    [1] = "OGN-012a",
    [2] = "OGN-012s",
    [3] = "OGN-012b",
    [4] = "OGN-012c",
  }
  for variant = 0, 4 do
    local expected = known[variant]
    local dMain = deck.decode(v3WithVariant(variant))
    local dChamp = deck.decode(v5ChampionWithVariant(variant))
    local dLegend = deck.decode(v6LegendWithVariant(variant))
    T.ok(dMain.mainDeck[1].cardCode == expected
         and dChamp.chosenChampion == expected
         and dLegend.additionalLegends[1] == expected,
         string.format("known variant byte %d decodes to %s everywhere", variant, expected),
         string.format("main=%s champ=%s legend=%s",
           tostring(dMain.mainDeck[1] and dMain.mainDeck[1].cardCode),
           tostring(dChamp.chosenChampion),
           tostring(dLegend.additionalLegends and dLegend.additionalLegends[1])))
  end
end

T.done("deck codes")
