-- Next update: silver nitrate on doors, window bars, barricades and wood.
-- API-shaped Lua mocks, not proof of engine behaviour. Run:
--   lua5.1 tests/silver_objects_test.lua <WTAGarou dir>
local root = assert(arg[1])
package.path = root .. "/42/media/lua/shared/?.lua;" .. root .. "/42/media/lua/server/?.lua;" .. root .. "/42/media/lua/client/?.lua;" .. package.path
local n = 0
local function check(ok, why) n = n + 1; assert(ok, why) end

-- ------------------------------------------------------------ engine stubs --
local mp = "sp"      -- "sp" | "server" | "client"
isServer = function() return mp == "server" end
isClient = function() return mp == "client" end
getTimestamp = function() return 1000 end
Events = setmetatable({}, { __index = function(t, k) t[k] = { handlers = {}, Add = function(f) table.insert(t[k].handlers, f) end }; return t[k] end })
SandboxVars = { WTAGarou = {} }
local hours = 100
getGameTime = function() return { getWorldAgeHours = function() return hours end } end
local ZR = 0
ZombRand = function(a, b) if b then return a + (ZR % (b - a)) end return ZR % a end
instanceof = function(o, cls) return type(o) == "table" and (o.__class == cls or (o.__is and o.__is[cls]) == true) end
local sent = {}
sendItemStats = function(item) sent[#sent + 1] = item end
syncItemFields = function() end
local commands = {}
WTAGarou = WTAGarou or {}
require "WTAGarouDefinitions"
require "WTAGarouState"
WTAGarou.HasGarouTrait = function(p) return p.garou ~= false end
require "WTAGarouNet"
local serverSent = {}
sendServerCommand = function(module, command, args) serverSent[#serverSent + 1] = { module = module, command = command, args = args } end
local sendCmd = {}
sendClientCommand = function(player, module, command, args) sendCmd[#sendCmd + 1] = { command = command, args = args } end

-- vanilla action skeletons, shaped like the 42.22 sources
package.preload["TimedActions/ISBaseTimedAction"] = function()
    ISBaseTimedAction = { Type = "ISBaseTimedAction" }; ISBaseTimedAction.__index = ISBaseTimedAction
    function ISBaseTimedAction:derive(t) local o = { Type = t }; o.__index = o; setmetatable(o, self); return o end
    function ISBaseTimedAction.new(self, character) local o = setmetatable({}, self); o.character = character; return o end
    function ISBaseTimedAction:perform() self.performed = true end
    function ISBaseTimedAction:stop() self.stopped = true end
    function ISBaseTimedAction:setActionAnim(a) self.anim = a end
    function ISBaseTimedAction:setOverrideHandModels() end
end
require "TimedActions/ISBaseTimedAction"
package.preload["TimedActions/ISOpenCloseDoor"] = function()
    ISOpenCloseDoor = ISBaseTimedAction:derive("ISOpenCloseDoor")
    function ISOpenCloseDoor:complete() self.item:ToggleDoor(self.character); return true end
    function ISOpenCloseDoor:new(character, item) local o = ISBaseTimedAction.new(self, character); o.item = item; return o end
end
package.preload["TimedActions/ISOpenCloseWindow"] = function()
    ISOpenCloseWindow = ISBaseTimedAction:derive("ISOpenCloseWindow")
    function ISOpenCloseWindow:perform()
        if self.object:IsOpen() then self.character:closeWindow(self.object) else self.character:openWindow(self.object) end
        ISBaseTimedAction.perform(self)
    end
    function ISOpenCloseWindow:complete() return true end
    function ISOpenCloseWindow:new(character, object) local o = ISBaseTimedAction.new(self, character); o.object = object; return o end
end
-- one plank (or the bars: three) comes back per run, like the vanilla file
package.preload["TimedActions/ISUnbarricadeAction"] = function()
    ISUnbarricadeAction = ISBaseTimedAction:derive("ISUnbarricadeAction")
    function ISUnbarricadeAction:complete()
        local b = self.item:getBarricadeForCharacter(self.character)
        if not b then return true end
        local inv = self.character:getInventory()
        if b:isMetalBar() then
            for _ = 1, 3 do inv:AddItem("Base.MetalBar") end
            b.removed = true; self.item.barricade = nil
        else
            inv:AddItem("Base.Plank")
            b.planks = b.planks - 1
            if b.planks <= 0 then b.removed = true; self.item.barricade = nil end
        end
        return true
    end
    function ISUnbarricadeAction:new(character, item) local o = ISBaseTimedAction.new(self, character); o.item = item; return o end
end

-- vanilla-shaped plank/sheet/bars barricade: RemoveAll takes the FIRST match
-- in the bag, not the item in hand (42.22 ISBarricadeAction:complete)
package.preload["TimedActions/ISBarricadeAction"] = function()
    ISBarricadeAction = ISBaseTimedAction:derive("ISBarricadeAction")
    function ISBarricadeAction:complete()
        local inv = self.character:getInventory()
        local want = self.isMetal and "SheetMetal" or (self.isMetalBar and "MetalBar" or "Plank")
        for i, it in ipairs(inv.items) do
            if it.full == "Base." .. want then table.remove(inv.items, i); break end
        end
        local b = self.item.barricade
        if not b then b = self.newBarricade(); self.item.barricade = b else b.planks = b.planks + 1 end
        return true
    end
    function ISBarricadeAction:new(character, item, isMetal, isMetalBar)
        local o = ISBaseTimedAction.new(self, character); o.item = item; o.isMetal = isMetal; o.isMetalBar = isMetalBar; return o
    end
end

-- ------------------------------------------------------------------ world ---
local cellSquares = {}
local function key(x, y, z) return x .. ":" .. y .. ":" .. z end
local function jlist(t) return { size = function() return #t end, get = function(_, i) return t[i + 1] end } end
local function newSquare(x, y, z, outside)
    local s = { x = x, y = y, z = z, outside = outside, objects = {} }
    function s:getX() return self.x end
    function s:getY() return self.y end
    function s:getZ() return self.z end
    function s:isOutside() return self.outside end
    function s:getObjects() return jlist(self.objects) end
    cellSquares[key(x, y, z)] = s
    return s
end
getCell = function() return { getGridSquare = function(_, x, y, z) return cellSquares[key(x, y, z)] end } end
local transmits = 0
local function base(o, cls, sq, opp)
    o.__class = cls; o.md = {}; o.square = sq; o.opposite = opp
    function o:getModData() return self.md end
    function o:getSquare() return self.square end
    function o:getOppositeSquare() return self.opposite end
    function o:transmitModData() transmits = transmits + 1 end
    function o:getObjectIndex() for i, v in ipairs(self.square.objects) do if v == self then return i - 1 end end return -1 end
    function o:getX() return self.square:getX() end
    function o:getY() return self.square:getY() end
    function o:getZ() return self.square:getZ() end
    sq.objects[#sq.objects + 1] = o
    return o
end
local inside, outside = newSquare(10, 10, 0, false), newSquare(10, 9, 0, true)
local room2 = newSquare(30, 30, 0, false)
local function newDoor(sq, opp)
    local d = base({ open = false, locked = false }, "IsoDoor", sq, opp)
    function d:IsOpen() return self.open end
    function d:ToggleDoor(who) self.open = not self.open end
    function d:isBarricaded() return self.barricade ~= nil end
    function d:getBarricadeForCharacter() return self.barricade end
    function d:getThumpableFor() return self.barricade end
    function d:isLocked() return self.locked end
    function d:isLockedByKey() return false end
    return d
end
local function newBarricade(sq, kind)
    local b = base({ kind = kind, planks = 2 }, "IsoBarricade", sq, nil)
    function b:isMetalBar() return self.kind == "bars" end
    function b:isMetal() return self.kind == "sheet" end
    function b:getNumPlanks() return (self.kind == "planks") and self.planks or 0 end
    function b:removePlank() self.planks = self.planks - 1; if self.planks <= 0 then self.removed = true; if self.owner then self.owner.barricade = nil end end; return {} end
    return b
end
local function newWindow(sq, opp)
    local w = base({ open = false }, "IsoWindow", sq, opp)
    function w:IsOpen() return self.open end
    function w:isBarricaded() return self.barricade ~= nil end
    function w:getBarricadeForCharacter() return self.barricade end
    function w:getThumpableFor() return self.barricade end
    function w:isLocked() return false end
    function w:isSmashed() return false end
    function w:isDestroyed() return false end
    return w
end

local function newPart(name)
    local bp = { name = name, health = 100, burn = 0 }
    function bp:getType() return self.name end
    function bp:getHealth() return self.health end
    function bp:getBurnTime() return self.burn end
    function bp:setBurnTime(v) self.burn = v end
    function bp:haveGlass() return false end
    function bp:setHaveGlass() end
    function bp:haveBullet() return false end
    return bp
end
local function newItem(full, opts)
    opts = opts or {}
    local it = { full = full, md = {}, name = opts.name or full, weapon = opts.weapon, metal = opts.metal or (type(full) == "string" and full:find("Metal") ~= nil), fluid = opts.fluid, id = opts.id }
    local classes = {}
    if opts.weapon then classes.HandWeapon = true end
    it.__is = classes
    function it:getFullType() return self.full end
    function it:getModData() return self.md end
    function it:getDisplayName() return self.name end
    function it:setName(v) self.name = v end
    function it:setCustomName() end
    function it:getID() return self.id end
    function it:isRanged() return false end
    function it:getMetalValue() return self.metal and 5 or 0 end
    function it:getBodyLocation() return self.loc end
    function it:isFluidContainer() return self.fluid ~= nil end
    function it:getFluidContainer() return self.fluid end
    return it
end
-- a vessel: litres of finished nitrate, litres of raw mix
local function vessel(done, raw)
    local f = { done = done, raw = raw or 0 }
    function f:isEmpty() return self.done + self.raw <= 0 end
    function f:getSpecificFluidAmount(fl) if fl == "done" then return self.done end return self.raw end
    function f:adjustSpecificFluidAmount(fl, v) if fl == "done" then self.done = v else self.raw = v end end
    return newItem("Base.Jar", { fluid = f })
end
Fluid = { Get = function(name) if name == "WTAGarou_SilverNitrate" then return "done" end return "raw" end }

local nextId = 1
local function newPlayer(name, opts)
    opts = opts or {}
    local p = { name = name, garou = opts.garou, worn = {}, items = {}, x = 10.5, y = 10.5, z = 0, md = {}, opened = {} }
    p.parts = { newPart("Hand_L"), newPart("Hand_R") }
    p.bd = { getBodyParts = function() return jlist(p.parts) end,
             getBodyPart = function(_, t) for _, bp in ipairs(p.parts) do if bp.name == t then return bp end end end }
    function p:getModData() return self.md end
    function p:getBodyDamage() return self.bd end
    function p:getX() return self.x end
    function p:getY() return self.y end
    function p:getZ() return self.z end
    function p:getOnlineID() return 1 end
    function p:getUsername() return self.name end
    function p:openWindow(w) w.open = true; self.opened[#self.opened + 1] = w end
    function p:closeWindow(w) w.open = false end
    function p:getWornItems()
        local list = {}
        for _, it in ipairs(self.worn) do list[#list + 1] = { getItem = function() return it end } end
        return jlist(list)
    end
    function p:getPrimaryHandItem() return nil end
    function p:getSecondaryHandItem() return nil end
    local inv = { items = p.items }
    function inv:getItems() return jlist(self.items) end
    function inv:AddItem(full)
        local it = type(full) == "table" and full or newItem(full, { weapon = true, id = nextId })
        nextId = nextId + 1; it.id = it.id or nextId
        self.items[#self.items + 1] = it
        return it
    end
    function p:getInventory() return inv end
    return p
end

WTAGarou.Silver = WTAGarou.Silver or {}
local announced = {}
require "WTAGarouSilver"
local S = WTAGarou.Silver
S.announce = function(player, part) announced[#announced + 1] = part end
require "WTAGarouSilverAmmo"
local A = WTAGarou.SilverAmmo
require "WTAGarouSilverObjects"
local SO = WTAGarou.SilverObjects
check(SO and SO.coat and SO.touch and SO.serveWindowTouch and WTAGarouCoatAction, "silver objects module loaded")
require "WTAGarouSilverObjectsServer"
require "WTAGarouSilverObjectsClient"

local function burned(p) return p.parts[1].burn > 0 or p.parts[2].burn > 0 end
local function reset(p) for _, bp in ipairs(p.parts) do bp.burn = 0 end; announced = {} end

-- ------------------------------------------------------------ sandbox ------
check(SO.ExteriorHours() == 72, "exterior coat life defaults to 72 hours")
SandboxVars.WTAGarou.SilverCoatExteriorHours = 24; check(SO.ExteriorHours() == 24, "setting is read")
SandboxVars.WTAGarou.SilverCoatExteriorHours = -5; check(SO.ExteriorHours() == 0, "negative clamps to 0 (never)")
SandboxVars.WTAGarou.SilverCoatExteriorHours = 99999; check(SO.ExteriorHours() == 8760, "huge clamps to a year")
SandboxVars.WTAGarou.SilverCoatExteriorHours = nil
do
    local f = io.open(root .. "/42/media/sandbox-options.txt"):read("*a")
    check(f:find("option WTAGarou.SilverCoatExteriorHours", 1, true) and f:find("default = 72", 1, true), "sandbox option declared with default 72")
    local j = io.open(root .. "/42/media/lua/shared/Translate/EN/Sandbox.json"):read("*a")
    check(j:find("Sandbox_WTAGarou_SilverCoatExteriorHours\"", 1, true) and j:find("Sandbox_WTAGarou_SilverCoatExteriorHours_tooltip", 1, true), "sandbox option translated")
end

-- ------------------------------------------------- coat, uses and weather ---
local door = newDoor(inside, outside)           -- an exterior door
local indoorDoor = newDoor(inside, room2)       -- interior door: both sides inside
local indoorDoorSq = newSquare(40, 40, 0, false)
local d2 = newDoor(indoorDoorSq, room2)
check(SO.kindOf(door) == "door" and SO.isExterior(door) and not SO.isExterior(d2), "door kind and exterior side")
check(SO.left(door) == 0, "a plain door has no coat")
check(SO.coat(door) and SO.left(door) == SO.OBJECT_USES and SO.OBJECT_USES < A.COAT_HITS, "coat gives fewer uses than a weapon coat")
check(transmits > 0, "coat is sent to clients")
SO.spend(door); check(SO.left(door) == SO.OBJECT_USES - 1, "a use is spent")
SO.coat(door); check(SO.left(door) == SO.OBJECT_USES, "re-coating resets the uses")
for _ = 1, SO.OBJECT_USES do SO.spend(door) end
check(SO.left(door) == 0 and door.md[SO.USES_KEY] == nil and door.md[SO.AT_KEY] == nil, "last use clears the coat")
check(SO.spend(door) == nil, "spending an uncoated door does nothing")

-- Next update: steady wear. A full coat lasts ExteriorHours (72) game hours, a
-- half-used one half of that, and the uses fall continuously.
hours = 100; SO.coat(door)
hours = 100 + 36; check(math.abs(SO.left(door) - 4) < 1e-9, "a full coat is at half its uses after 36 of 72 hours")
check(math.abs(SO.hoursLeft(door) - 36) < 1e-9, "and has 36 hours left")
hours = 100 + 71; check(math.abs(SO.left(door) - 8 / 72) < 1e-9 and SO.left(door) > 0, "one hour before the end a little is left")
hours = 100 + 72; check(SO.left(door) == 0 and door.md[SO.USES_KEY] == nil and door.md[SO.AT_KEY] == nil, "exterior coat gone at 72 hours and wiped")
hours = 100; SO.coat(door); hours = 100 + 30
check(math.abs(SO.left(door) - (8 - 30 * 8 / 72)) < 1e-9, "uses are not whole numbers in between")
-- a half-used coat is gone in half the time
hours = 100; SO.coat(door)
for _ = 1, 4 do SO.spend(door) end
check(math.abs(SO.left(door) - 4) < 1e-9 and math.abs(SO.hoursLeft(door) - 36) < 1e-9, "four uses spent: four left, 36 hours")
hours = 100 + 35.9; check(SO.left(door) > 0, "still there just before 36 hours")
hours = 100 + 36; check(SO.left(door) == 0, "gone at 36 hours: half the coat, half the time")
-- spending after some weathering rebases the clock, so nothing is lost or counted twice
hours = 100; SO.coat(door); hours = 100 + 36
local rest = SO.spend(door)
check(math.abs(rest - 3) < 1e-9 and door.md[SO.AT_KEY] == hours, "spending after 36 hours leaves 3 and rebases the stored time")
check(math.abs(SO.hoursLeft(door) - 27) < 1e-9, "3 uses is 27 hours of weather")
hours = hours + 27; check(SO.left(door) == 0, "gone after exactly those 27 hours")
-- server restart: the clock is the saved world age, so nothing needs prorating
hours = 100; SO.coat(door); hours = 100 + 10
local savedUses, savedAt = door.md[SO.USES_KEY], door.md[SO.AT_KEY]
-- ...the server is down; game time does not move; the chunk loads again
check(math.abs(SO.left(door) - (8 - 10 * 8 / 72)) < 1e-9 and door.md[SO.USES_KEY] == savedUses and door.md[SO.AT_KEY] == savedAt,
    "reading after a reload computes the wear from the saved time and changes nothing")
hours = 100 + 10 + 62; check(SO.left(door) == 0, "a coat that sat unloaded past its end is gone on the next read")
SO.coat(d2); hours = 100 + 5000; check(math.abs(SO.left(d2) - SO.OBJECT_USES) < 1e-9, "interior coat never wears with time")
check(SO.hoursLeft(d2) == nil, "no countdown indoors")
for _ = 1, SO.OBJECT_USES do SO.spend(d2) end
check(SO.left(d2) == 0, "interior coat still wears by use")
hours = 100; SO.coat(door); SandboxVars.WTAGarou.SilverCoatExteriorHours = 0; hours = 100 + 5000
check(math.abs(SO.left(door) - SO.OBJECT_USES) < 1e-9, "setting 0: weather never washes it off")
SandboxVars.WTAGarou.SilverCoatExteriorHours = 10; hours = 100 + 11
check(SO.left(door) == 0, "a shorter setting applies to an existing coat")
SandboxVars.WTAGarou.SilverCoatExteriorHours = 144; hours = 100; SO.coat(door); hours = 100 + 72
check(math.abs(SO.left(door) - 4) < 1e-9, "a longer setting stretches the same rule")
SandboxVars.WTAGarou.SilverCoatExteriorHours = nil
-- a multiplayer client never writes the wear
hours = 100; SO.coat(door); mp = "client"; hours = 100 + 80
check(SO.left(door) == 0 and door.md[SO.USES_KEY] ~= nil, "client reads it as expired but does not touch the data")
check(SO.expired(door) == true, "and can tell it has expired")
mp = "sp"; check(SO.left(door) == 0 and door.md[SO.USES_KEY] == nil, "single player wipes it")
hours = 100

-- ------------------------------------------------------------ server sync ---
do
    mp = "server"; serverSent = {}
    local sd = newDoor(newSquare(80, 80, 0, false), newSquare(80, 79, 0, true))
    SO.coat(sd)
    local m = serverSent[#serverSent]
    check(m and m.command == SO.CMD_SYNC and m.module == "WTAGarou" and m.args.x == 80 and m.args.y == 80 and m.args.kind == "door"
        and m.args.uses == SO.OBJECT_USES and m.args.at == hours and m.args.idx == 0, "server broadcasts a coat with square, index, kind, uses and time")
    SO.spend(sd); m = serverSent[#serverSent]
    check(math.abs(m.args.uses - (SO.OBJECT_USES - 1)) < 1e-9, "a spend is broadcast")
    for _ = 1, SO.OBJECT_USES do SO.spend(sd) end
    m = serverSent[#serverSent]
    check(m.args.uses == 0 and SO.left(sd) == 0, "the last use broadcasts an empty coat")
    SO.coat(sd); hours = 100 + 80; local cnt = #serverSent
    SO.left(sd); check(#serverSent == cnt + 1 and serverSent[#serverSent].args.uses == 0, "a weathered-away coat is broadcast as cleared when the server finds it")
    hours = 100
    -- the client side
    mp = "client"
    local cd = newDoor(newSquare(81, 80, 0, false), nil)
    check(SO.applySync({ x = 81, y = 80, z = 0, idx = 0, kind = "door", uses = 5, at = 100 }) == true, "client applies a sync")
    check(cd.md[SO.USES_KEY] == 5 and cd.md[SO.AT_KEY] == 100, "the client copy carries the server's uses and time")
    check(SO.applySync({ x = 81, y = 80, z = 0, idx = 0, kind = "door", uses = 0 }) and cd.md[SO.USES_KEY] == nil, "an empty sync clears the client copy")
    check(SO.applySync({ x = 999, y = 80, z = 0, idx = 0, kind = "door", uses = 3, at = 1 }) == false, "a square this client has not loaded is ignored")
    -- the object index moved: the only object of that kind is used
    local wsq = newSquare(82, 80, 0, false)
    base({}, "IsoObject", wsq, nil)
    local wd = newDoor(wsq, nil)
    check(SO.applySync({ x = 82, y = 80, z = 0, idx = 5, kind = "door", uses = 2, at = 100 }) and wd.md[SO.USES_KEY] == 2, "a stale index falls back to the only door on the square")
    check(SO.applySync({ x = 82, y = 80, z = 0, idx = 1, kind = "barricade", uses = 2, at = 100 }) == false, "a kind that is not there is refused")
    -- the client handler is wired
    local cl = io.open(root .. "/42/media/lua/client/WTAGarouClient.lua"):read("*a")
    check(cl:find('command == "SilverObjectSync"', 1, true) and cl:find("SO.applySync", 1, true), "the client command handler applies SilverObjectSync")
    -- barricades sync too, and the spend command names the barricade
    mp = "server"; serverSent = {}
    local bsq = newSquare(83, 80, 0, false)
    local bwin2 = newWindow(bsq, nil); local bbars = newBarricade(bsq, "bars"); bwin2.barricade = bbars
    SO.coat(bbars); m = serverSent[#serverSent]
    check(m.args.kind == "barricade" and m.args.idx == 1, "a barricade broadcast names the barricade, not the window")
    local near2 = newPlayer("N2"); near2.x, near2.y = 83.5, 80.5
    local h = Events.OnClientCommand.handlers[#Events.OnClientCommand.handlers]
    h("WTAGarou", SO.CMD_SPEND, near2, { x = 83, y = 80, z = 0, idx = 1, kind = "barricade" })
    check(math.abs(SO.left(bbars) - (SO.OBJECT_USES - 1)) < 1e-9, "the server spends a use on a barricade a savage burned on")
    mp = "client"; sendCmd = {}
    SO.requestSpend(near2, bbars)
    check(sendCmd[1].args.kind == "barricade" and sendCmd[1].args.idx == 1, "the client's spend request names kind and index")
    mp = "sp"
end

-- ------------------------------------------------------------- the burns ----
-- Next update: doors burn from the client door watcher (the E key opens a
-- door from Java with no Lua action), not from ISOpenCloseDoor:complete.
local C = WTAGarou.SilverObjectsClient
local wolf = newPlayer("W")
SO.coat(door)
local act = ISOpenCloseDoor:new(wolf, door)
act:complete()
check(door.open == true and not burned(wolf), "ISOpenCloseDoor itself no longer burns (no double burn with the watcher)")
door.open = false
check(C.doorOpened(wolf, door) and burned(wolf) and #announced == 1, "a bare Garou hand burns when the watcher sees a coated door open")
check(SO.left(door) == SO.OBJECT_USES - 1, "the burn spends one use")
reset(wolf)
local human = newPlayer("H", { garou = false })
check(not C.doorOpened(human, door) and not burned(human), "a human opens a coated door unharmed")
local gloved = newPlayer("G"); gloved.worn = { newItem("Base.Gloves_LeatherGloves") }
gloved.worn[1].loc = "Hands"
local before = SO.left(door)
check(not C.doorOpened(gloved, door) and not burned(gloved) and SO.left(door) == before, "gloves protect and spend nothing")
local plain = newDoor(newSquare(50, 50, 0, false), nil)
check(not C.doorOpened(wolf, plain) and not burned(wolf), "an uncoated door is unchanged")
local farWolf = newPlayer("FW"); farWolf.x, farWolf.y = 14.5, 10.5
check(not C.doorOpened(farWolf, door) and not burned(farWolf), "a Garou 4 tiles away did not open it")
-- both hands can be picked
ZR = 0; reset(wolf); C.doorOpened(wolf, door); local first = wolf.parts[1].burn > 0
ZR = 1; reset(wolf); C.doorOpened(wolf, door); local second = wolf.parts[2].burn > 0
check(first and second, "either hand can burn")
reset(wolf)
-- the watcher itself: first look only records, shut -> open fires once
do
    wolf.local_ = true
    function wolf:isLocalPlayer() return true end
    function wolf:getCurrentSquare() return inside end
    for _, sq in pairs(cellSquares) do function sq:getMovingObjects() return jlist({}) end end
    SO.coat(door); door.open = false
    local function look() for _ = 1, C.WATCH_TICKS do C.watchDoors(wolf) end end
    look(); check(not burned(wolf), "first look only records the door")
    door.open = true; look(); check(burned(wolf), "the watcher burns when the coated door goes shut -> open")
    reset(wolf); look(); check(not burned(wolf), "an already open door does not burn again")
    door.open = false; look(); check(not burned(wolf), "closing does not burn")
    -- somebody closer opened it
    local other = newPlayer("O"); other.x, other.y = 10.5, 10.1
    other.__is = { IsoGameCharacter = true }; function other:isDead() return false end
    function inside:getMovingObjects() return jlist({ other, wolf }) end
    wolf.x, wolf.y = 11.2, 10.5
    door.open = true; look(); check(not burned(wolf), "a door opened by someone closer does not burn this player")
    function inside:getMovingObjects() return jlist({}) end
    wolf.x, wolf.y = 10.5, 10.5; door.open = false; look()
    -- MP client reports, server decides
    mp = "client"; sendCmd = {}
    door.open = true; look()
    check(#sendCmd == 1 and sendCmd[1].command == SO.CMD_TOUCH and sendCmd[1].args.kind == "door" and not burned(wolf), "MP client reports a door touch and burns nobody")
    mp = "server"
    local h = Events.OnClientCommand.handlers[#Events.OnClientCommand.handlers]
    h("WTAGarou", SO.CMD_TOUCH, wolf, sendCmd[1].args)
    check(burned(wolf), "the server burns on a door report")
    reset(wolf)
    h("WTAGarou", SO.CMD_TOUCH, newPlayer("H9", { garou = false }), sendCmd[1].args)
    local farP = newPlayer("FP"); farP.x, farP.y = 30, 30
    h("WTAGarou", SO.CMD_TOUCH, farP, sendCmd[1].args); check(not burned(farP), "server refuses a door report from far away")
    mp = "sp"; door.open = false
end

-- windows with bars
local win = newWindow(inside, outside)
local bars = newBarricade(inside, "bars"); win.barricade = bars
SO.coat(bars)
local wolf2 = newPlayer("W2")
local winAct = ISOpenCloseWindow:new(wolf2, win)
winAct:perform()
check(win.open and #wolf2.opened == 1, "the window still opens")
check(burned(wolf2) and SO.left(bars) == SO.OBJECT_USES - 1, "opening a window with coated bars burns a bare hand (single player)")
reset(wolf2)
winAct:perform(); check(win.open == false and not burned(wolf2), "closing it does not burn")
local plankWin = newWindow(inside, outside); plankWin.barricade = newBarricade(inside, "planks"); SO.coat(plankWin.barricade)
ISOpenCloseWindow:new(wolf2, plankWin):perform()
check(not burned(wolf2), "a coated plank barricade is not opened as a window (planks block it); only bars burn on opening")
local freshWin = newWindow(inside, outside); freshWin.barricade = newBarricade(inside, "bars")
ISOpenCloseWindow:new(wolf2, freshWin):perform(); check(not burned(wolf2), "uncoated bars do not burn")
-- multiplayer: the client reports, the server decides
mp = "client"; sendCmd = {}
win.open = false
ISOpenCloseWindow:new(wolf2, win):perform()
check(#sendCmd == 1 and sendCmd[1].command == SO.CMD_TOUCH and sendCmd[1].args.x == 10, "client sends one touch command")
check(not burned(wolf2), "the client itself burns nobody")
mp = "server"
local handler = Events.OnClientCommand.handlers[#Events.OnClientCommand.handlers]
win.open = false
handler("WTAGarou", SO.CMD_TOUCH, wolf2, sendCmd[1].args)
check(burned(wolf2), "the server burns the Garou")
reset(wolf2)
local far = newPlayer("Far"); far.x = 25; far.y = 25
handler("WTAGarou", SO.CMD_TOUCH, far, { x = 10, y = 10, z = 0 }); check(not burned(far), "server refuses a report from far away")
handler("WTAGarou", SO.CMD_TOUCH, human, { x = 10, y = 10, z = 0 }); check(not burned(human), "server refuses a human")
handler("WTAGarou", SO.CMD_TOUCH, wolf2, { x = 99, y = 99, z = 0 }); check(not burned(wolf2), "server refuses a square with no coated bars")
handler("WTAGarou", "Other", wolf2, { x = 10, y = 10, z = 0 }); check(not burned(wolf2), "unknown command is ignored")
mp = "sp"

-- savage spend command
SO.coat(door); local u = SO.left(door)
mp = "server"; local near = newPlayer("N"); near.x, near.y = 12, 12
handler("WTAGarou", SO.CMD_SPEND, near, { x = 10, y = 10, z = 0 })
check(SO.left(door) == u - 1, "server spends a use for a savage near the player")
far.x, far.y = 45, 45
handler("WTAGarou", SO.CMD_SPEND, far, { x = 10, y = 10, z = 0 }); check(SO.left(door) == u - 1, "server refuses a spend from a player 20+ tiles away")
mp = "client"; sendCmd = {}
check(SO.requestSpend(near, door) == true and #sendCmd == 1 and sendCmd[1].command == SO.CMD_SPEND, "a client asks the server to spend")
mp = "sp"; u = SO.left(door); SO.requestSpend(near, door); check(SO.left(door) == u - 1, "single player spends directly")

-- ------------------------------------------------- barricade take-down ------
local bwin = newWindow(inside, outside)
local pl = newBarricade(inside, "planks"); bwin.barricade = pl
SO.coat(pl)
local wolf3 = newPlayer("W3")
ISUnbarricadeAction:new(wolf3, bwin):complete()
check(burned(wolf3), "taking down a coated barricade burns a bare Garou hand")
local plank = wolf3.items[#wolf3.items]
check(A.coatLeft(plank) == SO.OBJECT_USES - 1 and plank.md[A.COAT_MAX_KEY] == 8, "the plank it gives back keeps the remaining coat out of 8")
check(plank.name:find("^Silvered"), "the returned plank is renamed")
check(SO.left(pl) == SO.OBJECT_USES - 1, "the remaining plank stays coated")
local human2 = newPlayer("H2", { garou = false })
ISUnbarricadeAction:new(human2, bwin):complete()
check(not burned(human2) and A.coatLeft(human2.items[#human2.items]) == SO.OBJECT_USES - 1, "a human takes it down unharmed and still gets coated planks")
-- bars give three
local bw2 = newWindow(inside, outside); local bb = newBarricade(inside, "bars"); bw2.barricade = bb; SO.coat(bb)
local w4 = newPlayer("W4")
ISUnbarricadeAction:new(w4, bw2):complete()
check(#w4.items == 3, "three bars came back")
for _, it in ipairs(w4.items) do check(A.coatLeft(it) == 11 and it.md[A.COAT_MAX_KEY] == 12, "every returned bar keeps 7/8 of a metal coat: 11 of 12") end
-- an uncoated barricade is untouched
local bw3 = newWindow(inside, outside); bw3.barricade = newBarricade(inside, "planks")
local w5 = newPlayer("W5"); ISUnbarricadeAction:new(w5, bw3):complete()
check(not burned(w5) and A.coatLeft(w5.items[1]) == 0, "uncoated barricade: no burn, plain planks")
-- a hand-over never exceeds the item's own coat
bw3.barricade = newBarricade(inside, "planks"); bw3.barricade.md[SO.USES_KEY] = 50; bw3.barricade.md[SO.AT_KEY] = hours
local w6 = newPlayer("W6", { garou = false }); ISUnbarricadeAction:new(w6, bw3):complete()
check(A.coatLeft(w6.items[1]) == 8, "returned planks never exceed their own 8 hits")
-- a half-used barricade hands back half-used planks
bw3.barricade = newBarricade(inside, "planks"); SO.coat(bw3.barricade); for _ = 1, 4 do SO.spend(bw3.barricade) end
local w7 = newPlayer("W7", { garou = false }); ISUnbarricadeAction:new(w7, bw3):complete()
check(A.coatLeft(w7.items[1]) == 4, "half a barricade coat gives planks with 4 of 8")

-- ------------------------------------- Next update: coated item put up ------
do
    local bsq = newSquare(70, 70, 0, false)
    local wwin = newWindow(bsq, newSquare(70, 69, 0, true))
    local builder = newPlayer("B", { garou = false }); builder.x, builder.y = 70.5, 70.5
    local plainP = newItem("Base.Plank", { weapon = true, name = "Plank", id = 950 })
    local coatP = newItem("Base.Plank", { weapon = true, name = "Plank", id = 951 })
    A.setCoat = A.setCoat
    SO.setItemCoat(coatP, 8, 8)
    builder.items[1] = plainP; builder.items[2] = coatP        -- the plain one is first in the bag
    function builder:getSecondaryHandItem() return coatP end
    local mk = function() return newBarricade(bsq, "planks") end
    local ba = ISBarricadeAction:new(builder, wwin); ba.newBarricade = function() local b = mk(); b.planks = 1; return b end
    ba:complete()
    check(wwin.barricade and math.abs(SO.left(wwin.barricade) - SO.OBJECT_USES) < 1e-9, "a fully coated plank nailed up gives a fully coated barricade")
    check(A.coatLeft(coatP) == 0 and coatP.name == "Plank", "the coat left the plank in hand even though vanilla took the other plank")
    -- a half-coated plank on top of a coated barricade keeps the stronger coat
    local half = newItem("Base.Plank", { weapon = true, name = "Plank", id = 952 }); SO.setItemCoat(half, 4, 8)
    builder.items[#builder.items + 1] = half
    function builder:getSecondaryHandItem() return half end
    ISBarricadeAction:new(builder, wwin):complete()
    check(math.abs(SO.left(wwin.barricade) - SO.OBJECT_USES) < 1e-9, "a weaker plank does not lower a stronger barricade coat")
    -- plain plank: nothing
    local w2 = newWindow(newSquare(72, 70, 0, false), nil)
    local p2 = newItem("Base.Plank", { weapon = true, name = "Plank", id = 953 })
    builder.items = { p2 }; builder.inv = nil
    function builder:getSecondaryHandItem() return p2 end
    local ba2 = ISBarricadeAction:new(builder, w2); ba2.newBarricade = function() local b = newBarricade(w2.square, "planks"); b.planks = 1; return b end
    ba2:complete(); check(w2.barricade and SO.left(w2.barricade) == 0, "a plain plank makes a plain barricade")
    -- metal bar: 6 of 12 hits is half an object coat
    local w3 = newWindow(newSquare(74, 70, 0, false), nil)
    local bar = newItem("Base.MetalBar", { weapon = true, name = "Metal Bar", metal = true, id = 954 }); SO.setItemCoat(bar, 6, 12)
    function builder:getSecondaryHandItem() return bar end
    local ba3 = ISBarricadeAction:new(builder, w3, false, true); ba3.newBarricade = function() return newBarricade(w3.square, "bars") end
    ba3:complete(); check(w3.barricade and math.abs(SO.left(w3.barricade) - 4) < 1e-9, "a bar with 6 of 12 makes bars with 4 of 8")
end

-- --------------------------------- Next update: bare hand on a barricade ----
do
    local hsq = newSquare(90, 90, 0, false)
    local hwin = newWindow(hsq, newSquare(90, 89, 0, true)); hwin.barricade = newBarricade(hsq, "sheet"); SO.coat(hwin.barricade)
    local puncher = newPlayer("P1"); puncher.x, puncher.y = 90.5, 90.5
    function puncher:isLocalPlayer() return true end
    function puncher:getForwardDirection() return { getX = function() return 0 end, getY = function() return -1 end } end
    local t = 1000; getTimestampMs = function() return t end
    C.onSwing(puncher, nil)
    check(burned(puncher) and math.abs(SO.left(hwin.barricade) - (SO.OBJECT_USES - 1)) < 1e-9, "a bare-hand swing at a coated metal sheet burns and spends a use")
    reset(puncher); C.onSwing(puncher, nil); check(not burned(puncher), "a second swing inside a second does not burn again")
    t = 2500; C.onSwing(puncher, nil); check(burned(puncher), "a swing a second and a half later burns again")
    reset(puncher); t = 5000
    local held = newItem("Base.Crowbar", { weapon = true, metal = true })
    function puncher:getPrimaryHandItem() return held end
    C.onSwing(puncher, nil); check(not burned(puncher), "a weapon in the primary hand does not burn")
    function puncher:getPrimaryHandItem() return nil end
    puncher.worn = { newItem("Base.Gloves_LeatherGloves") }; puncher.worn[1].loc = "Hands"
    t = 7000; C.onSwing(puncher, nil); check(not burned(puncher), "gloves protect from a punch")
    puncher.worn = {}
    local hum = newPlayer("H3", { garou = false }); hum.x, hum.y = 90.5, 90.5
    function hum:isLocalPlayer() return true end
    hum.getForwardDirection = puncher.getForwardDirection
    t = 9000; C.onSwing(hum, nil); check(not burned(hum), "a human punch never burns")
    -- MP: the client reports, the server rate-limits too
    mp = "client"; sendCmd = {}; t = 11000
    C.onSwing(puncher, nil)
    check(#sendCmd == 1 and sendCmd[1].args.kind == "hit" and not burned(puncher), "MP client reports a hit and burns nobody")
    mp = "server"
    local h = Events.OnClientCommand.handlers[#Events.OnClientCommand.handlers]
    t = 12500; h("WTAGarou", SO.CMD_TOUCH, puncher, sendCmd[1].args)  -- one process plays both sides here; check(burned(puncher), "the server burns on a hit report")
    reset(puncher); h("WTAGarou", SO.CMD_TOUCH, puncher, sendCmd[1].args); check(not burned(puncher), "the server refuses two hits inside a second")
    mp = "sp"
end

-- ------------------------------------------------ coat action and vessel ----
local jar = vessel(1.0)
local raw = vessel(0, 1.0)
local empty = vessel(0.1)
check(SO.vesselOk(jar) and not SO.vesselOk(raw) and not SO.vesselOk(empty), "only 0.2 L or more of FINISHED nitrate is a vessel")
local painter = newPlayer("P"); painter.items[1] = raw; painter.items[2] = empty; painter.items[3] = jar
check(SO.findVessel(painter) == jar, "finds the right container")
local cdoor = newDoor(newSquare(60, 60, 0, false), nil)
local ca = WTAGarouCoatAction:new(painter, cdoor, jar, "door")
check(ca:isValid(), "coat action is valid with a vessel and a door")
check(ca:complete() == true and SO.left(cdoor) == SO.OBJECT_USES, "completing the action coats the door")
check(math.abs(jar.fluid.done - 0.8) < 1e-9, "one pour (0.2 L) is taken")
check(#sent >= 1, "the vessel's new amount is sent")
check(A.COAT_FLUID == 0.2, "the pour matches the weapon coat")
check(WTAGarouCoatAction:new(painter, cdoor, empty, "door"):isValid() == false, "no valid action without enough nitrate")
check(WTAGarouCoatAction:new(painter, cdoor, empty, "door"):complete() == false and SO.left(cdoor) == SO.OBJECT_USES, "an empty vessel coats nothing")
-- barricade mode goes through the door or window
local cwin = newWindow(newSquare(61, 60, 0, false), nil); cwin.barricade = newBarricade(cwin.square, "bars")
local cb = WTAGarouCoatAction:new(painter, cwin, jar, "barricade")
check(cb:isValid() and cb:complete() and SO.left(cwin.barricade) == SO.OBJECT_USES and SO.left(cwin) == 0, "barricade mode coats the barricade, not the window")
check(WTAGarouCoatAction:new(painter, newWindow(newSquare(62, 60, 0, false), nil), jar, "barricade"):isValid() == false, "a window with no barricade cannot be coated")
-- wrong kind of object
local junk = base({}, "IsoThumpable", newSquare(63, 60, 0, false), nil)
check(WTAGarouCoatAction:new(painter, junk, jar, "door"):isValid() == false, "a non-door is refused")
-- thumpable doors
local td = base({ __is = { IsoThumpable = true } }, "IsoThumpable", newSquare(64, 60, 0, false), nil)
function td:isDoor() return true end
check(SO.isDoor(td) and SO.kindOf(td) == "door", "a thumpable door counts as a door")

-- ------------------------------------------------------------ wood ----------
local plankItem = newItem("Base.Plank", { weapon = true, name = "Plank", id = 900 })
local bat = newItem("Base.BaseballBat", { weapon = true, name = "Baseball Bat", id = 901 })
local pipe = newItem("Base.Crowbar", { weapon = true, name = "Crowbar", metal = true, id = 902 })
local bottle = newItem("Base.Water", { name = "Water" })
check(A.canCoatWoodWeapon(plankItem) and A.canCoatWoodWeapon(bat), "wooden melee weapons can take the wood coat")
check(not A.canCoatWoodWeapon(pipe) and not A.canCoatWoodWeapon(bottle), "metal weapons and non-weapons cannot")
check(A.canCoatWeapon(pipe) and not A.canCoatWeapon(plankItem), "the metal recipe's own rule is unchanged")
check(A.OnTestCoatWoodInput(plankItem) and not A.OnTestCoatWoodInput(pipe) and A.OnTestCoatWoodInput(jar) and not A.OnTestCoatWoodInput(bottle),
    "wood recipe OnTest: wood weapon or a filled vessel, nothing else")
check(A.OnTestCoatInput(pipe) and not A.OnTestCoatInput(plankItem), "metal recipe OnTest unchanged")
check(A.WOOD_COAT_HITS == 8 and A.WOOD_COAT_HITS < A.COAT_HITS, "wood has 8 uses, fewer than metal")
check(A.WOOD_COAT_CONDITION_FRACTION > A.COAT_CONDITION_FRACTION, "wood loses more condition than metal")
local function recipeData(items) return { getAllKeepInputItems = function() return jlist(items) end } end
plankItem.cond, plankItem.condMax = 10, 10
function plankItem:getCondition() return self.cond end
function plankItem:getConditionMax() return self.condMax end
function plankItem:setCondition(v) self.cond = v end
check(A.OnCoatWoodWeapon(recipeData({ plankItem, jar }), painter) == 1, "the wood recipe coats the weapon and not the vessel")
check(A.coatLeft(plankItem) == 8 and plankItem.name == "Silvered Plank (8)", "a coated plank has 8 hits and says so")
check(plankItem.cond == 8, "and lost 15 percent of 10 condition, rounded (2)")
check(S.itemIsSilver and S.itemIsSilver(plankItem), "a coated plank counts as silver for bare-hand burns")
A.spendCoat(plankItem); check(A.coatLeft(plankItem) == 7, "hits spend as a weapon coat does")
local tl = A.tooltipLine(plankItem); check(tl and tl:find("7 of 8"), "the tooltip line says 7 of 8 on wood")
A.OnCoatWoodWeapon(recipeData({ plankItem }), painter)
check(plankItem.name == "Silvered Plank (8)" and plankItem.md[A.COAT_NAME_KEY] == "Plank", "re-coating resets and does not stack the name")
for _ = 1, 8 do A.spendCoat(plankItem) end
check(A.coatLeft(plankItem) == 0 and plankItem.name == "Plank" and plankItem.md[A.COAT_MAX_KEY] == nil, "wears off after 8 hits and restores the name")
-- metal recipe unchanged: 12 hits, 10 percent
local crow = pipe; crow.cond, crow.condMax = 100, 100
function crow:getCondition() return self.cond end
function crow:getConditionMax() return self.condMax end
function crow:setCondition(v) self.cond = v end
check(A.OnCoatWeapon(recipeData({ crow, jar }), painter) == 1 and A.coatLeft(crow) == 12 and crow.cond == 90, "the metal recipe still gives 12 hits and costs 10 percent")
check(A.tooltipLine(crow):find("12 of 12"), "metal tooltip says 12 of 12")
-- the custom inventory command is gone; recipes carry the shortcut
check(SO.canCoatItem == nil and WTAGarou.SilverObjectsClient.fillInventoryMenu == nil and WTAGarou.SilverObjectsClient.onCoatItem == nil,
    "no separate inventory command for weapons")
check(WTAGarouCoatAction:new(painter, plankItem, jar, "weapon"):isValid() == false, "the coat action no longer has a weapon mode")
check(Events.OnFillInventoryObjectContextMenu == nil or #Events.OnFillInventoryObjectContextMenu.handlers == 0, "the objects menu adds nothing to the inventory menu")

-- ----------------------------------------------------------- recipe list ----
do
    local f = io.open(root .. "/42/media/scripts/silver_recipes.txt"):read("*a")
    local coat = f:match("craftRecipe WTAGarou_CoatSilverNitrate.-\n}") or f
    check(coat:find("Base.MetalBar;", 1, true), "Steel Rod is in the coat recipe's explicit list")
    local wood = f:match("craftRecipe WTAGarou_CoatSilverNitrateWood.-\n    }\n") or ""
    check(wood ~= "", "the wood recipe exists")
    check(wood:find("OnTest = WTAGarou.SilverAmmo.OnTestCoatWoodInput", 1, true) and wood:find("OnCreate = WTAGarou.SilverAmmo.OnCoatWoodWeapon", 1, true), "wood recipe hooks")
    check(wood:find("Time = 150", 1, true) and wood:find("Tags = InHandCraft", 1, true) and wood:find("-fluid 0.2 [WTAGarou_SilverNitrate]", 1, true), "wood recipe: same time, hand craft and pour as the metal one")
    check(wood:find("item 1 [*] mode:keep flags[ItemIsFluid]", 1, true), "wood recipe keeps the vessel")
    local list = wood:match("item 1 %[(Base%.[^%]]+)%] mode:keep")
    check(list and list:find("Base.Plank;", 1, true) and list:find("Base.BaseballBat;", 1, true) and list:find("Base.Broom;", 1, true), "wood list has planks, bats and brooms")
    local metalList = coat:match("item 1 %[(Base%.[^%]]+)%]")
    local overlap = {}
    for name in list:gmatch("Base%.[%w_]+") do if (";" .. metalList .. ";"):find(";" .. name .. ";", 1, true) then overlap[#overlap + 1] = name end end
    check(#overlap == 0, "no item is in both recipe lists: " .. table.concat(overlap, ","))
    local tr = io.open(root .. "/42/media/lua/shared/Translate/EN/Recipes.json"):read("*a")
    check(tr:find("WTAGarou_CoatSilverNitrateWood", 1, true) and tr:find("Recipe_WTAGarou_CoatSilverNitrateWood", 1, true), "wood recipe is named")
end

-- ------------------------------------------------------------- savage -------
dofile(root .. "/42/media/lua/shared/WTAGarouSavage.lua")
dofile(root .. "/42/media/lua/shared/WTAGarouSavageBrain.lua")
local SV = WTAGarou.Savage
local B = SV.Brain
check(B and B.doorBurn and B.actOn, "savage brain has the door burn")
local function zed(health)
    local z = { hp = health or 1.0, md = {} }
    function z:getHealth() return self.hp end
    function z:setHealth(v) self.hp = v end
    function z:getModData() return self.md end
    return z
end
SV.Registry = SV.Registry or {}
SV.Key = function() return "k1" end
local nowMs = 5000
SV.NowMs = function() return nowMs end
SV.Log = function() end
local rec = { variant = "Crinos" }
local sdoor = newDoor(newSquare(70, 70, 0, false), nil); SO.coat(sdoor)
local z = zed(5.0)
local plan = SV.HealthPlan("Crinos", SV.HealthScale())
local open = B.actOn(z, sdoor, "door", "Crinos", z.md, rec)
check(open == "open" and sdoor.open, "a Crinos still opens the door")
check(z.hp < 5.0 and math.abs((5.0 - z.hp) - math.min(5.0 - plan * SV.SCATTER_FLOOR, plan * SV.SCATTER_HIT_FRACTION)) < 1e-6, "and burns as on scattered silver")
check(z.md.sLimpUntil == nil and z.md.sHp == z.hp, "opening a coated door does NOT make it limp, and it records its health")
check(SO.left(sdoor) == SO.OBJECT_USES - 1, "the door spent a use")
-- the floor holds
local weak = zed(plan * SV.SCATTER_FLOOR * 0.5)
local sdoor2 = newDoor(newSquare(71, 70, 0, false), nil); SO.coat(sdoor2)
B.actOn(weak, sdoor2, "door", "Crinos", weak.md, rec)
check(weak.hp > 0 and weak.hp <= plan * SV.SCATTER_FLOOR * 0.5, "a weak savage is never killed by a door")
-- no hands, no door: a wolf bashes and is not burned
local sdoor3 = newDoor(newSquare(72, 70, 0, false), nil); SO.coat(sdoor3)
local lupus = zed(5.0)
local thumped
lupus.setThumpTarget = function(_, o) thumped = o end
local act3 = B.actOn(lupus, sdoor3, "door", "Lupus", lupus.md, { variant = "Lupus" })
check(act3 ~= "open" and lupus.hp == 5.0 and SO.left(sdoor3) == SO.OBJECT_USES, "a Lupus never opens it and takes no burn")
-- a locked door is bashed, not burned
local sdoor4 = newDoor(newSquare(73, 70, 0, false), nil); SO.coat(sdoor4); sdoor4.locked = true
function sdoor4:isLocked() return true end
local z4 = zed(5.0); z4.setThumpTarget = function() end
local act4 = B.actOn(z4, sdoor4, "door", "Crinos", z4.md, rec)
check(act4 == "thump" and z4.hp == 5.0 and SO.left(sdoor4) == SO.OBJECT_USES, "a locked coated door is bashed with no burn")
-- an uncoated door: nothing
local sdoor5 = newDoor(newSquare(74, 70, 0, false), nil); local z5 = zed(5.0)
B.actOn(z5, sdoor5, "door", "Crinos", z5.md, rec); check(z5.hp == 5.0, "an uncoated door never burns a savage")
-- old signature still works
local sdoor6 = newDoor(newSquare(75, 70, 0, false), nil); SO.coat(sdoor6); local z6 = zed(5.0)
B.actOn(z6, sdoor6, "door", "Crinos"); check(sdoor6.open and z6.hp == 5.0, "the old four-argument call opens and does not burn")
-- ------------------------------------------- coated barricades and bars ----
local function barricaded(x, y, kind, coated, planks)
    local sq = newSquare(x, y, 0, true)
    local w = newWindow(sq, nil)
    local b = newBarricade(sq, kind); b.owner = w; w.barricade = b; b.planks = planks or 2
    if coated then SO.coat(b) end
    return w, b
end
local function zed2()
    local zz = zed(5.0); zz.thumps = {}
    function zz:setThumpTarget(t) self.thumps[#self.thumps + 1] = t or "nil" end
    return zz
end
local function nothumpTarget(zz) for _, t in ipairs(zz.thumps) do if t ~= "nil" then return false end end return true end
do
    local w, b = barricaded(90, 90, "planks", true)
    local zc = zed2()
    check(B.obstacleAction(w, "window", true, zc) == "unbarricade", "a savage with hands takes planks off rather than bashing them")
    check(B.obstacleAction(w, "window", true) == "thump", "no savage given: the old answer")
    check(B.obstacleAction(w, "window", false, zc) == "thump", "a wolf has no hands and bashes planks")
    local wb, bars = barricaded(91, 90, "bars", false); local ws, sheet = barricaded(92, 90, "sheet", false)
    check(B.obstacleAction(wb, "window", true, zc) == "thump" and B.obstacleAction(ws, "window", true, zc) == "thump", "bars and a metal sheet are bashed, not unbarricaded")
    local dbar = newDoor(newSquare(93, 90, 0, false), nil); local db = newBarricade(dbar.square, "planks"); db.owner = dbar; dbar.barricade = db
    check(B.obstacleAction(dbar, "door", true, zc) == "unbarricade", "a barricaded door is unbarricaded the same way")

    -- coated planks: one plank off, one burn, no limp, then abandoned
    local u0 = SO.left(b)
    local act = B.actOn(zc, w, "window", "Crinos", zc.md, rec)
    check(act == "unbarricade" and b.planks == 1, "the Crinos took one plank off (single player)")
    check(zc.hp < 5.0 and zc.md.sLimpUntil == nil, "and was burned without limping")
    check(math.abs(SO.left(b) - (u0 - 1)) < 1e-9, "the coat spent a use")
    check(zc.md.sAvoid and next(zc.md.sAvoid) ~= nil, "the savage remembers the barricade")
    local hpAfter = zc.hp
    nowMs = nowMs + 1000
    B.actOn(zc, w, "window", "Crinos", zc.md, rec)
    check(b.planks == 1 and zc.hp == hpAfter, "inside the plank cooldown nothing more happens")
    local ctxAvoid = { who = zc, avoid = zc.md.sAvoid }
    local found = B.findObstacle(90.5, 90.5, 0, 0, -1, 0, 3, 0.3, 0, true, ctxAvoid)
    check(found == nil, "the entry seeker no longer picks a barricade that burned it")
    check(B.findObstacle(90.5, 90.5, 0, 0, -1, 0, 3, 0.3, 0, true, { who = zc }) == w, "without the memory it would")
    -- the memory ends with the coat
    hours = hours + 100
    check(B.findObstacle(90.5, 90.5, 0, 0, -1, 0, 3, 0.3, 0, true, ctxAvoid) == w and next(zc.md.sAvoid) == nil, "when the coat is gone it is a normal barricade again")
    hours = 100

    -- plain planks: all of them come off, no burn
    local w2, b2 = barricaded(94, 90, "planks", false)
    local zp = zed2()
    B.actOn(zp, w2, "window", "Crinos", zp.md, rec); nowMs = nowMs + 3100
    B.actOn(zp, w2, "window", "Crinos", zp.md, rec)
    check(b2.removed == true and w2.barricade == nil and zp.hp == 5.0 and zp.md.sAvoid == nil, "plain planks: both come off, no burn, nothing avoided")
    -- a barricade the savage cannot take down by hand is bashed
    local w3, b3 = barricaded(95, 90, "planks", false)
    local zw = zed2()
    B.actOn(zw, w3, "window", "Lupus", zw.md, { variant = "Lupus" })
    check(b3.planks == 2 and zw.thumps[1] == b3, "a wolf bashes the barricade (the thump target is the barricade)")

    -- coated bars and a coated barricade bashed by a wolf: no attack at all
    local w4, b4 = barricaded(96, 90, "bars", true)
    local zb = zed2()
    local ub = SO.left(b4)
    local actb = B.actOn(zb, w4, "window", "Lupus", zb.md, { variant = "Lupus" })
    check(actb == "thump" and nothumpTarget(zb), "a wolf does not start bashing coated bars")
    check(zb.hp < 5.0 and zb.md.sLimpUntil == nil and math.abs(SO.left(b4) - (ub - 1)) < 1e-9, "it takes the one burn, no limp, and the coat spends a use")
    check(B.avoided(zb.md.sAvoid, w4) == true, "and it will not choose those bars again")
    local w5, b5 = barricaded(97, 90, "sheet", true)
    local zs = zed2(); B.actOn(zs, w5, "window", "Crinos", zs.md, rec)
    check(nothumpTarget(zs) and zs.hp < 5.0 and B.avoided(zs.md.sAvoid, w5), "a coated metal sheet: one burn, no bash, avoided")
    local w6, b6 = barricaded(98, 90, "bars", false)
    local zu = zed2(); B.actOn(zu, w6, "window", "Lupus", zu.md, { variant = "Lupus" })
    check(zu.thumps[1] == b6 and zu.hp == 5.0, "uncoated bars are bashed as before")
    -- a locked, coated door with no barricade is bashed: the coat is on the handle only
    local ld = newDoor(newSquare(99, 90, 0, false), nil); SO.coat(ld); ld.locked = true
    local zl = zed2(); B.actOn(zl, ld, "door", "Lupus", zl.md, { variant = "Lupus" })
    check(zl.thumps[1] == ld and zl.hp == 5.0 and SO.left(ld) == SO.OBJECT_USES, "a coated locked door is bashed with no burn")
    -- a coated barricaded door
    local bd = newDoor(newSquare(100, 90, 0, false), nil); local bdb = newBarricade(bd.square, "planks"); bdb.owner = bd; bd.barricade = bdb; SO.coat(bdb)
    local zd = zed2(); B.actOn(zd, bd, "door", "Lupus", zd.md, { variant = "Lupus" })
    check(nothumpTarget(zd) and zd.hp < 5.0 and B.avoided(zd.md.sAvoid, bd), "a coated barricade on a door works like one on a window")

    -- multiplayer: the client asks, the server removes the plank
    mp = "client"; sendCmd = {}
    local w7, b7 = barricaded(101, 90, "planks", false)
    local zm = zed2(); local mpl = newPlayer("MP"); mpl.x, mpl.y = 101.5, 91.5
    getPlayer = function() return mpl end
    nowMs = nowMs + 5000
    B.actOn(zm, w7, "window", "Crinos", zm.md, rec)
    check(b7.planks == 2 and #sendCmd == 1 and sendCmd[1].command == B.CMD_REMOVE_PLANK and sendCmd[1].args.x == 101 and sendCmd[1].args.idx == 1,
        "multiplayer: the client does not touch the barricade, it sends a request with its square and index")
    mp = "sp"
    getPlayer = nil
end
-- server side of the plank request
do
    package.loaded["WTAGarouSavageServer"] = nil
    local okLoad = pcall(dofile, root .. "/42/media/lua/server/WTAGarouSavageServer.lua")
    local D = SV.Director
    check(D and D.removePlank, "the director exposes removePlank")
    check(okLoad, "the savage server file loads in the test")
    local srv = io.open(root .. "/42/media/lua/server/WTAGarouSavageServer.lua"):read("*a")
    check(srv:find('command == "SavageRemovePlank"', 1, true) and srv:find("function D.removePlank", 1, true), "the server handles SavageRemovePlank")
    if D and D.removePlank then
        local w, b = barricaded(110, 90, "planks", false)
        local pl = newPlayer("PL"); pl.x, pl.y = 110.5, 92.5
        mp = "server"
        check(D.removePlank(pl, { x = 110, y = 90, z = 0, idx = 1 }) == true and b.planks == 1, "the server takes a plank off")
        check(D.removePlank(pl, { x = 110, y = 90, z = 0, idx = 1 }) == false and b.planks == 1, "and not twice in a row from one sender")
        local farp = newPlayer("FP"); farp.x, farp.y = 200, 200
        check(D.removePlank(farp, { x = 110, y = 90, z = 0, idx = 1 }) == false, "refuses a sender who is far away")
        local wb, bars = barricaded(111, 90, "bars", false)
        local pl2 = newPlayer("PL2"); pl2.x, pl2.y = 111.5, 92.5
        check(D.removePlank(pl2, { x = 111, y = 90, z = 0, idx = 1 }) == false and not bars.removed, "refuses bars: only planks come off by hand")
        mp = "sp"
    end
end

-- module absent: no error
local saved = WTAGarou.SilverObjects; WTAGarou.SilverObjects = nil
local sdoor7 = newDoor(newSquare(76, 70, 0, false), nil); local z7 = zed(5.0)
check(pcall(B.actOn, z7, sdoor7, "door", "Crinos", z7.md, rec), "no silver objects module: no error")
WTAGarou.SilverObjects = saved

print("silver_objects_test: " .. n .. " checks passed")

-- Next update: short menu line
do
    local C2 = WTAGarou.SilverObjectsClient
    local od = newDoor(newSquare(95, 95, 0, true), nil); SO.coat(od)
    local idd = newDoor(newSquare(96, 96, 0, false), nil); SO.coat(idd)
    check(C2.stateText(od, "Barricade") == "Silvered Barricade: 72 hours left", "outdoors: name and hours left")
    check(C2.stateText(idd, "Door") == "Silvered Door", "indoors: name only")
    check(C2.stateText(newDoor(newSquare(97, 97, 0, false), nil), "Door") == nil, "no line on a plain object")
    print("silver_objects_test: menu lines ok")
end
