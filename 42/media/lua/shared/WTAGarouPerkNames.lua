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

-- Dec 15: the raw-key halo (+1 IGUI_perks_WTAGarou_Resolve) comes from the server's level-up. The server
-- process may not have the mod translations when it stores the name, so getText gives the raw key
-- back and the repair above gave up. These plain names are the fallback for that case only.
PN.FALLBACK = { WTAGarou_Garou = "Werewolf", WTAGarou_Resolve = "Resolve" }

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
    if PN.isRaw(after) then
        for _, id in ipairs(PN.IDS) do
            pcall(function()
                local perk = Perks and Perks[id]
                if perk and perk.setName and PN.isRaw(PN.nameOf(id)) then perk:setName(PN.FALLBACK[id]) end
            end)
        end
        after = PN.nameOf("WTAGarou_Resolve")
    end
    print("[WTAGarou][Perks] skill names re-read (" .. tostring(reason) .. "): Resolve "
        .. tostring(before) .. " -> " .. tostring(after) .. (ok and "" or (" failed: " .. tostring(err))))
    return ok and not PN.isRaw(after)
end

-- Dec 2 night: the level-up halo ("+1 <name>") reads the stored skill name at the moment the XP
-- lands, so check it right before every Resolve XP award (see WTAGarouResolve.lua addXpTo) and
-- repair it if it is not the translated name. Cheap: two string reads when it is already right.
local lastEnsure
function PN.ensure(id)
    id = id or "WTAGarou_Resolve"
    local expected
    pcall(function() expected = getText("IGUI_perks_" .. id) end)
    if expected == nil or PN.isRaw(expected) then
        -- translations not loaded in this process (seen on the host's server): use the plain name
        expected = PN.FALLBACK[id]
        if expected == nil then return false end
    end
    local name = PN.nameOf(id)
    if name == expected then return true end
    pcall(function()
        local perk = Perks and Perks[id]
        if perk and perk.setName then perk:setName(expected) end
    end)
    if PN.nameOf(id) ~= expected then
        pcall(function() if PerkFactory and PerkFactory.initTranslations then PerkFactory.initTranslations() end end)
    end
    local after = PN.nameOf(id)
    local note = tostring(name) .. " -> " .. tostring(after)
    if lastEnsure ~= note then
        lastEnsure = note
        print("[WTAGarou][Perks] fixed the stored name of " .. id .. " before an XP award: " .. note)
    end
    return after == expected
end

if Events and Events.LevelPerk then
    -- Log only: what the game stored for our skills when one levelled up.
    Events.LevelPerk.Add(function(owner, perk, level)
        pcall(function()
            local text = tostring(perk)
            if text:find("WTAGarou", 1, true) or text:find("Resolve", 1, true) then
                print("[WTAGarou][Perks] level-up " .. text .. " -> " .. tostring(level) .. "; stored name \"" .. tostring(perk.getName and perk:getName()) .. "\"")
            end
        end)
    end)
end

if Events then
    if Events.OnGameBoot then Events.OnGameBoot.Add(function() PN.fix("boot") end) end
    if Events.OnGameStart then Events.OnGameStart.Add(function() PN.fix("game start") end) end
    if Events.OnServerStarted then Events.OnServerStarted.Add(function() PN.fix("server start") end) end
end

return PN
