
prop_id = "riftbound-card-menu"
version = "1.0.0"

local encoder
do
	local mt = {
		__index = function(self, index)
			return function(args) return rawget(self, "object").call("API" .. index, args) end
		end
	}

	encoder = function()
		local object = Global.getVar("Encoder")
		return object ~= nil and setmetatable({ object = object }, mt) or nil
	end
end

local function register_module()
	local enc = encoder()
	if enc == nil then return end

	if tonumber(enc.object.getVar("version"):match("%d+%.%d+")) < 4.4 then
		broadcastToAll("encoder version must be >=4.4", { 1, 0, 0, 1 })
		error("bad encoder version")
	end

	enc.registerProperty {
		propID = prop_id,
		name = "Card Menu",
		values = { "riftbound_might", "riftbound_cards_equipped", "riftbound_equipped_spawns"  },
		tags = "basic,counter",
		visible = false,
		visible_in_hand = 0,

		funcOwner = self,
		activateFunc = "",
	}

	enc.registerValue {
		valueID = "riftbound_might",
		validType = "nil",
		desc = "",
		default = {},
	}

	enc.registerValue {
		valueID = "riftbound_cards_equipped",
		validType = "nil",
		desc = "",
		default = {},
	}

	enc.registerValue {
	    valueID = "riftbound_equipped_spawns",
	    validType = "nil",
	    desc = "Cached GMNotes.spawn of equipped cards",
	    default = {}
	}

end

buffZoneGuid = "2fad01"
function isObjectInBuffZone(obj)
		local isInBuffZone = false
		local isInChampionZone = false
    if not obj then return false end
    for _, z in ipairs(obj.getZones()) do
        if z.guid == buffZoneGuid then
            isInBuffZone = true
        end
				if z.getName() == "MaterialDeckZone" then
					isInChampionZone = true
				end
    end
    return isInBuffZone and not isInChampionZone
end

function init_card(card)
	if card.tag ~= "Card" or card.getName()=="Quick Actions Panel" then return end
	if card.getVar('noencode') ~= nil and card.getVar('noencode') == true then return end

	local gm_notes = parseGMNotes(card.getGMNotes())
	if not gm_notes["type"] or gm_notes["type"]=="rune" then return end

	local enc = encoder()
	if enc == nil then return end

	if not enc.objectExists { obj = card } then enc.encodeObject { obj = card } end

	if not enc.propertyExists { propID = prop_id } then return end

	if not enc.objIsPropEnabled { obj = card, propID = prop_id } then
		enc.objEnableProp { obj = card, propID = prop_id }
		enc.rebuildButtons { obj = card }
	end
end

equip_rows = 3

local function equipped_offset(i)
	local col = math.floor(i / equip_rows)
	local row = i % equip_rows
	return Vector(-1.85 - 1.35 * col, 0.07 + row * (-0.05 / equip_rows), -0.58 + row * (1.7 / equip_rows))
end

local function attachment_guid(attached)
	if attached and type(attached.getGUID) == "function" then
		return attached.getGUID()
	elseif type(attached) == "table" then
		return attached.guid
	end
	return nil
end

local function normalize_equipped_cards(host, data)
	data.riftbound_cards_equipped = data.riftbound_cards_equipped or {}
	local raw = data.riftbound_cards_equipped

	if type(raw.slot_count) == "number" and type(raw.slots) == "table" then
		return raw
	end

	local migrated = { slot_count = 0, slots = {} }
	if type(raw) == "table" and #raw > 0 and type(raw[1]) == "number" then
		local atts = host.getAttachments() or {}
		for i, idx in ipairs(raw) do
			local guid = attachment_guid(atts[idx])
			migrated.slot_count = i
			migrated.slots[i] = (type(guid) == "string" and guid ~= "") and guid or false
		end
	elseif type(raw) == "table" then
		for i, guid in ipairs(raw) do
			migrated.slot_count = i
			migrated.slots[i] = (type(guid) == "string" and guid ~= "") and guid or false
		end
	end

	data.riftbound_cards_equipped = migrated
	return migrated
end

local function slot_guid(slot_data, slot)
	if not slot_data or type(slot_data.slots) ~= "table" then return nil end
	local v = slot_data.slots[slot]
	return (type(v) == "string" and v ~= "") and v or nil
end

