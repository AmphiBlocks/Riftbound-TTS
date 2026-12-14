MIN_VALUE = 0
MAX_VALUE = 21

local val = 0
local color = ""

-- ---------- LOAD / SAVE ----------

function onLoad(saved_data)
    color = self.getName():match("^%S+") or ""

    if saved_data ~= "" then
        local ok, data = pcall(JSON.decode, saved_data)
        if ok and data and data[1] then
            val = data[1]
        end
    end

    rebuildUI()
    createButtons()
end

function updateSave()
    self.script_state = JSON.encode({ val })
end

-- ---------- UI ----------

function rebuildUI()
    local fontColor = getFontColor(val)

    local xml = [[
    <Panel width="800" height="800" position="0 50 -60" rotation="180 180 0">
        <Text
            id="score"
            text="]] .. val .. [["
            fontSize="420"
            fontStyle="Bold"
            alignment="MiddleCenter"
            color="]] .. fontColor .. [["
        />
    </Panel>
    ]]

    self.UI.setXml(xml)
end

function getFontColor(v)
    if v == 5 then return "#FFFF00" end
    if v == 6 then return "#FFCC00" end
    if v == 7 then return "#FF8800" end
    if v == 8 then return "#00FF00" end
    return "#FFFFFF"
end

-- ---------- BUTTONS ----------

function createButtons()
    self.clearButtons()

    -- Single invisible button that handles both clicks
    self.createButton({
        click_function = "onClick",
        function_owner = self,
        position = {0, 0.4, 0},
        width = 1400,
        height = 2200,
        color = {0,0,0,0},
        tooltip = self.getName()
    })
end

function onClick(_, player_color, alt_click)
    local delta = alt_click and -1 or 1
    setValue(val + delta, player_color)
end

-- ---------- LOGIC ----------

function setValue(newVal, player_color)
    newVal = math.max(MIN_VALUE, math.min(MAX_VALUE, newVal))
    if newVal == val then return end

    if val<newVal then broadcastToAll(color.." Player scores! ("..newVal.." points)", {1, 1, 0}) end
    if val>newVal then broadcastToAll(color.." Player loses a point! ("..newVal.." points)", {1, 1, 0}) end

    val = newVal
    rebuildUI()
    createButtons()    
    updateSave()

    Global.call("onAdjustScoreRemote", {
        player_color = player_color,
        new_score = val
    })
end

-- ---------- UTIL ----------

function reset_val()
    val = 0
    rebuildUI()
    createButtons()
    updateSave()
end

self.max_typed_number = 99
function onNumberTyped(_, int)
    setValue(int)
end