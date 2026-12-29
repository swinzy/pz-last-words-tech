-- LastWordsTech: shared rules for autobiographies and their records.
--
-- The authoritative record of a book (the owner's XP and recipes, the progress, each reader's gain) is in the world's global mod data,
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

-- The recipes' bit in sendSyncPlayerFields
local SYNC_RECIPES = 1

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

-- How many of the owner's levels a book passes on: those that a reader without the skill gains from it.
function LastWordsTech.getTaughtLevels(id, perk, level, ownerXP, startXP)
    local taught, base = LastWordsTech.getTaughtXP(id, ownerXP, startXP)
    local reached = base + LastWordsTech.getGain(taught, base, sandboxValue("XPPercent", 85), base)
    local count = 0
    for i = 1, level do
        local needed = perk:getTotalXpForLevel(i)
        if needed > base and needed <= reached then count = count + 1 end
    end
    return count
end

function LastWordsTech.canReaderSurpassOwner()
    return sandboxValue("XPPercent", 85) > 100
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

-- Calls callback(id, type, perk) for every skill.
function LastWordsTech.forEachPerk(callback)
    local perks = PerkFactory.PerkList
    for i = 0, perks:size() - 1 do
        local perk = perks:get(i)
        -- Perks without a parent are only categories.
        if perk:getParent() ~= Perks.None then
            callback(perk:getId(), perk:getType(), perk)
        end
    end
end

local forEachPerk = LastWordsTech.forEachPerk

function LastWordsTech.getSkillLevels(character)
    local levels = {}
    forEachPerk(function(id, perk)
        local level = character:getPerkLevel(perk)
        if level > 0 then levels[id] = level end
    end)
    return levels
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

-- Calls callback(definition, isTrait) for the character's occupation and traits.
local function forEachDefinition(character, callback)
    local profession = CharacterProfessionDefinition.getCharacterProfessionDefinition(character:getDescriptor():getCharacterProfession())
    if profession then callback(profession, false) end
    local traits = character:getCharacterTraits():getKnownTraits()
    for i = 0, traits:size() - 1 do
        local trait = CharacterTraitDefinition.getCharacterTraitDefinition(traits:get(i))
        if trait then callback(trait, true) end
    end
end

local function addToSet(set, names)
    for i = 0, names:size() - 1 do set[names:get(i)] = true end
end

-- Whether the game teaches this recipe by itself at these skill levels, as in CraftRecipe.checkAutoLearnAnySkills and
-- checkAutoLearnAllSkills.
local function isLearnedAt(recipe, levels, isInventive)
    local function has(skill)
        local needed = math.max(1, skill:getLevel() - (isInventive and 1 or 0))
        return (levels[skill:getPerk():getId()] or 0) >= needed
    end
    for i = 0, recipe:getAutoLearnAnySkillCount() - 1 do
        if has(recipe:getAutoLearnAnySkill(i)) then return true end
    end
    local count = recipe:getAutoLearnAllSkillCount()
    for i = 0, count - 1 do
        if not has(recipe:getAutoLearnAllSkill(i)) then return false end
    end
    return count > 0
end

-- The recipes a character gets for nothing: from the occupation and traits, and those the game adds later because of the
-- starting levels or because they belong to a recipe of the start.
local function getStartRecipes(character, levels)
    local set = {}
    forEachDefinition(character, function(definition) addToSet(set, definition:getGrantedRecipes()) end)
    local recipes, isInventive = getScriptManager():getAllCraftRecipes(), character:isInventive()
    for i = 0, recipes:size() - 1 do
        local recipe = recipes:get(i)
        if isLearnedAt(recipe, levels, isInventive) then set[recipe:getName()] = true end
    end
    for i = 0, recipes:size() - 1 do
        local recipe = recipes:get(i)
        local meta = recipe:getMetaRecipe()
        if meta and set[meta] then set[recipe:getName()] = true end
    end
    return set
end

-- Remembers the XP and recipes a new character has from their occupation and traits.
function LastWordsTech.recordStart(character)
    local key = getStartKey(character)
    getTable("starts")[key] = getAllXP(character)
    getTable("startRecipes")[key] = getStartRecipes(character, LastWordsTech.getSkillLevels(character))
end

-- For characters created before the start was recorded. Strength and Fitness traits change with the level during play, so
-- they say nothing about the start, and only the occupation counts for these two.
local function estimateStartLevels(character)
    local levels = { Strength = PASSIVE_START_LEVEL, Fitness = PASSIVE_START_LEVEL }
    forEachDefinition(character, function(definition, isTrait)
        for perk, boost in pairs(transformIntoKahluaTable(definition:getXpBoosts())) do
            local id = perk:getId()
            if not (isTrait and IS_PASSIVE[id]) then levels[id] = (levels[id] or 0) + boost:intValue() end
        end
    end)
    for id, level in pairs(levels) do levels[id] = math.max(0, math.min(10, level)) end
    return levels
end

