function onLoad()
    self.interactable = false
    self.UI.setXml("")
end

function imprintRemote(params)
  imprint(params.obj, params.player_color)
end

function imprint(obj, player_color)
  if obj then
    updateBattlefieldUI(obj.getName(), obj.getDescription())
  else
    self.UI.setXml("") -- clear UI
  end
end

function updateBattlefieldUI(title, effect)
    local PANEL_WIDTH      = 3000
    local PANEL_HEIGHT     = 400
    local PANEL_SCALE      = 0.1
    local TITLE_FONT_SIZE  = 80
    local EFFECT_FONT_SIZE = 60
    local TEXT_COLOR       = "#FFFFFF"
    local OUTLINE_COLOR    = "rgba(0,0,0,1)"

    local function makePanel(pos, rot)
        return {
            tag = "Panel",
            attributes = {
                anchor   = "LowerMiddle",
                position = pos,
                rotation = rot,
                width    = PANEL_WIDTH,
                height   = PANEL_HEIGHT,
                scale    = PANEL_SCALE,
            },
            children = {
                {
                    tag = "VerticalLayout",
                    attributes = {
                        childForceExpandHeight = false,
                        childAlignment         = "LowerCenter",
                    },
                    children = {
                        {
                            tag = "Text",
                            attributes = {
                                text      = title,
                                fontSize = TITLE_FONT_SIZE,
                                color     = TEXT_COLOR,
                                alignment = "LowerCenter",
                                wrap      = true,
                                outline   = OUTLINE_COLOR,
                            }
                        },
                        {
                            tag = "Text",
                            attributes = {
                                text      = effect,
                                fontSize = EFFECT_FONT_SIZE,
                                color     = TEXT_COLOR,
                                alignment = "LowerCenter",
                                wrap      = true,
                                outline   = OUTLINE_COLOR,
                            }
                        },
                    }
                }
            }
        }
    end

    self.UI.setXmlTable({
        makePanel("0 67 -25", "0 0 180"),
        makePanel("0 -67 -25", "0 0 0"),
    })
end