local function first_empty_slot(slot_data)
	local limit = math.max(slot_data.slot_count or 0, 0)
	for i = 1, limit do
		if not slot_guid(slot_data, i) then
			return i
		end
	end
	return limit + 1
end

local function count_occupied_slots(slot_data)
	local n = 0
	local limit = math.max(slot_data.slot_count or 0, 0)
	for i = 1, limit do
		if slot_guid(slot_data, i) then n = n + 1 end
	end
	return n
end

local function guid_to_attachment_index(host)
	local map = {}
	for i, attached in ipairs(host.getAttachments() or {}) do
		local guid = attachment_guid(attached)
		if type(guid) == "string" and guid ~= "" then
			map[guid] = i
		end
	end
	return map
end

local MAX_EQUIP_SLOTS = 18

local function add_host_slot_unequip_buttons(host, slot_data)
	local max_slots = math.min(slot_data.slot_count or 0, MAX_EQUIP_SLOTS)
	for i = 1, max_slots do
		if slot_guid(slot_data, i) then
			local slot_pos = equipped_offset(i - 1)
		host.createButton({
			label = "X",
			position = {-(slot_pos.x + 0.55), 0.30, slot_pos.z - 0.20},
			scale = {0.40, 0.40, 0.40},
			width = 320,
			height = 320,
			color = {0.15, 0.15, 0.15, 1},
			font_color = {1, 1, 1, 1},
			font_size = 240,
			tooltip = "Unequip",
			click_function = "unequip_equipped_slot_" .. tostring(i),
			function_owner = self,
		})
		end
	end
end

function equip_to_overlapped_card(obj, player_color, alt_click)
    if not obj or obj.tag ~= "Card" then return end

		local source_notes = parseGMNotes(obj.getGMNotes())
		local is_empower_token = source_notes.slug == "VEN-T01"
		local card_scale = obj.getScale()[1]
		local equipped_card_scale = card_scale/1.618

    local enc = encoder()
    if enc == nil then return end

    -- Find overlapping cards beneath this equipment
    local hits = Physics.cast({
        origin       = obj.getPosition() + Vector(0, 0.2, 0),
        direction    = {0, -1, 0},
        max_distance = 1.5,
        type         = 3, -- box
        size         = {2.5*card_scale, 0.2, 3*card_scale}, -- roughly card footprint
        debug        = false,
    })

    local candidates = {}

    for _, hit in ipairs(hits) do
        local hitObj = hit.hit_object
				if hitObj and hitObj ~= obj and hitObj.tag == "Card" and not hitObj.is_face_down then
					local parsednotes = parseGMNotes(hitObj.getGMNotes())
					local target_type = type(parsednotes.type) == "string" and parsednotes.type:lower() or ""
					local is_empower_target = parsednotes.might
						or target_type == "legend"
						or target_type == "gear"
						or target_type == "signature gear"
	        if parsednotes.might or (is_empower_token and is_empower_target) then
	            table.insert(candidates, hitObj)
	        end
				end
    end

    if #candidates == 0 then
        broadcastToColor("No valid card to equip to.", player_color, {1,0.4,0.4})
        return
    end

    -- Choose top-left-most card
    table.sort(candidates, function(a, b)
        local pa = a.getPosition()
        local pb = b.getPosition()

        if math.abs(pa.x - pb.x) > 0.01 then
            return pa.x < pb.x
        end
        return pa.z > pb.z
    end)

    local target = candidates[1]

    -- Ensure encoder data exists
    if not enc.objectExists { obj = target } then
        enc.encodeObject { obj = target }
    end

    if not enc.objIsPropEnabled { obj = target, propID = prop_id } then
        enc.objEnableProp { obj = target, propID = prop_id }
    end

    local data = enc.objGetPropData { obj = target, propID = prop_id }
    local slot_data = normalize_equipped_cards(target, data)
		data.riftbound_might = data.riftbound_might or {}
		data.riftbound_equipped_spawns = data.riftbound_equipped_spawns or {}

		-- snapshot GMNotes of the gear
		if obj.getGMNotes() ~= "" then
				local parsednotes = parseGMNotes(obj.getGMNotes())
				if parsednotes.spawn then
					table.insert(data.riftbound_equipped_spawns, parsednotes.spawn)
				end
		end

    -- Position + attach
    local slot = first_empty_slot(slot_data)
    if slot > MAX_EQUIP_SLOTS then
        broadcastToColor("No equip slots available.", player_color, {1,0.4,0.4})
        return
    end
    local offsetIndex = slot - 1
    local angles = target.getRotation()

    obj.setPosition(target.positionToWorld(equipped_offset(offsetIndex)))
    obj.setRotation(angles, false, false)
    obj.setScale({equipped_card_scale,equipped_card_scale,equipped_card_scale})
    obj.locked = true

    target.addAttachment(obj)

    slot_data.slot_count = math.max(slot_data.slot_count or 0, slot)
    slot_data.slots[slot] = obj.getGUID()

    broadcastToColor(
        "Equipped to " .. (target.getName() or "card"),
        player_color,
        {0.6, 0.9, 1}
    )

		Global.call("onEquipGearRemote", { unit_object = target, gear_object = obj, player_color = player_color })

		local targetparsednotes={}
		if obj.getGMNotes() ~= "" then
			targetparsednotes = Global.call("parseGMNotes", target.getGMNotes())
			if targetparsednotes.might then
				data.riftbound_might.original_might = targetparsednotes.might
			end
		end

		local gearparsednotes={}
		if obj.getGMNotes() ~= "" then
			gearparsednotes = Global.call("parseGMNotes", obj.getGMNotes())
			if gearparsednotes.might_delta then
				data.riftbound_might.gear_might_delta = gearparsednotes.might_delta + (data.riftbound_might.gear_might_delta or 0)
			end
		end

		enc.objSetPropData { obj = target, propID = prop_id, data = data }
		enc.rebuildButtons { obj = target }
