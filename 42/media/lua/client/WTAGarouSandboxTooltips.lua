--[[
    WTAGarou - word wrap for the mod's sandbox tooltips (next update)

    Vanilla draws a sandbox tooltip with a 300 px wrap, EXCEPT when the text
    contains a line break: then the wrap is turned off (1000 px). Number
    settings get a second line for their minimum and maximum, so their tooltips
    stretched across the screen while the checkbox ones wrapped.

    This replaces the line breaks of WTAGarou settings with the rich text
    line tag, so every line wraps at the normal width. Only settings whose name
    starts with "WTAGarou." are touched. Both sandbox screens are covered: the
    new game / host screen (SandboxOptionsScreen) and the admin panel
    (ISServerSandboxOptionsUI). Nothing else changes: values, layout, the
    tooltip text itself.
]]
WTAGarou = WTAGarou or {}
WTAGarou.SandboxTooltips = WTAGarou.SandboxTooltips or {}
local ST = WTAGarou.SandboxTooltips

ST.PREFIX = "WTAGarou."
ST.BREAK  = " <LINE> "

-- Pure: one tooltip string. Returns the new text and whether it changed.
function ST.wrapText(text)
    if type(text) ~= "string" or not text:find("[\r\n]") then return text, false end
    local out = text:gsub("[ \t]*\r?\n[ \t]*", ST.BREAK)
    return out, out ~= text
end

-- A control keeps its tooltip as a string, or as { defaultTooltip = string }.
local function fixHolder(holder)
    if type(holder) ~= "table" then return 0 end
    local n = 0
    local t = holder.tooltip
    if type(t) == "string" then
        local s, changed = ST.wrapText(t)
        if changed then holder.tooltip = s; n = n + 1 end
    elseif type(t) == "table" and type(t.defaultTooltip) == "string" then
        local s, changed = ST.wrapText(t.defaultTooltip)
        if changed then t.defaultTooltip = s; n = n + 1 end
    end
    return n
end

local function isOurs(name)
    return type(name) == "string" and name:sub(1, #ST.PREFIX) == ST.PREFIX
end

-- Pure-ish: walks one built panel. Returns how many tooltips were changed.
function ST.fixPanel(panel)
    if type(panel) ~= "table" or type(panel.settingNames) ~= "table" then return 0 end
    local n = 0
    for _, name in ipairs(panel.settingNames) do
        if isOurs(name) then
            local control = panel.controls and panel.controls[name]
            local label = panel.labels and panel.labels[name]
            n = n + fixHolder(label) + fixHolder(control)
            if control then n = n + fixHolder(control.entry) + fixHolder(control.combo) end
        end
    end
    return n
end

local function wrapBuilder(class, className)
    if type(class) ~= "table" or type(class.createPanel) ~= "function" then return false end
    if class.createPanel == ST["orig_" .. className] then return true end
    local original = class.createPanel
    ST["orig_" .. className] = original
    class.createPanel = function(self, ...)
        local panel = original(self, ...)
        local ok, n = pcall(ST.fixPanel, panel)
        if ok and n > 0 then ST.wrapped = (ST.wrapped or 0) + n end
        if not ok then print("[WTAGarou][SandboxTooltips] " .. className .. ": " .. tostring(n)) end
        return panel
    end
    return true
end

function ST.install()
    local a = wrapBuilder(rawget(_G, "SandboxOptionsScreen"), "SandboxOptionsScreen")
    local b = wrapBuilder(rawget(_G, "ISServerSandboxOptionsUI"), "ISServerSandboxOptionsUI")
    return a, b
end

ST.install()
-- Both vanilla files load before mods; the events are only a safety net.
if Events then
    if Events.OnGameBoot then Events.OnGameBoot.Add(ST.install) end
    if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(ST.install) end
    if Events.OnGameStart then Events.OnGameStart.Add(ST.install) end
end

return ST
