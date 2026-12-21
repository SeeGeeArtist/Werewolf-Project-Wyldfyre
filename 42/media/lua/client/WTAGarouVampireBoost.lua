--[[
    WTAGarou - skill boosts for a character who turns vampire in game
    (next update, Vargur's Vampires compatibility).

    Vargur's vampire trait lists XP boosts (Fitness, Strength, Nimble), but a
    boost is only applied when the trait is chosen at character creation. A
    character who is turned later (drinking vampire blood) gets the trait
    without them. This watches the local player: when the trait is seen to
    appear, the boosts are applied once; if it is later removed, only a boost
    this file applied is taken off. A vampire seen from the first check (a
    creation-time vampire) is never touched. The state lives in the player's
    mod data, so a reload cannot apply it twice.

    Inert without Vargur's Vampires. Not tested in game.
]]

require "WTAGarouDefinitions"

WTAGarou.VampireBoost = WTAGarou.VampireBoost or {}
local VB = WTAGarou.VampireBoost

-- Pure state step so it can be tested without the game.
-- md: the player's mod data; has: current trait state. Returns "add", "remove" or nil.
function VB.step(md, has, enabled)
    if md.wtaVampSeen == nil then md.wtaVampSeen = has and true or false; return nil end
    if has and not md.wtaVampSeen then
        md.wtaVampSeen = true
        if enabled and not md.wtaVampBoost then md.wtaVampBoost = true; return "add" end
    elseif (not has) and md.wtaVampSeen then
        md.wtaVampSeen = false
        if md.wtaVampBoost then md.wtaVampBoost = false; return "remove" end
    end
    return nil
end

function VB.check(player)
    if not player or not WTAGarou.VampireTraitObject then return end
    local trait = WTAGarou.VampireTraitObject()
    if not trait then return end
    local okMd, md = pcall(function() return player:getModData() end)
    if not okMd or not md then return end
    local has = WTAGarou.HasVampireTrait(player)
    local action = VB.step(md, has, WTAGarou.Settings.VampireSkillBoost())
    if not action then return end
    if not player.modifyTraitXPBoost then return end
    local ok, err = pcall(function() player:modifyTraitXPBoost(trait, action == "remove") end)
    print("[WTAGarou][Vargur] vampire skill boosts " .. action .. (ok and "" or (" failed: " .. tostring(err))))
    if not ok then
        -- Undo the flag so the next check tries again.
        if action == "add" then md.wtaVampBoost = false; md.wtaVampSeen = false end
        if action == "remove" then md.wtaVampBoost = true; md.wtaVampSeen = true end
    end
end

local ticks = 0
local function onTick()
    ticks = ticks + 1
    if ticks < 120 then return end
    ticks = 0
    for i = 0, 3 do
        local p = getSpecificPlayer and getSpecificPlayer(i) or nil
        if p and not (p.isDead and p:isDead()) then pcall(VB.check, p) end
    end
end
if Events and Events.OnTick then Events.OnTick.Add(onTick) end
