status_token_modes = {
    ["Float"] = "https://steamusercontent-a.akamaihd.net/ugc/12603962990235933102/35BFB67B408A229113E87E51AE32592273A2155A/",
    ["Mighty"] = "https://steamusercontent-a.akamaihd.net/ugc/9466263804734080223/7783378230D05122F13D909AD1BEC54A0193C710/",
    ["Ganking"] = "https://steamusercontent-a.akamaihd.net/ugc/13595869276222322351/8126866066A0C1517EB949F4481123CE1E23541B/",
    ["Hidden"] = "https://steamusercontent-a.akamaihd.net/ugc/9282182403135233141/3C9D66DD201D1B16857845C11832D93D0F864225/",
    ["Deflect"] = "https://steamusercontent-a.akamaihd.net/ugc/17587493008513316502/A2D63AD34B755097D2C60E6AF25005169A52159B/",
    ["Deathknell"] = "https://steamusercontent-a.akamaihd.net/ugc/10411708337604808672/84794C48D3251093EB5729CBB66A875FCD8EB2DE/",
    ["Temporary"] = "https://steamusercontent-a.akamaihd.net/ugc/11014272529216860740/746F1721516E64A68D597767A35F66911CCFFC02/",
    ["Tank"] = "https://steamusercontent-a.akamaihd.net/ugc/17488271310462753863/C5398C69A83CD877EE8EA719731710893F53453E/",
    ["Assault"] = "https://steamusercontent-a.akamaihd.net/ugc/11986826304869004265/DC1FA302EB6E57CB7E61776E198C62E86B72D725/",
    ["Assault 3"] = "https://steamusercontent-a.akamaihd.net/ugc/12919208068904869458/97B8862AAF53B9E194E24ACB7EBD4691D6559186/",
    ["Shield"] = "https://steamusercontent-a.akamaihd.net/ugc/11491241060871351556/B653DDB03D9D0C5F1479A3CE56756392AFB951E0/",
    ["Shield 3"] = "https://steamusercontent-a.akamaihd.net/ugc/10446144312172833824/B94544E4AE0179C8862493573ED09B0F7C8B9B70/",
}

status_token_modes_by_number = {}
status_token_numbers_by_mode = {}
num_token_types = 0

current_mode = "Mighty"
current_mode_number = 1

function findKeyByValue(table, value)
    for key, val in pairs(table) do
        if val == value then
            return key
        end
    end
    return nil
end

function onLoad()
    status_token_modes_by_number = {}
    status_token_numbers_by_mode = {}
    num_token_types = 0
    for mode, _ in pairs(status_token_modes) do
        self.addContextMenuItem("Switch to " .. mode, function() setTokenImage(mode) end)
        num_token_types = num_token_types + 1
        status_token_modes_by_number[num_token_types] = mode
        status_token_numbers_by_mode[mode] = num_token_types
    end
    self.addTag("StatusToken")
end

function setTokenImage(mode)
    local custom = self.getCustomObject()
    custom.image = status_token_modes[mode]
    self.setCustomObject(custom)
    self.setName(mode .. " Token")
    self.reload()
    current_mode = mode
    current_mode_number = status_token_numbers_by_mode[mode]
end

function onNumberTyped(player_color, number)
  if (number==0) then
      number = (current_mode_number % num_token_types)+1
  end
  setTokenImage(status_token_modes_by_number[number])
  return true
end

function getCorrectRotation()
  local sideOfTable = self.getPosition().z > 0
  return sideOfTable and {0,0,0} or {0,180,0}
end

function onDrop(color)
    self.setRotationSmooth(getCorrectRotation(), false, true)
end

function onRotate(spin, flip, player_color, old_spin, old_flip)
  local tokenPos = self.getPosition()

  local closest, bestDist = nil, 2.0  -- only within 1 unit
  for _, obj in ipairs(getAllObjects()) do
    if obj.tag == "Card" and not obj.hasTag("StatusToken") then
      local d = (obj.getPosition() - tokenPos):magnitude()
      if d < bestDist then
        closest, bestDist = obj, d
      end
    end
  end

  if closest then
    local r = closest.getRotation()
    local sideOfTable = self.getPosition().z > 0
    if sideOfTable then
      r.y = (r.y + spin) % 360
    else
      r.y = (r.y - spin) % 360
    end
    closest.setRotationSmooth(r, false, true)
  end

  Wait.time(function()
    self.setRotationSmooth(getCorrectRotation(), false, true)
  end, 0.1)
end
