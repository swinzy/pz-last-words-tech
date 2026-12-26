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

-- Everyone starts with Strength and Fitness at level 5, and they need about 15 times the XP of other skills.
local PASSIVE_START_LEVEL = 5
local PASSIVE_START_XP = 37500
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

-- What a book teaches of one skill: the owner's XP that counts, and the XP that everyone has and it builds on.
-- startXP is what the owner was created with, nil in books from before version 0.2.0.
function LastWordsTech.getTaughtXP(id, ownerXP, startXP)
    if IS_PASSIVE[id] and not sandboxValue("PhysicalXP", true) then return 0, 0 end
    if not sandboxValue("EarnedXPOnly", true) then return ownerXP, 0 end
    local base = IS_PASSIVE[id] and PASSIVE_START_XP or 0
    return math.max(0, ownerXP - math.max(startXP or 0, base)), base
end

-- XP gained from a whole book for one skill. Below the limit it raises the reader to the limit, but never by more than the
-- book teaches: a reader who starts below the base does not get the difference for free.
function LastWordsTech.getGain(taughtXP, readerXP, percent, base)
    local share = taughtXP * percent / 100
    if share <= 0 then return 0 end
    local limit = base + share
    local ratio = limit / math.max(limit, readerXP)
    local bonus = BONUS_SHARE * share * ratio ^ BONUS_POWER
    return math.min(share, math.max(limit - readerXP, bonus)) + limit * ROUNDING_MARGIN
end

-- Game hours to read a whole book, before the sandbox multiplier. Only what the book teaches counts.
function LastWordsTech.getReadingHours(xpByPerk, startByPerk)
    local total = 0
    for id, xp in pairs(xpByPerk) do
        local taught, base = LastWordsTech.getTaughtXP(id, xp, startByPerk[id])
        if IS_PASSIVE[id] then
            total = total + math.max(0, taught + base - PASSIVE_START_XP) / PASSIVE_SCALE
        else
            total = total + taught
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

local function getTable(name)
    local data = ModData.getOrCreate(MOD_DATA_TAG)
    data[name] = data[name] or {}
    return data[name]
end

local function getRecords()
    return getTable("books")
end

local function getAllXP(character)
    local result = {}
    forEachPerk(function(id, perk)
        local xp = character:getXp():getXP(perk)
        if xp > 0 then result[id] = xp end
    end)
    return result
end

-- In single player the username is not set yet when the character is created.
local function getStartKey(character)
    local name = LastWordsTech.getCharacterName(character)
    return isServer() and (tostring(character:getUsername()) .. "|" .. name) or name
end

-- Remembers the XP a new character has from their occupation and traits.
function LastWordsTech.recordStart(character)
    getTable("starts")[getStartKey(character)] = getAllXP(character)
end

-- For characters created before version 0.2.0. Strength and Fitness traits change with the level during play, so they say
-- nothing about the start, and only the occupation counts for these two.
local function estimateStart(character)
    local levels = { Strength = PASSIVE_START_LEVEL, Fitness = PASSIVE_START_LEVEL }
    local function add(definition, isTrait)
        if not definition then return end
        for perk, boost in pairs(transformIntoKahluaTable(definition:getXpBoosts())) do
            local id = perk:getId()
            if not (isTrait and IS_PASSIVE[id]) then levels[id] = (levels[id] or 0) + boost:intValue() end
        end
    end
    add(CharacterProfessionDefinition.getCharacterProfessionDefinition(character:getDescriptor():getCharacterProfession()), false)
    local traits = character:getCharacterTraits():getKnownTraits()
    for i = 0, traits:size() - 1 do
        add(CharacterTraitDefinition.getCharacterTraitDefinition(traits:get(i)), true)
    end
    local result = {}
    forEachPerk(function(id, perk)
        local level = math.max(0, math.min(10, levels[id] or 0))
        if level > 0 then result[id] = perk:getTotalXpForLevel(level) end
    end)
    return result
end

local function takeStart(character)
    local starts, key = getTable("starts"), getStartKey(character)
    local start = starts[key]
    starts[key] = nil
    return start or estimateStart(character)
end

-- Stores the owner's XP and returns the data for the item.
function LastWordsTech.createRecord(owner)
    local record = { xp = getAllXP(owner), start = takeStart(owner), progress = 0, readers = {} }
    record.hours = LastWordsTech.getReadingHours(record.xp, record.start)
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
            local taught, base = LastWordsTech.getTaughtXP(id, ownerXP, record.start and record.start[id])
            local gain = LastWordsTech.getGain(taught, reader:getXp():getXP(perk), percent, base)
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
