local PACK_SET_CONFIG = {
  RAD = {
    label = "RAD",
    image = "https://steamusercontent-a.akamaihd.net/ugc/12595648246541048523/D91923A2FB9C4D07EFEA74057345832F11A559CC/",
  },
  VEN = {
    label = "VEN",
    image = "https://steamusercontent-a.akamaihd.net/ugc/12058968815963453462/DE7AA1284AB0B9199935F71568500DA1168D3E16/",
  },
  SFD = {
    label = "SFD",
    image = "https://steamusercontent-a.akamaihd.net/ugc/14410242526919890640/D7B6EB271552D25B8718DEB4E05F84577822AB00/",
  },
  OGN = {
    label = "OGN",
    image = "https://steamusercontent-a.akamaihd.net/ugc/18145712918562890733/12DCF9231FFDEF5ED47C92AC8E18B8AD48220080/",
  },
  UNL = {
    label = "UNL",
    image = "https://steamusercontent-a.akamaihd.net/ugc/12817711439876771065/1D7EBB383E7B5E6376302E425E3E516E18E990E3/",
  },
}

local current_setcode = "RAD"
local PACK_STATE_KEY = "rb_pack_set"

local function parseGMNotesSafe(raw)
  if not raw or raw == "" then return {} end
  local ok, parsed = pcall(JSON.decode, raw)
  if ok and type(parsed) == "table" then
    return parsed
  end
  return {}
end

local function readSetcodeFromGMNotes()
  local data = parseGMNotesSafe(self.getGMNotes())
  local candidate = data[PACK_STATE_KEY]
  if PACK_SET_CONFIG[candidate] then
    return candidate
  end
  return nil
end

local function buildGMNotesForSet(setcode)
  local data = parseGMNotesSafe(self.getGMNotes())
  data[PACK_STATE_KEY] = setcode
  return JSON.encode(data)
end

local function writeSetcodeToGMNotes()
  self.setGMNotes(buildGMNotesForSet(current_setcode))
end

local function rebuildSelfForSet(setcode, player_color)
  local cfg = PACK_SET_CONFIG[setcode]
  if not cfg then return end

  local data = self.getData()
  data.Nickname = "Flip it to rip it"
  data.GMNotes = buildGMNotesForSet(setcode)
  if type(data.CustomMesh) == "table" then
    data.CustomMesh.DiffuseURL = cfg.image
  end

  local pos = self.getPosition()
  local rot = self.getRotation()
  local lock = self.getLock()
  local scale = self.getScale()

  spawnObjectData({
    data = data,
    position = pos,
    rotation = rot,
    callback_function = function(new_obj)
      new_obj.setLock(lock)
      new_obj.setScale(scale)
      if player_color then
        broadcastToColor("Booster set to " .. cfg.label, player_color, {0.6, 1, 0.6})
      end
    end
  })

  self.destruct()
end

local function setPackSet(new_setcode, player_color)
  if not PACK_SET_CONFIG[new_setcode] then return end
  current_setcode = new_setcode
  rebuildSelfForSet(new_setcode, player_color)
end

function onSave()
  return JSON.encode({ setcode = current_setcode })
end

function onLoad(saved_data)
  local gm_setcode = readSetcodeFromGMNotes()
  if gm_setcode then
    current_setcode = gm_setcode
  elseif saved_data and saved_data ~= "" then
    local ok, state = pcall(JSON.decode, saved_data)
    if ok and type(state) == "table" and PACK_SET_CONFIG[state.setcode] then
      current_setcode = state.setcode
    end
  end

  self.clearContextMenu()
  self.addContextMenuItem("Set to RAD", function(player_color) setPackSet("RAD", player_color) end)
  self.addContextMenuItem("Set to VEN", function(player_color) setPackSet("VEN", player_color) end)
  self.addContextMenuItem("Set to SFD", function(player_color) setPackSet("SFD", player_color) end)
  self.addContextMenuItem("Set to OGN", function(player_color) setPackSet("OGN", player_color) end)
  self.addContextMenuItem("Set to UNL", function(player_color) setPackSet("UNL", player_color) end)

  writeSetcodeToGMNotes()
  self.setName("Flip it to rip it")
end

function onObjectRotate(rotated_object, spin, flip, player_color, old_spin, old_flip)
  if flip ~= old_flip and rotated_object == self then
    Global.call("RipBoosterPack", { player_color = player_color, object = self, setcode = current_setcode })
  end
end
