--[[
    WTAGarou - Silver on doors, barricades and bars, and on non-metal weapons
    (Next update)

    A silver nitrate coat can be painted on:
      - a door (the doorknob in real life; the door object is the stand-in),
      - a barricade: wooden planks, a metal sheet or metal bars, which is also
        what "bars on a window" is in Build 42,
    (Wooden weapons have their own craft recipe, WTAGarou_CoatSilverNitrateWood,
    next to the metal one in silver_recipes.txt; the inventory menu offers it
    like the metal one. This file only handles objects.)

    The cost is the same as a weapon coat: one pour, 0.2 L of finished silver
    nitrate (S.COAT_FLUID). Bare werewolf hands burn on it:
      - opening or closing a coated door (Next update: the client door watcher; the E
        key opens doors in Java and never runs ISOpenCloseDoor),
      - opening or closing a window that has coated metal bars (ISOpenCloseWindow),
      - removing a coated barricade (ISUnbarricadeAction),
      - Next update: punching a coated door or barricade with an empty
        primary hand and no gloves (client OnWeaponSwing, server re-checks).
    Next update: nailing up a coated plank, metal sheet or bars moves the
    item's coat onto the barricade (ISBarricadeAction complete).
    Gloves stop it (the same rule as held silver). Weapons hitting a door or a
    barricade are not bare hands and are never burned. Holding a coated plank
    or bar item is the ordinary coated-weapon contact burn (WTAGarouSilver.lua),
    and a coated barricade hands its remaining coat to the plank or bars it
    gives back when it is taken down.

    A coat on an object wears off two ways, both steady:
      - one use per burn (OBJECT_USES = 8, a little fewer than the 12 hits of
        a metal weapon coat and the same as a wooden one), and
      - outdoors only, with time: a full coat (8 uses) is gone after the
        sandbox setting SilverCoatExteriorHours game hours (default 72, 0 =
        never), losing OBJECT_USES / hours uses every hour. A coat that is
        half used up is gone in half that time. Indoor objects do not wear
        with time.
    The uses are a number that falls continuously, not a counter that ticks
    down in steps. The stored value is "uses at WTAGarou_ObjCoatAt"; the
    uses left now are worked out when somebody looks (SO.left), and every
    write rebases the stored value to the present. Nothing needs to run for
    a coat to wear, so an unloaded chunk or a server restart loses nothing:
    the clock is the world age in game hours, which is saved with the world
    and does not advance while the server is down, so on the next load the
    coat has worn exactly as far as game time has really passed.

    Mod data on the object: WTAGarou_ObjCoat = uses (as of WTAGarou_ObjCoatAt),
    WTAGarou_ObjCoatAt = world age in hours. The server owns it. Every change
    is sent twice: transmitModData() (the engine, which logs "object is null"
    for some objects) and a SilverObjectSync broadcast that names the object
    by square and index, which every client applies to its own copy.

    Multiplayer: the coat action and the barricade burns run in the vanilla
    action's complete(), which is the server in multiplayer. Opening a window
    or a door and bare-hand hits are client-driven, so the client sends
    SilverObjectTouch (kind window, door or hit) and the server re-checks
    everything (SO.serveTouch).
    A savage burning on a coated door or barricade is decided on the machine
    that controls it; the coat use is spent by the server (SilverObjectSpend).

    Not verified in the game. Written from the 42.22 vanilla Lua for the three
    actions; the engine calls (getBarricadeForCharacter, transmitModData,
    adjustAmount) are the ones vanilla Lua itself uses.
]]

require "TimedActions/ISBaseTimedAction"
require "TimedActions/ISOpenCloseDoor"
require "TimedActions/ISOpenCloseWindow"
require "TimedActions/ISUnbarricadeAction"
require "TimedActions/ISBarricadeAction"
require "WTAGarouSilverAmmo"

WTAGarou = WTAGarou or {}
WTAGarou.SilverObjects = WTAGarou.SilverObjects or {}
local SO = WTAGarou.SilverObjects

SO.USES_KEY     = "WTAGarou_ObjCoat"
SO.AT_KEY       = "WTAGarou_ObjCoatAt"
SO.OBJECT_USES  = 8            -- weapons: 12 hits (WTAGarou.SilverAmmo.COAT_HITS)
SO.DEFAULT_EXTERIOR_HOURS = 72
SO.EPSILON      = 0.001        -- below this many uses the coat is gone
SO.ACTION_TIME  = 150          -- doors and barricades (the weapon coat recipes are now Time = 75)
SO.CMD_TOUCH    = "SilverObjectTouch"
SO.CMD_SPEND    = "SilverObjectSpend"
SO.CMD_SYNC     = "SilverObjectSync"   -- server -> every client: one object's coat
SO.REACH        = 3.5          -- tiles the server allows between player and object
SO.SPEND_REACH  = 20           -- a savage can be farther from the player than that

