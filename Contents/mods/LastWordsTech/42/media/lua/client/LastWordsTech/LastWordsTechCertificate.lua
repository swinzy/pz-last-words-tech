-- The certificate window. The layout is worked out once from the size of the player's fonts, then only drawn.

require "ISUI/ISCollapsableWindowJoypad"
require "ISUI/ISPanel"
require "LastWordsTech/LastWordsTech"

local PAPER = { 0.95, 0.92, 0.85 }
local INK = { 0.17, 0.16, 0.20 }
local FADED = { 0.17, 0.16, 0.20, 0.45 }
local BRONZE = { 0.50, 0.36, 0.13 }
local RED = { 0.62, 0.12, 0.12 }
local GREY = { 0.38, 0.37, 0.39 }
local GOLD = { 0.78, 0.62, 0.30 }
local PIP_EMPTY = { 0.17, 0.16, 0.20, 0.14 }

local TEXTURE_FOLDER = "media/ui/LastWordsTech/"
-- The ornaments are drawn for this height of the small font and grow with it.
local REFERENCE_FONT_HEIGHT = 19
local EDGE, EDGE_LENGTH, CORNER = 30, 32, 92
local MAX_LEVEL = 10
-- The seal is put on by hand: each time the window opens it is turned by up to this many degrees.
local SEAL_TILT = 15
-- Sizes of the images at the bottom left, and the space between them.
local SEAL_WIDTH, SEAL_HEIGHT = 76, 100
local WARRANTY_WIDTH, WARRANTY_HEIGHT = 196, 116
local SEAL_GAP = 4
-- The English title is a picture in blackletter. Other languages use the game's font, which has their characters.
local TITLE_TEXT = "Death Certificate"
local TITLE_WIDTH, TITLE_HEIGHT = 298, 48
-- The Chinese remark is a picture, because the game's Chinese font lacks two of its characters.
local REMARK_WIDTH, REMARK_HEIGHT = 208, 60

---------------------------------------------------------------------------------------------------
-- Content
---------------------------------------------------------------------------------------------------

-- getText would show a plain number as "3.0".
local function whole(number)
    return string.format("%d", math.floor(number))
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

