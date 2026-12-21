--[[
    WTAGarou - Savage Pack Manager commands (client, feature/savage-werewolf)

    For admins, game managers and single player. The server checks the role
    again for every command, so this file only decides what to show.

    Ways in (all the same commands):
      chat (multiplayer)     /savage spawn 2 wolf 1 berserker
      Lua console            savage("spawn 2 wolf 1 berserker")
                             (the console's /garou shortcut does not know /savage)
      right-click the ground Spawn Savage Pack > ...
      panel                  /savage panel, or the button at the bottom of the
                             Werewolf Cheats panel

    Commands:
      savage panel                      open / close the Savage Pack Manager
      savage countdown [in S] [at X Y] [pack]
                                        start the howl and countdown. Target is
                                        the tile (X Y) or you.
      savage spawn [at X Y] [pack]      create the pack now, already hunting
      savage cancel                     stop every running countdown
      savage clear                      remove every savage (nothing remembered)
      savage list                       packs and countdowns that exist
      savage help

    pack = what to make. "2 wolf 1 berserker", "wolf wolf hispo", or a lone
    number ("5") for a random pack of that size. Nothing = rolled like a
    natural pack. Kinds: wolf (Lupus), hispo / nearwolf (Near-Wolf), crinos /
    berserker. At most S.ADMIN_MAX_PACK in one command.
]]

WTAGarou = WTAGarou or {}
require "WTAGarouAccess"
require "WTAGarouSavage"

local S = WTAGarou.Savage
S.Admin = S.Admin or {}
local A = S.Admin

A.HELP = {
    "/savage panel                      open the Savage Pack Manager",
    "/savage countdown [in S] [at X Y] [pack]   start the howl and countdown",
    "/savage spawn [at X Y] [pack]      spawn now, already hunting",
    "/savage cancel                     cancel running countdowns",
    "/savage clear                      remove every savage",
    "/savage list                       what exists right now",
    "pack: \"2 wolf 1 berserker\", \"wolf hispo\", or just \"5\" (random pack of 5). Empty = rolled like a natural pack.",
    "kinds: wolf, hispo (near-wolf), crinos (berserker). Console: savage(\"spawn 2 wolf\")",
}

local function say(text)
    for line in (tostring(text) .. "\n"):gmatch("(.-)\n") do
        if line ~= "" then
            if WTAGarou.Debug and WTAGarou.Debug.say then WTAGarou.Debug.say(line) else print("[WTAGarou] " .. line) end
        end
    end
    if A.Panel and A.Panel.notify then A.Panel.notify(text) end
end
A.say = say

local function localPlayer()
    return getPlayer and getPlayer() or nil
end

-- May this player use the tools?
function A.allowed(player)
    if not player then return false end
    return WTAGarou.Access and WTAGarou.Access.privileged and WTAGarou.Access.privileged(player) or false
end

-- Should the right-click menu show the entry? Same rule as the Werewolf
-- Cheats panel in single player: nothing cheat-like in the menu unless the
-- game runs with -debug. In multiplayer every elevated role sees it.
function A.menuVisible(player)
    if not A.allowed(player) then return false end
    if isClient and isClient() then return true end
    local ok, dbg = pcall(function() return getDebug and getDebug() end)
    return ok and dbg == true
end

-- Words to a request, or nil and a message.
--   { pos = {x=, y=}, seconds = n, spec = <ParsePackSpec result> }
function A.parse(words)
    local req = { spec = {} }
    local rest, i = {}, 1
    while i <= #words do
        local w = string.lower(words[i])
        if w == "at" then
            local x, y = tonumber(words[i + 1]), tonumber(words[i + 2])
            if not (x and y) then return nil, "\"at\" needs two numbers: at <x> <y>" end
            req.pos = { x = x, y = y }
            i = i + 3
        elseif w == "in" or w == "after" then
            local n = tonumber(words[i + 1])
            if not n then return nil, "\"in\" needs a number of seconds" end
            req.seconds = n
            i = i + 2
        else
            rest[#rest + 1] = words[i]
            i = i + 1
        end
    end
    local ok, spec = S.ParsePackSpec(rest)
    if not ok then return nil, spec end
    req.spec = spec
    return req
end

local function args(req)
    local a = {}
    if req.pos then
        a.x, a.y = req.pos.x, req.pos.y
        if req.pos.z then a.z = req.pos.z end
    end
    if req.seconds then a.seconds = req.seconds end
    if req.spec.pack then a.pack = req.spec.pack end
    if req.spec.size then a.size = req.spec.size end
    return a
end

-- Run one line (what comes after "savage" / "/savage"). Returns true.
function A.handle(line)
    local words = {}
    for w in string.gmatch(tostring(line or ""), "%S+") do words[#words + 1] = w end
    local sub = string.lower(words[1] or "help")
    table.remove(words, 1)
    local player = localPlayer()

    if sub == "help" or sub == "?" then
        for _, l in ipairs(A.HELP) do say(l) end
        return true
    end
    if not A.allowed(player) then
        say("The savage pack tools are for admins and game managers.")
        return true
    end
    if sub == "panel" or sub == "manager" then
        require "WTAGarouSavagePanel"
        A.Panel.toggle()
        return true
    end
    if sub == "countdown" or sub == "spawn" then
        local req, err = A.parse(words)
        if not req then say(err); return true end
        S.ToServer(player, sub == "spawn" and "AdminSpawn" or "AdminCountdown", args(req))
        return true
    end
    if sub == "cancel" then S.ToServer(player, "AdminCancel", {}); return true end
    if sub == "clear" then S.ToServer(player, "AdminClear", {}); return true end
    if sub == "list" or sub == "status" then S.ToServer(player, "AdminList", {}); return true end
    say("unknown savage command: " .. sub .. " (try /savage help)")
    return true
end
A.command = A.handle

-- Direct calls for the menu and panel: x,y,z is the tile, pack the parsed spec.
function A.spawnAt(player, x, y, z, spec)
    local req = { spec = spec or {}, pos = { x = x, y = y, z = z } }
    S.ToServer(player, "AdminSpawn", args(req))
end
function A.countdownAt(player, x, y, z, spec, seconds)
    local req = { spec = spec or {}, pos = { x = x, y = y, z = z }, seconds = seconds }
    S.ToServer(player, "AdminCountdown", args(req))
end

-- The server's answer.
function A.onReply(a)
    if a and a.text then say(a.text) end
end

-- Lua console.
function savage(line) return A.handle(line) end
WTAGarou.savage = savage

-- ---------------------------------------------------------------------------
-- Right-click the ground: Spawn Savage Pack
-- ---------------------------------------------------------------------------
A.MENU_LABEL = "Spawn Savage Pack"

-- The tile under the mouse: convert the mouse position on the player's
-- floor. When that is not available, the tile of the first clicked object.
function A.clickedTile(player, worldObjects)
    local x, y
    pcall(function()
        if ISCoordConversion and getMouseXScaled then
            x, y = ISCoordConversion.ToWorld(getMouseXScaled(), getMouseYScaled(), player:getZ())
        end
    end)
    local z = math.floor(player:getZ())
    if x and y then return math.floor(x), math.floor(y), z end
    local sq
    pcall(function() sq = worldObjects and worldObjects[1] and worldObjects[1]:getSquare() end)
    if sq then return sq:getX(), sq:getY(), sq:getZ() end
    return nil
end

local function currentSpec()
    local P = A.Panel
    if P and P.spec then return P.spec() end
    return {}
end

function A.fillMenu(playerNum, context, worldObjects, test)
    if test then return end
    local player = getSpecificPlayer(playerNum)
    if not A.menuVisible(player) then return end
    local x, y, z = A.clickedTile(player, worldObjects)
    if not x then return end
    local sub = ISContextMenu:getNew(context)
    local top = context:addOption(A.MENU_LABEL, nil, nil)
    context:addSubMenu(top, sub)
    local spec = currentSpec()
    local what = spec.pack and S.PackText(spec.pack) or (spec.size and ("random pack of " .. spec.size)) or "random pack"
    sub:addOption("Start howl and countdown here (" .. what .. ")", player, function() A.countdownAt(player, x, y, z, spec) end)
    sub:addOption("Spawn here now (" .. what .. ")", player, function() A.spawnAt(player, x, y, z, spec) end)
    sub:addOption("Spawn one Wolf here now", player, function() A.spawnAt(player, x, y, z, { pack = { "Lupus" } }) end)
    sub:addOption("Spawn one Near-Wolf here now", player, function() A.spawnAt(player, x, y, z, { pack = { "Hispo" } }) end)
    sub:addOption("Spawn one Berserker here now", player, function() A.spawnAt(player, x, y, z, { pack = { "Crinos" } }) end)
    sub:addOption("Open the Savage Pack Manager", nil, function() A.handle("panel") end)
end

if Events and Events.OnFillWorldObjectContextMenu then
    Events.OnFillWorldObjectContextMenu.Add(A.fillMenu)
end
