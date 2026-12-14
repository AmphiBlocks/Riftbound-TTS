-- Test-only stand-ins for things Tabletop Simulator (MoonSharp, Lua 5.2 semantics) provides.
-- bit32: built into Lua 5.2 and MoonSharp; Lua 5.3+ needs a shim. The shim is compiled with
-- load() so this file still parses on Lua 5.2 (which has no bitwise operators).
if not bit32 then
  bit32 = load([[return {
    band = function(a, b) return a & b end,
    bor = function(a, b) return a | b end,
    bxor = function(a, b) return a ~ b end,
    lshift = function(a, n) return (a << n) & 0xFFFFFFFF end,
    rshift = function(a, n) return (a & 0xFFFFFFFF) >> n end,
  }]])()
end

-- Minimal test helpers
T = { pass = 0, fail = 0 }
function T.ok(cond, label, detail)
  if cond then
    T.pass = T.pass + 1
    print("PASS  " .. label)
  else
    T.fail = T.fail + 1
    print("FAIL  " .. label .. (detail and ("  -> " .. tostring(detail)) or ""))
  end
end
function T.done(name)
  print(string.format("%s: %d pass / %d fail", name, T.pass, T.fail))
  os.exit(T.fail == 0 and 0 or 1)
end

function readfile(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  return s
end

-- TTS's JSON.encode/decode stand-in: encode returns an opaque string handle, decode
-- returns the original table, so the string-typed contract between objects is kept.
local json_registry = {}
JSON = {
  encode = function(t)
    json_registry[#json_registry + 1] = t
    return "json#" .. #json_registry
  end,
  decode = function(s)
    if s == "null" then return nil end
    return json_registry[tonumber(tostring(s):match("^json#(%d+)$") or "")]
  end,
}

-- Load a TTS object script into its own environment (TTS gives each object its own globals).
function load_object_script(path, extra)
  local env = setmetatable({}, { __index = _G })
  env.self = { setVar = function() end, getVar = function() end }
  env.Global = { setVar = function() end, getVar = function() end, call = function() end }
  env.JSON = JSON
  for k, v in pairs(extra or {}) do env[k] = v end
  local chunk = assert(load(readfile(path), "@" .. path, "t", env))
  chunk()
  return env
end
