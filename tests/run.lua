-- Runs the mod's rules against a stubbed engine.
-- Usage: lua tests/run.lua <game media folder>
local media = assert(arg[1], "usage: lua tests/run.lua <game media folder>")
local root = arg[0]:gsub("tests/run%.lua$", "")
if root == "" then root = "./" end
local lua = root .. "Contents/mods/LastWordsTech/42/media/lua/"

function require() return true end

---------------------------------------------------------------------------------------------------
-- Engine
---------------------------------------------------------------------------------------------------

local function list(t)
    return { size = function() return #t end, get = function(_, i) return t[i + 1] end }
end

local client, server, now = false, true, 100
function isClient() return client end
function isServer() return server end
local gameTime = {
    getWorldAgeHours = function() return now end, getTimeOfDay = function() return 13.5 end,
    getYear = function() return 1993 end, getMonth = function() return 6 end, getDay = function() return 8 end,
    getMinutesPerDay = function() return 60 end, getMultiplier = function() return 1 end,
}
function getGameTime() return gameTime end
function getText(key, ...) return table.concat({ key, ... }, "|") end
function getItemNameFromFullType(t) return t end
function instanceof(object, class) return object.class == class end
local uuid = 0
function getRandomUUID() uuid = uuid + 1 return "id" .. uuid end
local modData = {}
ModData = { getOrCreate = function(tag) modData[tag] = modData[tag] or {} return modData[tag] end }
SandboxVars = { LastWordsTech = { XPPercent = 85, ReadingTime = 1 } }
local logs, synced, removed, emulated = {}, 0, 0, nil
function writeLog(_, line) logs[#logs + 1] = line end
function syncItemModData() synced = synced + 1 end
function sendRemoveItemFromContainer() removed = removed + 1 end
function ZombRand(min, max) return math.random(min, max - 1) end
local syncedRecipes, notes = 0, {}
function sendSyncPlayerFields(_, fields) if fields == 1 then syncedRecipes = syncedRecipes + 1 end end
function sendServerCommand(_, module, command, args)
    if module == "recipe" and command == "SayText" then for _, name in ipairs(args.names) do notes[#notes + 1] = name end end
end
HaloTextHelper = { addGoodText = function(_, text) notes[#notes + 1] = text end }
function getRecipeDisplayName(name) return name end
function emulateAnimEvent(_, period) emulated = period end

CharacterTrait = { ILLITERATE = "illiterate", FAST_READER = "fast", SLOW_READER = "slow" }
CharacterStat = { FOOD_SICKNESS = "food", ZOMBIE_INFECTION = "zombie", POISON = "poison", INTOXICATION = "drunk" }
MoodleType = { HUNGRY = "hungry", THIRST = "thirst", UNHAPPY = "unhappy", DRUNK = "drunkMoodle" }
ItemBodyLocation = { EYES = "eyes" }

Perks = { None = {} }
local TOTAL_NORMAL, TOTAL_PASSIVE = 32775, 487500
local function newPerk(id, parent, max)
    local perk = { max = max }
    function perk:getId() return id end
    function perk:getName() return id end
    function perk:getType() return self end
    function perk:getParent() return parent end
    function perk:getTotalXpForLevel(level)
        local levels = max == TOTAL_PASSIVE and { 1500, 3000, 6000, 9000, 18000, 30000, 60000, 90000, 120000, 150000 }
            or { 75, 150, 300, 750, 1500, 3000, 4500, 6000, 7500, 9000 }
        local total = 0
        for i = 1, level do total = total + levels[i] end
        return total
    end
    return perk
end
local category = newPerk("Crafting", Perks.None, TOTAL_NORMAL)
local woodwork = newPerk("Woodwork", category, TOTAL_NORMAL)
local cooking = newPerk("Cooking", category, TOTAL_NORMAL)
local strength = newPerk("Strength", category, TOTAL_PASSIVE)
PerkFactory = { PerkList = list({ category, woodwork, cooking, strength }), getPerkName = function(perk) return perk:getId() end }

local allRecipes = {}
function getScriptManager() return { getAllCraftRecipes = function() return list(allRecipes) end } end
local function boosts(map, granted)
    local result = {}
    for perk, level in pairs(map) do result[perk] = { intValue = function() return level end } end
    return { getXpBoosts = function() return result end, getGrantedRecipes = function() return list(granted or {}) end }
end
function transformIntoKahluaTable(map) return map end
local traitDefinitions = { Handy = boosts({ [woodwork] = 1 }, { "Granted by trait" }), Strong = boosts({ [strength] = 4 }) }
CharacterTraitDefinition = { getCharacterTraitDefinition = function(trait) return traitDefinitions[trait] end }
CharacterProfessionDefinition = { getCharacterProfessionDefinition = function(profession)
    return profession == "Lumberjack" and boosts({ [strength] = 1, [woodwork] = 2 }, { "Granted by job", "Meta" }) or nil
end }

local handlers = {}
Events = setmetatable({}, { __index = function(_, name) return { Add = function(f) handlers[name] = f end } end })

local function newItem(itemType)
    local item = { data = {} }
    function item:getFullType() return itemType end
    function item:getModData() return self.data end
    function item:setName(name) self.name = name end
    function item:getContainer() return self.container end
    return item
end

local function newPlayer(name, xp)
    local p = { class = "IsoPlayer", xp = xp or {}, items = {}, traits = {}, stats = {}, moodles = {}, parts = {}, proteins = 0, hours = 50, cold = 0, pills = 0 }
    local inventory = {
        contains = function(_, item) for _, i in ipairs(p.items) do if i == item then return true end end return false end,
        AddItem = function(self, t) local item = newItem(t) item.container = self p.items[#p.items + 1] = item return item end,
        Remove = function(_, item) for i, v in ipairs(p.items) do if v == item then table.remove(p.items, i) item.container = nil end end end,
    }
    function p:getInventory() return inventory end
    p.recipes = {}
    function p:isInventive() return self.inventive or false end
    function p:getKnownRecipes() return list(p.recipes) end
    function p:learnRecipe(name)
        for _, known in ipairs(p.recipes) do if known == name then return false end end
        p.recipes[#p.recipes + 1] = name
        return true
    end
    function p:getOnlineID() return 1 end
    function p:getUsername() return "user" .. name end
    function p:getPlayerNum() return 0 end
    function p:getDescriptor() return { getForename = function() return name end, getSurname = function() return "Test" end,
        getCharacterProfession = function() return p.profession end } end
    function p:getCharacterTraits() return { getKnownTraits = function() return list(p.knownTraits or {}) end } end
    function p:getXp() return { getXP = function(_, perk) return p.xp[perk] or 0 end } end
    function p:getPerkLevel(perk) return p.levels and p.levels[perk] or 0 end
    function p:getNutrition() return { getProteins = function() return p.proteins end } end
    function p:getHoursSurvived() return self.hours end
    function p:getZombieKills() return 7 end
    function p:isAnimal() return false end
    function p:isDead() return self.dead or false end
    function p:isExistInTheWorld() return true end
    function p:hasTrait(trait) return self.traits[trait] or false end
    function p:isKilledByFall() return self.fell or false end
    function p:isDeathDragDown() return self.dragged or false end
    function p:getHitReaction() return "" end
    function p:isVehicleCollision() return self.vehicleHit or false end
    function p:getSleepingPillsTaken() return self.pills end
    function p:getAttackedBy() return self.attacker end
    function p:getCurrentBuilding() return self.building end
    function p:isProtectedFromToxic() return false end
    function p:getZ() return 0 end
    function p:getStats() return { get = function(_, stat) return p.stats[stat] or 0 end } end
    function p:getMoodles() return { getMoodleLevel = function(_, m) return p.moodles[m] or 0 end } end
    function p:getTimedActionTimeModifier() return 1 end
    function p:isTimedActionInstant() return false end
    function p:isSitting() return false end
    function p:getWornItems() return { getItem = function() return nil end } end
    function p:isDoShove() return self.shove or false end
    function p:isAimAtFloor() return false end
    function p:getBodyDamage()
        return {
            getBodyParts = function() return list(p.parts) end, isInfected = function() return p.infected or false end,
            getColdDamageStage = function() return p.cold end,
        }
    end
    return p
end

local function newPart(state)
    local part = {}
    for method, field in pairs({ bitten = "bitten", scratched = "scratched", isCut = "cut", bleeding = "bleeding", haveBullet = "bullet",
        haveGlass = "glass", deepWounded = "deep", isInfectedWound = "infected" }) do
        part[method] = function() return state[field] or false end
    end
    part.getFractureTime = function() return state.fracture or 0 end
    part.getBurnTime = function() return state.burn or 0 end
    return part
end

local payments = 0
-- As IsoGameCharacter.XP.AddXP: protein changes Strength, and the total stops at level 10.
function addXpNoMultiplier(player, perk, amount)
    payments = payments + 1
    if perk == strength then
        if player.proteins > 50 and player.proteins < 300 then amount = amount * 1.5 end
        if player.proteins < -300 then amount = amount * 0.7 end
    end
    player.xp[perk] = math.min(perk.max, (player.xp[perk] or 0) + amount)
end

ISBaseObject = { derive = function(self, name) local c = setmetatable({ Type = name }, self) self.__index = self return c end }
dofile(media .. "/lua/shared/TimedActions/ISBaseTimedAction.lua")
dofile(lua .. "shared/LastWordsTech/LastWordsTech.lua")
dofile(lua .. "shared/TimedActions/LastWordsTechReadAction.lua")
dofile(lua .. "server/LastWordsTech/LastWordsTechDeath.lua")

---------------------------------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------------------------------

local checks = 0
local function check(condition, message)
    checks = checks + 1
    if not condition then error("FAILED: " .. message, 2) end
end
local function near(a, b, message) check(math.abs(a - b) <= math.max(1, math.abs(b)) * 0.0005, message .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end

local function die(player)
    handlers.OnCharacterDeath(player)
    local book, certificate
    for _, item in ipairs(player.items) do
        if item:getFullType() == LastWordsTech.TYPE_AUTOBIOGRAPHY then book = item else certificate = item end
    end
    return certificate and certificate.data.LastWordsTech, book
end

local function give(player, item)
    item.container = player:getInventory()
    player.items[#player.items + 1] = item
end

-- Reads on the server from the current progress up to this share of the rest.
local function read(player, book, share, finish)
    local action = LastWordsTechReadAction:new(player, book)
    local progress = 0
    action.netAction = { getProgress = function() return progress end }
    action:serverStart()
    local steps = 50
    for i = 1, steps do
        progress = share * i / steps
        action:animEvent("LastWordsTechPage")
    end
    if finish then return action:complete(), action end
    action:serverStop()
    return nil, action
end

---------------------------------------------------------------------------------------------------
-- XP formula
---------------------------------------------------------------------------------------------------

local function gain(taught, readerXP, percent, base) return LastWordsTech.getGain(taught, readerXP, percent, base or 0) end
near(gain(10000, 0, 85), 8500, "fresh reader")
near(gain(10000, 8500, 85), 425, "at the limit")
near(gain(10000, 17000, 85), 26.65, "twice the limit")
near(gain(10000, 0, 200), 20000, "200 percent")
check(gain(0, 0, 85) == 0 and gain(500, 0, 0) == 0, "nothing to pass on")
local huge = gain(TOTAL_PASSIVE, 0, 2147483647)
check(huge > 0 and huge < 1e14, "huge percentage")
local previous = math.huge
for reader = 0, 40000, 10 do
    local g = gain(10000, reader, 85)
    check(g > 0 and g <= previous, "gain falls and never reaches zero")
    previous = g
end

---------------------------------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------------------------------

local function newBook(xp) return select(2, die(newPlayer("Owner", xp))) end

local reader = newPlayer("A", { [strength] = 37500 })
local book = newBook({ [woodwork] = 10000, [strength] = 100000 })
check(book.name:find("Owner Test"), "book is named after the owner")
give(reader, book)
local done = read(reader, book, 0.99, true)
check(done and #reader.items == 0 and removed == 1, "a finished book is removed")
near(reader.xp[woodwork], 8500, "full read")
check(reader.xp[woodwork] >= 8500, "rounding never misses the limit")
near(reader.xp[strength], 37500 + 0.85 * 62500, "Strength")
check(reader.xp[cooking] == nil, "no XP for a skill the owner did not have")
check(next(modData.LastWordsTech.books) == nil, "the record of a finished book is deleted")

for _, proteins in ipairs({ 100, -400 }) do
    reader = newPlayer("A", { [strength] = 37500 }) reader.proteins = proteins
    book = newBook({ [strength] = 100000 }) give(reader, book) read(reader, book, 1, true)
    near(reader.xp[strength], 37500 + 0.85 * 62500, "protein does not change the gain")
end

-- Many breaks give the same total
reader = newPlayer("A")
book = newBook({ [woodwork] = 10000 }) give(reader, book)
for _ = 1, 8 do read(reader, book, 0.3) end
check(reader.xp[woodwork] < 8500, "not finished yet")
read(reader, book, 1, true)
near(reader.xp[woodwork], 8500, "breaks lose nothing")

-- A second reader gets only the rest of their own gain
local first, second = newPlayer("A"), newPlayer("B")
book = newBook({ [woodwork] = 10000 }) give(first, book)
read(first, book, 0.6)
near(first.xp[woodwork], 5100, "60 percent read")
near(book.data.LastWordsTech.progress, 0.6, "progress is shown on the item")
first:getInventory():Remove(book) give(second, book)
-- A client that overwrites the item's data changes nothing.
book.data.LastWordsTech.progress = 0
book.data.LastWordsTech.xp = { Woodwork = 1e9 }
read(second, book, 1, true)
near(second.xp[woodwork], 3400, "the second reader gets 40 percent")

-- A new character with the same name gets their own gain
reader = newPlayer("A")
book = newBook({ [woodwork] = 10000 }) give(reader, book)
read(reader, book, 0.5)
local reborn = newPlayer("A") reborn.hours = 0
give(reborn, book) read(reborn, book, 1, true)
near(reborn.xp[woodwork], 4250, "new character, same name")

-- No payment when the book has left the inventory, the reader is dead or cannot read
local function expectNothing(message, change)
    local r = newPlayer("A")
    local b = newBook({ [woodwork] = 10000 }) give(r, b)
    change(r, b)
    payments = 0
    local ok = read(r, b, 1, true)
    check(ok == false and payments == 0, message)
end
expectNothing("book not in inventory", function(r, b) r:getInventory():Remove(b) end)
expectNothing("dead reader", function(r) r.dead = true end)
expectNothing("illiterate reader", function(r) r.traits.illiterate = true end)
expectNothing("unknown record", function(_, b) b.data.LastWordsTech.id = "made up" end)
expectNothing("no data", function(_, b) b.data = {} end)

-- Two actions on the same book: only one is paid
reader = newPlayer("A")
book = newBook({ [woodwork] = 10000 }) give(reader, book)
local _, stale = read(reader, book, 0.2)
read(reader, book, 1, true)
check(stale:complete() == false, "a finished book cannot be finished again")
near(reader.xp[woodwork], 8500, "paid once")

-- Single player path
server = false
reader = newPlayer("A")
book = newBook({ [woodwork] = 10000 }) give(reader, book)
local action = LastWordsTechReadAction:new(reader, book)
local delta = 0
book.setJobDelta = function() end
action.getJobDelta = function() return delta end
action:open()
payments = 0
for i = 1, 1000 do delta = i / 1000 action:update() end
check(payments <= 101, "about one payment per percent")
check(action:complete(), "single player finishes")
near(reader.xp[woodwork], 8500, "single player total")
server = true

---------------------------------------------------------------------------------------------------
-- Starting XP and its sandbox options
---------------------------------------------------------------------------------------------------

local options = SandboxVars.LastWordsTech
local function hours(xp, start) return LastWordsTech.getReadingHours(xp, start or {}) end
-- Creates a character with this XP, lets them earn some, and returns their book.
local function bookOf(startXP, earned)
    local p = newPlayer("Owner", startXP)
    handlers.OnNewGame(p)
    for perk, xp in pairs(earned or {}) do p.xp[perk] = (p.xp[perk] or 0) + xp end
    return select(2, die(p))
end
local function readAllOf(b, xp)
    local r = newPlayer("R", xp) give(r, b) read(r, b, 1, true)
    return r.xp
end

for _, onServer in ipairs({ true, false }) do
    server = onServer
    book = bookOf({ [woodwork] = 1275, [strength] = 487500 })
    check(LastWordsTech.getRecord(book).hours == 1, "a book that teaches nothing is short")
    check(next(modData.LastWordsTech.starts) == nil, "the start is forgotten at death")
    server = true
    local xp = readAllOf(book, { [strength] = 37500 })
    check(xp[strength] == 37500 and xp[woodwork] == nil, "starting XP is not passed on")
end

near(readAllOf(bookOf({ [woodwork] = 1275 }, { [woodwork] = 10000 }))[woodwork], 8500, "only earned XP counts")
near(readAllOf(bookOf({ [strength] = 217500 }, { [strength] = 10000 }), { [strength] = 37500 })[strength], 46000, "earned on top of a strong start")
near(readAllOf(bookOf({ [strength] = 4500 }, { [strength] = 43000 }), { [strength] = 37500 })[strength], 46000, "a weak owner only teaches what is above level 5")
check(readAllOf(bookOf({ [strength] = 37500 }), { [strength] = 1500 })[strength] == 1500, "a weak reader gets nothing from a fresh book")
near(readAllOf(bookOf({ [strength] = 37500 }, { [strength] = 1000 }), { [strength] = 1500 })[strength], 2350, "a weak reader gets no more than the book teaches")

-- Two characters of the same name: the newer start replaces the old one
handlers.OnNewGame(newPlayer("Owner", { [woodwork] = 5000 }))
near(readAllOf(bookOf({}, { [woodwork] = 5000 }))[woodwork], 4250, "a new character has a new start")

-- The client of a multiplayer game records nothing
client = true
handlers.OnNewGame(newPlayer("Owner", { [woodwork] = 5000 }))
client = false
check(next(modData.LastWordsTech.starts) == nil, "clients record nothing")

-- Characters from before 0.2.0: estimated from occupation and traits
local veteran = newPlayer("V", { [woodwork] = 10525, [strength] = 77500 })
veteran.profession, veteran.knownTraits = "Lumberjack", { "Handy", "Strong", "Unknown" }
local veteranXP = readAllOf(select(2, die(veteran)), { [strength] = 37500 })
near(veteranXP[woodwork], 8500, "estimated start")
near(veteranXP[strength], 46000, "Strength start is estimated from the occupation only")

-- Books from before 0.2.0 have no start
book = bookOf({ [woodwork] = 10000 })
LastWordsTech.getRecord(book).start = nil
near(readAllOf(book)[woodwork], 8500, "old books still work")

options.EarnedXPOnly = false
near(readAllOf(bookOf({ [woodwork] = 10000, [strength] = 100000 }), {})[woodwork], 8500, "all XP counts")
near(readAllOf(bookOf({ [strength] = 100000 }), { [strength] = 37500 })[strength], 85000, "all Strength XP counts")
check(hours({ Strength = 37500, Fitness = 37500 }) == 1, "the common start does not make a book longer")
options.PhysicalXP = false
local without = readAllOf(bookOf({ [woodwork] = 10000, [strength] = 487500 }), { [strength] = 37500 })
check(without[strength] == 37500, "Strength can be turned off")
near(without[woodwork], 8500, "other skills stay on")
check(hours({ Strength = 487500 }) == 1, "skills that are turned off take no time")
options.EarnedXPOnly = true
check(readAllOf(bookOf({}, { [strength] = 487500 }), { [strength] = 37500 })[strength] == 37500, "off also for earned XP")
options.EarnedXPOnly, options.PhysicalXP = nil, nil

---------------------------------------------------------------------------------------------------
-- Recipes
---------------------------------------------------------------------------------------------------

local function recipeBook(count)
    local p = newPlayer("Owner")
    for i = 1, count do p.recipes[i] = "Recipe" .. i end
    -- An occupation and a trait can grant the same recipe.
    if count > 0 then p.recipes[count + 1] = "Recipe1" end
    return select(2, die(p))
end
local function recipesFrom(count, percent, known)
    options.RecipePercent = percent
    local r, b = newPlayer("R"), recipeBook(count)
    r.recipes = known or {}
    give(r, b) read(r, b, 1, true)
    return #r.recipes, r.recipes
end
-- The certificate promises exactly what the book teaches.
local function recipesOnCertificate(data)
    for _, field in ipairs(LastWordsTech.getCertificate(data).fields) do if field[1] == "Recipes" then return field[2] end end
end
for _, percent in ipairs({ 0, 25, 50, 100 }) do
    check(recipesFrom(40, percent) == 40 * percent / 100, percent .. " percent of the recipes")
end
check(recipesFrom(1, 100) == 1 and recipesFrom(1, 0) == 0 and recipesFrom(0, 100) == 0, "few recipes")
local total, picked = 0, {}
for _ = 1, 2000 do
    local n, names = recipesFrom(5, 50)
    check(n == 2 or n == 3, "broken numbers are rounded up or down")
    total = total + n
    for _, name in ipairs(names) do picked[name] = (picked[name] or 0) + 1 end
end
check(math.abs(total / 2000 - 2.5) < 0.08, "half of the recipes on average: " .. total / 2000)
for i = 1, 5 do check(math.abs(picked["Recipe" .. i] / 2000 - 0.5) < 0.08, "every recipe has the same chance") end
notes, syncedRecipes = {}, 0
check(recipesFrom(2, 100, { "Recipe1" }) == 2 and #notes == 1 and notes[1] == "Recipe2" and syncedRecipes == 1, "only new recipes are announced")
notes, syncedRecipes = {}, 0
recipesFrom(10, 0)
check(#notes == 0 and syncedRecipes == 0, "0 percent does nothing")

-- Recipes of the start are only passed on without the option for earned knowledge
local function newRecipe(name, meta, any, all)
    local function skills(levels)
        local result = {}
        for perk, level in pairs(levels or {}) do result[#result + 1] = { getPerk = function() return perk end, getLevel = function() return level end } end
        return result
    end
    local anySkills, allSkills = skills(any), skills(all)
    return {
        getName = function() return name end, getMetaRecipe = function() return meta end,
        getAutoLearnAnySkillCount = function() return #anySkills end, getAutoLearnAnySkill = function(_, i) return anySkills[i + 1] end,
        getAutoLearnAllSkillCount = function() return #allSkills end, getAutoLearnAllSkill = function(_, i) return allSkills[i + 1] end,
    }
end
allRecipes = {
    newRecipe("Part of meta", "Meta"), newRecipe("Wood 3", nil, { [woodwork] = 3, [cooking] = 9 }), newRecipe("Wood 4", nil, { [woodwork] = 4 }),
    newRecipe("Both", nil, nil, { [woodwork] = 3, [cooking] = 1 }), newRecipe("Magazine", "Other meta"),
}
local everything = { "Granted by job", "Granted by trait", "Meta", "Part of meta", "Wood 3", "Wood 4", "Both", "Magazine" }
local function earnedFrom(isNew, inventive)
    local p = newPlayer("Owner")
    p.profession, p.knownTraits, p.inventive, p.levels = "Lumberjack", { "Handy" }, inventive, { [woodwork] = 3 }
    if isNew then handlers.OnNewGame(p) end
    p.recipes, p.levels = { (table.unpack or unpack)(everything) }, { [woodwork] = 9, [cooking] = 9 }
    local data, b = die(p)
    check(next(modData.LastWordsTech.startRecipes) == nil, "the starting recipes are forgotten at death")
    local r = newPlayer("R") give(r, b) read(r, b, 1, true)
    check(data.book.recipes.known == #everything and (options.EarnedXPOnly == false or data.book.recipes.earned == #r.recipes), "counted for the certificate")
    table.sort(r.recipes)
    return table.concat(r.recipes, ", ")
end
options.RecipePercent = 100
for _, isNew in ipairs({ true, false }) do
    check(earnedFrom(isNew) == "Both, Magazine, Wood 4", "only earned recipes: " .. earnedFrom(isNew))
    check(earnedFrom(isNew, true) == "Both, Magazine", "inventive characters learn one level earlier: " .. earnedFrom(isNew, true))
end
options.EarnedXPOnly = false
check(select(2, earnedFrom(true):gsub(",", "")) == #everything - 1, "all recipes")
options.EarnedXPOnly = nil
allRecipes = {}

-- Two readers share the recipes as they share the pages, whatever the breaks
options.RecipePercent = 100
first, second = newPlayer("A"), newPlayer("B")
book = recipeBook(40) give(first, book)
read(first, book, 0.25) read(first, book, 1 / 3)
check(#first.recipes == 20 or #first.recipes == 19, "half of the pages, half of the recipes")
first:getInventory():Remove(book) give(second, book) read(second, book, 1, true)
check(#first.recipes + #second.recipes == 40, "every recipe is taught once")
for _, name in ipairs(first.recipes) do check(second:learnRecipe(name), "not to both") end

-- Single player, and books from before 0.3.0
server, notes = false, {}
reader, book = newPlayer("A"), recipeBook(3)
local record = LastWordsTech.getRecord(book)
LastWordsTech.pay(record, LastWordsTech.openBook(record, reader), reader, 1)
check(#reader.recipes == 3 and #notes == 3 and notes[1]:find("LearnedRecipe|Recipe"), "single player")
server = true
book = recipeBook(3)
record = LastWordsTech.getRecord(book)
record.recipes, record.recipeRounding = nil, nil
reader = newPlayer("A") give(reader, book)
check(read(reader, book, 1, true) and #reader.recipes == 0, "old books teach no recipes")
options.RecipePercent = nil

---------------------------------------------------------------------------------------------------
-- Reading time
---------------------------------------------------------------------------------------------------

check(hours({ Strength = 37500, Fitness = 37500 }) == 1, "a new character's book is short")
near(hours({ Woodwork = 20000 }), 7.07, "20000 XP")
check(hours({ Woodwork = 20000, Cooking = 20000 }) == 8, "maximum")
reader = newPlayer("A")
book = newBook({ [woodwork] = 21850, [cooking] = 21850 }) give(reader, book)
local full = LastWordsTechReadAction:new(reader, book).maxTime
near(full * 20 / 60000, 8 * 2.4, "real minutes for the longest book")
local clockSpeed = 0.25
CompleteFairnessTimeMachine = { getCurrentSpeed = function() return clockSpeed end }
gameTime.getMinutesPerDay = function() return 60 / clockSpeed end
check(math.abs(LastWordsTechReadAction:new(reader, book).maxTime - full) < 0.001, "a slowed clock keeps the real reading time")
clockSpeed = 1
check(LastWordsTechReadAction:new(reader, book).maxTime == full, "the clock's speed is looked up each time")
CompleteFairnessTimeMachine = nil
SandboxVars.LastWordsTech.ReadingTime = 1000
action = LastWordsTechReadAction:new(reader, book)
check(action:adjustMaxTime(action.maxTime) * 20 <= 25 * 60000, "one sitting stays under the server's limit")
SandboxVars.LastWordsTech.ReadingTime = 0
check(LastWordsTechReadAction:new(reader, book).maxTime == 1, "reading time 0")
SandboxVars.LastWordsTech.ReadingTime = 1

---------------------------------------------------------------------------------------------------
-- Cause of death
---------------------------------------------------------------------------------------------------

local function causeOf(expected, setup)
    now = now + 10
    local p = newPlayer("C")
    setup(p, function(damageType, amount) handlers.OnPlayerGetDamage(p, damageType, amount) end)
    local data = die(p)
    check(data.cause == expected, expected .. " expected, got " .. data.cause)
    return data
end
local function zombie(distance)
    return { class = "IsoZombie", isDead = function() return false end, getZ = function() return 0 end, DistTo = function() return distance end }
end

causeOf("UNDETERMINED", function() end)
causeOf("FALL", function(p) p.fell = true end)
causeOf("ZOMBIES", function(p) p.dragged = true end)
local data = causeOf("ZOMBIES", function(p, damage)
    damage("BLEEDING", 5) p.attacker = zombie(1) p.parts = { newPart({ bitten = true, bleeding = true }), newPart({ scratched = true }) }
end)
check(data.findings[1].code == "BITES" and data.findings[1].number == 1, "bites are listed")
causeOf("DEHYDRATION", function(p, damage) damage("THIRST", 0.1) p.attacker = zombie(80) p.parts = { newPart({ scratched = true }) } end)
data = causeOf("BLOOD_LOSS", function(p, damage) damage("BLEEDING", 20) p.infected = true end)
check(data.findings[1].code == "ZOMBIE_INFECTION", "infection is a finding when it was not the cause")
causeOf("BLOOD_LOSS", function(_, damage) damage("FALLDOWN", 30) now = now + 0.5 damage("BLEEDING", 3) end)
data = causeOf("ZOMBIE_INFECTION", function(p, damage) p.infected = true damage("BLEEDING", 50) damage("INFECTION", 110) end)
check(#data.findings == 0, "the cause is not repeated as a finding")
causeOf("POISONING", function(p, damage) damage("SICK", 5) p.stats.food = 90 end)
causeOf("WOUND_INFECTION", function(_, damage) damage("SICK", 5) end)
causeOf("FIRE", function(_, damage) damage("FIRE", 60) end)
causeOf("HIT_BY_VEHICLE", function(p) p.vehicleHit = true end)
causeOf("CAR_CRASH", function(_, damage) damage("CARCRASHDAMAGE", 60) end)
causeOf("HYPOTHERMIA", function(p) p.cold = 1 end)
causeOf("OVERDOSE", function(p) p.pills = 12 end)
causeOf("TOXIC_AIR", function(p) p.building = { isToxic = function() return true end } end)
causeOf("UNDETERMINED", function(_, damage) damage("BLEEDING", 20) now = now + 1 end)
local axe = { getFullType = function() return "Base.Axe" end }
data = causeOf("WEAPON", function(p) handlers.OnWeaponHitCharacter(newPlayer("K"), p, axe, 2) end)
check(data.weapon == "Base.Axe", "weapon is recorded")
check(logs[#logs]:match('^death user="userC" name="C Test" cause=WEAPON weapon=Base%.Axe findings=%- hours=50 kills=7$'), logs[#logs])
causeOf("UNDETERMINED", function(p) local k = newPlayer("K") k.shove = true handlers.OnWeaponHitCharacter(k, p, axe, 2) end)
causeOf("UNDETERMINED", function(p) handlers.OnWeaponHitCharacter(newPlayer("K"), p, axe, 0) end)
local before = uuid
handlers.OnCharacterDeath(zombie(0))
check(uuid == before, "zombies leave nothing")

---------------------------------------------------------------------------------------------------
-- Certificate text and menu
---------------------------------------------------------------------------------------------------

ISCollapsableWindowJoypad = ISBaseObject
ISPanel = ISBaseObject
ISInventoryPane = { getActualItems = function(items) return items end }
ISInventoryPaneContextMenu = { addToolTip = function() return {} end }
UIFont = { Small = 19, Medium = 25, Large = 36 }
local textManager = {
    getFontHeight = function(_, font) return font end,
    MeasureStringX = function(_, font, text) return #text * font * 0.4 end,
    WrapText = function(self, font, text, width) return self:MeasureStringX(font, text) > width and text .. "\nmore" or text end,
}
function getTextManager() return textManager end
local language = "EN"
Translator = { getLanguage = function() return { name = function() return language end } end }
dofile(lua .. "client/LastWordsTech/LastWordsTechCertificate.lua")
dofile(lua .. "client/LastWordsTech/LastWordsTechUI.lua")
local certificate = causeOf("WEAPON", function(p)
    p.parts = { newPart({ bullet = true }) }
    p.levels = { [woodwork] = 3, [strength] = 10 }
    handlers.OnWeaponHitCharacter(newPlayer("K"), p, axe, 2)
end)
check(certificate.skills.Woodwork == 3 and certificate.skills.Strength == 10, "skill levels are recorded")
check(certificate.skills.Cooking == nil, "level 0 is not stored")
certificate.name = "Bob\nTwo"
local content = LastWordsTech.getCertificate(certificate)
check(content.name == "Bob Two", "names stay on one line")
local fieldValues = {}
for _, field in ipairs(content.fields) do fieldValues[field[1]] = field[2] end
check(fieldValues.Cause == "IGUI_LastWordsTech_Cause_WEAPON_With|Base.Axe", "cause")
check(fieldValues.Date == "1993-07-09 13:30", "date")
check(fieldValues.Survived:find("DaysHours|2|2"), "survived")
check(fieldValues.Kills == "7", "kills")
check(content.findings[1]:find("BULLETS|1"), "findings")
check(fieldValues.Recipes == "0 / 0", "recipes")
check(#content.groups == 1 and #content.groups[1].skills == 3, "every skill is listed")
check(content.groups[1].skills[1].level == 3 and content.groups[1].skills[2].level == 0, "levels, also 0")

local function inside(c, message)
    local ops, width, height = LastWordsTech.layOutCertificate(c)
    local texts = {}
    for _, op in ipairs(ops) do
        check(op.x >= 0 and op.x <= width and op.y >= 0 and op.y <= height, message .. ": inside the paper")
        if op.texture then
            local file = assert(io.open(root .. "Contents/mods/LastWordsTech/42/media/ui/LastWordsTech/" .. op.texture .. ".png", "rb"))
            local b = { file:read(24):byte(17, 24) }
            file:close()
            if op.texture == "Seal" or op.texture == "Warranty" or op.texture == "Title" or op.texture == "SurpassedCN" then
                local w, h = b[3] * 256 + b[4], b[7] * 256 + b[8]
                check(op.w * h == op.h * w, message .. ": " .. op.texture .. " is not stretched")
                check(op.x + op.w <= width and op.y + op.h <= height, message .. ": " .. op.texture .. " is not cut off")
            end
        end
        if op.text then texts[op.text] = true end
    end
    return texts, width, height
end
local shown, withSkills = inside(content, "certificate")
check(shown.Woodwork and shown["3"] and shown["10"] and shown["IGUI_LastWordsTech_Skills"], "skills are shown")
for _, case in ipairs({ { 100, true }, { 85, true }, { 50, true }, { 0, true }, { 85, false }, { 33, false } }) do
    options.RecipePercent, options.EarnedXPOnly = case[1], case[2]
    for _ = 1, 20 do
        local p = newPlayer("Owner")
        handlers.OnNewGame(p)
        for i = 1, 13 do p.recipes[i] = "Recipe" .. i end
        local data, b = die(p)
        for i = 1, 4 do LastWordsTech.getRecord(b).startRecipes["Recipe" .. i] = true end
        data.book.recipes.earned = 9
        local r = newPlayer("R") give(r, b)
        local promised = recipesOnCertificate(data)
        read(r, b, 1, true)
        check(promised == #r.recipes .. " / 13", "the certificate promises what the book teaches: " .. promised)
    end
end
options.RecipePercent, options.EarnedXPOnly = nil, nil
-- The red squares are the levels that a new reader gets from the book.
local function levelOf(perk, xp)
    local level = 0
    while level < 10 and perk:getTotalXpForLevel(level + 1) <= xp do level = level + 1 end
    return level
end
for _, case in ipairs({ { 85, true, true }, { 100, true, true }, { 50, true, false }, { 0, true, true }, { 85, false, true }, { 100, false, true }, { 300, true, true } }) do
    options.XPPercent, options.EarnedXPOnly, options.PhysicalXP = case[1], case[2], case[3]
    for i = 1, 60 do
        local p = newPlayer("Owner")
        p.xp = { [woodwork] = math.random(0, 3) * 75, [strength] = 37500 }
        handlers.OnNewGame(p)
        p.xp = { [woodwork] = p.xp[woodwork] + math.random(0, 32000), [cooking] = i == 1 and 32775 or math.random(0, 1500), [strength] = 37500 + math.random(0, 200000) }
        p.levels = {}
        for perk, xp in pairs(p.xp) do p.levels[perk] = levelOf(perk, xp) end
        local data, b = die(p)
        local squares = {}
        for _, group in ipairs(LastWordsTech.getCertificate(data).groups) do
            for _, skill in ipairs(group.skills) do squares[skill.name] = skill end
        end
        local r = newPlayer("R")
        r.xp = { [strength] = case[2] and 37500 or 0 }
        give(r, b) read(r, b, 1, true)
        for _, perk in ipairs({ woodwork, cooking, strength }) do
            local before = perk == strength and case[2] and 5 or 0
            local expected = math.min(levelOf(perk, r.xp[perk] or 0), p.levels[perk]) - before
            local skill = squares[perk:getId()]
            check(skill.taught == expected, perk:getId() .. ": " .. skill.taught .. " red squares, the reader gets " .. expected)
            check(skill.level == p.levels[perk], "all squares together are the owner's level")
        end
    end
end
options.XPPercent, options.EarnedXPOnly, options.PhysicalXP = nil, nil, nil
for _, percent in ipairs({ 0, 85, 100, 101, 300 }) do
    options.XPPercent = percent
    local texts = inside(LastWordsTech.getCertificate(certificate), "certificate at " .. percent)
    check((texts["IGUI_LastWordsTech_Surpassed"] ~= nil) == (percent > 100), "the remark above 100 percent only")
end
language = "CN"
options.XPPercent = 101
check(not inside(LastWordsTech.getCertificate(certificate), "Chinese certificate")["IGUI_LastWordsTech_Surpassed"], "the Chinese remark is a picture")
language = "EN"
options.XPPercent = nil
certificate.skills, certificate.book = nil, nil
local old = LastWordsTech.getCertificate(certificate)
check(old.groups == nil, "certificates from before 0.3.0 have no skills")
check(#old.fields == 4, "and no recipes")
local oldShown, withoutSkills = inside(old, "old certificate")
check(not oldShown["IGUI_LastWordsTech_Skills"] and withoutSkills <= withSkills, "and no empty list")

reader = newPlayer("A")
function reader:isAsleep() return false end
function reader:tooDarkToRead() return self.dark end
function getSpecificPlayer() return reader end
local function readOption(item)
    local option
    handlers.OnFillInventoryObjectContextMenu(0, { addOption = function(_, name) option = { name = name } return option end }, { item })
    return option
end
book = newBook({ [woodwork] = 10000 }) give(reader, book) read(reader, book, 0.25)
local option = readOption(book)
check(not option.notAvailable and option.toolTip.description:find("ReadTooltip|2[45]|3.8"), "menu shows progress and time")
reader.dark = true
check(readOption(book).notAvailable, "too dark")
reader.dark = false
check(readOption(newItem(LastWordsTech.TYPE_AUTOBIOGRAPHY)).notAvailable, "blank book")
check(readOption(newItem("Base.Axe")) == nil, "other items get no option")

---------------------------------------------------------------------------------------------------
-- Translations
---------------------------------------------------------------------------------------------------

local function readAll(path) local f = assert(io.open(path, "rb")) local s = f:read("*a") f:close() return s end
local function keys(path)
    local t, n = {}, 0
    for k, v in readAll(path):gmatch('"([%w_.]+)": "([^\n]*)"') do t[k] = v n = n + 1 end
    return t, n
end
local texts = {}
for _, file in ipairs({ "ItemName", "Sandbox", "IG_UI" }) do
    local en, enCount = keys(lua .. "shared/Translate/EN/" .. file .. ".json")
    local cn, cnCount = keys(lua .. "shared/Translate/CN/" .. file .. ".json")
    check(enCount == cnCount and enCount > 0, file .. " has the same number of texts")
    for k in pairs(en) do check(cn[k], "missing in CN: " .. k) texts[k] = true end
    for _, set in ipairs({ en, cn }) do
        for k, v in pairs(set) do check(not v:gsub("%%%%", ""):gsub("%%%d", ""):find("%%"), "bare percent sign in " .. k) end
    end
end
local source = readAll(lua .. "server/LastWordsTech/LastWordsTechDeath.lua")
for code in source:gmatch('return "([%u_]+)"') do check(texts["IGUI_LastWordsTech_Cause_" .. code], "no text for cause " .. code) end
for code in source:match("CAUSE_BY_DAMAGE = (%b{})"):gmatch('"([%u_]+)"') do check(texts["IGUI_LastWordsTech_Cause_" .. code], "no text for cause " .. code) end
for code in source:gmatch('add%a*%("([%u_]+)"') do check(texts["IGUI_LastWordsTech_Finding_" .. code], "no text for finding " .. code) end

-- The game's Chinese font lacks many common characters, also ones in the game's own texts, so this is only a report.
-- The remark is a picture.
local glyphs, missing, seen = {}, {}, {}
for id in readAll(media .. "/fonts/CN/1x/zomboidSmallChinese.fnt"):gmatch("char id=(%d+)") do glyphs[tonumber(id)] = true end
for _, file in ipairs({ "ItemName", "Sandbox", "IG_UI" }) do
    for char in readAll(lua .. "shared/Translate/CN/" .. file .. ".json"):gmatch("[\194-\244][\128-\191]*") do
        local b = { char:byte(1, -1) }
        local code = b[1] % 2 ^ (7 - #b)
        for i = 2, #b do code = code * 64 + b[i] % 64 end
        if not glyphs[code] and not seen[char] then
            seen[char] = true
            missing[#missing + 1] = char
        end
    end
end

print("Not in the game's Chinese font: " .. table.concat(missing, " "))
print(checks .. " checks passed")