local function getXPForLevels(levels)
    local result = {}
    forEachPerk(function(id, perk)
        local level = levels[id] or 0
        if level > 0 then result[id] = perk:getTotalXpForLevel(level) end
    end)
    return result
end

-- Returns the starting XP and recipes, and forgets them.
local function takeStart(character)
    local key = getStartKey(character)
    local xp, recipes = getTable("starts")[key], getTable("startRecipes")[key]
    getTable("starts")[key], getTable("startRecipes")[key] = nil, nil
    if xp and recipes then return xp, recipes end
    local levels = estimateStartLevels(character)
    return xp or getXPForLevels(levels), recipes or getStartRecipes(character, levels)
end

-- Every recipe the owner knows, once and in random order: a book passes on the first ones of the list.
local function getShuffledRecipes(character)
    local recipes, seen = {}, {}
    local known = character:getKnownRecipes()
    for i = 0, known:size() - 1 do
        local recipe = known:get(i)
        if not seen[recipe] then
            seen[recipe] = true
            recipes[#recipes + 1] = recipe
        end
    end
    for i = #recipes, 2, -1 do
        local k = ZombRand(1, i + 1)
        recipes[i], recipes[k] = recipes[k], recipes[i]
    end
    return recipes
end

-- For the certificate, which shows the number that the current settings give.
local function countRecipes(record)
    local earned = 0
    for _, recipe in ipairs(record.recipes) do
        if not record.startRecipes[recipe] then earned = earned + 1 end
    end
    return { known = #record.recipes, earned = earned, rounding = record.recipeRounding }
end

-- What the certificate needs to show how much the book passes on.
local function getSummary(record)
    local start = {}
    for id in pairs(record.xp) do start[id] = record.start[id] end
    return { xp = record.xp, start = start, recipes = countRecipes(record) }
end

-- Stores the owner's XP and recipes. Returns the data for the item, and the summary for the certificate.
function LastWordsTech.createRecord(owner)
    local start, startRecipes = takeStart(owner)
    local record = { xp = getAllXP(owner), start = start, progress = 0, readers = {} }
    record.recipes = getShuffledRecipes(owner)
    record.startRecipes = {}
    for _, recipe in ipairs(record.recipes) do
        if startRecipes[recipe] then record.startRecipes[recipe] = true end
    end
    -- Decides once whether a broken number of recipes is rounded up or down.
    record.recipeRounding = ZombRand(0, 1000) / 1000
    record.hours = LastWordsTech.getReadingHours(record.xp, record.start)
    local id = getRandomUUID()
    getRecords()[id] = record
    return { id = id, name = LastWordsTech.getCharacterName(owner), hours = record.hours, progress = 0 }, getSummary(record)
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

-- How many recipes a book passes on. known and earned: how many the owner knew, and how many of them not from the start.
function LastWordsTech.getTaughtRecipeCount(known, earned, rounding)
    local percent = math.max(0, math.min(100, sandboxValue("RecipePercent", 85)))
    return math.floor((sandboxValue("EarnedXPOnly", true) and earned or known) * percent / 100 + rounding)
end

-- Teaches the recipes on the pages between these two places in the book. They are spread evenly over it.
local function teachRecipes(record, reader, from, to)
    -- Books from before version 0.3.0 have none.
    if not record.recipes then return end
    local isEarnedOnly = sandboxValue("EarnedXPOnly", true)
    local recipes = {}
    for _, recipe in ipairs(record.recipes) do
        if not (isEarnedOnly and record.startRecipes[recipe]) then recipes[#recipes + 1] = recipe end
    end
    local count = LastWordsTech.getTaughtRecipeCount(#record.recipes, #recipes, record.recipeRounding)
    local learned = {}
    for i = 1, count do
        local place = i / count
        if place > from and place <= to and reader:learnRecipe(recipes[i]) then learned[#learned + 1] = recipes[i] end
    end
    if #learned == 0 then return end
    if isServer() then
        sendSyncPlayerFields(reader, SYNC_RECIPES)
        -- The game's own message for learned recipes
        sendServerCommand(reader, "recipe", "SayText", { onlineID = reader:getOnlineID(), type = 5, names = learned })
    else
        for _, recipe in ipairs(learned) do
            HaloTextHelper.addGoodText(reader, getText("IGUI_HaloNote_LearnedRecipe", getRecipeDisplayName(recipe)))
        end
    end
end

-- Pays the reader for the pages since the last payment. The progress belongs to the book, so no page is ever paid twice.
function LastWordsTech.pay(record, entry, reader, progress)
    progress = math.min(progress, 1)
    local from = record.progress
    local step = progress - from
    if step <= 0 then return end
    record.progress = progress
    teachRecipes(record, reader, from, progress)
    forEachPerk(function(id, perk)
        local gain = entry.gains[id]
        if gain then
            local amount = gain * step
            if id == "Strength" then amount = amount / getStrengthFactor(reader) end
            addXpNoMultiplier(reader, perk, amount)
        end
    end)
end