end

function imprint_to_overlapped_battlefield(obj, player_color, alt_click)
    if not obj then return end
    local hits = Physics.cast({
        origin       = obj.getPosition()+vector(0,3,0),
        direction    = {0, -1, 0},
        max_distance = 5,
        type         = 1, -- ray
    })

    local candidates = {}

    for _, hit in ipairs(hits) do
        local hitObj = hit.hit_object
				local hitObjName = hitObj.getName()
        if hitObj
            and hitObj ~= obj
            and hitObj.tag == "Tile"
						and hitObjName
						and hitObjName:match("Battlefield")
        then
            table.insert(candidates, hitObj)
        end
    end

    if #candidates == 0 then
        broadcastToColor("No battlefield to imprint on.", player_color, {1,0.4,0.4})
        return
    end

    -- Choose topmost (highest Y)
    table.sort(candidates, function(a, b)
        return a.getPosition().y > b.getPosition().y
    end)

    local battlefield = candidates[1]

    -- Call imprint safely
    local ok, err = pcall(function()
        battlefield.call("imprintRemote", { obj = obj, player_color = player_color })
    end)

    if not ok then
        broadcastToColor("Battlefield cannot be imprinted.", player_color, {1,0.4,0.4})
        print("[IMPRINT ERROR]", err)
        return
    end

		obj.setPositionSmooth(battlefield.getPosition()+vector(0,0.4,0), false, true)
		obj.setRotationSmooth(battlefield.getRotation()+vector(0,90,0), false, true)
		obj.alt_view_angle = {0, 180, -90}
    broadcastToColor(
        "Imprinted onto battlefield.",
        player_color,
        {0.6, 1, 0.6}
    )
end

