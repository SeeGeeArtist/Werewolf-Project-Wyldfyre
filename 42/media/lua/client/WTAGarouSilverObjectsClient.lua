--[[
    WTAGarou - Silver on doors, bars, barricades and wood: the right-click menu
    (Next update)

    World menu, on a door, or on a window or door that has a barricade:
      Coat door with silver nitrate
      Coat barricade with silver nitrate / Coat window bars with silver nitrate
    plus a greyed line saying how many uses are left and how long an outdoor
    coat lasts. Weapons are not handled here: metal and wooden weapons both
    use the craft recipes, which the inventory menu already offers.

    Each option needs a container with 0.2 L of finished silver nitrate and
    queues WTAGarouCoatAction (shared) after walking next to the door or window.
    Nothing here changes the world; the action's complete() does that.
]]

WTAGarou = WTAGarou or {}
WTAGarou.SilverObjectsClient = WTAGarou.SilverObjectsClient or {}
local C = WTAGarou.SilverObjectsClient
local function SO() return WTAGarou.SilverObjects end

C.reported = {}
function C.report(where, err)
    if C.reported[where] then return end
    C.reported[where] = true
    print("[WTAGarou][Silver] objects menu " .. tostring(where) .. " failed: " .. tostring(err))
end

local function tooltip(opt, text)
    if not (opt and ISToolTip) then return end
    pcall(function()
        local tip = ISToolTip:new(); tip:initialise(); tip:setVisible(false)
        tip.description = text
        opt.toolTip = tip
    end)
end

-- Next update: short red line. "Silvered Barricade: 72 hours left" when the
-- coat wears with the weather (outdoors), "Silvered Barricade" indoors.
-- `label` is "Door", "Barricade" or "Window Bars".
function C.stateText(o, label)
    local so = SO()
    if so.left(o) <= 0 then return nil end
    local text = "Silvered " .. tostring(label or "Barricade")
    local hours = so.hoursLeft(o)
    if hours then text = text .. ": " .. math.max(1, math.ceil(hours)) .. " hours left" end
    return text
end

function C.walkTo(player, o)
    local ok = true
    pcall(function()
        local sq = o:getSquare()
        if luautils and luautils.walkAdjWindowOrDoor then
            ok = luautils.walkAdjWindowOrDoor(player, sq, o) ~= false
        elseif luautils and luautils.walkAdj then
            ok = luautils.walkAdj(player, sq, true) ~= false
        end
    end)
    return ok
end

function C.queue(player, o, vessel, mode)
    if not C.walkTo(player, o) then return false end
    if not (WTAGarouCoatAction and ISTimedActionQueue and ISTimedActionQueue.add) then return false end
    ISTimedActionQueue.add(WTAGarouCoatAction:new(player, o, vessel, mode))
    return true
end

function C.onCoat(worldObjects, player, o, vessel, mode) return C.queue(player, o, vessel, mode) end

local COST_TIP = "Uses one pour (0.2 L) of finished silver nitrate. Burns bare Garou hands that open, take down or hold it; gloves protect."

-- Options for one door or barricadable window or door.
function C.addFor(player, context, o, worldObjects, vessel, seen)
    local so = SO()
    if seen[o] then return 0 end
    seen[o] = true
    local n = 0
    if so.isDoor(o) then
        local line = C.stateText(o, "Door")
        if line then context:addOption(line, nil, nil).notAvailable = true end
        if vessel then
            tooltip(context:addOption("Coat door with silver nitrate", worldObjects, C.onCoat, player, o, vessel, "door"), COST_TIP)
        end
        n = n + 1
    end
    local b = so.barricadeFor(o, player)
    if b then
        local bars = so.isBars(b)
        local line = C.stateText(b, bars and "Window Bars" or "Barricade")
        if line then context:addOption(line, nil, nil).notAvailable = true end
        if vessel then
            tooltip(context:addOption(bars and "Coat window bars with silver nitrate" or "Coat barricade with silver nitrate",
                worldObjects, C.onCoat, player, o, vessel, "barricade"), COST_TIP)
        end
        n = n + 1
    end
    return n
end

function C.fillWorldMenu(playerNum, context, worldObjects, test)
    if test or not SO() then return end
    local ok, err = pcall(function()
        local player = getSpecificPlayer(playerNum)
        if not player or player:isDead() then return end
        local vessel = SO().findVessel(player)
        local seen = {}
        for _, o in ipairs(worldObjects or {}) do
            if SO().isDoor(o) or SO().isWindow(o) or (o.isBarricaded and o:isBarricaded()) then
                C.addFor(player, context, o, worldObjects, vessel, seen)
            elseif SO().isBarricade(o) then
                -- a barricade clicked on its own: go through the door or window under it
                local sq = o:getSquare()
                local objs = sq and sq:getObjects()
                for i = 0, (objs and objs:size() or 0) - 1 do
                    local w = objs:get(i)
                    if SO().isWindow(w) or SO().isDoor(w) then C.addFor(player, context, w, worldObjects, vessel, seen) end
                end
            end
        end
    end)
    if not ok then C.report("world menu", err) end
end

