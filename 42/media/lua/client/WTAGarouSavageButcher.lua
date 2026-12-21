--[[
    WTAGarou - Savage Werewolf: butchering a corpse (feature/savage-werewolf)

    A savage has no inventory and no clothes. Its corpse is butchered and gives
    meat, a hide, an ear and a fang (S.BUTCHER). A Homid player needs a
    knife (S.NeedsKnife); Glabro, Crinos, Hispo and Lupus cut with claws and teeth
    and need none (next update). "Take ear" and "Take fang" take those trophies on their own first.
    Right-click the corpse. The timed action walks the player next to it, plays a loot
    animation, then asks the server (command "Butcher") to do the work. The
    server checks the corpse, the knife (when the form needs one) and the distance before it hands out
    anything and removes the body.

    Vanilla butchering only works on animals (IsoAnimal), so this is our own
    action. Not tested in game.
]]

require "TimedActions/ISBaseTimedAction"
require "WTAGarouSavage"

local S = WTAGarou.Savage
S.Client = S.Client or {}
local C = S.Client
C.corpses = C.corpses or {}      -- { x, y, z, variant } from the server's "Corpse" command

local NEAR = 1.6

local function corpseEntry(x, y, z)
    for i, c in ipairs(C.corpses) do
        if math.floor(c.z or 0) == math.floor(z or 0)
            and math.sqrt((c.x - x) ^ 2 + (c.y - y) ^ 2) <= NEAR then return c, i end
    end
    return nil
end
C.corpseEntry = corpseEntry

-- The savage variant of a corpse, or nil when it is some other body.
function C.savageVariant(body)
    local variant, tagged
    pcall(function()
        local md = body:getModData()
        if md and md.wtaSavage == true and md.wtaButchered ~= true then
            tagged, variant = true, md.wtaVariant
        end
    end)
    if not (tagged and S.VARIANTS[variant]) then
        local ok, x, y, z = pcall(function() return body:getX(), body:getY(), body:getZ() end)
        local e = ok and corpseEntry(x, y, z) or nil
        if e then variant = e.variant end
    end
    return S.VARIANTS[variant] and variant or nil
end

-- Next update: has this corpse's ear been taken already? Single player reads the
-- corpse's own mod data; multiplayer uses the server's list.
function C.earTaken(body)
    local gone = false
    pcall(function()
        local md = body:getModData()
        if md and md.wtaEarTaken == true then gone = true end
    end)
    if gone then return true end
    local ok, x, y, z = pcall(function() return body:getX(), body:getY(), body:getZ() end)
    local e = ok and corpseEntry(x, y, z) or nil
    return e ~= nil and e.earTaken == true
end

-- Next update: the same for the fang.
function C.fangTaken(body)
    local gone = false
    pcall(function()
        local md = body:getModData()
        if md and md.wtaFangTaken == true then gone = true end
    end)
    if gone then return true end
    local ok, x, y, z = pcall(function() return body:getX(), body:getY(), body:getZ() end)
    local e = ok and corpseEntry(x, y, z) or nil
    return e ~= nil and e.fangTaken == true
end

-- ---------------------------------------------------------------------------
-- Timed action
-- ---------------------------------------------------------------------------
WTAGarouButcherAction = ISBaseTimedAction:derive("WTAGarouButcherAction")

function WTAGarouButcherAction:isValid()
    return self.body ~= nil and self.body:getSquare() ~= nil
end

function WTAGarouButcherAction:waitToStart()
    pcall(function() self.character:faceThisObject(self.body) end)
    local ok, turning = pcall(function() return self.character:shouldBeTurning() end)
    return ok and turning
end

function WTAGarouButcherAction:update()
    pcall(function() self.character:faceThisObject(self.body) end)
    pcall(function() self.character:setMetabolicTarget(Metabolics.HeavyWork) end)
end