ICON_URL = "https://steamusercontent-a.akamaihd.net/ugc/9257794450975868483/676E45F977E7D9200D25263512D57E2C97BA9176/"
function updateCardUI(obj)
		local enc = encoder()
    local menu_properties = enc.objGetPropData { obj = obj, propID = prop_id }

		if menu_properties.riftbound_might and menu_properties.riftbound_might.original_might then

			local originalMight = menu_properties.riftbound_might.original_might
			local mightTempDiff = menu_properties.riftbound_might.temp_might_delta or 0
			local mightGearDiff = menu_properties.riftbound_might.gear_might_delta or 0

			local totalMight = originalMight + mightTempDiff + mightGearDiff

	  	-- Determine text color based on count relative to original might
	    local textColor = "white" -- Default color when equal to original
			if mightTempDiff > 0 then
	        textColor = "rgba(0,200,0,1)" -- Green color when above original
	    elseif mightTempDiff < 0 then
	        textColor = "rgba(200,0,0,1)" -- Red color when below original
			elseif mightGearDiff > 0 then
		       textColor = "rgba(0,200,200,1)" -- Blue color when Equipped
			end

	    -- Calculate proper aspect ratio based on the original image dimensions (1659x873)
	    local imageRatio = 873 / 1659 -- height/width ratio
	    local imageWidth = 160
	    local imageHeight = imageWidth * imageRatio

	    -- Show counter with icon and outlined text - always visible for unit cards
			local xmlUI = [[
			<Defaults>
			    <Text color="]] .. textColor .. [[" fontSize="70" fontStyle="Bold" alignment="MiddleCenter" outline="rgba(0,0,0,1)" outlineSize="3 3" />
			</Defaults>

			<!-- Current Might (always visible) -->
			<Panel position="-60 -130 -100" width="200" height="100" scale="0.6 0.6 0.6" rotation="180 180 0">
			    <Image image="]] .. ICON_URL .. [[" color="white" width="]] .. imageWidth .. [[" height="]] .. imageHeight .. [[" preserveAspect="true" />
			    <Text position="37 0 2" fontSize="80" outline="true" outlineSize="2 2">]] .. totalMight .. [[</Text>
			</Panel>

			<!-- Original Might (only shown if mightTempDiff ~= 0) -->
			]]

			if mightTempDiff ~= 0 or mightGearDiff ~= 0 then
			    xmlUI = xmlUI .. [[
			    <Panel id="originalMightPanel" position="-77 -85 -100" width="200" height="100" scale="0.4 0.4 0.4" rotation="180 180 0">
			        <Image image="]] .. ICON_URL .. [[" color="white" width="]] .. imageWidth .. [[" height="]] .. imageHeight .. [[" preserveAspect="true" />
			        <Text position="37 0 2" fontSize="80" outline="true" outlineSize="2 2" color="#888888">]] .. originalMight .. [[</Text> <!-- Greyed out to indicate "old" value -->
			    </Panel>
			    ]]
			end

			xmlUI = xmlUI .. [[
			]]

			obj.UI.setXml(xmlUI)
		end
end

function adjust_might(obj, player_color, alt_click, temp_delta_delta)
	local enc = encoder()
	if enc == nil then return end
	local menu_properties = enc.objGetPropData { obj = obj, propID = prop_id }
	local might_data = menu_properties.riftbound_might or {}
	local original_might = might_data.original_might or 0
	local temp_might_delta = might_data.temp_might_delta or 0
	local gear_might_delta = might_data.gear_might_delta or 0
	might_data.temp_might_delta = temp_might_delta+temp_delta_delta
	enc.objSetPropData { obj = obj, propID = prop_id, data = { riftbound_might = might_data } }
	Global.call("onAdjustMightRemote", {
			obj = obj,
			total_might = original_might+temp_might_delta+gear_might_delta
	})
	updateCardUI(obj)
end

function increase_might(obj, player_color, alt_click)
	adjust_might(obj, player_color, alt_click, 1)
end

function decrease_might(obj, player_color, alt_click)
	adjust_might(obj, player_color, alt_click, -1)
end

function reset_might(obj, player_color, alt_click)
	local enc = encoder()
	if enc == nil then return end
	local menu_properties = enc.objGetPropData { obj = obj, propID = prop_id }
	local might_data = menu_properties.riftbound_might or {}
	local original_might = might_data.original_might or 0
	local temp_might_delta = might_data.temp_might_delta or 0
	local gear_might_delta = might_data.gear_might_delta or 0
	might_data.temp_might_delta = 0
	enc.objSetPropData { obj = obj, propID = prop_id, data = { riftbound_might = might_data } }
	Global.call("onAdjustMightRemote", {
			obj = obj,
			total_might = original_might+temp_might_delta+gear_might_delta
	})
	updateCardUI(obj)
end


-- Parse gmNotes JSON
function parseGMNotes(gmNotes)
    local success, data = pcall(JSON.decode, gmNotes)
    return success and data or {}
end

local function getSpawnNotes(obj)
    -- 1) Unit itself
    if obj.getGMNotes() ~= "" then
				local parsednotes = parseGMNotes(obj.getGMNotes())
				if parsednotes.spawn then
					return parsednotes.spawn
				end
    end

    -- 2) Cached equipped gear notes
    local enc = encoder()
    if not enc then return nil end

    local props = enc.objGetPropData { obj = obj, propID = prop_id }
    local equippedSpawns = props and props.riftbound_equipped_spawns or {}

    for _, spawn in ipairs(equippedSpawns) do
        if spawn ~= "" then
           return spawn
        end
    end

    return nil
