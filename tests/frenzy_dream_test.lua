-- Next update: the Frenzy Dream (rules v2: Crinos guarantee, strict order, cheat). Lua 5.1 mocks shaped like the engine; this
-- tests our trigger, timing and message flow, not the game.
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
dofile(root .. "/42/media/lua/shared/WTAGarouFrenzyDream.lua")
local FD = WTAGarou.FrenzyDream

local sent = {}
WTAGarou.Net = { ToClient = function(p, cmd, args) table.insert(sent, { p = p, cmd = cmd, args = args }) end }
local function stages() local t = {} for _, m in ipairs(sent) do t[#t + 1] = m.args.stage end return table.concat(t, ",") end


-- --------------------------------------------------------------- pure -----
local base = { cursed = false, rage = 95, form = "Homid", now = 5000, lastDreamAt = nil }
local function with(over) local c = {} for k, v in pairs(base) do c[k] = v end for k, v in pairs(over) do c[k] = v end return c end
check(FD.shouldDream(with({})) == true, "Garou at Rage 95 dreams")
check(FD.shouldDream(with({ rage = 90 })) == true, "Rage 90 is the threshold")
check(FD.shouldDream(with({ rage = 89 })) == false, "Rage 89 does not dream")
check(FD.shouldDream(with({ form = "Crinos", rage = 0 })) == true, "asleep in Crinos always dreams, even at Rage 0")
check(FD.shouldDream(with({ form = "Crinos", rage = 0, cursed = true, moonExposure = 0 })) == true, "cursed in Crinos always dreams, no moon needed")
check(FD.shouldDream(with({ form = "Lupus", rage = 10 })) == false, "other shifted forms follow the normal Rage rule")
check(FD.shouldDream(with({ form = "Hispo", rage = 95 })) == true, "a shifted form at Rage 95 still dreams (no form skip)")
check(FD.shouldDream(with({ dead = true })) == false, "dead skips")
check(FD.shouldDream(with({ inVehicle = true, pending = true })) == true, "vehicle and pending-shift no longer skip")
check(FD.shouldDream(with({ lastDreamAt = 4950 })) == false, "cooldown blocks a second dream")
check(FD.shouldDream(with({ lastDreamAt = 4950, form = "Crinos" })) == false, "cooldown blocks even Crinos")
check(FD.shouldDream(with({ lastDreamAt = 4880 })) == true, "cooldown ends after 120 s")
check(FD.shouldDream(with({ lastDreamAt = 4950, forced = true })) == true, "the cheat ignores the cooldown")
check(FD.shouldDream(with({ rage = 0, forced = true })) == true, "the cheat ignores Rage")
check(FD.shouldDream(with({ cursed = true, rage = 0, moonExposure = 0.60 })) == true, "cursed at 60% moonlight dreams")
check(FD.shouldDream(with({ cursed = true, rage = 100, moonExposure = 0.59 })) == false, "cursed under 60% does not, whatever the Rage")

-- site picking
local seq, i = { 0, 500, 100, 900, 250, 750 }, 0
local function rand(n) i = i + 1; return seq[(i - 1) % #seq + 1] % n end
local x, y = FD.pickSite(100, 100, 25, 70, function() return true end, rand)
local dist = math.sqrt((x - 100) ^ 2 + (y - 100) ^ 2)
check(x and dist >= 24 and dist <= 71, "picked square lies in the ring (" .. dist .. ")")
check(FD.pickSite(0, 0, 25, 70, function() return false end, rand, 10) == nil, "no valid square gives nil")
local fx, fy, how = FD.findSite(0, 0, function(px, py) return math.sqrt(px * px + py * py) < 40 end, rand)
check(fx and how == "fallback", "falls back to the closer ring when the far ring is all invalid")
check(select(3, FD.findSite(0, 0, function() return true end, rand)) == "ring", "normal case uses the ring")

-- --------------------------------------------------------- step flow -----
local events = {}
local function ev(name) events[#events + 1] = name end
local function order() return table.concat(events, ",") end
local function newPlayer()
    local p = { sleeping = false, dead = false, x = 50.5, y = 60.5, md = {}, stats = { HUNGER = 0.4, FATIGUE = 0.1, DISCOMFORT = 0 }, timer = 0,
        teleportsLand = true }
    function p:isAsleep() return self.sleeping end
    function p:isDead() return self.dead end
    function p:getX() return self.x end
    function p:getY() return self.y end
    function p:getModData() return self.md end
    function p:getBodyDamage() local s = self; return { setHealthFromFoodTimer = function(_, v) s.timer = v; ev("food") end } end
    function p:getStats() local s = self; return { set = function(_, stat, v) s.stats[stat] = v end } end
    function p:getMoodles()
        local s = self
        return { getMoodleLevel = function(_, mt)
            if mt == "FOOD_EATEN" then return s.timer >= 10000 and 4 or 0 end
            if mt == "TIRED" then return s.stats.FATIGUE >= 0.7 and 2 or 0 end
            if mt == "UNCOMFORTABLE" then return s.stats.DISCOMFORT >= 0.5 and 2 or 0 end
            return 0
        end }
    end
    return p
end
CharacterStat = { HUNGER = "HUNGER", FATIGUE = "FATIGUE", DISCOMFORT = "DISCOMFORT" }
WTAGarou.MoodleTypeFor = function(name)
    return ({ FoodEaten = "FOOD_EATEN", Tired = "TIRED", Uncomfortable = "UNCOMFORTABLE" })[name]
end
local worn, tryOnlyAt = 2, nil
local dropCalls = 0
WTAGarou.Clothing = {
    dropUndamaged = function() dropCalls = dropCalls + 1; ev("drop"); if worn > 0 then worn = worn - 1 end; return 3 end,
    stripCandidates = function() local t = {} for _ = 1, worn do t[#t + 1] = {} end return t end,
}
WTAGarou.Wardrobe = { count = function() return 0 end, entriesSince = function() return { { id = 1 } } end }
local killedAt = nil
local site = { 10, 10 }
FD.exteriorOk = function() return true end
local sweepKills = 0
FD.killZombiesNear = function(p, x, y, r) if killedAt then sweepKills = sweepKills + 1; return 0 end ev("kill"); killedAt = { x, y }; return 2 end
local ffOn = true
FD.fastForward = function() return ffOn, "mock" end
WTAGarou.Net = { ToClient = function(p, cmd, args) ev(args.stage); table.insert(sent, { p = p, cmd = cmd, args = args }) end }
WTAGarou.SetRage = function(p, v) ev("rage0") end
sent = {}

local function dataFor(rage, form, cursed, moon)
    return { rage = rage, form = form or "Homid", cursedActive = cursed, moonExposure = moon }
end
-- step the server every 0.5 s for `secs`, optionally landing the teleport
local function run(p, d, secs, land)
    local n = math.floor(secs / 0.5)
    for _ = 1, n do
        clock = clock + 0.5
        FD.step(p, d, clock)
        if land then
            for _, m in ipairs(sent) do
                if m.args.stage == "move" and not m.landed then
                    m.landed = true; p.x, p.y = m.args.x, m.args.y
                end
            end
        end
    end
end
local function reset() events = {}; sent = {}; worn = 2; dropCalls = 0; killedAt = nil end

-- the whole sequence, strict order
reset()
local p = newPlayer(); local d = dataFor(96)
FD.step(p, d, clock)
check(not FD.isActive(p), "awake: no dream")
p.sleeping = true; FD.step(p, d, clock)
check(FD.isActive(p), "falling asleep at Rage 96 starts the dream")
run(p, d, 4.5, true); check(order() == "", "nothing happens before the 5 s of sleep")
run(p, d, 1, true)
check(events[1] == "cue", "the crinos timer sound cue comes first")
run(p, d, 8, true)
check(order():find("^cue,drop,strip,drop,strip,move,kill") ~= nil, "order: cue, strip (retried while clothes remain), move, kill (" .. order() .. ")")
check(dropCalls == 2, "strip repeated until nothing strippable is worn")
check(killedAt[1] == p.x and killedAt[2] == p.y and p.x ~= 50.5, "zombies are killed around the NEW position")
check(d.rage == 96 and not order():find("rage0"), "Rage and stomach untouched while still asleep")
check(FD.isActive(p), "isActive stays true so forced Crinos stands down")
local sweepsBefore = sweepKills
run(p, d, 30, true); check(not order():find("wake"), "stays asleep until the engine wakes them")
check(sweepKills - sweepsBefore >= 1 and sweepKills <= FD.SWEEP_PASSES, "zombie sweep repeats after arriving, a limited number of times (" .. sweepKills .. ")")
p.sleeping = false; run(p, d, 0.5, true)
local o = order()
check(o:find("kill,rage0,food,wake"), "waking: Rage 0, food, then wake message (" .. o .. ")")
check(d.rage == 0 and p.timer == FD.FULL_STOMACH and p.stats.HUNGER == 0, "Rage 0, stomach full, hunger 0")
check(p.stats.FATIGUE == FD.TIRED_FATIGUE and p.stats.DISCOMFORT == FD.UNCOMFORTABLE, "Tired and Uncomfortable stats set")
check(d.lastDreamAt ~= nil and d.dreamForce == nil, "dream time remembered; force flag cleared")
run(p, d, 3.5, true)
check(not FD.isActive(p), "dream ends after the verify step")
local joined = table.concat(logged, "\n")
check(joined:find("full=4 tired=2 uncomfortable=2"), "moodle levels logged after the aftermath")
check(joined:find("3 s after waking: full=4 tired=2 uncomfortable=2"), "verify line logged")

-- cooldown
reset()
d.rage = 99; p.sleeping = false; FD.step(p, d, clock); p.sleeping = true
check(FD.step(p, d, clock + 1) == false, "no second dream inside the 120 s cooldown")
p.sleeping = false; FD.step(p, d, clock + 2)
clock = clock + 130
p.sleeping = true; FD.step(p, d, clock)
check(FD.isActive(p), "a dream is possible again after the cooldown")
p.sleeping = false; FD.step(p, d, clock + 1)
check(not FD.isActive(p) and #events == 0, "waking before the sound cancels with no effect")

-- Crinos guarantee
reset(); clock = clock + 500
local pc = newPlayer(); local dc = dataFor(0, "Crinos")
FD.step(pc, dc, clock); pc.sleeping = true; FD.step(pc, dc, clock)
check(FD.isActive(pc), "asleep in Crinos at Rage 0 dreams")
run(pc, dc, 12, true)
check(order():find("^cue,drop,strip") ~= nil, "Crinos dream runs the same sequence")
pc.sleeping = false; run(pc, dc, 0.5, true); run(pc, dc, 4, true)
local pcu = newPlayer(); local dcu = dataFor(0, "Crinos", true, 0.0)
FD.step(pcu, dcu, clock); pcu.sleeping = true; FD.step(pcu, dcu, clock)
check(FD.isActive(pcu), "cursed in Crinos with no moonlight dreams")

-- cursed by moon
reset(); clock = clock + 500
local pm = newPlayer(); local dm = dataFor(10, "Homid", true, 0.7)
FD.step(pm, dm, clock); pm.sleeping = true; FD.step(pm, dm, clock)
check(FD.isActive(pm), "cursed at 70% moon dreams")
local pm2 = newPlayer(); local dm2 = dataFor(100, "Homid", true, 0.3)
FD.step(pm2, dm2, clock); pm2.sleeping = true
check(FD.step(pm2, dm2, clock) == false, "cursed at 30% moon does not dream at Rage 100")

-- waking after the cue: remaining steps still run in order, pauses removed
reset(); clock = clock + 500
local pw = newPlayer(); local dw = dataFor(100)
FD.step(pw, dw, clock); pw.sleeping = true; FD.step(pw, dw, clock)
run(pw, dw, 5.5, true)
check(order() == "cue", "cue sent")
pw.sleeping = false
run(pw, dw, 5, true)
check(order():find("^cue,drop,strip,drop,strip,move,kill,rage0,food,wake") ~= nil, "woken after the cue: order still strict (" .. order() .. ")")

-- strip retries run out
reset(); clock = clock + 500
WTAGarou.Clothing.stripCandidates = function() return { {} } end
local pr = newPlayer(); local dr = dataFor(100)
FD.step(pr, dr, clock); pr.sleeping = true; FD.step(pr, dr, clock)
run(pr, dr, 12, true)
check(dropCalls == FD.STRIP_RETRIES, "strip stops after " .. FD.STRIP_RETRIES .. " tries")
check(order():find("move,kill") ~= nil, "after the retries it moves on")
check(table.concat(logged, "\n"):find("would not come off"), "unremovable clothing is logged")
WTAGarou.Clothing.stripCandidates = function() local t = {} for _ = 1, worn do t[#t + 1] = {} end return t end

-- arrival wait and timeout
reset(); clock = clock + 500
local pa = newPlayer(); local da = dataFor(100)
FD.step(pa, da, clock); pa.sleeping = true; FD.step(pa, da, clock)
run(pa, da, 12, false)   -- the teleport never lands
check(order():find("move") and not order():find("kill"), "no kill while the sleeper has not arrived")
run(pa, da, 6.5, false)
check(order():find("kill") ~= nil, "after the timeout it clears around the actual position")
check(killedAt[1] == 50.5, "timeout kill uses the real position, not the target")
check(table.concat(logged, "\n"):find("move unconfirmed"), "unconfirmed move is logged")

-- cheat: forced dream
reset(); clock = clock + 500
local pk = newPlayer(); local dk = dataFor(0)
FD.cheat(pk, dk)
check(sent[1].args.stage == "sleep" and sent[1].args.hours == FD.SLEEP_HOURS, "cheat tells the client to fall asleep")
FD.step(pk, dk, clock); check(not FD.isActive(pk), "no dream while still awake")
pk.sleeping = true; FD.step(pk, dk, clock)
check(FD.isActive(pk), "cheat: the next sleep dreams even at Rage 0 and in Homid")
run(pk, dk, 12, true); pk.sleeping = false; run(pk, dk, 0.5, true)
check(dk.dreamForce == nil and dk.lastDreamAt ~= nil, "force flag cleared after waking")
-- cheat while already asleep, inside the cooldown
reset()
local pk2 = newPlayer(); local dk2 = dataFor(0); dk2.lastDreamAt = clock; pk2.sleeping = true
FD.step(pk2, dk2, clock); check(not FD.isActive(pk2), "asleep with cooldown: no dream")
FD.cheat(pk2, dk2); FD.step(pk2, dk2, clock)
check(FD.isActive(pk2), "cheat works when already asleep and ignores the cooldown")

-- sandbox off: natural dreams stop, the cheat still works
SandboxVars = { WTAGarou = { FrenzyDream = false } }
reset(); clock = clock + 500
local ps = newPlayer(); local ds = dataFor(100)
FD.step(ps, ds, clock); ps.sleeping = true
check(FD.step(ps, ds, clock) == false and not FD.isActive(ps), "sandbox switch off: no natural dream")
FD.cheat(ps, ds); FD.step(ps, ds, clock)
check(FD.isActive(ps), "the cheat ignores the sandbox switch")
SandboxVars = nil

-- no site found: still wakes cleanly
FD.exteriorOk = function() return false end
reset(); clock = clock + 500
local pn = newPlayer(); local dn = dataFor(100)
FD.step(pn, dn, clock); pn.sleeping = true; FD.step(pn, dn, clock)
run(pn, dn, 12, true)
check(order() == "cue,drop,strip,drop,strip", "no outdoor square: no move command (" .. order() .. ")")
pn.sleeping = false; run(pn, dn, 0.5, true)
check(dn.rage == 0 and order():find("rage0,food,wake") ~= nil, "no square: still wakes with Rage 0")

-- client side
local cp = newPlayer()
cp.teleportTo = function(self, x, y, z) self.x, self.y = x, y; self.tp = { x, y, z } end
function cp:getVehicle() return nil end
function cp:isSitOnGround() return true end
function cp:setVariable(k, v) self.vars = self.vars or {}; self.vars[k] = v end
FD.clientReceive(cp, { stage = "move", x = 123.5, y = 456.5, z = 0 })
check(cp.tp and cp.tp[1] == 123.5 and cp.tp[2] == 456.5, "client teleports to the sent square")
cp.sleeping = false
FD.clientReceive(cp, { stage = "wake" })
check(cp.vars and cp.vars.forceGetUp == true, "client asks for the get-up when still on the ground after waking")
local cs = newPlayer(); cs.sleeping = true
cs.isSitOnGround = function() return true end; cs.setVariable = cp.setVariable
FD.clientReceive(cs, { stage = "wake" })
check(cs.vars == nil, "client leaves the engine alone while still asleep")
local played = 0
WTAGarou.ShiftSoundsRuntime = { onCountdown = function() played = played + 1 end }
FD.clientReceive(cp, { stage = "cue" })
check(played == 1, "client plays the crinos shift timer sound on the cue")
local exited = 0
local cv = newPlayer(); cv.sleeping = true
cv.teleportTo = cp.teleportTo
local placed = nil
cv.getVehicle = function() return { getSeat = function() return 0 end, exit = function() exited = exited + 1 end,
    setCharacterPosition = function(_, _, seat, where) placed = where end } end
FD.clientReceive(cv, { stage = "move", x = 5.5, y = 6.5, z = 0 })
check(exited == 1 and cv.x == 5.5, "client leaves a vehicle first, then teleports")
check(placed == "outside", "client sets the vanilla outside exit position (no vehicle damage path)")

-- Next update: natural dreams wait for the sleep fast-forward
reset(); clock = clock + 500
ffOn = false
local pf = newPlayer(); local df = dataFor(99)
FD.step(pf, df, clock); pf.sleeping = true
run(pf, df, 20, true)
check(not FD.isActive(pf) and order() == "", "asleep without fast-forward: no dream, no countdown")
check(table.concat(logged, "\n"):find("waiting for the sleep fast%-forward"), "waiting for fast-forward is logged")
df.rage = 10            -- Rage drained while lying there; the onset value counts
ffOn = true; FD.step(pf, df, clock)
check(FD.isActive(pf), "fast-forward starts: the dream is judged with the Rage from when sleep began")
run(pf, df, 4.5, true); check(order() == "", "the 5 s countdown starts at the fast-forward")
ffOn = false; run(pf, df, 0.5, true)
check(not FD.isActive(pf) and order() == "", "fast-forward stops during the countdown: cancelled")
ffOn = true; run(pf, df, 0.5, true)
check(FD.isActive(pf), "fast-forward resumes: the dream re-arms")
run(pf, df, 6, true); check(events[1] == "cue", "then the cue plays")
pf.sleeping = false; run(pf, df, 4, true)
-- judged once per sleep: a failed check does not retry each tick
reset(); clock = clock + 500
local pj = newPlayer(); local dj = dataFor(20)
FD.step(pj, dj, clock); pj.sleeping = true
run(pj, dj, 3, true)
check(not FD.isActive(pj), "Rage 20 at fast-forward: no dream")
dj.rage = 99; run(pj, dj, 3, true)
check(not FD.isActive(pj), "judged once per sleep; Rage rising later does not start one")
-- the cheat does not wait for fast-forward
reset(); clock = clock + 500
ffOn = false
local pc2 = newPlayer(); local dc2 = dataFor(0)
FD.cheat(pc2, dc2); pc2.sleeping = true; FD.step(pc2, dc2, clock)
check(FD.isActive(pc2), "cheat starts without fast-forward")
run(pc2, dc2, 6, true)
check(events[2] == "cue" or events[1] == "cue" or order():find("cue"), "cheat countdown runs without fast-forward (" .. order() .. ")")
ffOn = true
-- repeat sweeps after arriving
check(FD.SWEEP_PASSES > 0, "repeat sweeps configured")

print = realPrint
print(string.format("PASS: %d Frenzy Dream assertions.", checks))