-- Next update: Hispo and Lupus put their head down (Wolf_eat) while they butcher or
-- take an ear or fang. The node WTAGarouFeed plays a vanilla eating clip whose name
-- WolfRuntime maps to Wolf_eat. Every other form keeps the Loot node.
local function feedNodeFor(character)
    local ok, quad = pcall(function()
        return WTAGarou.Slots and WTAGarou.Slots.isQuadruped
            and WTAGarou.Slots.isQuadruped(character) == true
    end)
    return (ok and quad) and "WTAGarouFeed" or "Loot"
end
S.feedNodeFor = feedNodeFor

function WTAGarouButcherAction:start()
    pcall(function() self:setActionAnim(feedNodeFor(self.character)) end)
    pcall(function() self.character:SetVariable("LootPosition", "Low") end)
    pcall(function() self:setOverrideHandModels(nil, nil) end)
end

function WTAGarouButcherAction:stop()
    ISBaseTimedAction.stop(self)
end

function WTAGarouButcherAction:perform()
    print(string.format("[WTAGarou][Savage] %s finished; asking the server at %.1f,%.1f", tostring(self.command), self.bx or 0, self.by or 0))
    S.ToServer(self.character, self.command, { x = self.bx, y = self.by, z = self.bz })
    ISBaseTimedAction.perform(self)
end

-- `command` is "Butcher" (the default), "TakeEar" or "TakeFang" (Next update).
function WTAGarouButcherAction:new(character, body, variant, command)
    local o = ISBaseTimedAction.new(self, character)
    o.body = body
    o.bx, o.by, o.bz = body:getX(), body:getY(), body:getZ()
    o.stopOnWalk, o.stopOnRun = true, true
    o.command = command or "Butcher"
    local def = S.BUTCHER[variant] or S.BUTCHER.Lupus
    local seconds = def.seconds
    if o.command == "TakeEar" then seconds = S.TAKE_EAR_SECONDS
    elseif o.command == "TakeFang" then seconds = S.TAKE_FANG_SECONDS end
    o.maxTime = seconds * 20        -- placeholder pace
    return o
end

-- ---------------------------------------------------------------------------
-- Context menu
-- ---------------------------------------------------------------------------
local function addTip(option, text)
    pcall(function()
        local tip = ISWorldObjectContextMenu.addToolTip()
        tip.description = text
        option.toolTip = tip
    end)
end