end

function refreshButtons(obj)
	if obj.tag ~= "Card" or obj.getName() == "flourish" then return end
	local enc = encoder()
	if enc == nil then return end

	local flip = enc.getFlip { obj = obj } or 1
	if flip == -1 then return end

  if not isObjectInBuffZone(obj) then return end

	local parsednotes={}
	if obj.getGMNotes() ~= "" then
		parsednotes = Global.call("parseGMNotes", obj.getGMNotes())
	end

	local menu_properties = enc.objGetPropData { obj = obj, propID = prop_id }
	local slot_data = normalize_equipped_cards(obj, menu_properties)
	local occupied_slots = count_occupied_slots(slot_data)
	if occupied_slots > 0 then
		obj.createButton {
			label = "X",
			position = {1.65, 0.3, -1.4},
			scale = {0.45, 0.45, 0.45},
			width = 550,
			height = 550,
			color = {0.15, 0.15, 0.15, 1},
			font_color = {1, 1, 1, 1},
			font_size = 420,

			tooltip = "unequip all",

			click_function = 'unequip_all',
			function_owner = self,
		}

		if occupied_slots > 1 then
			add_host_slot_unequip_buttons(obj, slot_data)
		end
	end

	if parsednotes.might then
		local might_data = menu_properties.riftbound_might or {}
		might_data["original_might"] = parsednotes.might
		enc.objSetPropData { obj = obj, propID = prop_id, data = { riftbound_might = might_data } }

		if (might_data.temp_might_delta ~=0 or might_data.gear_might_delta~=0) then
			obj.createButton({
					function_owner = self,
					label = "+",
					position = {0.9, 0.5, -0.8},
					scale = {1, 1, 0.8},
					width = 280,
					height = 280,
					color = {0.1, 0.6, 0.1, 0},
					font_size = 400,
					font_color = {1, 1, 1, 1},
					tooltip = "Reset Might",
					click_function = "reset_might"
			})
		end

		obj.createButton({
				function_owner = self,
				label = "+",
				position = {0.9, 0.5, -0.4},
				scale = {1, 1, 0.8},
				width = 280,
				height = 280,
				color = {0.1, 0.6, 0.1, 1},
				font_size = 400,
				font_color = {1, 1, 1, 1},
				tooltip = "Increase might",
				click_function = "increase_might"
		})

		obj.createButton({
				function_owner = self,
				label = "-",
				position = {0.9, 0.5, 0.05},
				scale = {1, 1, 0.8},
				width = 280,
				height = 280,
				color = {0.7, 0.1, 0.1, 1},
				font_size = 400,
				font_color = {1, 1, 1, 1},
				tooltip = "Decrease might",
				click_function = "decrease_might"
		})
	end
	local spawnNotes = getSpawnNotes(obj)
	if spawnNotes then
	    obj.createButton({
	        function_owner = self,
	        label = "✦",
	        position = {0.0, 0.3, 1.5},
	        scale = {0.5, 0.5, 0.5},
	        width = 550,
	        height = 550,
	        color = {0, 0, 0, 1},
	        font_color = {250, 215, 0, 1},
	        font_size = 500,
	        tooltip = "Spawn token",
	        click_function = "spawn_token_from_unit"
	    })
	end

	if parsednotes.might_delta then
		obj.createButton({
			function_owner = self,
				label = "EQ",  -- Spawn symbol
				position = {0.8, 0.3, -0.5},
				scale = {0.5, 0.5, 0.5},
				width = 600,
				height = 600,
				color = {0, 0, 0, 1},
				font_color = {0, 215, 250, 1},
				font_size = 500,
				tooltip = "Equip",
				click_function = "equip_to_overlapped_card"
		})
	end

	if parsednotes.type == "battlefield" then
		obj.createButton({
				function_owner = self,
				label = "❖",  -- Spawn symbol
				position = {0, 0.8, -1.2},
				scale = {0.5, 0.5, 0.5},
				width = 600,
				height = 600,
				color = {0, 0, 0, 1},
				font_color = {0, 215, 250, 1},
				font_size = 500,
				tooltip = "Imprint",
				click_function = "imprint_to_overlapped_battlefield"
		})
	end

	updateCardUI(obj)
