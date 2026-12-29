-- Decides the cause of death and puts the certificate and the autobiography on the body.
-- Runs on the server and in single player.

if isClient() then return end

require "LastWordsTech/LastWordsTech"

-- Times are in game hours.
local DAMAGE_HALF_LIFE = 5 / 60
local DAMAGE_RECENT = 6 / 60
local SAME_MOMENT = 0.02

local INFECTION_FINAL_DAMAGE = 100
local ZOMBIE_REACH = 3
local PILLS_OVERDOSE = 12

-- The game's damage types, except those that are handled separately or cannot kill.
local CAUSE_BY_DAMAGE = {
    POISON = "POISONING",
    SICK = "WOUND_INFECTION", -- or poisoning, see getSicknessCause
    HUNGRY = "STARVATION",
    LOWWEIGHT = "STARVATION",
    THIRST = "DEHYDRATION",
    BLEEDING = "BLOOD_LOSS",
    INFECTION = "ZOMBIE_INFECTION",
    FALLDOWN = "FALL",
    FIRE = "FIRE",
    CARHITDAMAGE = "HIT_BY_VEHICLE",
    CARCRASHDAMAGE = "CAR_CRASH",
}

-- Recent damage by player: { [damage type] = { amount, last, time } }, where amount fades over time.
local damageByPlayer = {}
local weaponHitByPlayer = {}

local function isPlayer(character)
    return instanceof(character, "IsoPlayer") and not character:isAnimal()
end

local function getKey(player)
    if isServer() then return player:getUsername() end
    return player:getPlayerNum()
end

local function getNow()
    return getGameTime():getWorldAgeHours()
end

local function fade(entry, now)
    return entry.amount * 0.5 ^ (math.max(0, now - entry.time) / DAMAGE_HALF_LIFE)
end

local function onDamage(character, damageType, amount)
    if not CAUSE_BY_DAMAGE[damageType] or not isPlayer(character) then return end
    local key, now = getKey(character), getNow()
    local entries = damageByPlayer[key]
    if not entries then
        entries = {}
        damageByPlayer[key] = entries
    end
    local entry = entries[damageType]
    if not entry then
        entry = { amount = 0, last = 0, time = now }
        entries[damageType] = entry
    end
    entry.amount = fade(entry, now) + amount
    entry.last = amount
    entry.time = now
end

-- The damage of OnPlayerGetDamage is not known to have been dealt for weapons, so only the hit itself is kept.
local function onWeaponHit(wielder, target, weapon, damage)
    if not isPlayer(target) or not isPlayer(wielder) or damage <= 0 then return end
    if wielder:isDoShove() and not wielder:isAimAtFloor() then return end
    weaponHitByPlayer[getKey(target)] = { time = getNow(), weapon = weapon:getFullType() }
end

---------------------------------------------------------------------------------------------------
-- Cause of death
---------------------------------------------------------------------------------------------------

local function countParts(player)
    local count = { bitten = 0, zombieWounds = 0, bleeding = 0, bullets = 0, glass = 0, fractures = 0, burns = 0, deep = 0, infected = 0 }
    local parts = player:getBodyDamage():getBodyParts()
    local function add(name, condition)
        if condition then count[name] = count[name] + 1 end
    end
    for i = 0, parts:size() - 1 do
        local part = parts:get(i)
        add("bitten", part:bitten())
        add("zombieWounds", part:bitten() or part:scratched() or part:isCut())
        add("bleeding", part:bleeding())
        add("bullets", part:haveBullet())
        add("glass", part:haveGlass())
        add("fractures", part:getFractureTime() > 0)
        add("burns", part:getBurnTime() > 0)
        add("deep", part:deepWounded())
        add("infected", part:isInfectedWound())
    end
    return count
end

local function isAttackerNear(player, className)
    local attacker = player:getAttackedBy()
    return attacker ~= nil and instanceof(attacker, className) and not attacker:isDead()
        and math.abs(attacker:getZ() - player:getZ()) < 1
        and attacker:DistTo(player) <= ZOMBIE_REACH
end

local function getSicknessCause(player)
    local foodSickness = player:getStats():get(CharacterStat.FOOD_SICKNESS)
    -- The game uses this order: wounds only count when food sickness is not the stronger one.
    if foodSickness > player:getStats():get(CharacterStat.ZOMBIE_INFECTION) then return "POISONING" end
    return "WOUND_INFECTION"
end

-- The type that dealt the most recent damage, if there was any.
local function getMainDamage(entries, now)
    local best, bestAmount
    for damageType, entry in pairs(entries) do
        if now - entry.time <= DAMAGE_RECENT then
            local amount = fade(entry, now)
            if not best or amount > bestAmount then best, bestAmount = damageType, amount end
        end
    end
    return best
end