-- Next update: a corpse is not in the worldObjects list of the right-click menu in
-- Build 42. The game picks the corpse under the mouse separately and keeps it in
-- ISWorldObjectContextMenu.fetchVars.body before the menu event fires. So the
-- bodies come from: that picked body, anything in worldObjects, and, when none of
-- those is a savage, the savage corpses on the clicked square and the squares
-- next to it (the game's own "Grab corpse" list does the same).
local function isBody(o)
    local ok, yes = pcall(instanceof, o, "IsoDeadBody")
    return ok and yes
end

local function bodiesOnSquare(sq, add)
    if not sq then return end
    pcall(function()
        local list = sq:getStaticMovingObjects()
        for i = 0, list:size() - 1 do
            local o = list:get(i)
            if isBody(o) then add(o) end
        end
    end)
end

local menuLogLeft = 12
function C.menuBodies(worldObjects)
    local out, seen = {}, {}
    local function add(o)
        if o and not seen[o] and isBody(o) then seen[o] = true; out[#out + 1] = o end
    end
    local picked
    pcall(function()
        local fetch = ISWorldObjectContextMenu and ISWorldObjectContextMenu.fetchVars
        picked = fetch and fetch.body
    end)
    if not picked and IsoObjectPicker and IsoObjectPicker.Instance and getMouseX then
        pcall(function() picked = IsoObjectPicker.Instance:PickCorpse(getMouseX(), getMouseY()) end)
    end
    add(picked)
    for _, o in ipairs(worldObjects or {}) do add(o) end
    local anySavage = false
    for _, o in ipairs(out) do if C.savageVariant(o) then anySavage = true end end
    if not anySavage then
        local sq
        pcall(function()
            if picked then sq = picked:getSquare() end
            if not sq and worldObjects and worldObjects[1] then sq = worldObjects[1]:getSquare() end
        end)
        if sq then
            bodiesOnSquare(sq, add)
            for d = 0, 7 do
                local adj
                pcall(function() adj = sq:getAdjacentSquare(IsoDirections.fromIndex(d)) end)
                bodiesOnSquare(adj, add)
            end
        end
    end
    if menuLogLeft > 0 and #out > 0 then
        menuLogLeft = menuLogLeft - 1
        local parts = {}
        for _, o in ipairs(out) do
            local ok, x, y = pcall(function() return o:getX(), o:getY() end)
            parts[#parts + 1] = string.format("%s variant=%s", ok and string.format("%.1f,%.1f", x, y) or "?", tostring(C.savageVariant(o)))
        end
        print("[WTAGarou][Savage] butcher menu saw " .. #out .. " corpse(s): " .. table.concat(parts, "; ") .. (picked and " (game picked one)" or ""))
    end
    return out
end

function C.fillMenu(playerNum, context, worldObjects, test)
    if S.Opt("Butcherable") == false then return end
    local player = getSpecificPlayer(playerNum)
    if not player then return end
    for _, o in ipairs(C.menuBodies(worldObjects)) do
        local variant = C.savageVariant(o)
        if variant then
            if test then return true end
            -- Next update: both entries use the form name, the one on the ear item
            -- (Take Crinos Ear / Butcher Crinos), so the three forms read alike.
            local label = S.EAR_NAMES[variant] and S.EAR_NAMES[variant]:gsub(" Ear$", "") or variant
            -- Next update: the other forms cut with claws and teeth, no knife needed.
            local knife = (not S.NeedsKnife(player)) or S.FindKnife(player:getInventory())
            local earGone = C.earTaken(o)
            local fangGone = C.fangTaken(o)
            local function go(command)
                return function()
                    if S.NeedsKnife(player) and not S.FindKnife(player:getInventory()) then return end
                    local sq = o:getSquare()
                    if sq and luautils.walkAdj(player, sq) then
                        ISTimedActionQueue.add(WTAGarouButcherAction:new(player, o, variant, command))
                    end
                end
            end
            -- Next update: take the ear on its own. One ear a corpse; the option goes
            -- away once it is taken. The body stays butcherable.
            if not earGone then
                local earName = S.EAR_NAMES[variant] or "Ear"
                local earOpt = context:addOption("Take " .. earName, worldObjects, go("TakeEar"))
                if not knife then
                    earOpt.notAvailable = true
                    addTip(earOpt, "You need a sharp knife to cut off the ear. A corpse has one ear to take, as a trophy.")
                else
                    addTip(earOpt, "Cut off the ear as a trophy. The body stays where it is and can still be butchered for meat and a hide.")
                end
            end
            -- Next update: the fang on its own, the same way.
            if not fangGone then
                local fangOpt = context:addOption("Take " .. label .. " Fang", worldObjects, go("TakeFang"))
                if not knife then
                    fangOpt.notAvailable = true
                    addTip(fangOpt, "You need a sharp knife to pull the fang. A corpse has one fang to take, for trophies and jewellery.")
                else
                    addTip(fangOpt, "Pull the fang for trophies and jewellery. The body stays where it is and can still be butchered.")
                end
            end
            local opt = context:addOption("Butcher " .. label, worldObjects, go("Butcher"))
            local gives = "meat and a hide"
            if not earGone then gives = gives .. ", an ear" end
            if not fangGone then gives = gives .. ", a fang" end
            local gone = ""
            if earGone then gone = gone .. " The ear is already gone." end
            if fangGone then gone = gone .. " The fang is already gone." end
            if not knife then
                opt.notAvailable = true
                addTip(opt, "You need a sharp knife to butcher this. It gives " .. gives .. "." .. gone)
            else
                addTip(opt, "Gives " .. gives .. "." .. gone .. " Bigger forms give more.")
            end
        end
    end
end

if Events and Events.OnFillWorldObjectContextMenu then
    Events.OnFillWorldObjectContextMenu.Add(C.fillMenu)
end