-- Every skill in the game's own groups and order, or nil for certificates from before version 0.3.0.
local function getSkillGroups(levels, book)
    if not levels or not book then return nil end
    local groups, byParent = {}, {}
    LastWordsTech.forEachPerk(function(id, _, perk)
        local level = levels[id] or 0
        local parent = perk:getParent()
        local group = byParent[parent]
        if not group then
            group = { name = PerkFactory.getPerkName(parent), skills = {} }
            byParent[parent] = group
            groups[#groups + 1] = group
        end
        group.skills[#group.skills + 1] = {
            name = perk:getName(),
            level = level,
            taught = LastWordsTech.getTaughtLevels(id, perk, level, book.xp[id] or 0, book.start[id]),
        }
    end)
    return groups
end

function LastWordsTech.getCertificate(data)
    local content = {
        -- Players write the names: keep them on one line.
        name = (tostring(data.name):gsub("%c", " ")),
        fields = {
            { "Cause", getCauseText(data), important = true },
            { "Date", string.format("%04d-%02d-%02d %02d:%02d", data.year, data.month, data.day, data.hour, data.minute) },
            { "Survived", getText("IGUI_LastWordsTech_DaysHours", whole(data.hoursSurvived / 24), whole(data.hoursSurvived % 24)) },
            { "Kills", whole(data.kills) },
        },
        findings = {},
        groups = getSkillGroups(data.skills, data.book),
        isSurpassed = LastWordsTech.canReaderSurpassOwner(),
    }
    -- Certificates from before version 0.3.0 have none.
    local recipes = data.book and data.book.recipes
    if recipes then
        local taught = LastWordsTech.getTaughtRecipeCount(recipes.known, recipes.earned, recipes.rounding)
        table.insert(content.fields, { "Recipes", whole(taught) .. " / " .. whole(recipes.known) })
    end
    for i, finding in ipairs(data.findings) do content.findings[i] = getFindingText(finding) end
    return content
end

---------------------------------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------------------------------

-- Splits the groups over two columns so that the taller one is as short as possible. The order inside a column stays.
-- Returns the columns and the height of the taller one.
local function splitGroups(groups, getHeight)
    local total = 0
    for _, group in ipairs(groups) do total = total + getHeight(group) end
    local best, bestHeight = {}, math.huge
    -- The first group is always on the left. chosen[i]: group i is on the left too.
    local chosen = { true }
    local function try(i, height)
        if height >= bestHeight then return end
        if i > #groups then
            if math.max(height, total - height) < bestHeight then
                bestHeight = math.max(height, total - height)
                for k = 1, #groups do best[k] = chosen[k] end
            end
            return
        end
        chosen[i] = true
        try(i + 1, height + getHeight(groups[i]))
        chosen[i] = false
        try(i + 1, height)
    end
    try(2, getHeight(groups[1]))
    local columns = { {}, {} }
    for i, group in ipairs(groups) do table.insert(columns[best[i] and 1 or 2], group) end
    return columns, bestHeight
end

-- Returns the list of things to draw, the width and the height.
function LastWordsTech.layOutCertificate(content)
    local manager = getTextManager()
    local small, medium, large = UIFont.Small, UIFont.Medium, UIFont.Large
    local smallHeight, mediumHeight, largeHeight = manager:getFontHeight(small), manager:getFontHeight(medium), manager:getFontHeight(large)
    local scale = math.max(1, smallHeight / REFERENCE_FONT_HEIGHT)
    local function px(size) return math.floor(size * scale + 0.5) end
    local ops = {}
    local function measure(font, text) return manager:MeasureStringX(font, text) end
    local function image(name, x, y, w, h, alpha) ops[#ops + 1] = { texture = name, x = x, y = y, w = px(w), h = px(h), alpha = alpha or 1 } end
    local function rect(x, y, w, h, color) ops[#ops + 1] = { x = x, y = y, w = w, h = h, color = color } end
    local function text(value, font, x, y, color, align) ops[#ops + 1] = { text = value, font = font, x = x, y = y, color = color, align = align } end
    local function wrap(font, value, width)
        local wrapped = manager:WrapText(font, value, width)
        local _, breaks = wrapped:gsub("\n", "")
        return wrapped, breaks + 1
    end

    local margin = px(EDGE + 20)
    local gap = px(8)

    -- Widths
    local leftWidth = px(SEAL_WIDTH + SEAL_GAP + WARRANTY_WIDTH)
    for _, field in ipairs(content.fields) do leftWidth = math.max(leftWidth, measure(medium, field[2])) end
    for _, finding in ipairs(content.findings) do leftWidth = math.max(leftWidth, measure(small, finding) + px(14)) end
    leftWidth = math.min(leftWidth, px(300))

    local pip, pipGap = px(6), px(2)
    local pipsWidth = MAX_LEVEL * (pip + pipGap)
    local numberWidth = measure(small, "10")
    local columnWidth, columnGap = 0, px(24)
    if content.groups then
        for _, group in ipairs(content.groups) do
            columnWidth = math.max(columnWidth, measure(small, group.name))
            for _, skill in ipairs(group.skills) do
                columnWidth = math.max(columnWidth, measure(small, skill.name) + px(12) + pipsWidth + gap + numberWidth)
            end
        end
    end
    local innerWidth = leftWidth
    if content.groups then innerWidth = leftWidth + 2 * columnGap + 2 * columnWidth + columnGap end
    innerWidth = math.max(innerWidth, px(400), measure(large, content.name))
    local width = innerWidth + 2 * margin
    local centre = math.floor(width / 2)

    -- Heading
    local y = px(EDGE + 6)
    image("Crest", centre - px(78), y, 156, 88)
    y = y + px(88) + px(4)
    local title = getItemNameFromFullType(LastWordsTech.TYPE_CERTIFICATE)
    if title == TITLE_TEXT then
        image("Title", centre - math.floor(px(TITLE_WIDTH) / 2), y, TITLE_WIDTH, TITLE_HEIGHT)
        y = y + px(TITLE_HEIGHT)
    else
        text(title, large, centre, y, INK, "centre")
        y = y + largeHeight
    end
    local header, headerLines = wrap(small, getText("IGUI_LastWordsTech_Header"), innerWidth)
    text(header, small, centre, y, BRONZE, "centre")
    y = y + headerLines * smallHeight + px(4)
    image("Divider", centre - px(140), y, 280, 18)
    y = y + px(18) + px(2)
    text(getText("IGUI_LastWordsTech_Name"), small, centre, y, BRONZE, "centre")
    y = y + smallHeight
    text(content.name, large, centre, y, INK, "centre")
    y = y + largeHeight + gap
    local top = y

    -- Left: the record
    local x = margin
    if not content.groups then x = math.floor((width - leftWidth) / 2) end
    for _, field in ipairs(content.fields) do
        text(getText("IGUI_LastWordsTech_" .. field[1]), small, x, y, BRONZE)
        y = y + smallHeight
        local value, lines = wrap(medium, field[2], leftWidth)
        text(value, medium, x, y, field.important and RED or INK)
        y = y + lines * mediumHeight + gap
    end
    if #content.findings > 0 then
        text(getText("IGUI_LastWordsTech_Findings"), small, x, y, BRONZE)
        y = y + smallHeight
        for _, finding in ipairs(content.findings) do
            local value, lines = wrap(small, finding, leftWidth - px(14))
            rect(x + px(2), y + math.floor((smallHeight - px(5)) / 2), px(5), px(5), RED)
            text(value, small, x + px(14), y, INK)
            y = y + lines * smallHeight
        end
        y = y + gap
    end
    local bottom = y + px(WARRANTY_HEIGHT)

    -- Right: the skills
    if content.groups then
        local ruleX = margin + leftWidth + columnGap
        local rowHeight = smallHeight
        local function groupHeight(group) return (#group.skills + 1) * rowHeight + gap end
        local skillsX = ruleX + columnGap
        local skillsWidth = width - margin - skillsX
        columnWidth = math.floor((skillsWidth - columnGap) / 2)
        y = top
        text(getText("IGUI_LastWordsTech_Skills"), medium, skillsX + math.floor(skillsWidth / 2), y, INK, "centre")
        y = y + mediumHeight
        -- What the colours mean
        local legend = { { getText("IGUI_LastWordsTech_PassedOn"), RED }, { getText("IGUI_LastWordsTech_NotPassedOn"), GREY } }
        local legendWidth = px(20)
        for _, entry in ipairs(legend) do legendWidth = legendWidth + pip + gap + measure(small, entry[1]) end
        local legendX = skillsX + math.floor((skillsWidth - legendWidth) / 2)
        for _, entry in ipairs(legend) do
            rect(legendX, y + math.floor((smallHeight - pip) / 2), pip, pip, entry[2])
            text(entry[1], small, legendX + pip + gap, y, INK)
            legendX = legendX + pip + gap + measure(small, entry[1]) + px(20)
        end
        y = y + smallHeight + px(4)
        local columns, columnsHeight = splitGroups(content.groups, groupHeight)
        local columnTop = y
        for i, column in ipairs(columns) do
            local left = skillsX + (i - 1) * (columnWidth + columnGap)
            y = columnTop
            for _, group in ipairs(column) do
                text(group.name, small, left, y, BRONZE)
                rect(left, y + rowHeight - px(2), columnWidth, px(1), GOLD)
                y = y + rowHeight
                for _, skill in ipairs(group.skills) do
                    local color = skill.level > 0 and INK or FADED
                    text(skill.name, small, left, y, color)
                    local numberX = left + columnWidth
                    local pipX = numberX - numberWidth - gap - pipsWidth
                    local pipY = y + math.floor((rowHeight - pip) / 2)
                    for level = 1, MAX_LEVEL do
                        local pipColor = level <= skill.taught and RED or level <= skill.level and GREY or PIP_EMPTY
                        rect(pipX + (level - 1) * (pip + pipGap), pipY, pip, pip, pipColor)
                    end
                    text(whole(skill.level), small, numberX, y, color, "right")
                    y = y + rowHeight
                end
                y = y + gap
            end
        end
        local skillsBottom = columnTop + columnsHeight
        if content.isSurpassed then
            local remarkX = skillsX + math.floor(skillsWidth / 2)
            if Translator.getLanguage():name() == "CN" then
                image("SurpassedCN", remarkX - math.floor(px(REMARK_WIDTH) / 2), skillsBottom, REMARK_WIDTH, REMARK_HEIGHT)
                skillsBottom = skillsBottom + px(REMARK_HEIGHT)
            else
                local wrapped, lines = wrap(small, getText("IGUI_LastWordsTech_Surpassed"), skillsWidth)
                text(wrapped, small, remarkX, skillsBottom, BRONZE, "centre")
                skillsBottom = skillsBottom + lines * smallHeight
            end
            skillsBottom = skillsBottom + px(4)
        end
        bottom = math.max(bottom, skillsBottom)
        rect(ruleX, top + px(4), px(1), bottom - top - px(8), GOLD)
    end

    local sealX = x + math.floor((leftWidth - px(SEAL_WIDTH + SEAL_GAP + WARRANTY_WIDTH)) / 2)
    local warrantyY = bottom - px(WARRANTY_HEIGHT)
    image("Seal", sealX, warrantyY + px((WARRANTY_HEIGHT - SEAL_HEIGHT) / 2), SEAL_WIDTH, SEAL_HEIGHT)
    ops[#ops].angle = math.rad(ZombRand(-SEAL_TILT, SEAL_TILT + 1))
    image("Warranty", sealX + px(SEAL_WIDTH + SEAL_GAP), warrantyY, WARRANTY_WIDTH, WARRANTY_HEIGHT)

    -- Bottom: the small print
    y = bottom + px(2)
    image("Divider", centre - px(140), y, 280, 18)
    y = y + px(18) + px(4)
    -- Between the ornaments of the corners, every line centred by itself
    local footer = wrap(small, getText("IGUI_LastWordsTech_Footer"), width - 2 * px(CORNER + 4))
    for line in footer:gmatch("[^\n]+") do
        text(line, small, centre, y, BRONZE, "centre")
        y = y + smallHeight
    end
    local height = y + px(EDGE + 14)

    -- Frame and watermark, drawn first
    local content_ops = ops
    ops = {}
    rect(0, 0, width, height, PAPER)
    local rosette = math.min(width, height) - 2 * px(EDGE + 10)
    ops[#ops + 1] = { texture = "Rosette", x = centre - math.floor(rosette / 2), y = math.floor((height - rosette) / 2), w = rosette, h = rosette, alpha = 0.22 }
    local edge, corner = px(EDGE), px(CORNER)
    -- Stretch the pattern a little, so that a whole number of repeats fits. It runs on under the corners without a joint.
    local function border(length, place)
        local count = math.max(1, math.floor(length / px(EDGE_LENGTH) + 0.5))
        for i = 1, count do
            local from = math.floor(length * (i - 1) / count)
            place(from, math.floor(length * i / count) - from)
        end
    end
    local function piece(name, px1, py1, w, h) ops[#ops + 1] = { texture = name, x = px1, y = py1, w = w, h = h, alpha = 1 } end
    border(width, function(from, size)
        piece("EdgeH", from, 0, size, edge)
        piece("EdgeH2", from, height - edge, size, edge)
    end)
    border(height, function(from, size)
        piece("EdgeV", 0, from, edge, size)
        piece("EdgeV2", width - edge, from, edge, size)
    end)
    piece("CornerTL", 0, 0, corner, corner)
    piece("CornerTR", width - corner, 0, corner, corner)
    piece("CornerBL", 0, height - corner, corner, corner)
    piece("CornerBR", width - corner, height - corner, corner, corner)
    for _, op in ipairs(content_ops) do ops[#ops + 1] = op end
    return ops, width, height
end

---------------------------------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------------------------------

local LastWordsTechPaper = ISPanel:derive("LastWordsTechPaper")

-- Turns the image around its centre. drawTextureAllPoint takes places on the screen, not in the window.
function LastWordsTechPaper:drawTurned(texture, op)
    local cos, sin = math.cos(op.angle), math.sin(op.angle)
    local halfWidth, halfHeight = op.w / 2, op.h / 2
    local x = self:getAbsoluteX() + self:getXScroll() + op.x + halfWidth
    local y = self:getAbsoluteY() + self:getYScroll() + op.y + halfHeight
    local ax, ay = halfWidth * cos - halfHeight * sin, halfWidth * sin + halfHeight * cos
    local bx, by = halfWidth * cos + halfHeight * sin, halfWidth * sin - halfHeight * cos
    self:drawTextureAllPoint(texture, x - ax, y - ay, x + bx, y + by, x + ax, y + ay, x - bx, y - by, 1, 1, 1, op.alpha)
end

function LastWordsTechPaper:prerender()
    self:setStencilRect(0, 0, self.width, self.height)
    for _, op in ipairs(self.ops) do
        local color = op.color
        local texture = op.texture and getTexture(TEXTURE_FOLDER .. op.texture .. ".png")
        if op.angle then
            self:drawTurned(texture, op)
        elseif texture then
            self:drawTextureScaled(texture, op.x, op.y, op.w, op.h, op.alpha, 1, 1, 1)
        elseif not op.text then
            self:drawRect(op.x, op.y, op.w, op.h, color[4] or 1, color[1], color[2], color[3])
        elseif op.align == "centre" then
            self:drawTextCentre(op.text, op.x, op.y, color[1], color[2], color[3], color[4] or 1, op.font)
        elseif op.align == "right" then
            self:drawTextRight(op.text, op.x, op.y, color[1], color[2], color[3], color[4] or 1, op.font)
        else
            self:drawText(op.text, op.x, op.y, color[1], color[2], color[3], color[4] or 1, op.font)
        end
    end
end

function LastWordsTechPaper:render()
    self:clearStencilRect()
end

function LastWordsTechPaper:scroll(steps)
    self:setYScroll(self:getYScroll() - steps * 40)
end

function LastWordsTechPaper:onMouseWheel(del)
    self:scroll(del)
    return true
end

LastWordsTechCertificateWindow = ISCollapsableWindowJoypad:derive("LastWordsTechCertificateWindow")

function LastWordsTechCertificateWindow:createChildren()
    ISCollapsableWindowJoypad.createChildren(self)
    local top = self:titleBarHeight()
    self.paper = LastWordsTechPaper:new(0, top, self.width, self.height - top)
    self.paper.ops = self.ops
    self.paper:initialise()
    self.paper:instantiate()
    self:addChild(self.paper)
    if self.paperHeight > self.paper.height then
        self.paper:addScrollBars()
        self.paper:setScrollHeight(self.paperHeight)
    end
end

function LastWordsTechCertificateWindow:close()
    self:setVisible(false)
    self:removeFromUIManager()
    if getJoypadData(self.playerNum) then setJoypadFocus(self.playerNum, self.previousFocus) end
end

function LastWordsTechCertificateWindow:onJoypadDown(button)
    if button == Joypad.BButton then self:close() end
end

function LastWordsTechCertificateWindow:onJoypadDirUp()
    self.paper:scroll(-1)
end

function LastWordsTechCertificateWindow:onJoypadDirDown()
    self.paper:scroll(1)
end

function LastWordsTechCertificateWindow:open(playerNum, data)
    local ops, width, paperHeight = LastWordsTech.layOutCertificate(LastWordsTech.getCertificate(data))
    local o = ISCollapsableWindowJoypad.new(self, 0, 0, width, 200)
    local screenHeight = getPlayerScreenHeight(playerNum)
    o:setHeight(math.min(o:titleBarHeight() + paperHeight, screenHeight))
    -- Room for the scroll bar
    if o:titleBarHeight() + paperHeight > screenHeight then o:setWidth(width + 17) end
    o.title = getItemNameFromFullType(LastWordsTech.TYPE_CERTIFICATE)
    o.ops, o.paperHeight = ops, paperHeight
    o.playerNum = playerNum
    o.resizable = false
    o:initialise()
    o:addToUIManager()
    o:setX(getPlayerScreenLeft(playerNum) + math.floor((getPlayerScreenWidth(playerNum) - o.width) / 2))
    o:setY(getPlayerScreenTop(playerNum) + math.max(0, math.floor((screenHeight - o.height) / 2)))
    local joypad = getJoypadData(playerNum)
    if joypad then
        o.previousFocus = joypad.focus
        setJoypadFocus(playerNum, o)
    end
    return o
end
