-- Savage Pack Manager panel (feature/savage-werewolf). Admin, GM and single
-- player. Every button runs a "/savage ..." command, so the panel, chat and
-- console all do exactly the same thing.
require "ISUI/ISCollapsableWindow"
require "ISUI/ISButton"
require "WTAGarouSavageAdmin"

local S = WTAGarou.Savage
local A = S.Admin
A.Panel = A.Panel or {}
local Panel = A.Panel
local LAYOUT_KEY = "WTAGarouSavagePanelLayout"
WTAGarouSavageWindow = ISCollapsableWindow:derive("WTAGarouSavageWindow")

Panel.counts = Panel.counts or { Lupus = 0, Hispo = 0, Crinos = 0 }
Panel.size = Panel.size or 0   -- 0 = not used

-- The pack the panel is set to make, as a ParsePackSpec-style table. Empty
-- means "roll it the natural way".
function Panel.spec()
    local pack = {}
    for _, id in ipairs(S.ORDER) do
        for _ = 1, Panel.counts[id] or 0 do pack[#pack + 1] = id end
    end
    if #pack > 0 then return { pack = pack } end
    if (Panel.size or 0) > 0 then return { size = Panel.size } end
    return {}
end

function Panel.specText()
    local spec = Panel.spec()
    if spec.pack then return S.PackText(spec.pack) end
    if spec.size then return "random pack of " .. spec.size end
    return "random (rolled like a natural pack)"
end

-- Words for the command line.
function Panel.specWords()
    local spec = Panel.spec()
    if spec.pack then
        local words = {}
        for _, id in ipairs(S.ORDER) do
            if (Panel.counts[id] or 0) > 0 then words[#words + 1] = Panel.counts[id] .. " " .. string.lower(id) end
        end
        return table.concat(words, " ")
    end
    if spec.size then return tostring(spec.size) end
    return ""
end

function Panel.notify(text)
    if Panel.instance then Panel.instance:setOutput(text) end
end

local function measure(text) return getTextManager():MeasureStringX(UIFont.Small, text) end

function Panel.wrap(text, width)
    local lines, line = {}, ""
    for paragraph in (tostring(text) .. "\n"):gmatch("(.-)\n") do
        for word in paragraph:gmatch("%S+") do
            local joined = line == "" and word or line .. " " .. word
            if line ~= "" and measure(joined) > width then lines[#lines + 1], line = line, word else line = joined end
        end
        lines[#lines + 1], line = line, ""
    end
    return lines
end

function WTAGarouSavageWindow:new(x, y)
    local fontHeight = getTextManager():getFontHeight(UIFont.Small)
    local width = math.max(380, measure("Spawn now near me") * 2 + 80)
    local o = ISCollapsableWindow.new(self, x, y, width, 400)
    o.lineHeight, o.buttonHeight = fontHeight + 4, math.max(24, fontHeight + 8)
    o.resizable = false
    o.backgroundColor = { r = 0.04, g = 0.04, b = 0.05, a = 0.95 }
    o.borderColor = { r = 0.4, g = 0.4, b = 0.4, a = 1 }
    o:setTitle("Savage Pack Manager")
    o.labels, o.buttons = {}, {}
    o.outputLines, o.outputOffset = {}, 0
    return o
end

function WTAGarouSavageWindow:button(text, column, columns, y, command)
    local width = (self.width - 24 - (columns - 1) * 4) / columns
    local b = ISButton:new(12 + (column - 1) * (width + 4), y, width, self.buttonHeight, text, self, WTAGarouSavageWindow.onButton)
    b.panelCommand = command
    b:initialise()
    self:addChild(b)
    self.buttons[#self.buttons + 1] = b
end

function WTAGarouSavageWindow:createChildren()
    ISCollapsableWindow.createChildren(self)
    local y = self:titleBarHeight() + 8
    self.summaryY = y
    y = y + self.lineHeight * 2 + 6
    local function label(text) self.labels[#self.labels + 1] = { text = text, y = y }; y = y + self.lineHeight end
    local function row(items)
        for i, item in ipairs(items) do self:button(item[1], i, #items, y, item[2]) end
        y = y + self.buttonHeight + 6
    end
    label("What to make (all zero = rolled like a natural pack)")
    row({ { "Wolf +1", "@add Lupus 1" }, { "Near-Wolf +1", "@add Hispo 1" }, { "Berserker +1", "@add Crinos 1" } })
    row({ { "Wolf -1", "@add Lupus -1" }, { "Near-Wolf -1", "@add Hispo -1" }, { "Berserker -1", "@add Crinos -1" } })
    row({ { "Random size +1", "@size 1" }, { "Random size -1", "@size -1" }, { "Reset", "@reset" } })
    label("Where: on you. For a chosen tile, right-click the ground.")
    row({ { "Spawn now near me", "@spawn" }, { "Howl + countdown at me", "@countdown" } })
    label("Manage")
    row({ { "Cancel countdowns", "cancel" }, { "Remove all savages", "clear" }, { "Status", "list" } })
    self.outputLabelY = y
    self.outputY = y + self.lineHeight
    self.outputRows = 6
    self:setHeight(self.outputY + self.outputRows * self.lineHeight + 12)
    self:setOutput("Ready. Spawned savages start hunting at once. A countdown howls to everyone within " .. S.HOWL_RADIUS .. " tiles first.")
end

function WTAGarouSavageWindow:setOutput(text)
    self.outputLines = Panel.wrap(text, self.width - 32)
    self.outputOffset = 0
end

function WTAGarouSavageWindow:onButton(button)
    local command = button.panelCommand
    local words = {}
    for w in command:gmatch("%S+") do words[#words + 1] = w end
    local c = Panel.counts
    if words[1] == "@add" then
        local id, d = words[2], tonumber(words[3])
        c[id] = math.max(0, math.min(S.ADMIN_MAX_PACK, (c[id] or 0) + d))
    elseif words[1] == "@size" then
        Panel.size = math.max(0, math.min(S.ADMIN_MAX_PACK, (Panel.size or 0) + tonumber(words[2])))
    elseif words[1] == "@reset" then
        c.Lupus, c.Hispo, c.Crinos, Panel.size = 0, 0, 0, 0
    elseif words[1] == "@spawn" then
        A.handle("spawn " .. Panel.specWords())
    elseif words[1] == "@countdown" then
        local p = getPlayer()
        A.handle(string.format("countdown at %d %d %s", math.floor(p:getX()), math.floor(p:getY()), Panel.specWords()))
    else
        A.handle(command)
    end
end

function WTAGarouSavageWindow:onMouseWheel(delta)
    local maximum = math.max(0, #self.outputLines - self.outputRows)
    self.outputOffset = math.max(0, math.min(maximum, self.outputOffset + delta))
    return true
end

function WTAGarouSavageWindow:saveLayout()
    local player = getPlayer()
    if player then player:getModData()[LAYOUT_KEY] = { x = self:getX(), y = self:getY() } end
end

function WTAGarouSavageWindow:clampPosition()
    local core = getCore()
    self:setX(math.max(0, math.min(self:getX(), core:getScreenWidth() - self.width)))
    self:setY(math.max(0, math.min(self:getY(), core:getScreenHeight() - self.height)))
end

function WTAGarouSavageWindow:prerender()
    self:clampPosition()
    ISCollapsableWindow.prerender(self)
    local player = getPlayer()
    if not player or player:isDead() then self:close(); return end
    local allowed = A.allowed(player)
    for _, b in ipairs(self.buttons) do b.enable = allowed end
    if self.isCollapsed then return end
    self:drawText("Pack: " .. Panel.specText(), 12, self.summaryY, 0.85, 0.9, 1, 1, UIFont.Small)
    self:drawText(allowed and "Savages in the world: " .. (function() local n = 0 for _ in pairs(S.Registry) do n = n + 1 end return n end)()
        or "Admins and game managers only.", 12, self.summaryY + self.lineHeight, 0.85, 0.9, 1, 1, UIFont.Small)
    for _, label in ipairs(self.labels) do
        self:drawText(label.text, 12, label.y, 0.85, 0.85, 0.85, 1, UIFont.Small)
    end
    self:drawText("Latest result (mouse wheel scrolls)", 12, self.outputLabelY, 0.75, 0.75, 0.75, 1, UIFont.Small)
    self:drawRect(12, self.outputY, self.width - 24, self.outputRows * self.lineHeight, 0.5, 0, 0, 0)
    for i = 1, self.outputRows do
        self:drawText(self.outputLines[self.outputOffset + i] or "", 16, self.outputY + (i - 1) * self.lineHeight, 0.8, 1, 0.8, 1, UIFont.Small)
    end
end

function WTAGarouSavageWindow:close()
    self:saveLayout()
    ISCollapsableWindow.close(self)
    self:removeFromUIManager()
    Panel.instance = nil
end

function Panel.open()
    local player = getPlayer()
    if not A.allowed(player) then return end
    if Panel.instance then return Panel.instance end
    local saved = player:getModData()[LAYOUT_KEY]
    local x = type(saved) == "table" and tonumber(saved.x)
    local y = type(saved) == "table" and tonumber(saved.y)
    local ui = WTAGarouSavageWindow:new(x or 0, y or 40)
    ui:initialise()
    if not x then ui:setX(60) end
    ui:clampPosition()
    ui:addToUIManager()
    Panel.instance = ui
    return ui
end

function Panel.toggle()
    if Panel.instance then Panel.instance:close() else Panel.open() end
end
