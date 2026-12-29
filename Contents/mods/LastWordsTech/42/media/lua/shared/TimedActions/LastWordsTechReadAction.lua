-- Reading an autobiography. XP is paid while reading, by the server or in single player. The client only shows the action.

require "TimedActions/ISBaseTimedAction"
require "LastWordsTech/LastWordsTech"

LastWordsTechReadAction = ISBaseTimedAction:derive("LastWordsTechReadAction")

local PAGE_EVENT = "LastWordsTechPage"
local STEP = 0.01
local MS_PER_TICK = 20

-- The server stops repeating events 30 real minutes after an action starts, so one sitting must be shorter.
local MULTIPLAYER_TICKS_MAX = 25 * 60 * 1000 / MS_PER_TICK

local function isInInventory(character, item)
    if isClient() then return character:getInventory():containsID(item:getID()) end
    return character:getInventory():contains(item)
end

function LastWordsTechReadAction:isValid()
    if self.character:tooDarkToRead() then
        HaloTextHelper.addBadText(self.character, getText("ContextMenu_TooDark"))
        return false
    end
    if self.character:hasTrait(CharacterTrait.ILLITERATE) then return false end
    local vehicle = self.character:getVehicle()
    if vehicle and vehicle:isDriver(self.character) and vehicle:isEngineRunning() and vehicle:getSpeed2D() ~= 0 then
        return false
    end
    return isInInventory(self.character, self.item)
end

function LastWordsTechReadAction:isUsingTimeout()
    return false
end

---------------------------------------------------------------------------------------------------
-- Payment, server and single player only
---------------------------------------------------------------------------------------------------

function LastWordsTechReadAction:open()
    self.record = LastWordsTech.getRecord(self.item)
    if not self.record then return end
    self.startProgress = self.record.progress
    self.entry = LastWordsTech.openBook(self.record, self.character)
end

function LastWordsTechReadAction:canPay()
    return self.entry ~= nil
        and not self.character:isDead()
        and self.character:isExistInTheWorld()
        and not self.character:hasTrait(CharacterTrait.ILLITERATE)
        and self.character:getInventory():contains(self.item)
        -- Another action may have finished this book.
        and LastWordsTech.getRecord(self.item) == self.record
end

-- delta: how much of this action is done, 0 to 1.
function LastWordsTechReadAction:payUpTo(delta)
    if not self:canPay() then return false end
    local progress = 1
    if delta < 1 then progress = self.startProgress + (1 - self.startProgress) * delta end
    LastWordsTech.pay(self.record, self.entry, self.character, progress)
    self.item:getModData().LastWordsTech.progress = self.record.progress
    return true
end

-- The item's copy of the progress is only shown to players, so clients get it when the reading stops.
function LastWordsTechReadAction:syncProgress()
    if isServer() and self.item and self.item:getContainer() and LastWordsTech.getRecord(self.item) then
        syncItemModData(self.character, self.item)
    end
end

---------------------------------------------------------------------------------------------------
-- Server
---------------------------------------------------------------------------------------------------

function LastWordsTechReadAction:serverStart()
    self:open()
    local ticks = self:adjustMaxTime(self.maxTime)
    emulateAnimEvent(self.netAction, math.max(ticks * MS_PER_TICK * STEP, 250), PAGE_EVENT, nil)
end

function LastWordsTechReadAction:serverStop()
    self:payUpTo(self.netAction:getProgress())
    self:syncProgress()
end

function LastWordsTechReadAction:animEvent(event, parameter)
    if event == PAGE_EVENT and isServer() then
        self:payUpTo(self.netAction:getProgress())
    elseif event == "PageFlip" and not isServer() and getGameSpeed() == 1 then
        self.character:playSound("PageFlipBook")
    end
end