-- ---------------------------------------------------------------------------
-- Next update: the door watcher. The E key opens doors from Java with no Lua
-- action, so the client looks at the doors around its own player a few times
-- a second and reports a coated door that went from shut to open, or from open
-- to shut (Next update: closing burns too), while this player was the one next
-- to it.
-- ---------------------------------------------------------------------------
C.WATCH_TICKS  = 6            -- player updates between looks
C.DOOR_REACH   = 1.6          -- tiles from the player to the door square
local doorOpen = setmetatable({}, { __mode = "k" })
local watchTick = setmetatable({}, { __mode = "k" })

local function dist(player, sq)
    local dx = player:getX() - (sq:getX() + 0.5)
    local dy = player:getY() - (sq:getY() + 0.5)
    return math.sqrt(dx * dx + dy * dy)
end

-- Somebody else (another player, a bandit, an NPC) is closer to this door.
local function someoneCloser(player, door, mine)
    local closer = false
    pcall(function()
        local squares = { door:getSquare() }
        if door.getOppositeSquare then squares[#squares + 1] = door:getOppositeSquare() end
        for _, sq in ipairs(squares) do
            if sq then
                local movers = sq:getMovingObjects()
                for i = 0, movers:size() - 1 do
                    local m = movers:get(i)
                    if m ~= player and instanceof(m, "IsoGameCharacter") and not (m.isDead and m:isDead())
                        and dist(m, door:getSquare()) < mine then closer = true; return end
                end
            end
        end
    end)
    return closer
end

function C.doorOpened(player, door)
    local so = SO()
    if so.left(door) <= 0 then return false end
    if not (so.isWerewolf(player) and so.bareHanded(player)) then return false end
    local sq = door:getSquare(); if not sq then return false end
    local d = dist(player, sq)
    if d > C.DOOR_REACH or someoneCloser(player, door, d) then return false end
    print("[WTAGarou][Silver] coated door opened or closed by hand")
    return so.reportTouch(player, { kind = "door", x = sq:getX(), y = sq:getY(), z = sq:getZ(), idx = door:getObjectIndex() })
end

function C.watchDoors(player)
    if not (player and player.isLocalPlayer and player:isLocalPlayer()) then return end
    if not SO() then return end
    local t = (watchTick[player] or 0) + 1
    if t < C.WATCH_TICKS then watchTick[player] = t; return end
    watchTick[player] = 0
    local ok, err = pcall(function()
        local sq0 = player:getCurrentSquare(); if not sq0 then return end
        local cell = getCell()
        local x, y, z = sq0:getX(), sq0:getY(), sq0:getZ()
        for dx = -1, 1 do
            for dy = -1, 1 do
                local sq = cell:getGridSquare(x + dx, y + dy, z)
                local objs = sq and sq:getObjects()
                for i = 0, (objs and objs:size() or 0) - 1 do
                    local o = objs:get(i)
                    if SO().isDoor(o) then
                        local now = o:IsOpen() == true
                        local was = doorOpen[o]
                        doorOpen[o] = now
                        -- shut -> open and open -> shut both count; the first look only records
                        if was ~= nil and was ~= now then C.doorOpened(player, o) end
                    end
                end
            end
        end
    end)
    if not ok then C.report("door watch", err) end
end

-- ---------------------------------------------------------------------------
-- Next update: a bare-hand swing at a coated barricade burns. Bare means the
-- primary hand is empty (the claw/punch hand) and no gloves. The barricade is
-- the one on this player's side of a window or door on the player's own
-- square or the square straight ahead.
-- ---------------------------------------------------------------------------
function C.swingTarget(player)
    local so = SO(); local found
    pcall(function()
        local cell = getCell()
        local fx, fy = 0, 0
        local f = player:getForwardDirection()
        if f then fx, fy = f:getX(), f:getY() end
        local px, py, z = player:getX(), player:getY(), math.floor(player:getZ() + 0.5)
        local spots = { { math.floor(px), math.floor(py) }, { math.floor(px + fx * 0.9), math.floor(py + fy * 0.9) } }
        for _, s in ipairs(spots) do
            local args = { x = s[1], y = s[2], z = z }
            local b = so.coatedBarricadeAt(player, args)
            if b then found = args; return end
        end
    end)
    return found
end

function C.onSwing(player, weapon)
    if not (player and player.isLocalPlayer and player:isLocalPlayer()) then return end
    local so = SO(); if not so then return end
    if player:getPrimaryHandItem() ~= nil then return end
    if player.isAimAtFloor and player:isAimAtFloor() then return end
    if not (so.isWerewolf(player) and so.bareHanded(player)) then return end
    local ok, err = pcall(function()
        local args = C.swingTarget(player); if not args then return end
        if not so.hitReady(player) then return end
        args.kind = "hit"
        print("[WTAGarou][Silver] bare hand on a coated barricade")
        so.reportTouch(player, args)
    end)
    if not ok then C.report("swing", err) end
end

if Events and Events.OnPlayerUpdate then Events.OnPlayerUpdate.Add(C.watchDoors) end
if Events and Events.OnWeaponSwing then Events.OnWeaponSwing.Add(C.onSwing) end

if Events and Events.OnFillWorldObjectContextMenu then Events.OnFillWorldObjectContextMenu.Add(C.fillWorldMenu) end

return C
