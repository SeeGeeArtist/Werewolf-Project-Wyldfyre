--[[
    WTAGarou - Werewolf Trophy Necklace (Next update, not tested in game)

    The necklace (WTAGarou.TrophyNecklace, scripts/wtagarou_trophy_items.txt) is a worn container that
    only takes werewolf trophies: the three ears and the three fangs. The item script names this
    function in AcceptItemFunction, and the engine calls it with (container, item) before an item
    is allowed in. It lives in shared/ so a client has it as well as the server.

    The vanilla table AcceptItemFunction is created by the game's own lua/server/Items/AcceptItemFunction.lua.
    This file adds to it without replacing it, and adds the function again on game boot and game
    start in case the game's file ran after this one and started a fresh table.
]]

WTAGarou = WTAGarou or {}
WTAGarou.Trophy = WTAGarou.Trophy or {}
local T = WTAGarou.Trophy

-- Full item types the necklace takes.
T.ACCEPTED = {
    ["WTAGarou.LupusEar"] = true, ["WTAGarou.HispoEar"] = true, ["WTAGarou.CrinosEar"] = true,
    ["WTAGarou.LupusFang"] = true, ["WTAGarou.HispoFang"] = true, ["WTAGarou.CrinosFang"] = true,
}

function T.Accepts(item)
    if not item then return false end
    local ok, ft = pcall(function() return item:getFullType() end)
    return ok and T.ACCEPTED[ft] == true
end

local function install()
    AcceptItemFunction = AcceptItemFunction or {}
    AcceptItemFunction.WTAGarouTrophy = function(container, item)
        return T.Accepts(item)
    end
end

install()
if Events then
    if Events.OnGameBoot then Events.OnGameBoot.Add(install) end
    if Events.OnGameStart then Events.OnGameStart.Add(install) end
end