local function A() return WTAGarou.SilverAmmo end
local function call(o, name, ...)
    if o == nil or o[name] == nil then return nil end
    local ok, res = pcall(o[name], o, ...)
    if ok then return res end
    return nil
end
local function isClientSide() return isClient and isClient() == true end
local function isServerSide() return isServer and isServer() == true end
local function singlePlayer() return not isClientSide() and not isServerSide() end
SO.singlePlayer = singlePlayer

-- ---------------------------------------------------------------------------
-- Settings and the clock
-- ---------------------------------------------------------------------------
function SO.ExteriorHours()
    local sv = SandboxVars and SandboxVars.WTAGarou
    local v = tonumber(sv and sv.SilverCoatExteriorHours)
    if v == nil then v = SO.DEFAULT_EXTERIOR_HOURS end
    return math.max(0, math.min(8760, v))
end

function SO.nowHours()
    local h
    pcall(function() h = getGameTime():getWorldAgeHours() end)
    return h
end

-- ---------------------------------------------------------------------------
-- What the object is
-- ---------------------------------------------------------------------------
function SO.isDoor(o)
    if o == nil or not instanceof then return false end
    if instanceof(o, "IsoDoor") then return true end
    return instanceof(o, "IsoThumpable") and call(o, "isDoor") == true
end

function SO.isBarricade(o)
    return o ~= nil and instanceof ~= nil and instanceof(o, "IsoBarricade") == true
end

function SO.isWindow(o)
    return o ~= nil and instanceof ~= nil and instanceof(o, "IsoWindow") == true
end

-- "door" | "barricade" | nil
function SO.kindOf(o)
    if SO.isDoor(o) then return "door" end
    if SO.isBarricade(o) then return "barricade" end
    return nil
end

-- The barricade on the side of `player` of a door or window, or nil.
function SO.barricadeFor(o, player)
    if o == nil or player == nil then return nil end
    if call(o, "isBarricaded") ~= true then return nil end
    return call(o, "getBarricadeForCharacter", player)
end

-- Metal bars (what a barred window is), as opposed to planks or a sheet.
function SO.isBars(barricade)
    return SO.isBarricade(barricade) and call(barricade, "isMetalBar") == true
end

-- An object with an outdoor side: its own square or the other side of it.
function SO.isExterior(o)
    local out = false
    pcall(function()
        local sq = o:getSquare()
        if sq and sq:isOutside() then out = true; return end
        if o.getOppositeSquare then
            local opp = o:getOppositeSquare()
            if opp and opp:isOutside() then out = true end
        end
    end)
    return out
end

local function md(o)
    if o == nil or o.getModData == nil then return nil end
    local ok, m = pcall(o.getModData, o)
    return ok and m or nil
end

local function transmit(o)
    pcall(function() if o.transmitModData then o:transmitModData() end end)
end

-- ---------------------------------------------------------------------------
-- The coat on an object
-- ---------------------------------------------------------------------------
-- Uses lost per game hour to the weather, or nil when this object does not
-- weather (indoors, or the sandbox setting is 0).
function SO.rate(o)
    local hours = SO.ExteriorHours()
    if hours <= 0 or not SO.isExterior(o) then return nil end
    return SO.OBJECT_USES / hours
end

-- Uses left right now, as a number (not rounded), without changing anything.
local function effective(o, now)
    local m = md(o)
    local n = m and tonumber(m[SO.USES_KEY]) or 0
    if n <= 0 then return 0 end
    local rate = SO.rate(o)
    if rate then
        local at = tonumber(m[SO.AT_KEY]); now = now or SO.nowHours()
        if at and now and now > at then n = n - (now - at) * rate end
    end
    if n < SO.EPSILON then return 0 end
    return n
end
SO.effective = effective

-- Is the coat gone with time? Only an object with an outdoor side wears off.
function SO.expired(o, now)
    local m = md(o)
    if not (m and tonumber(m[SO.USES_KEY]) and m[SO.USES_KEY] > 0) then return false end
    return SO.rate(o) ~= nil and effective(o, now) <= 0
end