end

function createButtons(params)
refreshButtons(params.obj)

end

local function unequip_single_equipped_slot(host, slot, player_color)
	local enc = encoder()
	if enc == nil or not host or host.tag ~= "Card" then return end

	local menu_properties = enc.objGetPropData { obj = host, propID = prop_id }
	local slot_data = normalize_equipped_cards(host, menu_properties)
	if slot < 1 or slot > (slot_data.slot_count or 0) then return end

	local gear_guid = slot_guid(slot_data, slot)
	if not gear_guid then return end
	local att_index = guid_to_attachment_index(host)[gear_guid]
	if not att_index then
		slot_data.slots[slot] = false
		enc.objSetPropData {
			obj = host,
			propID = prop_id,
			data = {
				riftbound_might = menu_properties.riftbound_might or {},
				riftbound_cards_equipped = slot_data,
				riftbound_equipped_spawns = menu_properties.riftbound_equipped_spawns or {},
			}
		}
		enc.rebuildButtons { obj = host }
		return
	end

	local released = host.removeAttachment(att_index - 1)
	if not released then return end
	slot_data.slots[slot] = false

	local parsednotes = parseGMNotes(released.getGMNotes())
	if parsednotes.spawn and menu_properties.riftbound_equipped_spawns then
		for j = #menu_properties.riftbound_equipped_spawns, 1, -1 do
			if menu_properties.riftbound_equipped_spawns[j] == parsednotes.spawn then
				table.remove(menu_properties.riftbound_equipped_spawns, j)
				break
			end
		end
	end
	if parsednotes.might_delta and menu_properties.riftbound_might then
		menu_properties.riftbound_might.gear_might_delta =
			(menu_properties.riftbound_might.gear_might_delta or 0) - parsednotes.might_delta
	end

	local i = slot
	local unequip_offset = Vector(-1.6 + i * -0.55, 0.1 + i * 0.6, -1 + i * 0.45)
	released.setPositionSmooth(host.positionToWorld(unequip_offset), false, true)
	released.setScale(host.getScale())
	released.setRotation(host.getRotation())
	released.setVelocity({0,0,0})
	released.setAngularVelocity({0,0,0})
	released.locked = false

	enc.objSetPropData {
		obj = host,
		propID = prop_id,
		data = {
			riftbound_might = menu_properties.riftbound_might or {},
			riftbound_cards_equipped = slot_data,
			riftbound_equipped_spawns = menu_properties.riftbound_equipped_spawns or {},
		}
	}
	enc.rebuildButtons { obj = host }
end

for i = 1, MAX_EQUIP_SLOTS do
	_G["unequip_equipped_slot_" .. tostring(i)] = function(host, player_color, alt_click)
		unequip_single_equipped_slot(host, i, player_color)
	end
end

function unequip_all(obj, player_color)
	local enc = encoder()
	if enc == nil then return end

	local menu_properties = enc.objGetPropData { obj = obj, propID = prop_id }
	local slot_data = normalize_equipped_cards(obj, menu_properties)
	if count_occupied_slots(slot_data) == 0 then return end

	for i = (slot_data.slot_count or 0), 1, -1 do
			local guid = slot_guid(slot_data, i)
			if guid then
				local idx = guid_to_attachment_index(obj)[guid]
				local new = idx and obj.removeAttachment(idx - 1) or nil
				if new then
			local unequip_offset = Vector(-1.6+ i*-0.55, 0.1 + i*0.6, -1 + i* 0.45)
			new.setPositionSmooth(obj.positionToWorld(unequip_offset), false, true)
	    new.setScale(obj.getScale())
			new.setRotation( obj.getRotation() )
			new.setVelocity({0,0,0})
			new.setAngularVelocity({0,0,0})
			new.locked = false
				end
			end
	end

	local might_data = menu_properties.riftbound_might or {}
	might_data["gear_might_delta"] = 0
	enc.objSetPropData {
		obj = obj,
		propID = prop_id,
		data = {
			riftbound_might = might_data,
			riftbound_cards_equipped = { slot_count = 0, slots = {} },
			riftbound_equipped_spawns = {}
		}
	}
	enc.rebuildButtons { obj = obj }
end

