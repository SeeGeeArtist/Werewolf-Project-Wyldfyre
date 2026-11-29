--[[
    WTAGarou - Skill names for the level-up halo (Next update)

    The game reads a skill's display name once, very early, while it loads
    perks.txt. Mod translation files are not in yet at that point, so the
    Werewolf and Resolve skills got stuck with their raw keys (the Nov 28 log:
    'Missing translation "IGUI_perks_WTAGarou_Resolve"'). The skills panel looks
    the text up again when it draws, so it said "Resolve"; the level-up halo
    uses the stored name, so it showed the key.

    Fix: once translations are loaded, ask the game to read every skill name
    again (vanilla PerkFactory.initTranslations, the same call the game makes
    when the language changes). Nothing else about the skills changes.
]]

WTAGarou = WTAGarou or {}
WTAGarou.PerkNames = WTAGarou.PerkNames or {}
local PN = WTAGarou.PerkNames

PN.IDS = { "WTAGarou_Garou", "WTAGarou_Resolve" }

-- Name the game has stored for one of our skills, or nil.
function PN.nameOf(id)
    local name
    pcall(function()
        local perk = Perks and Perks[id]
        if perk and perk.getName then name = perk:getName() end
    end)
    return name
end

-- True when a stored name is still a raw key.
function PN.isRaw(name)
    return name == nil or tostring(name):find("IGUI_", 1, true) ~= nil or tostring(name):find("WTAGarou_", 1, true) ~= nil
end

function PN.fix(reason)
    local before = PN.nameOf("WTAGarou_Resolve")
    local ok, err = pcall(function()
        if PerkFactory and PerkFactory.initTranslations then PerkFactory.initTranslations() end
    end)
    local after = PN.nameOf("WTAGarou_Resolve")
    print("[WTAGarou][Perks] skill names re-read (" .. tostring(reason) .. "): Resolve "
        .. tostring(before) .. " -> " .. tostring(after) .. (ok and "" or (" failed: " .. tostring(err))))
    return ok and not PN.isRaw(after)
end

if Events then
    if Events.OnGameBoot then Events.OnGameBoot.Add(function() PN.fix("boot") end) end
    if Events.OnGameStart then Events.OnGameStart.Add(function() PN.fix("game start") end) end
    if Events.OnServerStarted then Events.OnServerStarted.Add(function() PN.fix("server start") end) end
end

return PN
