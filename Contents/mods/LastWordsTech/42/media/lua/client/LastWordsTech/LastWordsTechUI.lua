-- Inventory menu, item names and the certificate window.

require "ISUI/ISCollapsableWindowJoypad"
require "ISUI/ISRichTextPanel"
require "ISUI/ISInventoryPaneContextMenu"
require "LastWordsTech/LastWordsTech"

---------------------------------------------------------------------------------------------------
-- Certificate
---------------------------------------------------------------------------------------------------

local WINDOW_WIDTH = 420
local HEADING = " <RGB:1,1,0.8> "
local BODY = " <RGB:0.9,0.9,0.9> "
local FINE_PRINT = " <RGB:0.6,0.6,0.6> "

-- Names are written by players and must not be read as rich text commands.
local function plain(text)
    return (tostring(text):gsub("[<>]", ""))
end

-- getText would show a plain number as "3.0".
local function whole(number)
    return string.format("%d", math.floor(number))
end

local function formatSurvived(hours)
    return getText("IGUI_LastWordsTech_DaysHours", whole(hours / 24), whole(hours % 24))
end

local function getCauseText(data)
    if data.cause == "WEAPON" and data.weapon then
        return getText("IGUI_LastWordsTech_Cause_WEAPON_With", getItemNameFromFullType(data.weapon))
    end
    return getText("IGUI_LastWordsTech_Cause_" .. data.cause)
end

local function getFindingText(finding)
    if finding.number then return getText("IGUI_LastWordsTech_Finding_" .. finding.code, whole(finding.number)) end
    return getText("IGUI_LastWordsTech_Finding_" .. finding.code)
end

function LastWordsTech.getCertificateText(data)
    local lines = {}
    local function add(style, text) lines[#lines + 1] = style .. text end
    local function field(label, value)
        add(HEADING, getText("IGUI_LastWordsTech_" .. label) .. BODY .. plain(value))
    end
    add(FINE_PRINT, getText("IGUI_LastWordsTech_Header"))
    add("", "")
    field("Name", data.name)
    field("Date", string.format("%04d-%02d-%02d %02d:%02d", data.year, data.month, data.day, data.hour, data.minute))
    field("Survived", formatSurvived(data.hoursSurvived))
    field("Kills", whole(data.kills))
    add("", "")
    field("Cause", getCauseText(data))
    if #data.findings > 0 then
        add("", "")
        add(HEADING, getText("IGUI_LastWordsTech_Findings"))
        for _, finding in ipairs(data.findings) do add(BODY, "- " .. getFindingText(finding)) end
    end
    add("", "")
    add(FINE_PRINT, getText("IGUI_LastWordsTech_Footer"))
    return table.concat(lines, " <LINE> ")
end

LastWordsTechCertificateWindow = ISCollapsableWindowJoypad:derive("LastWordsTechCertificateWindow")

function LastWordsTechCertificateWindow:createChildren()
    ISCollapsableWindowJoypad.createChildren(self)
    local top = self:titleBarHeight()
    self.text = ISRichTextPanel:new(0, top, self.width, 10)
    self.text:initialise()
    self.text:instantiate()
    self.text.background = false
    self.text.autosetheight = true
    self:addChild(self.text)
    self.text:setText(self.content)
    self.text:paginate()
    self:setHeight(top + self.text:getHeight())
end

function LastWordsTechCertificateWindow:close()
    self:setVisible(false)
    self:removeFromUIManager()
    if getJoypadData(self.playerNum) then setJoypadFocus(self.playerNum, self.previousFocus) end
end

function LastWordsTechCertificateWindow:onJoypadDown(button)
    if button == Joypad.BButton then self:close() end
end

function LastWordsTechCertificateWindow:open(playerNum, data)
    local o = ISCollapsableWindowJoypad.new(self, 0, 0, WINDOW_WIDTH, 200)
    o.title = getItemNameFromFullType(LastWordsTech.TYPE_CERTIFICATE)
    o.content = LastWordsTech.getCertificateText(data)
    o.playerNum = playerNum
    o.resizable = false
    o:initialise()
    o:addToUIManager()
    o:setX(getPlayerScreenLeft(playerNum) + (getPlayerScreenWidth(playerNum) - o.width) / 2)
    o:setY(getPlayerScreenTop(playerNum) + math.max(0, (getPlayerScreenHeight(playerNum) - o.height) / 2))
    local joypad = getJoypadData(playerNum)
    if joypad then
        o.previousFocus = joypad.focus
        setJoypadFocus(playerNum, o)
    end
    return o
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
