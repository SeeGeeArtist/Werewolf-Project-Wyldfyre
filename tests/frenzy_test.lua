-- Next update: the Frenzy state. Lua 5.1 mocks shaped like the engine; this
-- tests our trigger, weighting and queueing logic, not the game.
local root = assert(arg[1], "supply WTAGarou directory")
package.path = root .. "/42/media/lua/shared/?.lua;" .. package.path
local checks = 0
local function check(ok, message) checks = checks + 1; if not ok then error("FAIL: " .. message, 2) end end

local clock = 1000
getTimestampMs = function() return clock * 1000 end
getTimestamp = function() return math.floor(clock) end
isClient = function() return false end
isServer = function() return true end
Events = setmetatable({}, { __index = function(t, k) t[k] = { Add = function() end }; return t[k] end })
local logged = {}
local realPrint = print
print = function(...) local t = {} for i = 1, select("#", ...) do t[#t + 1] = tostring(select(i, ...)) end logged[#logged + 1] = table.concat(t, " ") end
require "WTAGarouDefinitions"
require "WTAGarouState"
dofile(root .. "/42/media/lua/shared/WTAGarouFrenzy.lua")
local Fz = WTAGarou.Frenzy
WTAGarou.NowSeconds = function() return clock end

-- Next update: disabled and hidden. Nothing starts, not even the cheat.
check(Fz.DISABLED == true, "the Frenzy state ships disabled")
SandboxVars = { WTAGarou = { FrenzyState = true } }
check(Fz.enabled() == false, "disabled even if an old save has FrenzyState on")
check(Fz.start({}, {}, clock, 9, "cheat") == false and next(Fz.active) == nil, "the cheat refuses while disabled")
SandboxVars = nil
do
    local f = io.open(root .. "/42/media/sandbox-options.txt"):read("*a")
    check(not f:find("WTAGarou.FrenzyState", 1, true) and not f:find("WTAGarou.FrenzyDuration", 1, true), "the Frenzy sandbox options are hidden")
    check(f:find("WTAGarou.FrenzyDream", 1, true) ~= nil, "the Frenzy Dream option stays")
    local src = io.open(root .. "/42/media/lua/shared/WTAGarouFrenzy.lua"):read("*a")
    check(not src:find("RequestTransform", 1, true), "the frenzy never asks for the Crinos shift")
end
-- the rest tests the logic as it would run when switched back on
Fz.DISABLED = false

local sent = {}
WTAGarou.Net = { ToClient = function(p, cmd, args) table.insert(sent, { cmd = cmd, args = args }) end }

-- ---------------------------------------------------------------- pure -----
local base = { form = "Crinos", rage = 95, hunger = 0.1, now = 5000, lastAt = nil }
local function with(o) local c = {} for k, v in pairs(base) do c[k] = v end for k, v in pairs(o) do c[k] = v end return c end
check(Fz.shouldStart(with({})) == true, "Crinos at Rage 95 can frenzy")
check(Fz.shouldStart(with({ rage = 89 })) == false, "Crinos at Rage 89 is calm")
check(Fz.shouldStart(with({ form = "Homid" })) == false, "high Rage in Homid alone does not")
check(Fz.shouldStart(with({ form = "Homid", rage = 0, hunger = 0.45 })) == true, "very hungry in any form can frenzy")
check(Fz.shouldStart(with({ form = "Homid", rage = 0, hunger = 0.44 })) == false, "just under Very Hungry does not")
check(Fz.unit(45) == 0.45 and Fz.unit(0.3) == 0.3 and Fz.unit(-1) == 0 and Fz.unit(nil) == 0, "unit() normalises stats")
check(Fz.shouldStart(with({ lastAt = 4800 })) == false, "5 minute cooldown")
check(Fz.shouldStart(with({ lastAt = 4600 })) == true, "cooldown over")
check(Fz.shouldStart(with({ asleep = true })) == false and Fz.shouldStart(with({ dreaming = true })) == false
    and Fz.shouldStart(with({ active = true })) == false and Fz.shouldStart(with({ dead = true })) == false, "busy states never start")

-- weights and pick
local w = Fz.weights({ hunger = 0.6, anxiety = 0, rage = 0, haveFood = true, haveZombie = true, beast = true })
check(w.eat > w.walk and w.attack == 0, "hungry and calm: eat beats walk, no attack at Rage 0")
w = Fz.weights({ hunger = 0.6, anxiety = 0, rage = 0, haveFood = false, haveZombie = false, beast = true })
check(w.eat == 0 and w.attack == 0 and w.walk > 0, "no food, no zombie: only walk")
w = Fz.weights({ hunger = 0, anxiety = 0, rage = 100, haveFood = true, haveZombie = true, beast = true })
check(w.attack > w.walk and w.eat == 0, "full Rage: attack beats walk; not hungry means no eat")
w = Fz.weights({ hunger = 0, anxiety = 0, rage = 100, haveFood = true, haveZombie = true, beast = false })
check(w.attack == 0, "a non-beast never attacks")
local a1 = Fz.weights({ hunger = 0, anxiety = 0, rage = 0, haveFood = false, haveZombie = false })
local a2 = Fz.weights({ hunger = 0, anxiety = 1, rage = 0, haveFood = false, haveZombie = false })
check(a2.walk > a1.walk, "anxiety raises walk")
check(Fz.pick({ eat = 0, walk = 0, attack = 0 }, 0.5) == nil, "all zero picks nothing")
check(Fz.pick({ eat = 1, walk = 1, attack = 2 }, 0.0) == "eat" and Fz.pick({ eat = 1, walk = 1, attack = 2 }, 0.3) == "walk"
    and Fz.pick({ eat = 1, walk = 1, attack = 2 }, 0.9) == "attack" and Fz.pick({ eat = 1, walk = 1, attack = 2 }, 0.999) == "attack", "pick follows the weights")
check(Fz.pick({ eat = 0, walk = 1, attack = 0 }, 0.99) == "walk", "a zero weight is never picked")
check(Fz.foodScore({ rotten = true, hunger = 0.5 }) == nil and Fz.foodScore({ hunger = 0 }) == nil
    and Fz.foodScore({ hunger = 0.2, meat = true }) > Fz.foodScore({ hunger = 0.5 }), "foodScore: no rotten or empty food; meat beats a bigger non-meat")

-- ---------------------------------------------------------------- server -----
local function newPlayer()
    local p = { dead = false, sleeping = false, hunger = 0.1 }
    function p:isDead() return self.dead end
    function p:isAsleep() return self.sleeping end
    function p:getStats() local s = self; return { get = function(_, k) return k == "HUNGER" and s.hunger or 0 end } end
    return p
end
CharacterStat = { HUNGER = "HUNGER", PANIC = "PANIC", STRESS = "STRESS" }
local function roll(v) ZombRand = function() return math.floor(v * 1000) end end

-- sandbox off: nothing starts naturally
roll(0); SandboxVars = nil
local p, d = newPlayer(), { form = "Crinos", rage = 100 }
clock = clock + 1000; Fz.step(p, d, clock, false, false)
check(not Fz.isActive(p), "sandbox option off: no natural frenzy")

-- on: the roll decides, the check interval spaces it
SandboxVars = { WTAGarou = { FrenzyState = true, FrenzyDuration = 30 } }
roll(0.5); clock = clock + 6; Fz.step(p, d, clock, false, false)
check(not Fz.isActive(p), "a roll of 50% misses (10% chance)")
Fz.step(p, d, clock + 1, false, false); check(d.frenzyCheckAt == clock, "no second roll inside 5 s")
roll(0.05); clock = clock + 6; Fz.step(p, d, clock, false, false)
check(Fz.isActive(p) and sent[1].args.stage == "start" and sent[1].args.seconds == 30, "a hit starts a frenzy for the sandbox seconds")
check(d.lastFrenzyAt == clock, "start time remembered for the cooldown")
Fz.step(p, d, clock + 10, false, false); check(Fz.isActive(p), "still frenzied before the end")
Fz.step(p, d, clock + 31, false, false)
check(not Fz.isActive(p) and sent[#sent].args.stage == "stop", "ends on time with a stop message")
roll(0.01); clock = clock + 100; Fz.step(p, d, clock, false, false)
check(not Fz.isActive(p), "cooldown stops an immediate second frenzy")

-- sleep and dream end or block it
local p2, d2 = newPlayer(), { form = "Crinos", rage = 100 }
Fz.start(p2, d2, clock, 20, "test")
Fz.step(p2, d2, clock + 1, true, false)
check(not Fz.isActive(p2), "falling asleep ends a frenzy")
local p3, d3 = newPlayer(), { form = "Crinos", rage = 100 }
roll(0); clock = clock + 6; Fz.step(p3, d3, clock, false, true)
check(not Fz.isActive(p3), "never starts during a Frenzy Dream")
local p4, d4 = newPlayer(), { form = "Crinos", rage = 100 }
Fz.start(p4, d4, clock, 20, "test"); p4.dead = true; Fz.step(p4, d4, clock + 1, false, false)
check(not Fz.isActive(p4), "death clears it")

-- hunger read from the stat
local p5, d5 = newPlayer(), { form = "Homid", rage = 0 }; p5.hunger = 0.5
roll(0); clock = clock + 6; Fz.step(p5, d5, clock, false, false)
check(Fz.isActive(p5), "Very Hungry in Homid starts a frenzy")

-- cheat start ignores the toggle
SandboxVars = nil
local p6, d6 = newPlayer(), { form = "Homid", rage = 0 }
sent = {}
Fz.start(p6, d6, clock, 12, "cheat")
check(Fz.isActive(p6) and sent[1].args.seconds == 12, "cheat start ignores the option and the form")

-- ---------------------------------------------------------------- client -----
local queued, transforms, ate, swings = {}, {}, {}, 0
ISTimedActionQueue = { add = function(a) table.insert(queued, a) end,
    isPlayerDoingAction = function(pl) return pl.doing == true end }
ISPathFindAction = { pathToLocationF = function(_, pl, x, y, z) return { kind = "path", x = x, y = y, z = z } end }
ISInventoryPaneContextMenu = { eatItem = function(item) table.insert(ate, item) end }
instanceof = function(o, cls) return o.cls == cls end
WTAGarou.RequestTransform = function(form) table.insert(transforms, form) end
WTAGarou.HasGarouTrait = function() return true end
local rage = 50
local formNow = "Homid"
WTAGarou.GetData = function() return { rage = rage, form = formNow } end
local zlist = { items = {} }
function zlist:size() return #self.items end
function zlist:get(i) return self.items[i + 1] end
local foodList = { items = {} }
function foodList:size() return #self.items end
function foodList:get(i) return self.items[i + 1] end
local grid = { free = true }
getCell = function()
    return { getGridSquare = function(_, x, y, z)
        return { isFree = function() return grid.free end, getFloor = function() return {} end,
            getWorldObjects = function() return { size = function() return 0 end } end }
    end, getZombieList = function() return zlist end }
end
local function clientPlayer()
    local p = newPlayer()
    p.x, p.y, p.z = 100.5, 100.5, 0
    function p:getX() return self.x end function p:getY() return self.y end function p:getZ() return self.z end
    function p:getPlayerNum() return 0 end
    function p:getInventory() return { getAllEvalRecurse = function(_, pred)
        local out = { items = {} }
        for _, it in ipairs(foodList.items) do if pred(it) then out.items[#out.items + 1] = it end end
        function out:size() return #self.items end function out:get(i) return self.items[i + 1] end
        return out end } end
    function p:Say(t) self.said = t end
    function p:faceThisObject() self.faced = true end
    function p:pressedAttack(v) if v then swings = swings + 1 end self.attacking = v end
    function p:pressedMovement() return self.moving == true end
    function p:pressedCancelAction() return false end
    return p
end
local function food(name, hunger, meat, rotten)
    return { cls = "Food", isRotten = function() return rotten == true end, getHungChange = function() return -hunger end,
        getFoodType = function() return meat and "Meat" or "NoExplicit" end, name = name }
end
local function zombie(x, y)
    return { dead = false, isDead = function(self) return self.dead end, getX = function() return x end,
        getY = function() return y end, getZ = function() return 0 end }
end
local function tick(p, secs) for _ = 1, math.floor(secs * 2) do clock = clock + 0.5; Fz.clientTick(p) end end

local cp = clientPlayer()
Fz.clientReceive(cp, { stage = "start", seconds = 60 })
check(Fz.running[cp] and cp.said ~= nil, "client starts and the player says a line")
queued = {}; ate = {}
tick(cp, 1)
check(#queued == 0, "first action waits the short delay")

-- walk only: calm, no food, no zombie
roll(0.5); queued = {}; ate = {}
tick(cp, 2)
check(#queued == 1 and queued[1].kind == "path", "calm player: a walk is queued")
local dd = math.sqrt((queued[1].x - 100.5) ^ 2 + (queued[1].y - 100.5) ^ 2)
check(dd >= 5 and dd <= 15, "walk target 6 to 14 tiles away (" .. dd .. ")")
-- busy: no new action
cp.doing = true; queued = {}
tick(cp, 12)
check(#queued == 0, "never queues while the player is already doing an action")
cp.doing = false

-- eat when hungry with food
foodList.items = { food("apple", 0.2, false), food("steak", 0.3, true), food("old", 0.9, false, true) }
cp.hunger = 0.8; roll(0); queued = {}
tick(cp, 9)
check(#ate >= 1 and ate[1].name == "steak", "hungry: eats the meat first, never the rotten food")
foodList.items = {}

-- attack: Next update, no shift; only a werewolf already in Crinos charges
local function cp_attack_none(p) return Fz.running[p] == nil or Fz.running[p].attack == nil end
cp.hunger = 0; rage = 100; zlist.items = { zombie(110.5, 100.5) }
roll(0.99); queued = {}; transforms = {}
tick(cp, 9)
check(#transforms == 0 and cp_attack_none(cp), "attack from Homid does not shift and does not charge")
local before = swings
formNow = "Crinos"
roll(0.99); tick(cp, 9)
local pathed = false for _, a in ipairs(queued) do if a.kind == "path" and a.x == 110.5 then pathed = true end end
check(pathed, "in Crinos it paths toward the zombie")
cp.x = 109.5; cp.moving = false
tick(cp, 1.5)
check(swings > before and cp.faced, "close enough: faces and swings")
check(table.concat(logged, "\n"):find("first swing sent"), "first swing is logged")
-- movement interrupts the charge
cp.moving = true; tick(cp, 1)
local at = swings
cp.moving = false; tick(cp, 1)
check(swings == at, "player movement ends the charge")
-- dead target ends it
-- end
tick(cp, 40)
check(Fz.running[cp] == nil, "the client stops on its own at the end time")

Fz.clientReceive(cp, { stage = "start", seconds = 30 }); Fz.clientReceive(cp, { stage = "stop" })
check(Fz.running[cp] == nil, "stop message ends it")
Fz.clientReceive(cp, { stage = "start", seconds = 30 }); cp.sleeping = true; Fz.clientTick(cp)
check(Fz.running[cp] == nil, "falling asleep ends it on the client")

-- Settings
SandboxVars = nil
check(WTAGarou.Settings.AllowFrenzy() == false, "FrenzyState defaults off")
check(WTAGarou.Settings.FrenzySeconds() == 20, "default duration 20 s")
SandboxVars = { WTAGarou = { FrenzyDuration = 500 } }
check(WTAGarou.Settings.FrenzySeconds() == 120, "duration clamps to 120")
SandboxVars = { WTAGarou = { FrenzyDuration = 1 } }
check(WTAGarou.Settings.FrenzySeconds() == 5, "duration clamps to 5")
SandboxVars = nil

print = realPrint
print(string.format("PASS: %d Frenzy state assertions.", checks))