-- Tell every client about one object's coat. Server only (single player has
-- one copy of the world, a client never owns it).
function SO.sync(o)
    if not isServerSide() or o == nil then return false end
    local sq = call(o, "getSquare"); if not sq then return false end
    local m = md(o)
    local args = { x = sq:getX(), y = sq:getY(), z = sq:getZ(), idx = call(o, "getObjectIndex"),
        kind = SO.kindOf(o), uses = m and tonumber(m[SO.USES_KEY]) or 0, at = m and tonumber(m[SO.AT_KEY]) or nil }
    if WTAGarou.Net and WTAGarou.Net.Broadcast then WTAGarou.Net.Broadcast(SO.CMD_SYNC, args) end
    return true
end

-- A write has been made: engine mod data packet plus the explicit sync.
local function publish(o)
    transmit(o)
    SO.sync(o)
end

local function clear(o)
    local m = md(o)
    if not m then return end
    m[SO.USES_KEY] = nil
    m[SO.AT_KEY] = nil
    publish(o)
end

-- Uses left. Reading never changes anything on a multiplayer client; where
-- the world is owned (server, single player) a coat that has worn out is
-- wiped, and the object then looks bare to every client.
function SO.left(o, now)
    local m = md(o)
    local n = m and tonumber(m[SO.USES_KEY]) or 0
    if n <= 0 then return 0 end
    local e = effective(o, now)
    if e <= 0 then
        if not isClientSide() then clear(o) end
        return 0
    end
    return e
end

function SO.isCoated(o) return SO.left(o) > 0 end

-- Hours until an outdoor coat is gone, or nil (indoors, never, not coated).
function SO.hoursLeft(o, now)
    local left = SO.left(o, now)
    local rate = SO.rate(o)
    if left <= 0 or not rate then return nil end
    return left / rate
end

-- A fresh full coat (`uses` defaults to OBJECT_USES).
function SO.coat(o, now, uses)
    local m = md(o)
    if not m then return false end
    m[SO.USES_KEY] = uses or SO.OBJECT_USES
    m[SO.AT_KEY] = now or SO.nowHours()
    publish(o)
    return true
end

-- One use. Returns the uses left, or nil when it was not coated. The stored
-- value is rebased to now, so the weather keeps wearing the rest evenly.
function SO.spend(o, now)
    local left = SO.left(o, now)
    if left <= 0 then return nil end
    local m = md(o)
    left = left - 1
    if left < SO.EPSILON then
        m[SO.USES_KEY] = nil
        m[SO.AT_KEY] = nil
        left = 0
    else
        m[SO.USES_KEY] = left
        m[SO.AT_KEY] = now or SO.nowHours()
    end
    publish(o)
    return left
end

