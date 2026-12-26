-- LastWordsTech: shared rules for autobiographies and their records.
--
-- The authoritative record of a book (the owner's XP, the progress, each reader's gain) is in the world's global mod data,
-- on the server or in single player. The item only holds the record's ID and a copy of what the UI shows, because a client
-- can overwrite the mod data of any item it holds.

LastWordsTech = LastWordsTech or {}

LastWordsTech.TYPE_CERTIFICATE = "Base.LastWordsTechCertificate"
LastWordsTech.TYPE_AUTOBIOGRAPHY = "Base.LastWordsTechAutobiography"

local MOD_DATA_TAG = "LastWordsTech"

-- At the limit a book still gives this share of the limit. Above it, the gain falls with this power.
local BONUS_SHARE = 0.05
local BONUS_POWER = 4

-- Paying in many small steps loses a little to rounding, which could miss a level by a hair.
local ROUNDING_MARGIN = 0.00001

-- Strength and Fitness start at level 5 and need about 15 times the XP of other skills.
local PASSIVE_START_XP = 25000
local PASSIVE_SCALE = 15
local IS_PASSIVE = { Strength = true, Fitness = true }

-- Game hours for a whole book.
local READING_HOURS_MIN = 1
local READING_HOURS_MAX = 8
local READING_XP_DIVISOR = 20

local function sandboxValue(name, default)
    local vars = SandboxVars and SandboxVars.LastWordsTech
    local value = vars and vars[name]
    if value == nil then return default end
    return value
end

function LastWordsTech.isAuthority()
    return not isClient()
end

-- XP gained from a whole book for one skill. Below the limit it raises the reader to the limit.
function LastWordsTech.getGain(ownerXP, readerXP, percent)
    local limit = ownerXP * percent / 100
    if limit <= 0 then return 0 end
    local ratio = limit / math.max(limit, readerXP)
    local bonus = BONUS_SHARE * limit * ratio ^ BONUS_POWER
    return math.max(limit - readerXP, bonus) + limit * ROUNDING_MARGIN
end

-- Game hours to read a whole book, before the sandbox multiplier.
function LastWordsTech.getReadingHours(xpByPerk)
    local total = 0
    for id, xp in pairs(xpByPerk) do
        if IS_PASSIVE[id] then
            total = total + math.max(0, xp - PASSIVE_START_XP) / PASSIVE_SCALE
        else
            total = total + xp
        end
    end
    local hours = math.sqrt(total) / READING_XP_DIVISOR
    return math.max(READING_HOURS_MIN, math.min(READING_HOURS_MAX, hours))
end

function LastWordsTech.getReadingTimeMultiplier()
    return sandboxValue("ReadingTime", 1)
end

local function forEachPerk(callback)
    local perks = PerkFactory.PerkList
    for i = 0, perks:size() - 1 do
        local perk = perks:get(i)
        -- Perks without a parent are only categories.
        if perk:getParent() ~= Perks.None then
            callback(perk:getId(), perk:getType())
        end
    end
end

function LastWordsTech.getCharacterName(character)
    local descriptor = character:getDescriptor()
    return (descriptor:getForename() or "") .. " " .. (descriptor:getSurname() or "")
end

function LastWordsTech.getItemName(itemType, ownerName)
    return getText("IGUI_LastWordsTech_ItemName", getItemNameFromFullType(itemType), ownerName)
end

---------------------------------------------------------------------------------------------------
-- Records, server and single player only
---------------------------------------------------------------------------------------------------

local function getRecords()
    local data = ModData.getOrCreate(MOD_DATA_TAG)
    data.books = data.books or {}
    return data.books
end

-- Stores the owner's XP and returns the data for the item.
function LastWordsTech.createRecord(owner)
    local record = { xp = {}, progress = 0, readers = {} }
    forEachPerk(function(id, perk)
        local xp = owner:getXp():getXP(perk)
        if xp > 0 then record.xp[id] = xp end
    end)
    record.hours = LastWordsTech.getReadingHours(record.xp)
    local id = getRandomUUID()
    getRecords()[id] = record
    return { id = id, name = LastWordsTech.getCharacterName(owner), hours = record.hours, progress = 0 }
end

function LastWordsTech.getRecord(item)
    if not item or item:getFullType() ~= LastWordsTech.TYPE_AUTOBIOGRAPHY then return nil end
    local data = item:getModData().LastWordsTech
    local id = data and data.id
    return id and getRecords()[id] or nil
end

function LastWordsTech.deleteRecord(item)
    local data = item:getModData().LastWordsTech
    if data and data.id then getRecords()[data.id] = nil end
end

-- Fixes what this reader gains from the whole book when they first open it. Working it out again after each break would
-- shrink the total, because the reader's XP has risen by then.
function LastWordsTech.openBook(record, reader)
    local key = tostring(reader:getUsername()) .. "|" .. LastWordsTech.getCharacterName(reader)
    local hours = reader:getHoursSurvived()
    local entry = record.readers[key]
    -- Fewer hours survived than last time: a new character with the same name.
    if entry and hours >= entry.hours then
        entry.hours = hours
        return entry
    end
    entry = { hours = hours, gains = {} }
    local percent = sandboxValue("XPPercent", 85)
    forEachPerk(function(id, perk)
        local ownerXP = record.xp[id]
        if ownerXP then
            local gain = LastWordsTech.getGain(ownerXP, reader:getXp():getXP(perk), percent)
            if gain > 0 then entry.gains[id] = gain end
        end
    end)
    record.readers[key] = entry
    return entry
end

-- The game scales Strength XP by the protein eaten, also in addXpNoMultiplier. This is the factor in
-- IsoGameCharacter.XP.AddXP.
local function getStrengthFactor(character)
    local proteins = character:getNutrition():getProteins()
    if proteins > 50 and proteins < 300 then return 1.5 end
    if proteins < -300 then return 0.7 end
    return 1
end

-- Pays the reader for the pages since the last payment. The progress belongs to the book, so no page is ever paid twice.
function LastWordsTech.pay(record, entry, reader, progress)
    progress = math.min(progress, 1)
    local step = progress - record.progress
    if step <= 0 then return end
    record.progress = progress
    forEachPerk(function(id, perk)
        local gain = entry.gains[id]
        if gain then
            local amount = gain * step
            if id == "Strength" then amount = amount / getStrengthFactor(reader) end
            addXpNoMultiplier(reader, perk, amount)
        end
    end)
end