-- Server and single player
function LastWordsTechReadAction:complete()
    if not self:payUpTo(1) then return false end
    local inventory = self.character:getInventory()
    LastWordsTech.deleteRecord(self.item)
    inventory:Remove(self.item)
    sendRemoveItemFromContainer(inventory, self.item)
    return true
end

---------------------------------------------------------------------------------------------------
-- Client and single player
---------------------------------------------------------------------------------------------------

function LastWordsTechReadAction:start()
    if isClient() then
        self.item = self.character:getInventory():getItemById(self.item:getID())
    else
        self:open()
    end
    self.item:setJobType(getText("ContextMenu_Read") .. " " .. self.item:getName())
    self.item:setJobDelta(0.0)
    self:setAnimVariable("ReadType", "book")
    self:setOverrideHandModels(nil, self.item)
    self:setActionAnim(CharacterActionAnims.Read)
    self.character:setReading(true)
    self.character:reportEvent("EventRead")
    self.character:playSound("OpenBook")
end

function LastWordsTechReadAction:update()
    local delta = self:getJobDelta()
    self.item:setJobDelta(delta)
    if not isClient() and delta - (self.paidDelta or 0) >= STEP then
        self.paidDelta = delta
        self:payUpTo(delta)
    end
end

function LastWordsTechReadAction:closeBook()
    self.character:setReading(false)
    self.item:setJobDelta(0.0)
    self.character:playSound("CloseBook")
end

function LastWordsTechReadAction:stop()
    if not isClient() then
        self:payUpTo(self:getJobDelta())
    end
    self:closeBook()
    ISBaseTimedAction.stop(self)
end

function LastWordsTechReadAction:perform()
    self:closeBook()
    local container = self.item:getContainer()
    if container then container:setDrawDirty(true) end
    ISBaseTimedAction.perform(self)
end

---------------------------------------------------------------------------------------------------
-- Duration
---------------------------------------------------------------------------------------------------

function LastWordsTechReadAction:adjustMaxTime(maxTime)
    maxTime = ISBaseTimedAction.adjustMaxTime(self, maxTime)
    if isServer() or isClient() then maxTime = math.min(maxTime, MULTIPLAYER_TICKS_MAX) end
    return maxTime
end

-- The mod CompleteFairnessTimeMachine slows the clock when few players are online. Reading keeps its normal real time.
-- Looked up on each call: that mod may load after this one, and its speed changes.
local function getClockSpeed()
    return CompleteFairnessTimeMachine and CompleteFairnessTimeMachine.getCurrentSpeed() or 1
end

function LastWordsTechReadAction:getDuration()
    if self.character:isTimedActionInstant() then return 1 end
    -- The server uses its own record. The client only knows the copy on the item.
    local book = self.item and (LastWordsTech.isAuthority() and LastWordsTech.getRecord(self.item)
        or self.item:getModData().LastWordsTech)
    if not book then return 1 end

    local gameMinutes = book.hours * 60 * (1 - book.progress) * LastWordsTech.getReadingTimeMultiplier()
    -- The same conversion as in ISReadABook.
    local time = gameMinutes * getGameTime():getMinutesPerDay() * getClockSpeed() * 2
    if self.character:hasTrait(CharacterTrait.FAST_READER) then time = time * 0.7 end
    if self.character:hasTrait(CharacterTrait.SLOW_READER) then time = time * 1.3 end
    local eyeItem = self.character:getWornItems():getItem(ItemBodyLocation.EYES)
    if eyeItem and eyeItem:getType() == "Glasses_Reading" then time = time * 0.9 end
    if self.character:isSitting() then time = time * 0.9 end
    return math.max(time, 1)
end

-- The parameter names must match the field names: the game rebuilds the action from them on the server.
function LastWordsTechReadAction:new(character, item)
    local o = ISBaseTimedAction.new(self, character)
    o.character = character
    o.item = item
    o.ignoreHandsWounds = true
    o.caloriesModifier = 0.5
    o.forceProgressBar = true
    o.maxTime = o:getDuration()
    return o
end
