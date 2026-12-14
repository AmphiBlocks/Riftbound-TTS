-- usage: lua test_global_decode.lua <repo root>
-- Exercises Global's DecodeDeckCodeToTables guard in isolation.
local root = arg[1]
dofile(root .. "/tests/lua/compat.lua")
local gsrc = readfile(root .. "/src/global/LuaScript.lua")
local fn = gsrc:match("(function DecodeDeckCodeToTables%(code%).-\nend)")
T.ok(fn ~= nil, "found DecodeDeckCodeToTables in global script")
JSON = { decode = function(s) if s == "null" then return nil end; return { decoded_from = s } end }

local function run(label, mod, expect_table)
  Riftbound_DeckCodes = mod
  Global = { getVar = function() return nil end }
  assert(load(fn))()
  local ok, r = pcall(DecodeDeckCodeToTables, "X")
  T.ok(ok and ((type(r) == "table") == expect_table), "global decode: " .. label,
       "ok=" .. tostring(ok) .. " result=" .. tostring(r))
end
run("deck-code object missing -> nil", nil, false)
run("object returns nothing -> nil", { call = function() return nil end }, false)
run("object throws -> nil", { call = function() error("boom") end }, false)
run("object returns JSON null -> nil", { call = function() return "null" end }, false)
run("valid decode -> table", { call = function() return "{...}" end }, true)
T.done("global decode")
