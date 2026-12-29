-- Inventory menu and item names.

require "ISUI/ISInventoryPaneContextMenu"
require "LastWordsTech/LastWordsTech"
require "LastWordsTech/LastWordsTechCertificate"

-- getText would show a plain number as "3.0".
local function whole(number)
    return string.format("%d", math.floor(number))
end

---------------------------------------------------------------------------------------------------
-- Menu
---------------------------------------------------------------------------------------------------

local function onReadCertificate(playerNum, data)
    LastWordsTechCertificateWindow:open(playerNum, data)
end

local function onReadAutobiography(playerNum, item)
    local player = getSpecificPlayer(playerNum)
    if not item:getContainer() then return end
    ISInventoryPaneContextMenu.transferIfNeeded(player, item)
    ISTimedActionQueue.add(LastWordsTechReadAction:new(player, item))
end

local function getReadProblem(player)
    if player:isAsleep() then return getText("ContextMenu_NoOptionSleeping") end
    if player:hasTrait(CharacterTrait.ILLITERATE) then return getText("ContextMenu_Illiterate") end
    if player:tooDarkToRead() then return getText("ContextMenu_TooDark") end
    return nil
end

local function getBookDescription(data)
    local hours = data.hours * (1 - data.progress) * LastWordsTech.getReadingTimeMultiplier()
    return getText("IGUI_LastWordsTech_ReadTooltip", whole(data.progress * 100), string.format("%.1f", hours))
end

local function onFillMenu(playerNum, context, items)
    local actualItems = ISInventoryPane.getActualItems(items)
    if #actualItems ~= 1 then return end
    local item = actualItems[1]
    local itemType = item:getFullType()
    local isBook = itemType == LastWordsTech.TYPE_AUTOBIOGRAPHY
    if not isBook and itemType ~= LastWordsTech.TYPE_CERTIFICATE then return end

    local data = item:getModData().LastWordsTech
    local problem = getReadProblem(getSpecificPlayer(playerNum))
    -- Items that were not left by a player, such as those from the debug menu
    if not data then problem = getText("IGUI_LastWordsTech_Blank") end

    local option
    if isBook then
        option = context:addOption(getText("ContextMenu_Read"), playerNum, onReadAutobiography, item)
    else
        option = context:addOption(getText("ContextMenu_Read"), playerNum, onReadCertificate, data)
    end
    option.itemForTexture = item
    option.notAvailable = problem ~= nil
    local description = problem or (isBook and getBookDescription(data))
    if description then
        option.toolTip = ISInventoryPaneContextMenu.addToolTip()
        option.toolTip.description = description
    end
end

-- The server names the items in its own language, so rename them in the player's language when they are shown.
local function renameItems(container, itemType)
    local items = container:getAllType(itemType)
    for i = 0, items:size() - 1 do
        local item = items:get(i)
        local data = item:getModData().LastWordsTech
        if data and data.name then item:setName(LastWordsTech.getItemName(itemType, data.name)) end
    end
end

local function onRefreshContainers(page, stage)
    if stage ~= "buttonsAdded" then return end
    for _, button in ipairs(page.backpacks) do
        if button.inventory then
            renameItems(button.inventory, LastWordsTech.TYPE_CERTIFICATE)
            renameItems(button.inventory, LastWordsTech.TYPE_AUTOBIOGRAPHY)
        end
    end
end

Events.OnFillInventoryObjectContextMenu.Add(onFillMenu)
Events.OnRefreshInventoryWindowContainers.Add(onRefreshContainers)