-- The object of `kind` ("door" | "barricade") at square `sq`: the one at
-- index `idx` if it is that kind, else the only one of that kind, else the
-- first with a coat. Object indexes shift when something is added to a
-- square, so the kind is always checked.
function SO.objectAt(sq, idx, kind)
    local found
    pcall(function()
        local objs = sq:getObjects()
        idx = tonumber(idx)
        local c = (idx ~= nil and idx >= 0 and idx < objs:size()) and objs:get(idx) or nil
        if c and SO.kindOf(c) == kind then found = c; return end
        local same = {}
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            if SO.kindOf(o) == kind then same[#same + 1] = o end
        end
        if #same == 1 then found = same[1]; return end
        for _, o in ipairs(same) do
            local m = md(o)
            if m and (tonumber(m[SO.USES_KEY]) or 0) > 0 then found = o; return end
        end
    end)
    return found
end

-- Client side of SO.sync: write what the server says onto the local copy.
function SO.applySync(args)
    if not args then return false end
    local sq
    pcall(function() sq = getCell():getGridSquare(tonumber(args.x), tonumber(args.y), tonumber(args.z or 0)) end)
    if not sq then return false end      -- not loaded here; the chunk carries the mod data when it loads
    local o = SO.objectAt(sq, args.idx, args.kind)
    local m = o and md(o)
    if not m then return false end
    local uses = tonumber(args.uses) or 0
    if uses > 0 then
        m[SO.USES_KEY] = uses
        m[SO.AT_KEY] = tonumber(args.at)
    else
        m[SO.USES_KEY] = nil
        m[SO.AT_KEY] = nil
    end
    return true
end

-- ---------------------------------------------------------------------------
-- A werewolf's bare hand on the coat
-- ---------------------------------------------------------------------------
function SO.isWerewolf(player)
    return player ~= nil and WTAGarou.HasGarouTrait ~= nil and WTAGarou.HasGarouTrait(player) == true
end

function SO.bareHanded(player)
    local S = WTAGarou.Silver
    if S and S.wearsGloves then return not S.wearsGloves(player) end
    return true
end

-- A werewolf with no gloves touched the coated object `o`: one hand burns and
-- one use is spent. Returns the hand burned, or nil.
function SO.touch(player, o)
    if not (player and o) or SO.left(o) <= 0 then return nil end
    if not (SO.isWerewolf(player) and SO.bareHanded(player)) then return nil end
    local S = WTAGarou.Silver
    if not (S and S.partByName and S.burnPart) then return nil end
    local hand = (ZombRand and ZombRand(2) == 0) and "Hand_L" or "Hand_R"
    local bd = call(player, "getBodyDamage")
    local bp = bd and S.partByName(bd, hand)
    if not bp then return nil end
    S.burnPart(player, bp, nil)
    if S.announce then S.announce(player, hand) end
    SO.spend(o)
    return hand
end

-- ---------------------------------------------------------------------------
-- Items: what a coated barricade hands back
-- ---------------------------------------------------------------------------
local function itemMd(item)
    return md(item)
end

-- Put `uses` coat charges (of `max`) on an item with no condition cost; the
-- barricade it came from already paid.
function SO.setItemCoat(item, uses, max)
    local a = A(); local m = itemMd(item)
    if not (a and m) then return false end
    if not m[a.COAT_NAME_KEY] then
        m[a.COAT_NAME_KEY] = tostring(call(item, "getDisplayName") or "Weapon")
    end
    m[a.COAT_KEY] = uses
    m[a.COAT_MAX_KEY] = max or a.COAT_HITS
    a.rename(item, a.coatName(m[a.COAT_NAME_KEY], uses), true)
    return true
end

function SO.syncItem(character, item)
    pcall(function() if type(syncItemFields) == "function" then syncItemFields(character, item) end end)
    pcall(function() if type(sendItemStats) == "function" then sendItemStats(item) end end)
    pcall(function() if isServerSide() and item.syncItemFields then item:syncItemFields() end end)
end

-- ---------------------------------------------------------------------------
-- The vessel: a non-empty container of FINISHED silver nitrate, 0.2 L or more
-- ---------------------------------------------------------------------------
function SO.nitrateAmount(item)
    local a = A(); if not (a and a.readNitrate) then return 0 end
    local raw, done = a.readNitrate(item)
    return tonumber(done) or 0
end

function SO.vesselOk(item)
    local a = A()
    return SO.nitrateAmount(item) + 1e-6 >= ((a and a.COAT_FLUID) or 0.2)
end

-- First usable vessel in the player's inventory and bags.
function SO.findVessel(player)
    local found
    pcall(function()
        local items = player:getInventory():getItems()
        local function scan(list, depth)
            for i = 0, list:size() - 1 do
                local it = list:get(i)
                if SO.vesselOk(it) then found = it; return end
                if depth < 3 and it.getInventory and it:getInventory() then
                    scan(it:getInventory():getItems(), depth + 1)
                    if found then return end
                end
            end
        end
        scan(items, 0)
    end)
    return found
end

-- Take one pour out of the vessel (authoritative side). True when done.
function SO.drainVessel(vessel)
    local a = A(); local pour = (a and a.COAT_FLUID) or 0.2
    if not SO.vesselOk(vessel) then return false end
    local fc = call(vessel, "getFluidContainer"); if not fc then return false end
    local doneF = a.fluidByName and a.fluidByName(a.FLUID_DONE)
    if not doneF then return false end
    local have = SO.nitrateAmount(vessel)
    local ok = pcall(function() fc:adjustSpecificFluidAmount(doneF, math.max(0, have - pour)) end)
    if not ok then return false end
    pcall(function() if type(sendItemStats) == "function" then sendItemStats(vessel) end end)
    return true
end

-- ---------------------------------------------------------------------------
-- The coat action (shared, so a server can build it by name)
-- ---------------------------------------------------------------------------
WTAGarouCoatAction = ISBaseTimedAction:derive("WTAGarouCoatAction")

-- mode: "door" | "barricade" (item is the door or window). Weapons are coated
-- by the craft recipes (metal and wood), not by this action.
function WTAGarouCoatAction:isValid()
    if not SO.vesselOk(self.vessel) then return false end
    if self.item == nil then return false end
    if call(self.item, "getObjectIndex") == -1 then return false end
    if self.mode == "barricade" then return SO.barricadeFor(self.item, self.character) ~= nil end
    return SO.isDoor(self.item)
end

function WTAGarouCoatAction:waitToStart()
    if self.item and self.character.faceThisObject then
        self.character:faceThisObject(self.item)
        return self.character:shouldBeTurning()
    end
    return false
end

function WTAGarouCoatAction:update()
    if self.item and self.character.faceThisObject then
        self.character:faceThisObject(self.item)
    end
end

function WTAGarouCoatAction:start()
    pcall(function()
        self:setActionAnim("Loot")
        self.character:SetVariable("LootPosition", "Mid")
        self:setOverrideHandModels(nil, nil)
    end)
end

function WTAGarouCoatAction:stop() ISBaseTimedAction.stop(self) end
function WTAGarouCoatAction:perform() ISBaseTimedAction.perform(self) end

function WTAGarouCoatAction:complete()
    if not SO.vesselOk(self.vessel) then return false end
    local target = self.item
    if self.mode == "barricade" then target = SO.barricadeFor(self.item, self.character) end
    if target == nil then return false end
    if SO.kindOf(target) == nil then return false end
    if not SO.drainVessel(self.vessel) then return false end
    SO.coat(target)
    print("[WTAGarou][Silver] silver nitrate coat on a " .. tostring(self.mode))
    return true
end

function WTAGarouCoatAction:getDuration()
    if self.character.isTimedActionInstant and self.character:isTimedActionInstant() then return 1 end
    return SO.ACTION_TIME
end

function WTAGarouCoatAction:new(character, item, vessel, mode)
    local o = ISBaseTimedAction.new(self, character)
    o.item = item; o.vessel = vessel; o.mode = mode or "door"
    o.maxTime = o:getDuration()
    o.caloriesModifier = 2
    return o
end

-- ---------------------------------------------------------------------------
-- Window with coated bars, opened by a werewolf: the client reports, the
-- server decides
-- ---------------------------------------------------------------------------
local function squareAt(args)
    if not (args and getCell) then return nil end
    local sq
    pcall(function() sq = getCell():getGridSquare(tonumber(args.x), tonumber(args.y), tonumber(args.z or 0)) end)
    return sq
end

local function near(player, sq, reach)
    local ok, res = pcall(function()
        return math.abs(player:getX() - (sq:getX() + 0.5)) <= reach and math.abs(player:getY() - (sq:getY() + 0.5)) <= reach
            and math.floor(player:getZ() + 0.5) == sq:getZ()
    end)
    return ok and res == true
end

-- The coated bars on the window of square `args`, on `player`'s side.
function SO.barsAt(player, args)
    local sq = squareAt(args); if not sq then return nil, nil end
    local found, win
    pcall(function()
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            if SO.isWindow(o) then
                local b = SO.barricadeFor(o, player)
                if SO.isBars(b) and SO.left(b) > 0 then found, win = b, o; return end
            end
        end
    end)
    return found, sq
end

-- Server (or single player) side of "a werewolf opened a barred window".
function SO.serveWindowTouch(player, args)
    local bars, sq = SO.barsAt(player, args)
    if not (bars and sq and near(player, sq, SO.REACH)) then return false end
    return SO.touch(player, bars) ~= nil
end

-- The door of `args` (square + idx) if it carries a coat.
function SO.coatedDoorAt(args)
    local sq = squareAt(args); if not sq then return nil, nil end
    local o = SO.objectAt(sq, args.idx, "door")
    if o and SO.left(o) > 0 then return o, sq end
    return nil, sq
end

-- The coated barricade on `player`'s side of a window or door on the square
-- of `args`, or nil.
function SO.coatedBarricadeAt(player, args)
    local sq = squareAt(args); if not sq then return nil, nil end
    local found
    pcall(function()
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            if SO.isWindow(o) or SO.isDoor(o) then
                local b = SO.barricadeFor(o, player)
                if b and SO.left(b) > 0 then found = b; return end
            end
        end
    end)
    return found, sq
end

-- Bare-hand hits: at most one burn per HIT_GAP seconds per player, on both
-- sides (a flurry of punches is one touch, not eight).
SO.HIT_GAP = 1.0
local lastHit = setmetatable({}, { __mode = "k" })
local function clockSeconds()
    local t = 0
    pcall(function() t = getTimestampMs() / 1000 end)
    if t == 0 then t = os.time() end
    return t
end
function SO.hitReady(player, now)
    now = now or clockSeconds()
    local last = lastHit[player]
    if last and now - last < SO.HIT_GAP then return false end
    lastHit[player] = now
    return true
end

-- Server (or single player) side of every SilverObjectTouch. `args.kind`:
--   nil / "window"  a barred window was opened (the older message),
--   "door"          a coated door was opened (client door watcher),
--   "hit"           a bare-hand attack on a coated barricade.
function SO.serveTouch(player, args)
    local kind = args and args.kind or "window"
    if kind == "door" then
        local door, sq = SO.coatedDoorAt(args)
        if not (door and sq and near(player, sq, SO.REACH)) then return false end
        return SO.touch(player, door) ~= nil
    elseif kind == "hit" then
        local b, sq = SO.coatedBarricadeAt(player, args)
        if not (b and sq and near(player, sq, SO.REACH)) then return false end
        if isServerSide() and not SO.hitReady(player) then return false end
        return SO.touch(player, b) ~= nil
    end
    return SO.serveWindowTouch(player, args)
end

-- Client: hand a touch to whoever decides it (self in single player).
function SO.reportTouch(player, args)
    if singlePlayer() then return SO.serveTouch(player, args) end
    if WTAGarou.Net and WTAGarou.Net.ToServer then WTAGarou.Net.ToServer(player, SO.CMD_TOUCH, args) end
    return true
end

-- Client side, called from ISOpenCloseWindow:perform BEFORE the window moves.
-- Next update: closing a window with coated bars burns a bare hand too (it used
-- to be opening only).
function SO.onWindowOpen(player, win)
    if not (player and win and SO.isWindow(win)) then return false end
    if not SO.isWerewolf(player) then return false end
    local b = SO.barricadeFor(win, player)
    if not (SO.isBars(b) and SO.left(b) > 0) then return false end
    local sq = call(win, "getSquare"); if not sq then return false end
    local args = { x = sq:getX(), y = sq:getY(), z = sq:getZ() }
    if singlePlayer() then return SO.serveWindowTouch(player, args) end
    if WTAGarou.Net and WTAGarou.Net.ToServer then WTAGarou.Net.ToServer(player, SO.CMD_TOUCH, args) end
    return true
end

-- ---------------------------------------------------------------------------
-- A savage werewolf's hand on a coated door
-- ---------------------------------------------------------------------------
-- Spend one use of the coat that burned a savage. The machine that controls
-- the savage may not own the world: it asks the server.
function SO.requestSpend(player, o)
    if not o then return false end
    if not isClientSide() then return SO.spend(o) ~= nil end
    local sq = call(o, "getSquare"); if not (sq and player) then return false end
    if WTAGarou.Net and WTAGarou.Net.ToServer then
        WTAGarou.Net.ToServer(player, SO.CMD_SPEND, { x = sq:getX(), y = sq:getY(), z = sq:getZ(),
            idx = call(o, "getObjectIndex"), kind = SO.kindOf(o) })
    end
    return true
end

-- Server side of requestSpend. `kind` is "door" or "barricade" (default door,
-- for a message from an older client).
function SO.serveSpend(player, args)
    local sq = squareAt(args)
    if not (sq and player and near(player, sq, SO.SPEND_REACH)) then return false end
    local kind = args.kind == "barricade" and "barricade" or "door"
    local o = SO.objectAt(sq, args.idx, kind)
    if not (o and SO.left(o) > 0) then return false end
    SO.spend(o)
    return true
end

-- ---------------------------------------------------------------------------
-- Vanilla action patches
-- ---------------------------------------------------------------------------
-- Opening a coated door. Next update: NOT in ISOpenCloseDoor:complete any
-- more. The E key opens a door straight from Java (IsoPlayer contextual
-- action ToggleDoor calls IsoDoor.ToggleDoor), so no Lua action runs and the
-- Nov 28 test opened a coated door with no burn. The client now watches the
-- doors next to its player instead (WTAGarouSilverObjectsClient.lua,
-- C.watchDoors) and reports through SilverObjectTouch with kind "door". That
-- covers the E key and the click (ISOpenCloseDoor) alike, so the old
-- complete() burn is gone to stop a double burn in single player.

-- Opening a window (client): the bars may be coated.
if ISOpenCloseWindow and not ISOpenCloseWindow.WTAGarou_silver_perform then
    ISOpenCloseWindow.WTAGarou_silver_perform = ISOpenCloseWindow.perform
    function ISOpenCloseWindow:perform(...)
        local ok, err = pcall(SO.onWindowOpen, self.character, self.object)
        if not ok then print("[WTAGarou][Silver] window touch failed: " .. tostring(err)) end
        return ISOpenCloseWindow.WTAGarou_silver_perform(self, ...)
    end
end

-- Ids of the loose items in the main inventory, to spot what an action adds.
local function inventoryIds(player)
    local ids = {}
    pcall(function()
        local items = player:getInventory():getItems()
        for i = 0, items:size() - 1 do ids[items:get(i):getID()] = true end
    end)
    return ids
end
SO.inventoryIds = inventoryIds

-- Taking a coated barricade down: the werewolf's hands touch it, and the
-- planks or bars it gives back keep what is left of the coat.
function SO.beforeUnbarricade(action)
    local b = SO.barricadeFor(action.item, action.character)
    if not (b and SO.left(b) > 0) then return nil end
    SO.touch(action.character, b)
    return { uses = SO.left(b), ids = inventoryIds(action.character) }
end

function SO.afterUnbarricade(action, state)
    if not (state and state.uses and state.uses > 0) then return 0 end
    local a = A(); local given = 0
    local fraction = math.min(1, state.uses / SO.OBJECT_USES)
    pcall(function()
        local items = action.character:getInventory():getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if not state.ids[it:getID()] and instanceof(it, "HandWeapon") and call(it, "isRanged") ~= true then
                -- a fraction of THIS item's full coat: 12 for metal, 8 for wood
                local max = a.maxUsesFor(it)
                SO.setItemCoat(it, math.max(1, math.floor(fraction * max + 0.5)), max)
                SO.syncItem(action.character, it)
                given = given + 1
            end
        end
    end)
    return given
end

-- Next update: a coated plank, metal sheet or bar item put UP as a barricade
-- passes its coat to the barricade. Nov 28 test: a silvered plank nailed up
-- came back as a plain plank. Vanilla complete() takes the material with
-- RemoveAll("Plank", 1), which removes the first plank in the bag, not
-- necessarily the one in hand, so the coat is moved off the item in hand
-- whether or not that exact item was used up.
function SO.clearItemCoat(item)
    local a = A(); local m = itemMd(item)
    if not (a and m and m[a.COAT_KEY]) then return false end
    local base = m[a.COAT_NAME_KEY]
    m[a.COAT_KEY] = nil
    m[a.COAT_NAME_KEY] = nil
    if a.COAT_MAX_KEY then m[a.COAT_MAX_KEY] = nil end
    if base and a.rename then a.rename(item, base, false) end
    return true
end

-- The share of a full object coat that a coated item carries (0..OBJECT_USES).
function SO.usesFromItem(item)
    local a = A(); if not (a and a.coatLeft and a.maxUsesFor) then return 0 end
    local left = a.coatLeft(item)
    if left <= 0 then return 0 end
    local max = a.maxUsesFor(item)
    if not max or max <= 0 then return 0 end
    return math.min(SO.OBJECT_USES, SO.OBJECT_USES * left / max)
end

function SO.beforeBarricade(action)
    local material = call(action.character, "getSecondaryHandItem")
    local uses = material and SO.usesFromItem(material) or 0
    if uses <= 0 then return nil end
    return { item = material, uses = uses }
end

function SO.afterBarricade(action, state)
    if not (state and state.uses and state.uses > 0) then return false end
    local b = SO.barricadeFor(action.item, action.character)
    if not b then return false end
    -- a barricade that already holds a stronger coat keeps it
    if SO.left(b) < state.uses then SO.coat(b, nil, state.uses) end
    -- the coat is on the wall now, not on whatever is still in the bag
    if state.item and SO.clearItemCoat(state.item) then SO.syncItem(action.character, state.item) end
    print(string.format("[WTAGarou][Silver] coated item barricaded: barricade coat %.1f of %d", SO.left(b), SO.OBJECT_USES))
    return true
end

if ISBarricadeAction and not ISBarricadeAction.WTAGarou_silver_complete then
    ISBarricadeAction.WTAGarou_silver_complete = ISBarricadeAction.complete
    function ISBarricadeAction:complete(...)
        local ok, state = pcall(SO.beforeBarricade, self)
        if not ok then print("[WTAGarou][Silver] barricade coat check failed: " .. tostring(state)); state = nil end
        local result = ISBarricadeAction.WTAGarou_silver_complete(self, ...)
        if state then
            local ok2, err = pcall(SO.afterBarricade, self, state)
            if not ok2 then print("[WTAGarou][Silver] barricade coat hand-over failed: " .. tostring(err)) end
        end
        return result
    end
end

if ISUnbarricadeAction and not ISUnbarricadeAction.WTAGarou_silver_complete then
    ISUnbarricadeAction.WTAGarou_silver_complete = ISUnbarricadeAction.complete
    function ISUnbarricadeAction:complete(...)
        local ok, state = pcall(SO.beforeUnbarricade, self)
        if not ok then print("[WTAGarou][Silver] barricade touch failed: " .. tostring(state)); state = nil end
        local result = ISUnbarricadeAction.WTAGarou_silver_complete(self, ...)
        if state then
            local ok2, err = pcall(SO.afterUnbarricade, self, state)
            if not ok2 then print("[WTAGarou][Silver] barricade hand-over failed: " .. tostring(err)) end
        end
        return result
    end
end

-- ---------------------------------------------------------------------------
-- Next update: the build-menu barricade (B42 "Barricade window/door" with
-- planks, which runs BuildRecipeCode.barricade.*). Dec 3 test:
--   * vanilla OnIsValidPlanks / TimedActionOnIsValid raise "attempted index:
--     getObjects of non-table: null" while the cursor is over a tile with no
--     square next to it. Guarded here: no square means "not valid".
--   * a silvered plank used there gave a plain barricade. The coat of the
--     consumed plank, metal sheet or bar items now passes to the barricade
--     that OnCreate built or added to.
-- Nothing else of the vanilla functions is changed: they run as they are.
-- ---------------------------------------------------------------------------
local function facingSquare(params)
    local sq = params and params.square
    if not sq then return nil end
    local ok, out = pcall(function()
        local x, y, z = sq:getX(), sq:getY(), sq:getZ()
        if params.facing == "s" then y = y + 1 elseif params.facing == "e" then x = x + 1 end
        return getWorld():getCell():getGridSquare(x, y, z)
    end)
    return ok and out or nil
end
SO.facingSquare = facingSquare

-- The best coat (0..OBJECT_USES) among the items a barricade recipe consumed.
function SO.consumedCoat(params)
    local best = 0
    pcall(function()
        local items = params.craftRecipeData:getAllRecordedConsumedItems()
        if not items then return end
        for i = 0, items:size() - 1 do
            local u = SO.usesFromItem(items:get(i))
            if u > best then best = u end
        end
    end)
    return best
end

-- The barricade OnCreate just built or added to (mirrors vanilla's own search).
function SO.createdBarricade(params, square)
    local check = facingSquare({ square = square, facing = params.facing })
    if not check then return nil end
    local doNorth = params.facing == "n" or params.facing == "s"
    local objects = check:getObjects()
    for i = objects:size() - 1, 0, -1 do
        local o = objects:get(i)
        local valid = instanceof(o, "IsoDoor") or instanceof(o, "IsoWindow") or instanceof(o, "IsoWindowFrame")
            or (instanceof(o, "IsoThumpable") and (o:isDoor() or o:isWindow()))
        if valid and o:getNorth() == doNorth then
            if square == o:getOppositeSquare() then return o:getBarricadeOnOppositeSquare() end
            return o:getBarricadeOnSameSquare()
        end
    end
    return nil
end

function SO.afterBarricadeBuild(params, uses, square)
    if not (uses and uses > 0) then return false end
    local b = SO.createdBarricade(params, square)
    if not b then return false end
    if SO.left(b) < uses then SO.coat(b, nil, uses) end
    print(string.format("[WTAGarou][Silver] coated item built into a barricade: coat %.1f of %d", SO.left(b), SO.OBJECT_USES))
    return true
end

function SO.installBarricadeBuild()
    local B = rawget(_G, "BuildRecipeCode")
    B = B and B.barricade
    if not B or B.WTAGarou_silver_wrapped then return B ~= nil end
    B.WTAGarou_silver_wrapped = true
    local isValid, timedValid, onCreate = B.OnIsValidPlanks, B.TimedActionOnIsValid, B.OnCreate
    if isValid then
        B.OnIsValidPlanks = function(params, ...)
            if not facingSquare(params) then return false end
            return isValid(params, ...)
        end
    end
    if timedValid then
        B.TimedActionOnIsValid = function(params, ...)
            if not facingSquare(params) then return false end
            return timedValid(params, ...)
        end
    end
    if onCreate then
        B.OnCreate = function(params, ...)
            local uses, square = 0, nil
            local ok = pcall(function()
                uses = SO.consumedCoat(params)
                if uses > 0 then square = params.thumpable:getSquare() end
            end)
            if not ok then uses = 0 end
            local result = onCreate(params, ...)
            if uses > 0 and square then
                local ok2, err = pcall(SO.afterBarricadeBuild, params, uses, square)
                if not ok2 then print("[WTAGarou][Silver] barricade build coat hand-over failed: " .. tostring(err)) end
            end
            return result
        end
    end
    print("[WTAGarou][Silver] build-menu barricade guarded")
    return true
end

-- The vanilla recipe code is a server-folder file, so it may not exist yet when
-- this one loads: try now and again on the usual start events.
SO.installBarricadeBuild()
if Events then
    for _, name in ipairs({ "OnGameBoot", "OnGameStart", "OnServerStarted", "OnInitWorld", "OnLoad" }) do
        if Events[name] and Events[name].Add then Events[name].Add(SO.installBarricadeBuild) end
    end
end

return SO
