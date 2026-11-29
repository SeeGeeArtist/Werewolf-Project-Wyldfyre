--[[
    WTAGarou - Savage Werewolf: butchering a corpse (feature/savage-werewolf)

    A savage has no inventory and no clothes. Its corpse is butchered with a
    knife and gives meat, a hide and an ear (S.BUTCHER). Right-click the
    corpse. The timed action walks the player next to it, plays a loot
    animation, then asks the server (command "Butcher") to do the work. The
    server checks the corpse, the knife and the distance before it hands out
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

function WTAGarouButcherAction:start()
    pcall(function() self:setActionAnim("Loot") end)
    pcall(function() self.character:SetVariable("LootPosition", "Low") end)
    pcall(function() self:setOverrideHandModels(nil, nil) end)
end

function WTAGarouButcherAction:stop()
    ISBaseTimedAction.stop(self)
end

function WTAGarouButcherAction:perform()
    S.ToServer(self.character, "Butcher", { x = self.bx, y = self.by, z = self.bz })
    ISBaseTimedAction.perform(self)
end

function WTAGarouButcherAction:new(character, body, variant)
    local o = ISBaseTimedAction.new(self, character)
    o.body = body
    o.bx, o.by, o.bz = body:getX(), body:getY(), body:getZ()
    o.stopOnWalk, o.stopOnRun = true, true
    local def = S.BUTCHER[variant] or S.BUTCHER.Lupus
    o.maxTime = def.seconds * 20        -- placeholder pace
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

function C.fillMenu(playerNum, context, worldObjects, test)
    if S.Opt("Butcherable") == false then return end
    local player = getSpecificPlayer(playerNum)
    if not player then return end
    local seen = {}
    for _, o in ipairs(worldObjects) do
        local ok, isBody = pcall(instanceof, o, "IsoDeadBody")
        if ok and isBody and not seen[o] then
            seen[o] = true
            local variant = C.savageVariant(o)
            if variant then
                if test then return true end
                local label = "Butcher " .. (S.VARIANTS[variant].label or "Werewolf")
                local knife = S.FindKnife(player:getInventory())
                local opt = context:addOption(label, worldObjects, function()
                    if not S.FindKnife(player:getInventory()) then return end
                    local sq = o:getSquare()
                    if sq and luautils.walkAdj(player, sq) then
                        ISTimedActionQueue.add(WTAGarouButcherAction:new(player, o, variant))
                    end
                end)
                if not knife then
                    opt.notAvailable = true
                    addTip(opt, "You need a sharp knife to butcher this. It gives meat, a hide and an ear.")
                else
                    addTip(opt, "Gives meat, a hide and an ear. Bigger forms give more.")
                end
            end
        end
    end
end

if Events and Events.OnFillWorldObjectContextMenu then
    Events.OnFillWorldObjectContextMenu.Add(C.fillMenu)
end