local function getCause(player, count)
    local key, now = getKey(player), getNow()
    local entries = damageByPlayer[key] or {}
    local hit = weaponHitByPlayer[key]
    local body = player:getBodyDamage()
    local main = getMainDamage(entries, now)
    local infection = entries.INFECTION

    -- What the game states directly
    if player:isKilledByFall() then return "FALL" end
    if player:isDeathDragDown() or player:getHitReaction() == "EndDeath" then return "ZOMBIES" end
    if hit and now - hit.time <= SAME_MOMENT then return "WEAPON", hit.weapon end
    if player:isVehicleCollision() then return "HIT_BY_VEHICLE" end
    if infection and infection.last >= INFECTION_FINAL_DAMAGE and now - infection.time <= SAME_MOMENT then
        return "ZOMBIE_INFECTION"
    end
    if body:getColdDamageStage() >= 1 then return "HYPOTHERMIA" end
    if player:getSleepingPillsTaken() >= PILLS_OVERDOSE then return "OVERDOSE" end
    if main == "FIRE" or main == "CARCRASHDAMAGE" then return CAUSE_BY_DAMAGE[main] end

    -- Damage that the game does not report
    if count.zombieWounds > 0 and isAttackerNear(player, "IsoZombie") then return "ZOMBIES" end
    if isAttackerNear(player, "IsoAnimal") then return "ANIMAL" end
    local building = player:getCurrentBuilding()
    if building and building:isToxic() and not player:isProtectedFromToxic(false) then return "TOXIC_AIR" end

    if main == "SICK" then return getSicknessCause(player) end
    if main then return CAUSE_BY_DAMAGE[main] end
    return "UNDETERMINED"
end

local function getFindings(player, count, cause)
    local findings = {}
    local function add(code, condition, number)
        if condition and code ~= cause then findings[#findings + 1] = { code = code, number = number } end
    end
    local body, stats = player:getBodyDamage(), player:getStats()
    local function addCount(code, number) add(code, number > 0, number) end
    add("ZOMBIE_INFECTION", body:isInfected())
    addCount("BITES", count.bitten)
    addCount("BLEEDING", count.bleeding)
    addCount("DEEP_WOUNDS", count.deep)
    addCount("BULLETS", count.bullets)
    addCount("GLASS", count.glass)
    addCount("FRACTURES", count.fractures)
    addCount("BURNS", count.burns)
    addCount("INFECTED_WOUNDS", count.infected)
    add("POISONING", stats:get(CharacterStat.POISON) > 10)
    add("STARVATION", player:getMoodles():getMoodleLevel(MoodleType.HUNGRY) >= 4)
    add("DEHYDRATION", player:getMoodles():getMoodleLevel(MoodleType.THIRST) >= 4)
    add("HYPOTHERMIA", body:getColdDamageStage() > 0.1)
    add("DRUNK", stats:get(CharacterStat.INTOXICATION) > 40)
    return findings
end

---------------------------------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------------------------------

local function addItem(player, itemType, name, data)
    local item = player:getInventory():AddItem(itemType)
    if not item then return end
    item:getModData().LastWordsTech = data
    item:setName(LastWordsTech.getItemName(itemType, name))
end

local function quote(text)
    return '"' .. tostring(text):gsub('[%c"\\]', "_") .. '"'
end

-- One line per death in a fixed format, for tools that read the server's logs.
local function logDeath(player, data)
    local findings = {}
    for i, finding in ipairs(data.findings) do
        findings[i] = finding.code .. (finding.number and (":" .. finding.number) or "")
    end
    writeLog("LastWordsTech", string.format("death user=%s name=%s cause=%s weapon=%s findings=%s hours=%d kills=%d",
        quote(player:getUsername()), quote(data.name), data.cause, data.weapon or "-",
        #findings > 0 and table.concat(findings, ",") or "-", math.floor(data.hoursSurvived), data.kills))
end

local function onDeath(character)
    if not isPlayer(character) then return end
    local count = countParts(character)
    local cause, weapon = getCause(character, count)
    local time = getGameTime()
    local timeOfDay = time:getTimeOfDay()
    local name = LastWordsTech.getCharacterName(character)
    local certificate = {
        name = name,
        year = time:getYear(),
        month = time:getMonth() + 1,
        day = time:getDay() + 1,
        hour = math.floor(timeOfDay),
        minute = math.floor(timeOfDay * 60) % 60,
        hoursSurvived = character:getHoursSurvived(),
        kills = character:getZombieKills(),
        cause = cause,
        weapon = weapon,
        findings = getFindings(character, count, cause),
        skills = LastWordsTech.getSkillLevels(character),
    }
    local autobiography
    autobiography, certificate.book = LastWordsTech.createRecord(character)
    -- The body takes over the inventory after this event, and the server sends it to the clients then.
    addItem(character, LastWordsTech.TYPE_CERTIFICATE, name, certificate)
    addItem(character, LastWordsTech.TYPE_AUTOBIOGRAPHY, name, autobiography)

    local key = getKey(character)
    damageByPlayer[key] = nil
    weaponHitByPlayer[key] = nil
    if isServer() then logDeath(character, certificate) end
end

-- Fires right after the game has applied the occupation and traits.
local function onNewGame(player)
    if player and LastWordsTech.isAuthority() then LastWordsTech.recordStart(player) end
end

Events.OnNewGame.Add(onNewGame)
Events.OnPlayerGetDamage.Add(onDamage)
Events.OnWeaponHitCharacter.Add(onWeaponHit)
Events.OnCharacterDeath.Add(onDeath)