function spawn_token_from_unit(obj, player_color, alt_click)
    if not obj or obj.tag ~= "Card" then return end

    local spawn_name = getSpawnNotes(obj)
    if not spawn_name then return end

    local new_token = spawn_token(obj, spawn_name, player_color, alt_click)
end

function spawn_token(obj, spawn_name, player_color, alt_click)
		if not obj or obj.tag ~= "Card" then return end
    if not spawn_name or spawn_name == "" then return end

    local i = 0
    for name in string.gmatch(spawn_name, "([^;]+)") do
        name = name:match("^%s*(.-)%s*$")
        if name ~= "" then
            local new = Global.call("spawnFromNameFragmentRemote", {
                nameFragment = name,
                player_color = player_color
            })

						if new then
                -- HARD STOP: prevent instant deck merge
                new.locked = true
                new.setVelocity({0,0,0})
                new.setAngularVelocity({0,0,0})

                -- spawn in local space, slightly elevated
                local localOffset = Vector(
                    -2 - 1 * i,
                    1.2,            -- IMPORTANT: high enough to avoid deck snap
                    0.3 * i
                )

                new.setPositionSmooth(obj.positionToWorld(localOffset), false, true)
                new.setRotation(obj.getRotation(), false, true)


                -- finalize next frame
                Wait.frames(function()
                    if not new or new.tag ~= "Card" then return end
                    new.locked = false
                    init_card(new)
                end, 2)

                i = i + 1
            end
        end
    end
end

local function isHandZone(zone)
		return zone.tag=="Hand"
end


local function cleanupCardLeavingPlay(card)
    if not card or card.tag ~= "Card" or card.getName() == "flourish" then return end


    local enc = encoder()
    if not enc then return end
    if not enc.objectExists { obj = card } then return end
    if not enc.objIsPropEnabled { obj = card, propID = prop_id } then return end

    local data = enc.objGetPropData { obj = card, propID = prop_id } or {}

    if data.riftbound_might then
        data.riftbound_might.temp_might_delta = 0
        data.riftbound_might.gear_might_delta = 0
    end

    enc.objSetPropData {
        obj = card,
        propID = prop_id,
        data = data
    }

		unequip_all(card, nil)

    card.UI.setXml("") -- clear UI overlay
    enc.rebuildButtons { obj = card }
end

local destroyedGuids = {}

function onObjectDestroy(obj)
  if obj then
    destroyedGuids[obj.guid] = true
  end
end

function onObjectLeaveZone(zone, obj)
  if not obj or obj.tag ~= "Card" or obj.getName()=="Quick Actions Panel" then return end

  if zone.guid ~= buffZoneGuid then return end

  local guid = obj.guid

  Wait.frames(function()
    if not destroyedGuids[guid] then
      cleanupCardLeavingPlay(obj)
    end
		destroyedGuids[guid] = nil
  end, 1)


end

function onObjectEnterZone(zone, obj)
    if not obj or obj.tag ~= "Card" then return end
    if not isHandZone(zone) then return end

  	cleanupCardLeavingPlay(obj)
end


function onload()
	self.addContextMenuItem("Register Module", register_module)
	Global.setVar('Riftbound_CardMenu', self)
	Wait.condition(register_module, function() return Global.getVar("Encoder") ~= nil end, 30)
end

function onObjectDropped(ply, obj)
	init_card(obj)
	local enc = encoder()
	if not enc or not obj or obj.tag ~= "Card" then return end
	if not enc.objectExists { obj = obj } then return end
	if not enc.objIsPropEnabled { obj = obj, propID = prop_id } then return end

	-- A card is destroyed when it merges into a deck. Never retain that object
	-- reference in delayed callbacks; reacquire it by GUID instead.
	local guid = obj.getGUID()
	enc.rebuildButtons { obj = obj }
	Wait.frames(function()
		local card = getObjectFromGUID(guid)
		if not card or card.tag ~= "Card" then return end

		local delayed_enc = encoder()
		if not delayed_enc then return end
		if not delayed_enc.objectExists { obj = card } then return end
		if not delayed_enc.objIsPropEnabled { obj = card, propID = prop_id } then return end

		delayed_enc.rebuildButtons { obj = card }
	end, 2)
end

function onObjectRotate(rotated_object, spin, flip, player_color, old_spin, old_flip)
	init_card(rotated_object)
end
