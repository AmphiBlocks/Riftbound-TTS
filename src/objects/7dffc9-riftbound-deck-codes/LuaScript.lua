-- Riftbound Deck Code library (Format 1, Versions 1-6) for Tabletop Simulator
-- Mirrors: https://github.com/Piltover-Archive/RiftboundDeckCodes

local bit = bit32 or bit
if not bit then
    error("bit32 library not found; TTS Lua requires bit32 for deckcode decoding")
end
local bit32 = bit

local M = {}

---------------------------------------------------------------------
-- BASE32 (RFC 4648)
---------------------------------------------------------------------
local BASE32_ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"
local BASE32_INV = {}
for i = 1, #BASE32_ALPHABET do
    BASE32_INV[string.byte(BASE32_ALPHABET, i)] = i - 1
end

-- Streaming Base32 decode (RFC 4648)
local function base32Decode(str)
    local out = {}
    local buffer = 0
    local bitsLeft = 0

    str = str:gsub("%s+", "")
    str = str:gsub("=+$", "")

    for i = 1, #str do
        local v = BASE32_INV[string.byte(str, i)]
        if v == nil then
            return nil
        end

        buffer = bit.bor(bit.lshift(buffer, 5), v)
        bitsLeft = bitsLeft + 5

        while bitsLeft >= 8 do
            bitsLeft = bitsLeft - 8
            local byte = bit.band(bit.rshift(buffer, bitsLeft), 0xFF)
            out[#out + 1] = byte
        end
    end

    return out
end

local function base32Encode(bytes)
    local out = {}
    local buffer = 0
    local bitsLeft = 0

    for i = 1, #bytes do
        buffer = bit.bor(bit.lshift(buffer, 8), bytes[i])
        bitsLeft = bitsLeft + 8

        while bitsLeft >= 5 do
            bitsLeft = bitsLeft - 5
            local index = bit.band(bit.rshift(buffer, bitsLeft), 0x1F)
            out[#out + 1] = string.sub(BASE32_ALPHABET, index + 1, index + 1)
        end
    end

    if bitsLeft > 0 then
        buffer = bit.lshift(buffer, 5 - bitsLeft)
        local index = bit.band(buffer, 0x1F)
        out[#out + 1] = string.sub(BASE32_ALPHABET, index + 1, index + 1)
    end

    return table.concat(out)
end

---------------------------------------------------------------------
-- VARINT (DECODE/ENCODE)
---------------------------------------------------------------------
local function readVarint(bytes, pos)
    local result = 0
    local shift = 0
    local startPos = pos.pos

    while true do
        if pos.pos > #bytes then
            error("Unexpected EOF while reading varint at pos " .. startPos)
        end

        local b = bytes[pos.pos]
        pos.pos = pos.pos + 1

        result = result + bit32.lshift(bit32.band(b, 0x7F), shift)

        if bit32.band(b, 0x80) == 0 then
            return result, startPos, pos.pos - 1
        end

        shift = shift + 7
        if shift > 35 then
            error("Varint too large / corrupted at pos " .. startPos)
        end
    end
end

local function writeVarint(value)
    if value == 0 then
        return { 0 }
    end

    local out = {}
    while value ~= 0 do
        local byteVal = bit.band(value, 0x7F)
        value = bit.rshift(value, 7)

        if value ~= 0 then
            byteVal = bit.bor(byteVal, 0x80)
        end

        out[#out + 1] = byteVal
    end

    return out
end

local function appendBytes(dst, src)
    for i = 1, #src do
        dst[#dst + 1] = src[i]
    end
end

---------------------------------------------------------------------
-- SET + VARIANT MAPPINGS (must be filled using your data)
---------------------------------------------------------------------
local SET_MAP = rawget(_G, "SET_MAP") or {
    OGN = 0,
    OGS = 1,
    ARC = 2,
    SFD = 3,
    UNL = 4,
    VEN = 5,
    RAD = 6,
    LGC = 7,
}
_G.SET_MAP = SET_MAP

local VARIANT_MAP = rawget(_G, "VARIANT_MAP") or {
    [""] = 0,
    a = 1,
    s = 2,
    ["*"] = 2,
    b = 3,
    c = 4,
}
_G.VARIANT_MAP = VARIANT_MAP

M.SET_MAP = SET_MAP
M.VARIANT_MAP = VARIANT_MAP

-- Reverse lookup maps
local SET_MAP_REV = {}
for k, v in pairs(SET_MAP) do
    SET_MAP_REV[v] = k
end

local VARIANT_MAP_REV = {}
for k, v in pairs(VARIANT_MAP) do
    VARIANT_MAP_REV[v] = k
end

local function resolveVariant(varValue, signedSuffix, label)
    if varValue == 2 then
        return signedSuffix
    end

    local variantCode = VARIANT_MAP_REV[varValue]
    if variantCode == nil then
        if label then
            error("Unknown variant code in " .. label .. ": " .. tostring(varValue))
        end
        error("Unknown variant code: " .. tostring(varValue))
    end

    return variantCode
end

---------------------------------------------------------------------
-- CARD CODE HELPERS
---------------------------------------------------------------------
local function parseCardCode(cardCode)
    if type(cardCode) ~= "string" then
        error("Invalid card code format: " .. tostring(cardCode))
    end

    local set, rest = cardCode:match("^([^%-]+)%-(.+)$")
    if not set or not rest or rest:find("-", 1, true) then
        error("Invalid card code format: " .. tostring(cardCode))
    end

    local number, variant = rest:match("^(SP%d+)([a-z%*]?)$")
    if not number then
        number, variant = rest:match("^(R%d+)([a-z%*]?)$")
    end
    if not number then
        number, variant = rest:match("^(%d+)([a-z%*]?)$")
    end
    if not number then
        error("Invalid card code format: " .. tostring(cardCode))
    end

    return set, number, variant or ""
end

local function cardNumberSortKey(numStr)
    if numStr:sub(1, 2) == "SP" then
        return 2, tonumber(numStr:sub(3)) or 0
    elseif numStr:sub(1, 1) == "R" then
        return 1, tonumber(numStr:sub(2)) or 0
    end
    return 0, tonumber(numStr) or 0
end

local function groupBySetAndVariant(cards)
    local groups = {}
    local list = {}

    for _, card in ipairs(cards) do
        local set, number, variant = parseCardCode(card.cardCode)

        local setValue = SET_MAP[set]
        if setValue == nil then
            error("Unknown set: " .. tostring(set))
        end

        local variantValue = VARIANT_MAP[variant]
        if variantValue == nil then
            error("Unknown variant: " .. tostring(variant))
        end

        local key = tostring(setValue) .. ":" .. tostring(variantValue)
        local group = groups[key]
        if not group then
            group = {
                set = setValue,
                variant = variantValue,
                cardNumbers = {},
            }
            groups[key] = group
            list[#list + 1] = group
        end

        group.cardNumbers[#group.cardNumbers + 1] = number
    end

    table.sort(list, function(a, b)
        if a.set ~= b.set then
            return a.set < b.set
        end
        return a.variant < b.variant
    end)

    for _, group in ipairs(list) do
        table.sort(group.cardNumbers, function(a, b)
            local ra, na = cardNumberSortKey(a)
            local rb, nb = cardNumberSortKey(b)
            if ra ~= rb then
                return ra < rb
            end
            if na ~= nb then
                return na < nb
            end
            return a < b
        end)
    end

    return list
end

---------------------------------------------------------------------
-- CARD NUMBER (v4+ may prefix each number with a flag byte)
---------------------------------------------------------------------
local function readCardNumber(bytes, pos, flagged, label)
    local flag = 0x00
    if flagged then
        if pos.pos > #bytes then
            error("Unexpected EOF reading card number flag")
        end
        flag = bytes[pos.pos]
        pos.pos = pos.pos + 1
    end

    local cardNumber = readVarint(bytes, pos)

    if flag == 0x00 then
        return string.format("%03d", cardNumber)
    elseif flag == 0x01 then
        return string.format("R%02d", cardNumber) -- rune
    elseif flag == 0x02 then
        return "SP" .. cardNumber -- special, unpadded
    end

    if label then
        error("Unknown card number flag in " .. label .. ": " .. tostring(flag))
    end
    error("Unknown card number flag: " .. tostring(flag))
end

local function writeCardNumber(bytes, cardNumber, flagged)
    if not flagged then
        appendBytes(bytes, writeVarint(tonumber(cardNumber)))
    elseif cardNumber:sub(1, 2) == "SP" then
        bytes[#bytes + 1] = 0x02 -- special
        appendBytes(bytes, writeVarint(tonumber(cardNumber:sub(3))))
    elseif cardNumber:sub(1, 1) == "R" then
        bytes[#bytes + 1] = 0x01 -- rune
        appendBytes(bytes, writeVarint(tonumber(cardNumber:sub(2))))
    else
        bytes[#bytes + 1] = 0x00 -- normal
        appendBytes(bytes, writeVarint(tonumber(cardNumber)))
    end
end

local function encodeCardRef(cardCode, flagged, label)
    local set, number, variant = parseCardCode(cardCode)
    local setValue = SET_MAP[set]
    if setValue == nil then
        error("Unknown set in " .. label .. ": " .. tostring(set))
    end

    local variantValue = VARIANT_MAP[variant]
    if variantValue == nil then
        error("Unknown variant in " .. label .. ": " .. tostring(variant))
    end

    local bytes = { setValue, variantValue }
    writeCardNumber(bytes, number, flagged)
    return bytes
end

local function decodeCardRef(bytes, pos, signedSuffix, flagged, label)
    if pos.pos + 1 > #bytes then
        error("Unexpected EOF reading " .. label .. " set/variant")
    end

    local setValue = bytes[pos.pos]
    local varValue = bytes[pos.pos + 1]
    pos.pos = pos.pos + 2

    local cardNumber = readCardNumber(bytes, pos, flagged, label)

    local setCode = SET_MAP_REV[setValue]
    if not setCode then
        error("Unknown set code in " .. label .. ": " .. tostring(setValue))
    end

    local variantCode = resolveVariant(varValue, signedSuffix, label)

    return setCode .. "-" .. cardNumber .. variantCode
end

---------------------------------------------------------------------
-- DECODE A SECTION (main deck or sideboard)
---------------------------------------------------------------------
local function decodeDeckSection(bytes, pos, maxCount, signedSuffix, flagged, sparse)
    local results = {}
    signedSuffix = signedSuffix or "s"

    -- v1-v4 walk every count from maxCount down to 1; v5+ ("sparse") list
    -- only the counts that occur, high to low, each prefixed by the count itself
    local steps = maxCount
    if sparse then
        steps = readVarint(bytes, pos)
    end

    for step = 1, steps do
        local count = maxCount - step + 1
        if sparse then
            count = readVarint(bytes, pos)
        end

        local numGroups, err = readVarint(bytes, pos)
        if not numGroups then
            error(err)
        end

        for _ = 1, numGroups do
            local numCards, err = readVarint(bytes, pos)
            if not numCards then
                error(err)
            end

            -- set and variant are RAW BYTES (not varints)
            if pos.pos + 1 > #bytes then
                error("Unexpected EOF reading set/variant")
            end

            local setValue = bytes[pos.pos]
            pos.pos = pos.pos + 1

            local varValue = bytes[pos.pos]
            pos.pos = pos.pos + 1

            local setCode = SET_MAP_REV[setValue]
            if not setCode then
                error("Unknown set code: " .. tostring(setValue))
            end

            local variantCode = resolveVariant(varValue, signedSuffix)

            for i = 1, numCards do
                local cardNumber = readCardNumber(bytes, pos, flagged)

                table.insert(results, {
                    cardCode = setCode .. "-" .. cardNumber .. variantCode,
                    count = count
                })
            end
        end
    end

    return results
end

local function decodeChosenChampion(bytes, pos, signedSuffix, flagged)
    signedSuffix = signedSuffix or "s"

    -- Read presence flag (exactly 1 byte)
    if pos.pos > #bytes then
        return nil
    end

    local hasChampion = bytes[pos.pos]
    pos.pos = pos.pos + 1

    if hasChampion ~= 0x01 then
        -- 0x00 -> no chosen champion
        return nil
    end

    return decodeCardRef(bytes, pos, signedSuffix, flagged, "champion")
end

local function decodeAdditionalLegends(bytes, pos, signedSuffix, flagged)
    signedSuffix = signedSuffix or "s"
    local numLegends = readVarint(bytes, pos)
    local legends = {}
    for i = 1, numLegends do
        legends[i] = decodeCardRef(bytes, pos, signedSuffix, flagged, "additional legend")
    end
    return legends
end

---------------------------------------------------------------------
-- ENCODE A SECTION (main deck or sideboard)
---------------------------------------------------------------------
local function encodeDeckSection(deck, maxCount, flagged)
    local bytes = {}

    for count = maxCount, 1, -1 do
        local matching = {}
        for _, card in ipairs(deck) do
            if card.count == count then
                matching[#matching + 1] = card
            end
        end

        local groups = groupBySetAndVariant(matching)
        appendBytes(bytes, writeVarint(#groups))

        for _, group in ipairs(groups) do
            appendBytes(bytes, writeVarint(#group.cardNumbers))
            bytes[#bytes + 1] = group.set
            bytes[#bytes + 1] = group.variant

            for _, cardNumber in ipairs(group.cardNumbers) do
                writeCardNumber(bytes, cardNumber, flagged)
            end
        end
    end

    return bytes
end

local function encodeDeckSectionSparse(deck, flagged)
    local bytes = {}
    local countSeen = {}
    local counts = {}

    for _, card in ipairs(deck) do
        if card.count >= 1 and not countSeen[card.count] then
            countSeen[card.count] = true
            counts[#counts + 1] = card.count
        end
    end

    table.sort(counts, function(a, b)
        return a > b
    end)

    appendBytes(bytes, writeVarint(#counts))

    for _, count in ipairs(counts) do
        appendBytes(bytes, writeVarint(count))

        local matching = {}
        for _, card in ipairs(deck) do
            if card.count == count then
                matching[#matching + 1] = card
            end
        end

        local groups = groupBySetAndVariant(matching)
        appendBytes(bytes, writeVarint(#groups))

        for _, group in ipairs(groups) do
            appendBytes(bytes, writeVarint(#group.cardNumbers))
            bytes[#bytes + 1] = group.set
            bytes[#bytes + 1] = group.variant

            for _, cardNumber in ipairs(group.cardNumbers) do
                writeCardNumber(bytes, cardNumber, flagged)
            end
        end
    end

    return bytes
end

---------------------------------------------------------------------
-- PUBLIC API
---------------------------------------------------------------------
function M.decode(code, options)
    local rawBytes = base32Decode(code)
    if not rawBytes or #rawBytes == 0 then
        return nil
    end

    local pos = { pos = 1 }
    local signedSuffix = (options and options.signedSuffix) or "s"

    -- Header
    local FV = rawBytes[pos.pos]
    pos.pos = pos.pos + 1

    local format = bit32.band(bit32.rshift(FV, 4), 0x0F)
    local version = bit32.band(FV, 0x0F)

    if format ~= 1 then
        error("Unsupported format: " .. format)
    end

    if version > 6 then
        error("Unsupported version: " .. version)
    end

    -- v4 always flags card numbers; v5+ store a deck-level flag byte that
    -- says whether they do (only decks with R/SP cards need it)
    local flagged = version >= 4
    if version >= 5 then
        local prefixFlag = rawBytes[pos.pos]
        pos.pos = pos.pos + 1
        if prefixFlag == nil or prefixFlag > 1 then
            error("Unsupported deck prefix flag: " .. tostring(prefixFlag))
        end
        flagged = prefixFlag == 1
    end
    local sparse = version >= 5

    -- Main deck
    local main = decodeDeckSection(rawBytes, pos, 12, signedSuffix, flagged, sparse)

    -- Sideboard
    local side = {}
    if version >= 2 then
        side = decodeDeckSection(rawBytes, pos, 3, signedSuffix, flagged, sparse)
    end

    -- Chosen champion (version 3+)
    local chosenChampion = nil
    if version >= 3 then
        chosenChampion = decodeChosenChampion(rawBytes, pos, signedSuffix, flagged)
    end

    -- Additional legends (version 6+)
    local additionalLegends = nil
    if version >= 6 then
        additionalLegends = decodeAdditionalLegends(rawBytes, pos, signedSuffix, flagged)
    end

    return {
        mainDeck = main,
        sideDeck = side,
        chosenChampion = chosenChampion,
        additionalLegends = additionalLegends,
        format = format,
        version = version,
    }
end

local function validateDeckCounts(deck)
    for _, card in ipairs(deck) do
        if type(card.count) ~= "number" or card.count < 1 or math.floor(card.count) ~= card.count then
            error("Invalid card count for " .. tostring(card.cardCode) .. ": " .. tostring(card.count))
        end
    end
end

local function hasPrefix(cardCode, prefix)
    local _, number = parseCardCode(cardCode)
    return number:sub(1, #prefix) == prefix
end

local function deckHasPrefix(deck, prefix)
    for _, card in ipairs(deck) do
        if hasPrefix(card.cardCode, prefix) then
            return true
        end
    end
    return false
end

local function listHasPrefix(list, prefix)
    for _, code in ipairs(list) do
        if hasPrefix(code, prefix) then
            return true
        end
    end
    return false
end

local function maxCardCount(deck)
    local maxCount = 0
    for _, card in ipairs(deck) do
        if card.count > maxCount then
            maxCount = card.count
        end
    end
    return maxCount
end

function M.encode(mainDeck, sideDeck, chosenChampion, additionalLegends)
    mainDeck = mainDeck or {}
    sideDeck = sideDeck or {}
    additionalLegends = additionalLegends or {}

    validateDeckCounts(mainDeck)
    validateDeckCounts(sideDeck)

    for _, legend in ipairs(additionalLegends) do
        if type(legend) ~= "string" or #legend == 0 then
            error("Invalid additional legend: " .. tostring(legend))
        end
    end

    local hasChampion = chosenChampion ~= nil and chosenChampion ~= ""
    local needsV4 = deckHasPrefix(mainDeck, "R")
        or deckHasPrefix(sideDeck, "R")
        or (hasChampion and hasPrefix(chosenChampion, "R"))
        or listHasPrefix(additionalLegends, "R")
    local anySpecial = deckHasPrefix(mainDeck, "SP")
        or deckHasPrefix(sideDeck, "SP")
        or (hasChampion and hasPrefix(chosenChampion, "SP"))
        or listHasPrefix(additionalLegends, "SP")
    local needsV5 = maxCardCount(mainDeck) > 12 or maxCardCount(sideDeck) > 3
    local needsV6 = #additionalLegends > 0

    local version = 3
    if needsV6 then
        version = 6
    elseif needsV5 or anySpecial then
        version = 5
    elseif needsV4 then
        version = 4
    end

    local flagged = needsV4 or anySpecial
    local bytes = {}

    -- Format 1 + selected version
    bytes[#bytes + 1] = bit.bor(bit.lshift(1, 4), version)

    if version >= 5 then
        bytes[#bytes + 1] = flagged and 1 or 0
        appendBytes(bytes, encodeDeckSectionSparse(mainDeck, flagged))
        appendBytes(bytes, encodeDeckSectionSparse(sideDeck, flagged))
    else
        appendBytes(bytes, encodeDeckSection(mainDeck, 12, flagged))
        appendBytes(bytes, encodeDeckSection(sideDeck, 3, flagged))
    end

    if hasChampion then
        bytes[#bytes + 1] = 0x01
        appendBytes(bytes, encodeCardRef(chosenChampion, flagged, "chosen champion"))
    else
        bytes[#bytes + 1] = 0x00
    end

    if version >= 6 then
        appendBytes(bytes, writeVarint(#additionalLegends))
        for _, legend in ipairs(additionalLegends) do
            appendBytes(bytes, encodeCardRef(legend, flagged, "additional legend"))
        end
    end

    return base32Encode(bytes)
end

DeckCodes = M
decode = M.decode
encode = M.encode

function decode_json(params)
  local code = params.code
  local decoded = M.decode(code, params.options)
  if not decoded then
    return nil -- not a deck code
  end
  return JSON.encode(decoded)
end

function onLoad(saved_data)
  Global.setVar('Riftbound_DeckCodes', self)
end