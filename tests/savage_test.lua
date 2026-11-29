-- Savage Werewolf: rules, director, brain and client. API-shaped Lua mocks,
-- not proof of engine behaviour. Run: lua5.1 tests/savage_test.lua <WTAGarou dir>
local root = assert(arg[1])
local checks = 0
local function check(ok, why) checks = checks + 1; assert(ok, why) end
local function close(a, b, why, eps) check(math.abs(a - b) <= (eps or 1e-6), (why or "close") .. ": " .. tostring(a) .. " vs " .. tostring(b)) end
require = function() end

-- ---- engine mocks ---------------------------------------------------------
local handlers = {}
Events = setmetatable({}, { __index = function(t, k)
    local e = { Add = function(fn) handlers[k] = handlers[k] or {}; table.insert(handlers[k], fn) end }
    rawset(t, k, e); return e
end })
local function fire(name, ...) for _, fn in ipairs(handlers[name] or {}) do fn(...) end end
local clockMs = 1000000
getTimestampMs = function() return clockMs end
local hours = 100
getGameTime = function() return { getWorldAgeHours = function() return hours end } end
isServer = function() return false end
isClient = function() return false end
local seed = 12345
ZombRand = function(n) seed = (seed * 1103515245 + 12345) % 2147483648; return math.floor(seed / 2147483648 * n) end
local modData = {}
ModData = { getOrCreate = function(k) modData[k] = modData[k] or {}; return modData[k] end }
SandboxVars = { WTAGarou = {} }
local night, cloud, fog, moonF = 1, 0, 0, 0.7
getClimateMoon = function() return { getMoonFloat = function() return moonF end } end
local cmObj = { getNightStrength = function() return night end, getCloudIntensity = function() return cloud end,
                getFogIntensity = function() return fog end }
getClimateManager = function() return cmObj end
instanceof = function(o, cls) return o and o.__class == cls end
BodyPartType = setmetatable({ ToIndex = function() return 0 end }, { __index = function(_, k) return k end })
local scriptItems = { ["Base.Leather_Crude_Small"] = true, ["WTAGarou.SilverFilings"] = true }
getScriptManager = function() return { FindItem = function(_, ft) return scriptItems[ft] and {} or nil end } end

dofile(root .. "/42/media/lua/shared/WTAGarouDefinitions.lua")
dofile(root .. "/42/media/lua/shared/WTAGarouWolfCoats.lua")
dofile(root .. "/42/media/lua/shared/WTAGarouResolve.lua")
dofile(root .. "/42/media/lua/shared/WTAGarouSavage.lua")
local S = WTAGarou.Savage

-- Sky access without the door/window rules: open sky for every player.
WTAGarou.MoonSkyAccess = function() return 1 end

-- ---- settings and chance --------------------------------------------------
check(S.Enabled() and S.MaxPack() == 2, "default max pack is 2")
SandboxVars.WTAGarou.SavageMaxPackSize = 99
check(S.MaxPack() == 10, "max pack clamps to 10")
SandboxVars.WTAGarou.SavageMaxPackSize = 0
check(S.MaxPack() == 1, "max pack clamps to 1")
SandboxVars.WTAGarou.SavageMaxPackSize = nil
SandboxVars.WTAGarou.SavagePackFalloff = 90
check(S.Falloff() < 0.5, "falloff stays below one half so a lone wolf stays most likely")
SandboxVars.WTAGarou.SavagePackFalloff = nil

-- Moon and mist add. They must not cancel.
local player = { __class = "IsoPlayer" }
moonF = 0.7; night = 1; cloud = 0; fog = 0
close(S.MoonSansFog(player), 1, "full moon, clear")
fog = 1
close(S.MoonSansFog(player), 1, "full moon stays 1 in thick mist (no fog factor)")
check(WTAGarou.MoonLightExposure(player) == 0, "the existing exposure still goes to 0 in full mist (untouched)")
local rec = S.Recovery(nil, 24, 10)
local base = 2.0
local function terms(t) local o = { night = 1, moon = 0, fog = 0, trees = 0, spawn = 1, kills = 0 }; for k, v in pairs(t or {}) do o[k] = v end; return o end
local total = 0
for _, k in ipairs(S.WEIGHT_ORDER) do check(S.WEIGHTS[k] > 0, "every weight is above zero: " .. k); total = total + S.WEIGHTS[k] end
-- Everything at its maximum is exactly the Base chance; nothing is zero.
close(S.SpawnChance(base, { night = 1, moon = 1, fog = 1, trees = 1, spawn = 1, kills = 1 }, 1), base, "all terms at 1 equals the base chance")
close(S.SpawnChance(5, { night = 1, moon = 1, fog = 1, trees = 1, spawn = 1, kills = 1 }, 1), 5, "the base setting is the ceiling")
check(S.SpawnChance(base, { night = 0, moon = 0, fog = 0, trees = 0, spawn = 0, kills = 0 }, 1) == 0, "all terms at 0 is 0")
-- Moon and mist add. They never cancel.
local pMoonOnly = S.SpawnChance(base, terms({ moon = 1 }), 1)
local pFogOnly = S.SpawnChance(base, terms({ fog = 1 }), 1)
local pBoth = S.SpawnChance(base, terms({ moon = 1, fog = 1 }), 1)
local pNeither = S.SpawnChance(base, terms(), 1)
close(pBoth - pNeither, (pMoonOnly - pNeither) + (pFogOnly - pNeither), "moon and mist add up exactly", 1e-9)
check(pBoth > pMoonOnly and pBoth > pFogOnly and pMoonOnly > pNeither and pFogOnly > pNeither, "each term raises the chance")
check(S.SpawnChance(base, terms({ trees = 1 }), 1) > pNeither, "trees raise the chance")
check(S.SpawnChance(1000, terms({ moon = 1, fog = 1, trees = 1, kills = 1 }), 1) == 100, "chance caps at 100")
check(pNeither > 0, "night alone is never zero")
-- Day barely counts next to night.
SandboxVars.WTAGarou.SavageDaylightChance = nil
local day = S.SpawnChance(base, terms({ night = S.DayFactor(0, S.Opt("DaylightChance")) }), 1)
local nightP = S.SpawnChance(base, terms({ night = S.DayFactor(1, S.Opt("DaylightChance")) }), 1)
check(S.Opt("DaylightChance") == 5, "default daytime share is 5")
check(day > 0 and day < nightP * 0.55, "daytime is low but not zero")
check(S.WEIGHTS.night > S.WEIGHTS.moon and S.WEIGHTS.night > S.WEIGHTS.fog and S.WEIGHTS.night > S.WEIGHTS.trees,
      "the day/night weight is the biggest")
-- A busy night (moon, some mist, forest) is clearly above a plain dark day.
local busy = S.SpawnChance(base, { night = 1, moon = 0.8, fog = 0.3, trees = 0.5, spawn = 1, kills = 0.2 }, 1)
local dullDay = S.SpawnChance(base, { night = 0.05, moon = 0, fog = 0, trees = 0.2, spawn = 1, kills = 0 }, 1)
check(busy > dullDay * 3, "busy night far above a dull day")
check(busy <= base, "never above the base chance")
-- Recovery: floor right after a spawn, linear back to 1.
close(S.Recovery(0, 24, 10), 0.10, "floor")
close(S.Recovery(12, 24, 10), 0.55, "half way")
close(S.Recovery(48, 24, 10), 1.0, "recovered")
check(S.SpawnChance(base, terms({ spawn = S.Recovery(0, 24, 10) }), 1) < S.SpawnChance(base, terms({ spawn = 1 }), 1), "a recent spawn lowers the chance")
close(S.DayFactor(0, 15), 0.15, "day keeps 15 percent"); close(S.DayFactor(1, 15), 1.0, "night is full")
close(S.DayFactor(0, 0), 0, "daytime share can be set to 0 (the other terms still allow a spawn)")
-- Recent kills add to the chance and tick down with in-game time.
close(S.KillsNow(50, 10, 2), 30, "kills tick down per hour"); close(S.KillsNow(5, 100, 2), 0, "kills never go below zero")
check(S.SpawnChance(base, terms({ kills = S.KillNorm(100) }), 1) > S.SpawnChance(base, terms({ kills = S.KillNorm(0) }), 1), "kills raise the chance")
SandboxVars.WTAGarou.SavageKillInfluence = 0
close(S.SpawnChance(base, terms({ kills = 1 }), 1), S.SpawnChance(base, terms({ kills = 0 }), 1), "kill influence 0 turns the term off")
close(S.SpawnChance(base, { night = 1, moon = 1, fog = 1, trees = 1, spawn = 1, kills = 0 }, 1), base, "...and the rest still fill the whole range")
SandboxVars.WTAGarou.SavageKillInfluence = nil
check(S.SpawnChance(base, terms(), S.SCENT_BOOST) > S.SpawnChance(base, terms(), 1), "scent raises the chance")
-- Pack memory: default 48 hours, -1 is for ever, 0 is never remembered.
check(S.MemoryHours() == 48, "default pack memory is 48 hours")
check(not S.MemoryExpired(0, 47, 48) and S.MemoryExpired(0, 48, 48), "memory ends at the limit")
check(not S.MemoryExpired(0, 100000, -1), "-1 means remembered for ever")
check(S.MemoryExpired(5, 5, 0), "0 means never remembered")
SandboxVars.WTAGarou.SavageMemoryHours = -5
check(S.MemoryHours() == -1, "memory below -1 clamps to -1")
SandboxVars.WTAGarou.SavageMemoryHours = nil
check(S.GroupLeft({ { x = 100, y = 0 }, { x = 0, y = 90 } }, 0, 0, 60), "everyone beyond the radius means left")
check(not S.GroupLeft({ { x = 100, y = 0 }, { x = 10, y = 10 } }, 0, 0, 60), "one member still there means not left")
check(S.GroupLeft({}, 0, 0, 60), "nobody online means left")
check(S.DespawnDistance() >= 58, "despawn distance")
close(S.WanderAngle(5, 1), S.WanderAngle(5, 1), "same pack, same heading")
check(S.WanderAngle(5, 1) ~= S.WanderAngle(5, 2) and S.WanderAngle(5, 1) ~= S.WanderAngle(6, 1), "different pack or episode, different heading")

-- ---- grouping -------------------------------------------------------------
local groups = S.Cluster({ { id = "a", x = 0, y = 0 }, { id = "b", x = 30, y = 0 }, { id = "c", x = 60, y = 0 },
                           { id = "d", x = 500, y = 500 } })
check(#groups == 2, "chained players share a group, far player alone")
check(#groups[1].members == 3 and #groups[2].members == 1, "group sizes")
close(groups[1].cx, 30, "group centre")

-- ---- pack rolls -----------------------------------------------------------
local function lcg(s) local st = s; return function() st = (st * 1103515245 + 12345) % 2147483648; return st / 2147483648 end end
local r = lcg(7)
local counts, N = {}, 40000
for _ = 1, N do local n = S.RollPackSize(10, 0.35, r); counts[n] = (counts[n] or 0) + 1 end
check(counts[1] > counts[2] and counts[2] > counts[3], "each extra member is less likely")
check(counts[1] / N > 0.6, "a lone werewolf is the usual result")
for _ = 1, 2000 do check(S.RollPackSize(2, 0.35, r) <= 2, "default cap respected") end
check(S.RollPackSize(10, 0.35, function() return 0 end) == 10, "a pack of ten can happen at max 10")
check(S.RollPackSize(1, 0.35, function() return 0 end) == 1, "max 1 means one")
local ten = S.RollPack(10, function() return 0.9999 end)
local allCrinos = #ten == 10
for _, v in ipairs(ten) do if v ~= "Crinos" then allCrinos = false end end
check(allCrinos, "ten Berserkers is reachable")
for leader, w in pairs(S.FOLLOWERS) do for _, id in ipairs(S.ORDER) do check(w[id] > 0, "no zero weight " .. leader .. id) end end
-- Mix of threes: Berserker-led packs are the rarest leaders.
local lead, hll, ccc = {}, 0, 0
local r2 = lcg(99)
for _ = 1, 30000 do
    local p = S.RollPack(3, r2)
    lead[p[1]] = (lead[p[1]] or 0) + 1
    local c = { Lupus = 0, Hispo = 0, Crinos = 0 }
    for _, v in ipairs(p) do c[v] = c[v] + 1 end
    if c.Hispo == 1 and c.Lupus == 2 then hll = hll + 1 end
    if c.Crinos == 3 then ccc = ccc + 1 end
end
check(lead.Crinos < lead.Hispo and lead.Hispo < lead.Lupus, "Berserker least likely, Wolf most likely as leader")
check(hll > ccc * 20, "Hispo plus two Lupus far more common than three Berserkers")

-- ---- health, spots, loot --------------------------------------------------
local hpL, exL = S.HealthPlan("Lupus", 1)
local hpC, exC = S.HealthPlan("Crinos", 1)
local hpH, exH = S.HealthPlan("Hispo", 1)
check(hpL < hpC and exL == 1 and exC > 1, "Berserker has more health and a damage reduction past the cap")
local totH, totC = hpH * exH, hpC * exC
check(totC > totH * 1.1 and totC < totH * 1.4, "Berserker is a little tankier than a Near-Wolf, not double")
check(hpC <= S.HP_CAP, "health stays under the network cap")
check(S.DamageKept(1, 3, true) > S.DamageKept(1, 3, false), "silver gets through the reduction")
check(S.ScoreSpot({ loaded = true, free = true, minDist = 46, nearestPlayer = 40 }) == nil, "too close rejected")
check(S.ScoreSpot({ loaded = false, free = true, minDist = 46, nearestPlayer = 60 }) == nil, "unloaded rejected")
check(S.ScoreSpot({ loaded = true, free = true, minDist = 46, nearestPlayer = 50, hidden = true }) >
      S.ScoreSpot({ loaded = true, free = true, minDist = 46, nearestPlayer = 50, hidden = false }), "hidden spot preferred")
-- Butchering: no loot, no silver, no inventory. Meat, hide, ear.
check(S.LOOT_TIERS == nil and S.RollLoot == nil and S.LootChances == nil, "loot tiers are gone")
check(SandboxVars.WTAGarou.SavageLootEnabled == nil and S.DEFAULTS.LootCommon == nil, "loot settings are gone")
local allItems = {}
scriptItems["WTAGarou.WerewolfMeat"], scriptItems["WTAGarou.WerewolfEar"], scriptItems["Base.Leather_Crude_Large"] = true, true, true
for _, id in ipairs(S.ORDER) do
    for _, e in ipairs(S.BUTCHER[id].yields) do
        allItems[e[1]] = true
        check(not e[1]:lower():find("silver"), "no silver in " .. id .. " yields")
        check(e[2] >= 1 and e[3] >= e[2], "sane count")
    end
    local got = S.ButcherYield(id, function() return 0 end, function(ft) return scriptItems[ft] end)
    local kinds = {}
    for _, d in ipairs(got) do kinds[d.item] = d.count end
    check(kinds["WTAGarou.WerewolfMeat"] and kinds["WTAGarou.WerewolfEar"], id .. " gives meat and an ear")
    check(kinds["Base.Leather_Crude_Small"] or kinds["Base.Leather_Crude_Large"], id .. " gives a hide")
end
local function meatMax(id) return S.BUTCHER[id].yields[1][3] end
check(meatMax("Crinos") > meatMax("Hispo") and meatMax("Hispo") > meatMax("Lupus"), "bigger forms give more meat")
check(#S.ButcherYield("Lupus", function() return 0 end, function() return false end) == 0, "items missing from the build are skipped")
check(S.VARIANTS.Lupus.loot == nil, "variants no longer carry a loot multiplier")
-- Knives are found by tag name, also inside a bag.
local function mkItem(tags, bag)
    local it = { getTags = function() return { iterator = function()
        local i = 0
        return { hasNext = function() return i < #tags end, next = function() i = i + 1; return "base:" .. tags[i] end }
    end } end }
    if bag then it.IsInventoryContainer = function() return true end; it.getInventory = function() return bag end end
    return it
end
local function mkBox(items) return { getItems = function() return { size = function() return #items end, get = function(_, i) return items[i + 1] end } end } end
check(S.FindKnife(mkBox({ mkItem({ "hasmetal" }) })) == nil, "no knife")
local knife = mkItem({ "SharpKnife" })
check(S.FindKnife(mkBox({ mkItem({}), knife })) == knife, "knife found")
check(S.FindKnife(mkBox({ mkItem({}, mkBox({ knife })) })) == knife, "knife found in a bag")
check(S.IsKnife(mkItem({ "ButcherAnimal" })), "ButcherAnimal counts")

-- ---- director -------------------------------------------------------------
-- A plain world: every tile loaded and free, no line of sight blocked.
local squares = {}
local function mkSquare(x, y)
    return { isFree = function() return true end, TreatAsSolidFloor = function() return true end,
             HasTree = function() return (x + y) % 5 == 0 end, getRoom = function() return nil end }
end
local cell = { getGridSquare = function(_, x, y, z)
    if math.abs(x) > 300 or math.abs(y) > 300 then return nil end
    return mkSquare(x, y)
end, getZombieList = function() return { size = function() return 0 end } end }
getCell = function() return cell end
getWorld = function() return { getFreeEmitter = function() return { playSound = function() end } end } end

local function mkPlayer(name, x, y)
    local p = { __class = "IsoPlayer", name = name, x = x, y = y, damage = {}, hp = 100 }
    function p:getUsername() return self.name end
    function p:getX() return self.x end
    function p:getY() return self.y end
    function p:getZ() return 0 end
    function p:isDead() return false end
    function p:isGhostMode() return false end
    function p:getOnlineID() return 1 end
    function p:getAccessLevel() return "Admin" end
    function p:getBodyPartClothingDefense() return 0 end
    local bd = { getBodyPart = function(_, t) return { AddDamage = function(_, d) table.insert(p.damage, { t = t, d = d }) end,
        setScratched = function() end, setCut = function() end, setDeepWounded = function() end } end }
    function p:getBodyDamage() return bd end
    return p
end
local alice, bob = mkPlayer("alice", 0, 0), mkPlayer("bob", 20, 0)
local activePlayers = { alice, bob }
getNumActivePlayers = function() return #activePlayers end
getSpecificPlayer = function(i) return activePlayers[i + 1] end
getPlayer = function() return activePlayers[1] end

-- Mock zombie
local made = {}
local function mkZombie(x, y)
    local z = { x = x, y = y, hp = 2, vars = {}, md = {}, calls = {}, __class = "IsoZombie" }
    function z:getX() return self.x end
    function z:getY() return self.y end
    function z:getZ() return 0 end
    function z:getModData() return self.md end
    function z:setVariable(k, v) self.vars[k] = v end
    function z:clearVariable(k) self.vars[k] = nil end
    function z:getVariableBoolean(k) return self.vars[k] == true end
    function z:setHealth(h) self.hp = h end
    function z:getHealth() return self.hp end
    function z:isDead() return self.hp <= 0 end
    function z:setTarget(t) self.target = t end
    function z:getTarget() return self.target end
    function z:pathToLocationF(px, py, pz) self.path = { px, py, pz } end
    function z:doSprinter() self.calls.sprinter = true end
    function z:setNoTeeth(b) self.noTeeth = b end
    function z:getWalkType() return self.walk end
    function z:setWalkType(w) self.walk = w end
    function z:isKnockedDown() return false end
    function z:isFakeDead() return false end
    function z:isCrawling() return false end
    function z:Kill() self.killed = true; self.hp = 0 end
    function z:removeFromWorld() self.removed = true end
    function z:removeFromSquare() end
    -- Savages must end up bare: these record what was cleared.
    z.cleared = {}
    function z:getInventory() return { AddItem = function(_, ft) z.loot = z.loot or {}; table.insert(z.loot, ft); return {} end,
                                       removeAllItems = function() z.cleared.inventory = true end } end
    function z:getWornItems() return { clear = function() z.cleared.worn = true end } end
    function z:getAttachedItems() return { clear = function() z.cleared.attached = true end } end
    function z:getItemVisuals() return { clear = function() z.cleared.visuals = true end } end
    function z:resetModelNextFrame() end
    return z
end
addZombiesInOutfit = function(x, y)
    local z = mkZombie(x, y); table.insert(made, z)
    return { size = function() return 1 end, get = function() return z end }
end

local sentToClients = {}
dofile(root .. "/42/media/lua/server/WTAGarouSavageServer.lua")
dofile(root .. "/42/media/lua/shared/WTAGarouSavageBrain.lua")
dofile(root .. "/42/media/lua/client/WTAGarouSavageClient.lua")
local D, B, C = S.Director, S.Brain, S.Client
local halo = {}
WTAGarou.Halo = function(p, text) table.insert(halo, { p = p, text = text }); return true end
local played = {}
C.playAt = function(name, x, y) table.insert(played, { name = name, x = x, y = y }); return true end

-- The first roll is low so the hourly check hits; the rest are random, so the
-- spawn spot search sees a real spread of directions.
local firstRoll = true
D.rng = function()
    if firstRoll then firstRoll = false; return 0 end
    return ZombRand(1000000) / 1000000
end
night = 1; fog = 0; moonF = 0.7
D.hourly()
check(#D.pending == 1, "alice and bob (20 tiles apart) get ONE shared roll")
check(#D.pending[1].members == 2, "both are in the group")
check(#halo == 2, "one halo per player")
-- The text names the direction from each player to the spot the pack will spawn at.
local spot0 = D.pending[1].spot
check(spot0 and spot0.x and spot0.y, "the spawn spot is chosen when the howl sounds")
for _, h in ipairs(halo) do
    local want = "A distant howl from the " .. S.Cardinal(spot0.x - h.p.x, spot0.y - h.p.y) .. " shivers your spine."
    check(h.text == want, "halo names the direction to the spawn spot: " .. h.text .. " / " .. want)
end
-- The howl is a distant event sound, 55 tiles out along the same direction.
check(played[1] and played[1].name == "WTAGarou_DistantHowl", "distant howl sound")
local d1 = math.sqrt((played[1].x - alice.x) ^ 2 + (played[1].y - alice.y) ^ 2)
close(d1, 55, "howl is 55 tiles away", 0.01)
close(S.Angle(played[1].x - alice.x, played[1].y - alice.y), S.Angle(spot0.x - alice.x, spot0.y - alice.y),
      "the howl sound comes from the same direction as the spawn spot", 1e-6)
D.hourly()
check(#D.pending == 1, "no second summon for a group that already has one")

-- Before the countdown ends nothing spawns.
D.tick()
check(#made == 0, "nothing before the countdown")
clockMs = clockMs + 61000
D.tick()
check(#made >= 1 and #D.pending == 0, "spawned after the countdown")
check(math.abs(made[1].x - spot0.x) <= S.PACK_SPREAD + 1 and math.abs(made[1].y - spot0.y) <= S.PACK_SPREAD + 1,
      "the pack spawned at the spot the howl pointed to")
local z1 = made[1]
local key = S.Key(z1)
local reg = S.Registry[key]
check(reg and reg.variant and reg.coat and reg.tx, "registered with variant, coat, target")
-- Spawn spot at least min distance from every player.
for _, z in ipairs(made) do
    for _, p in ipairs({ alice, bob }) do
        check(math.sqrt((z.x - p.x) ^ 2 + (z.y - p.y) ^ 2) >= S.MinDistance() - 0.5, "spawned out of sight range")
    end
end
-- Spawn drops that player's chance.
check(modData.WTAGarouSavage.lastSpawn.alice == hours, "spawn time stored")
local before = D.groupChance({ members = { { id = "carol", ref = alice, treeCount = 0 } } }, cmObj, 1, 0)
local after = D.groupChance({ members = { { id = "alice", ref = alice, treeCount = 0 } } }, cmObj, 1, 0)
check(after < before and after > before * 0.8, "right after a spawn only the spawn term drops (it is one weight of six)")
hours = hours + 24
local later = D.groupChance({ members = { { id = "alice", ref = alice, treeCount = 0 } } }, cmObj, 1, 0)
close(later, before, "recovered after 24 hours", 1e-9)
-- Disabled
SandboxVars.WTAGarou.SavageEnabled = false
local n = #D.pending; D.hourly(); check(#D.pending == n, "disabled means no summon")
SandboxVars.WTAGarou.SavageEnabled = nil

-- ---- brain: travel then hunt ----------------------------------------------
-- Put the savage far from the target and from every player.
z1.x, z1.y = 400, 400
reg.tx, reg.ty = 0, 0
reg.targets = { "alice" }
-- A plain zombie right next to it: travelling ignores it.
local bystander = mkZombie(398, 400)
local zlist = { bystander }
cell.getZombieList = function() return { size = function() return #zlist end, get = function(_, i) return zlist[i + 1] end } end
z1.target = bystander
B.update(z1)
check(z1.vars.bWTASavage == true and z1.walk == "WTASavageRun", "identity variables set")
check(z1.noTeeth == true and z1.calls.sprinter, "bite off, sprinter on")
check(z1.vars.WTASavagePace == tostring(S.VARIANTS[S.Registry[S.Key(z1)].variant].pace), "movement pace variable set for the form")
do
    local v1 = S.VARIANTS[S.Registry[S.Key(z1)].variant]
    check(z1.vars.WTASavageAtkPace == tostring(v1.atk) and z1.vars.WTASavageAtkMissPace == tostring(v1.atkMiss), "attack speed variables set for the form")
end
-- Wolf and Near-Wolf attack below the old 1.15 / 1.05; Berserker is unchanged.
check(S.VARIANTS.Lupus.atk < 1 and S.VARIANTS.Lupus.atkMiss < 1 and S.VARIANTS.Hispo.atk < 1 and S.VARIANTS.Hispo.atkMiss < 1, "Wolf and Near-Wolf attack animations run below normal speed")
check(S.VARIANTS.Hispo.atk <= S.VARIANTS.Lupus.atk, "Near-Wolf is not quicker than Wolf")
check(S.VARIANTS.Crinos.atk == 1.15 and S.VARIANTS.Crinos.atkMiss == 1.05, "Berserker attack speed unchanged")
for _, n in ipairs({ "AttackSuccess:WTASavageAtkPace", "AttackFail:WTASavageAtkMissPace", "AttackInterrupted:WTASavageAtkMissPace" }) do
    local f, var = n:match("(.-):(.*)")
    local h = io.open(root .. "/42/media/AnimSets/zombie/attack/WTASavage" .. f .. ".xml"); local x = h:read("*a"); h:close()
    check(x:find("<m_SpeedScale>" .. var .. "</m_SpeedScale>", 1, true), f .. " node reads " .. var)
end
check(z1.target == nil, "travel clears a zombie target (ignores nearby zombies)")
check(z1.path and z1.path[1] == 0 and z1.path[2] == 0, "travel paths to the target spot")
check(not reg.hunt, "not hunting yet")
-- A player within 18 tiles of the road is a fight.
local stranger = mkPlayer("stranger", 395, 400); stranger.getOnlineID = function() return 2 end
table.insert(activePlayers, stranger)
clockMs = clockMs + 2000
B.update(z1)
check(reg.hunt == true, "travel ends when a player comes close")
table.remove(activePlayers)
zlist = {}
-- Reset to travelling to test arrival by spot
reg.hunt = false
z1.x, z1.y = 10, 10
clockMs = clockMs + 2000
B.update(z1)
check(reg.hunt == true, "near the target spot -> hunt (spot)")
-- Arrive by target player, whichever first
local z2 = made[2] or mkZombie(0, 0)
local k2 = z2
S.Registry[k2] = { variant = "Hispo", coat = "default", tx = 900, ty = 900, tz = 0, targets = { "alice" }, hunt = false, packId = 1 }
z2.x, z2.y = alice.x + 23, alice.y
B.update(z2)
check(S.Registry[k2].hunt == true, "near the target player -> hunt (player), though the spot is far")
-- Hunting targets the nearest player
clockMs = clockMs + 2000
z1.x, z1.y = 5, 0
B.update(z1)
check(z1.target == alice, "hunting picks the nearest player")
-- Hit frame -> wound
z1.x = 2
z1.vars.WTASavageHit = true
local lastDmg = #alice.damage
B.update(z1)
check(z1.vars.WTASavageHit == false, "hit flag cleared")
check(#alice.damage == lastDmg + 1, "the server applied a wound")
-- A reported hit from too far away is refused by the server
D.lastHit = {}
local nd = #alice.damage
S.serverHandler(alice, "Hit", { id = z1, pn = "alice", x = 40, y = 40 })
check(#alice.damage == nd, "hit from far away is refused")

-- ---- lycanthropy: separate setting, same rules as the cursed werewolf -----
local bites, infected = 0, 0
local canReceive = true
WTAGarou.Lycanthropy = { canReceive = function() return canReceive end,
    biteOn = function() bites = bites + 1; return true end,
    infect = function() infected = infected + 1 end }
local fakePart = { AddDamage = function() end, setScratched = function() end, setCut = function() end, setDeepWounded = function() end }
check(S.Opt("LycanChance") == 25, "default savage bite chance equals the cursed default (25)")
D.rng = function() return 0 end
check(D.maybeBite(alice, fakePart) and bites == 1 and infected == 1, "bite roll below the chance infects")
canReceive = false
check(not D.maybeBite(alice, fakePart) and infected == 1, "Garou and already cursed are skipped")
canReceive = true
SandboxVars.WTAGarou.SavageLycanChance = 0
check(not D.maybeBite(alice, fakePart), "0 percent never bites")
SandboxVars.WTAGarou.SavageLycanChance = 100
D.rng = function() return 0.99 end
check(D.maybeBite(alice, fakePart), "100 percent always bites (when allowed)")
-- Clothing that stops the wound stops the bite
local b0 = bites
alice.getBodyPartClothingDefense = function() return 100 end
D.rng = function() return 0 end
D.hurtPlayer(alice, "Lupus")
check(bites == b0, "fully protected: no wound, no bite")
alice.getBodyPartClothingDefense = function() return 0 end
D.hurtPlayer(alice, "Lupus")
check(bites == b0 + 1, "unprotected wound can bite")
SandboxVars.WTAGarou.SavageLycanChance = nil
D.rng = function() return ZombRand(1000000) / 1000000 end

-- ---- no inventory, butchering ---------------------------------------------
-- A savage is bare from the moment it is registered.
local bare = mkZombie(0, 0)
S.Registry[bare] = nil
D.register(bare, { variant = "Hispo", coat = "default", tx = 0, ty = 0, tz = 0, targets = {}, packId = 99 })
check(bare.cleared.inventory and bare.cleared.worn and bare.cleared.visuals and bare.cleared.attached, "a savage has no inventory and no clothes")
S.Registry[bare] = nil

-- Death: no loot of any kind; the corpse is remembered as a savage.
local corpse = mkZombie(5, 5)
S.Registry[corpse] = { variant = "Crinos", coat = "default", targets = {} }
local toClients = {}
local oldToClients = S.ToClients
S.ToClients = function(command, args) table.insert(toClients, { command = command, args = args }) end
D.onDead(corpse)
check(corpse.loot == nil, "nothing is added to a savage corpse")
check(S.Registry[corpse] == nil, "registry cleaned on death")
check(corpse.md.wtaSavage == true and corpse.md.wtaVariant == "Crinos", "the corpse keeps the savage tag and the variant")
local sawCorpse
for _, m in ipairs(toClients) do if m.command == "Corpse" then sawCorpse = m.args end end
check(sawCorpse and sawCorpse.variant == "Crinos", "clients are told where the corpse is")
local sawLook
for _, m in ipairs(toClients) do if m.command == "CorpseLook" then sawLook = m.args end end
check(sawLook and sawLook.variant == "Crinos" and sawLook.coat == "default" and sawLook.x == 5, "clients are told the death spot, variant and coat for the corpse look")
local sawGone
for _, m in ipairs(toClients) do if m.command == "Gone" then sawGone = m.args end end
check(sawGone and sawGone.died == true, "a death is sent to clients as Gone with died = true, so the look stays through the fall")

-- A fake corpse on a fake square, and a player with and without a knife.
local body = { __class = "IsoDeadBody", md = { wtaSavage = true, wtaVariant = "Crinos" } }
function body:getX() return 5 end
function body:getY() return 5 end
function body:getZ() return 0 end
function body:getModData() return self.md end
function body:removeFromWorld() self.removed = true end
function body:removeFromSquare() end
local bodySquare = { getStaticMovingObjects = function() return { size = function() return 1 end, get = function() return body end } end,
                     removeCorpse = function(_, b) body.corpseRemoved = (b == body) end }
local oldCell = getCell
getCell = function() return { getGridSquare = function() return bodySquare end } end
local given = {}
local function mkCarrier(hasKnife)
    local inv = { AddItem = function(_, ft) table.insert(given, ft); return {} end }
    local knifeItem = mkItem({ "SharpKnife" })
    local items = hasKnife and { knifeItem } or {}
    inv.getItems = function() return { size = function() return #items end, get = function(_, i) return items[i + 1] end } end
    local p = { __class = "IsoPlayer" }
    function p:getX() return 5 end
    function p:getY() return 6 end
    function p:getInventory() return inv end
    function p:getUsername() return "alice" end
    function p:isDead() return false end
    function p:isGhostMode() return false end
    return p
end
check(not D.butcher(mkCarrier(false), { x = 5, y = 5, z = 0 }) and #given == 0, "no knife, no butchering")
local far = mkCarrier(true); far.getY = function() return 40 end
check(not D.butcher(far, { x = 5, y = 5, z = 0 }), "too far away is refused")
check(not body.removed, "refused butchering leaves the body")
D.rng = function() return 0 end
check(D.butcher(mkCarrier(true), { x = 5, y = 5, z = 0 }), "a knife butchers the corpse")
local counts = {}
for _, ft in ipairs(given) do counts[ft] = (counts[ft] or 0) + 1 end
check(counts["WTAGarou.WerewolfMeat"] == 6 and counts["WTAGarou.WerewolfEar"] == 1, "Berserker meat and ear (low roll)")
for ft in pairs(counts) do check(not ft:lower():find("silver"), "no silver from butchering") end
check(body.removed and body.corpseRemoved, "the corpse is removed")
local gone
for _, m in ipairs(toClients) do if m.command == "CorpseGone" then gone = true end end
check(gone, "clients are told the corpse is gone")
local before = #given
check(not D.butcher(mkCarrier(true), { x = 5, y = 5, z = 0 }) and #given == before, "a corpse is only butchered once")
body.md = { wtaSavage = nil }
check(not D.butcher(mkCarrier(true), { x = 5, y = 5, z = 0 }), "an ordinary corpse is refused")
SandboxVars.WTAGarou.SavageButcherable = false
body.md = { wtaSavage = true, wtaVariant = "Lupus" }
check(not D.butcher(mkCarrier(true), { x = 5, y = 5, z = 0 }), "setting off: no butchering")
SandboxVars.WTAGarou.SavageButcherable = nil
getCell = oldCell
S.ToClients = oldToClients
D.rng = function() return ZombRand(1000000) / 1000000 end
D.corpses = {}

-- A killed animal counts toward recent kills.
local deer = { __class = "IsoAnimal", getAttackedBy = function() return alice end, getX = function() return 1 end, getY = function() return 1 end }
local kk = D.killsOf("alice")
D.onCharacterDead(deer)
close(D.killsOf("alice"), kk + 1, "an animal kill counts")
D.onCharacterDead(alice)
close(D.killsOf("alice"), kk + 1, "a player death does not count")

-- ---- recent kills ---------------------------------------------------------
local kz = mkZombie(1, 1)
kz.getAttackedBy = function() return alice end
local k0 = D.killsOf("alice")
D.onDead(kz)
close(D.killsOf("alice"), k0 + 1, "a plain zombie killed counts for the killer")
local lone = mkZombie(3, 3)           -- no attacker recorded: nearest player within 12 tiles
D.onDead(lone)
close(D.killsOf("alice"), k0 + 2, "nearest player gets the kill when no attacker is known")
D.addKill("alice", 98)
local peak = D.killsOf("alice")
hours = hours + 10
close(D.killsOf("alice"), peak - 20, "recent kills tick down with in-game time (2 per hour)")
local g = { members = { { id = "alice", ref = alice, treeCount = 0 } } }
local withKills = D.groupChance(g, cmObj, 1, 0)
hours = hours + 1000
local withoutKills = D.groupChance(g, cmObj, 1, 0)
check(withKills > withoutKills, "recent kills raised the group chance")
check(D.killsOf("alice") == 0, "all kills forgotten eventually")

-- ---- the group leaves before the spawn: cancelled -------------------------
local nMade = #made
D.pending = {}
D.rng = function() return 0.5 end
local pe = D.debugSummon(alice, { "Lupus" })
local c1 = modData.WTAGarouSavage.lastSpawn.alice
check(#D.pending == 1, "debug summon queued")
alice.x, alice.y, bob.x, bob.y = 700, 0, 700, 50
clockMs = clockMs + 61000
D.tick()
check(#D.pending == 0 and #made == nMade, "everyone left the target area: no spawn")
check(modData.WTAGarouSavage.lastSpawn.alice == c1, "a cancelled summon does not touch the recovery clock")
alice.x, alice.y, bob.x, bob.y = 0, 0, 20, 0
-- Someone still in the area: it goes ahead.
D.pending = {}
pe = D.debugSummon(alice, { "Lupus" })
bob.x = 800
clockMs = clockMs + 61000
D.tick()
check(#made == nMade + 1, "one member still near the target: it spawns")
local zNew = made[#made]
S.Registry[S.Key(zNew)] = nil

-- ---- fighting packs, wandering, despawn, returning pack --------------------
-- Two packmates (pack 99) and a lone one (pack 98).
D.packs[99] = { users = { "alice" }, damage = {} }
local pa, pb = mkZombie(100, 100), mkZombie(140, 100)
S.Registry[pa] = { variant = "Lupus", coat = "default", tx = 0, ty = 0, tz = 0, targets = { "alice" }, hunt = true, packId = 99 }
S.Registry[pb] = { variant = "Crinos", coat = "default", tx = 0, ty = 0, tz = 0, targets = { "alice" }, hunt = true, packId = 99 }
alice.x, alice.y = 108, 100
clockMs = clockMs + 5000
B.update(pa)
check(pa.target == alice, "packmate A picks the player")
check(S.Registry[pb].rx == 108 and S.Registry[pb].rpn == "alice", "packmate B was told where the fight is")
B.update(pb)
check(pb.path and math.abs(pb.path[1] - 108) < 1 and pb.path[2] == 100, "packmate B converges on the fight")
-- Out of combat they howl, in combat they bark
local sounds = {}
addSound = function(src, x, y, zc, radius) sounds[#sounds + 1] = radius end
local lastBarkSent
local origCmd = S.serverHandler
S.serverHandler = function(pl, cmd, args) if cmd == "Bark" then lastBarkSent = args end; return origCmd(pl, cmd, args) end
pa.md.sNextBark = 0
clockMs = clockMs + 1000
B.update(pa)
check(lastBarkSent and not lastBarkSent.howl, "in combat: a bark")
-- Nobody to fight: after IDLE_SECONDS it wanders, and it howls at random
alice.x, alice.y = 105, 150   -- 45 tiles off: out of pick range, inside despawn range
pa.x, pa.y = 150, 150
pb.x, pb.y = 150, 152
pa.target, pb.target = nil, nil
S.Registry[pa].rx, S.Registry[pb].rx = nil, nil
pa.md.sTarget, pb.md.sTarget = nil, nil
pa.md.sLastFight, pa.md.sNextHowl = clockMs, 0
lastBarkSent = nil
clockMs = clockMs + 1000
B.update(pa)
check(lastBarkSent and lastBarkSent.howl == true, "out of combat: a howl")
check(not pa.md.sWander, "not wandering before the idle time is up")
clockMs = clockMs + (S.IDLE_SECONDS + 1) * 1000
pa.md.sLastFight = clockMs - (S.IDLE_SECONDS + 1) * 1000
B.update(pa)
check(pa.md.sWander ~= nil, "idle too long: wandering")
local ang = pa.md.sWander
check(math.abs(pa.path[1] - (pa.x + math.cos(ang) * 40)) < 1e-6, "wander heads along its heading")
pb.md.sLastFight = clockMs - (S.IDLE_SECONDS + 1) * 1000
clockMs = clockMs + 1000
B.update(pb)
close(pb.md.sWander, ang, "packmates wander the same way")
-- A target ends the wander
local ghostZ = mkZombie(152, 150)
zlist = { ghostZ }
clockMs = clockMs + 1000
B.update(pa)
check(pa.md.sWander == nil and pa.target == ghostZ, "finding a zombie to fight ends the wander")
zlist = {}
-- Too far from every player: the whole pack despawns and is remembered
pa.md.sTarget = nil; pa.target = nil
S.Registry[pa].rx, S.Registry[pb].rx = nil, nil   -- that fight is over
pa.x, pa.y = 200, 200
pb.x, pb.y = 201, 200
pa.md.sLastFight = clockMs - (S.IDLE_SECONDS + 1) * 1000
modData.WTAGarouSavage.lastSpawn.alice = hours      -- penalty in force
clockMs = clockMs + 1000
B.update(pa)
check(S.Registry[pa] == nil and S.Registry[pb] == nil, "the whole pack is removed from the registry")
check(pa.removed and pb.removed, "both zombies removed from the world")
local ret = modData.WTAGarouSavage.returning.alice
check(ret and #ret.pack == 2 and ((ret.pack[1].variant == "Lupus" and ret.pack[2].variant == "Crinos") or (ret.pack[1].variant == "Crinos" and ret.pack[2].variant == "Lupus")),
      "living members remembered, with their forms")
check(ret.pack[1].coat == "default" and ret.pack[2].coat == "default", "and their coats")
check(modData.WTAGarouSavage.lastSpawn.alice == hours, "the spawn cooldown stays in force")
-- Chance restored and raised
local gA = { members = { { id = "alice", ref = alice, treeCount = 0 } } }
local boosted = D.groupChance(gA, cmObj, 1, 0)
modData.WTAGarouSavage.returning.alice = nil
local plain = D.groupChance(gA, cmObj, 1, 0)
modData.WTAGarouSavage.returning.alice = ret
close(boosted, plain * S.SCENT_BOOST, "returning pack raises the chance by the scent boost", 1e-9)
-- The next summon brings the same pack back
D.pending = {}
local nBefore = #made
D.rng = function() return 0 end
activePlayers[2] = nil      -- bob is somewhere else
D.hourly()
check(#D.pending == 1 and #D.pending[1].pack == 2 and D.pending[1].returning, "next summon is the same pack")
check(modData.WTAGarouSavage.returning.alice, "still remembered until it actually spawns")
clockMs = clockMs + 61000
D.tick()
check(#made == nBefore + 2, "the remembered pack spawned")
activePlayers[2] = bob
check(modData.WTAGarouSavage.returning.alice == nil, "memory cleared once it is back")
-- Pack memory runs out (default 48 hours); -1 keeps it for ever, 0 forgets at once.
modData.WTAGarouSavage.returning.zed = { pack = { "Lupus" }, h = hours }
hours = hours + 47
check(D.rememberedPack("zed") ~= nil, "remembered after 47 hours")
hours = hours + 2
check(D.rememberedPack("zed") == nil and modData.WTAGarouSavage.returning.zed == nil, "forgotten after 48 hours")
SandboxVars.WTAGarou.SavageMemoryHours = -1
modData.WTAGarouSavage.returning.zed = { pack = { "Lupus" }, h = hours }
hours = hours + 100000
check(D.rememberedPack("zed") ~= nil, "memory -1 means for ever")
SandboxVars.WTAGarou.SavageMemoryHours = 0
modData.WTAGarouSavage.returning.zed = { pack = { "Lupus" }, h = hours }
check(D.rememberedPack("zed") == nil, "memory 0 means no memory")
modData.WTAGarouSavage.returning.zed = nil
SandboxVars.WTAGarou.SavageMemoryHours = nil
local back = {}
for i = nBefore + 1, #made do back[#back + 1] = S.Registry[S.Key(made[i])].variant end
table.sort(back); local want = { ret.pack[1].variant, ret.pack[2].variant }; table.sort(want)
check(back[1] == want[1] and back[2] == want[2], "the same variants came back")
D.rng = function() return ZombRand(1000000) / 1000000 end

-- ---- silver, other victims, plain zombies ----------------------------------
local sz = mkZombie(0, 0)
S.Registry[sz] = { variant = "Lupus", coat = "default", targets = {}, hunt = true, packId = 5 }
local silverKnife = { getFullType = function() return "WTAGarou.SilverKnife" end }
local plain = { getFullType = function() return "Base.Axe" end }
sz.hp = 10; B.onWeaponHit(alice, sz, plain, 1); check(sz.hp == 10, "plain weapon: no extra")
B.onWeaponHit(alice, sz, silverKnife, 1); check(sz.hp < 10, "silver weapon: extra damage")
sz.hp = 10
WTAGarou.Silver = { itemIsSilver = function() return false end, firesSilver = function(w) return w.silverRounds == true end }
B.onWeaponHit(alice, sz, { silverRounds = true }, 1); check(sz.hp < 10, "a gun firing silver rounds counts")
B.onWeaponHit(alice, sz, { silverRounds = false }, 1)
WTAGarou.Silver = nil
local victim = mkZombie(6, 0)
B.hurtOther(sz, S.Registry[sz], victim)
check(victim.hp < 2, "savage hurts a zombie")
local plainZ = mkZombie(1, 1)
B.update(plainZ)
check(plainZ.vars.bWTASavage == nil and plainZ.target == nil, "normal zombies untouched")

-- ---- health plan applied at first update ----------------------------------
local fresh = mkZombie(0, 0)
S.Registry[fresh] = { variant = "Crinos", coat = "default", tx = 0, ty = 0, tz = 0, targets = {}, hunt = true, packId = 6 }
B.update(fresh)
local planHp = S.HealthPlan("Crinos", 1)
close(fresh.hp, planHp, "Berserker health set from plan")
fresh.hp = fresh.hp - 3
B.update(fresh)
check(fresh.hp > planHp - 3, "damage reduction gives some health back")

-- ---- client ---------------------------------------------------------------
local calls = {}
WTAGarouJava = setmetatable({}, { __index = function(_, name)
    return function(...) calls[#calls + 1] = { name = name, args = { ... } }; return "ready" end
end })
local zw = mkZombie(0, 0)
C.applyLook(zw, { variant = "Lupus", coat = "default" })
local names = {}
for _, c in ipairs(calls) do names[c.name] = c end
check(names.setWolf and names.setWolf.args[2] == true, "Wolf variant: wolf model on")
check(names.setScale and names.setScale.args[2] == 1.15, "Wolf variant: scale 1.15")
calls = {}
local zc = mkZombie(0, 0)
C.applyLook(zc, { variant = "Crinos", coat = "default" })
names = {}
for _, c in ipairs(calls) do names[c.name] = c end
local cc = names.setCrinosCosmeticsScaled
check(cc and cc.args[2] == true, "Berserker: Crinos cosmetics on")
check(cc.args[5] ~= "" and cc.args[6] ~= "", "Berserker always has digitigrade legs and a tail")
check(names.setScale.args[2] == 1.65, "Berserker scale 1.65")
check(names.setWolf == nil, "Berserker does not use the quadruped swap")
-- The Berserker steps like a player Crinos: same layer, same numbers from the same table.
local sn = names.setNoise
local pcr = WTAGarou.Stealth.Crinos
check(sn and sn.args[1] == zc and sn.args[2] == pcr.footstepMul and sn.args[5] == false and sn.args[6] == "WTAGarou_CrinosStep"
      and sn.args[6] == pcr.stepLayer, "Berserker gets the player Crinos step layer and volume multiplier")
-- Next update: Wolf and Near-Wolf step with the wolf step bank at the player form's volume, and spotMul stays 1.0.
for _, name in ipairs({ "Hispo", "Lupus" }) do
    calls = {}
    C.applyLook(mkZombie(0, 0), { variant = name, coat = "default" })
    local wn
    for _, c in ipairs(calls) do if c.name == "setNoise" then wn = c end end
    check(wn and wn.args[6] == "WTAGarou_WolfStep" and wn.args[5] == false and wn.args[2] == WTAGarou.Stealth[name].footstepMul
          and wn.args[3] == 1.0 and wn.args[4] == 1.0, name .. " savage gets the wolf step at the player form's volume, no stealth change")
end
-- Sync / Hunt / Gone mirror
C.onCommand("Sync", { full = true, list = { { id = 77, variant = "Hispo", coat = "default", tx = 1, ty = 2, tz = 0, targets = {} } } })
check(S.Registry[77] and S.Registry[77].variant == "Hispo", "Sync fills the registry")
C.onCommand("Hunt", { id = 77 }); check(S.Registry[77].hunt, "Hunt flag mirrored")
C.onCommand("Gone", { id = 77 }); check(S.Registry[77] == nil, "Gone removes it")
C.onCommand("Bark", { sound = "WTAGarou_CrinosRoar", x = 1, y = 2, z = 0 })
check(played[#played].name == "WTAGarou_CrinosRoar", "bark plays at the position")

-- Voice and radius table matches the player forms
check(S.VOICE.Crinos.radius == WTAGarou.Voice.Crinos.radiusStanding, "Crinos radius matches player Crinos")
check(S.VOICE.Hispo.radius == WTAGarou.Voice.Hispo.radiusStanding, "Hispo radius matches")
check(S.VOICE.Lupus.radius == WTAGarou.Voice.Lupus.radiusStanding, "Lupus radius matches")
check(S.VARIANTS.Crinos.scale == 1.65 and S.VARIANTS.Hispo.scale == 1.55 and S.VARIANTS.Lupus.scale == 1.15, "scales")

-- ---- butcher menu (client) ------------------------------------------------
ISBaseTimedAction = { derive = function(self, name) local c = {}; c.__index = c; setmetatable(c, { __index = self }); return c end,
                      new = function(self, ch) local o = setmetatable({ character = ch }, self); return o end }
local menuOptions = {}
local ctxMenu = { addOption = function(_, label, _, fn) local o = { label = label, fn = fn }; table.insert(menuOptions, o); return o end }
ISWorldObjectContextMenu = { addToolTip = function() return {} end }
luautils = { walkAdj = function() return true end }
local queued = {}
ISTimedActionQueue = { add = function(a) table.insert(queued, a) end }
dofile(root .. "/42/media/lua/client/WTAGarouSavageButcher.lua")
local cBody = { __class = "IsoDeadBody", md = { wtaSavage = true, wtaVariant = "Hispo" } }
function cBody:getX() return 7 end
function cBody:getY() return 7 end
function cBody:getZ() return 0 end
function cBody:getModData() return self.md end
function cBody:getSquare() return {} end
local clientPlayer = { getInventory = function() return mkBox({ mkItem({ "SharpKnife" }) }) end }
getSpecificPlayer = function() return clientPlayer end
C.fillMenu(0, ctxMenu, { cBody }, false)
check(#menuOptions == 1 and menuOptions[1].label == "Butcher Near-Wolf" and not menuOptions[1].notAvailable, "savage corpse offers Butcher with a knife")
menuOptions[1].fn()
check(#queued == 1 and queued[1].maxTime == S.BUTCHER.Hispo.seconds * 20, "timed action queued, longer for bigger forms")
menuOptions = {}
clientPlayer.getInventory = function() return mkBox({}) end
C.fillMenu(0, ctxMenu, { cBody }, false)
check(#menuOptions == 1 and menuOptions[1].notAvailable == true, "no knife: the option is greyed out")
menuOptions = {}
cBody.md = {}
C.fillMenu(0, ctxMenu, { cBody }, false)
check(#menuOptions == 0, "an ordinary corpse gets no butcher option")
-- Multiplayer: the client cannot read the corpse's mod data, so it uses the server's position list.
C.onCommand("Corpse", { x = 7.5, y = 7.2, z = 0, variant = "Lupus" })
C.fillMenu(0, ctxMenu, { cBody }, false)
check(#menuOptions == 1 and menuOptions[1].label == "Butcher Wolf", "corpse known from the server list")
C.onCommand("CorpseGone", { x = 7, y = 7, z = 0 })
-- Wolf corpses: Wolf and Near-Wolf are marked for the wolf corpse drawing, Berserker is not.
do
    local saved = WTAGarouJava
    local seen = {}
    WTAGarouJava = { markSavageCorpse = function(...) seen[#seen + 1] = { "mark", ... } end,
                     forgetSavageCorpse = function(...) seen[#seen + 1] = { "forget", ... } end }
    C.onCommand("CorpseLook", { x = 3.5, y = 4.5, z = 0, variant = "Hispo", coat = "default" })
    C.onCommand("CorpseLook", { x = 9, y = 9, z = 0, variant = "Crinos", coat = "default" })
    check(#seen == 1 and seen[1][1] == "mark" and seen[1][2] == 3.5 and seen[1][5] == "Hispo" and seen[1][7] == 1.55,
          "a Near-Wolf death is passed to Java with its scale; a Berserker is not")
    C.onCommand("CorpseGone", { x = 3, y = 4, z = 0 })
    check(seen[2] and seen[2][1] == "forget", "a butchered corpse is forgotten by Java")
    WTAGarouJava = saved
end
menuOptions = {}
C.fillMenu(0, ctxMenu, { cBody }, false)
check(#menuOptions == 0, "gone corpse is forgotten")

-- ---- howl direction, listeners, pairing, returning pack ---------------------
-- Compass names (+x east, +y south).
check(S.Cardinal(0, -10) == "north" and S.Cardinal(10, 0) == "east" and S.Cardinal(0, 10) == "south"
      and S.Cardinal(-10, 0) == "west", "four main compass points")
check(S.Cardinal(10, -10) == "northeast" and S.Cardinal(10, 10) == "southeast"
      and S.Cardinal(-10, 10) == "southwest" and S.Cardinal(-10, -10) == "northwest", "four diagonals")
check(S.Cardinal(100, -30) == "east" and S.Cardinal(100, -50) == "northeast", "sector edges: 22.5 degrees each side")
check(S.Cardinal(0, 0) == nil and S.HowlText(nil) == S.HOWL_TEXT, "no direction falls back to the plain text")
check(S.HowlText("west") == "A distant howl from the west shivers your spine.", "howl text")

-- The scenario: Alex rolls, Brian and Charlie are in earshot too.
getNumActivePlayers = function() return #activePlayers end
getSpecificPlayer = function(i) return activePlayers[i + 1] end
getPlayer = function() return activePlayers[1] end
do
    for k in pairs(S.Registry) do S.Registry[k] = nil end
    D.pending, D.packs, D.lastEngage = {}, {}, {}
    modData.WTAGarouSavage = nil
    local alex, brian, charlie = mkPlayer("alex", 0, 0), mkPlayer("brian", 0, -50), mkPlayer("charlie", 50, 0)
    local dave = mkPlayer("dave", 0, 120)      -- too far to hear
    activePlayers = { alex, brian, charlie, dave }
    local realChoose = D.chooseSpot
    D.chooseSpot = function() return { x = -40, y = -40, z = 0 } end    -- north-west of Alex
    D.rng = function() return 0.5 end
    halo = {}
    local entry = D.begin({ members = { { id = "alex", ref = alex, x = 0, y = 0, z = 0 } }, cx = 0, cy = 0 },
                          { "Lupus", "Lupus" })
    D.chooseSpot = realChoose
    local heard = {}
    for _, h in ipairs(halo) do heard[h.p.name] = h.text end
    check(heard.alex == "A distant howl from the northwest shivers your spine.", "Alex hears it from the northwest")
    check(heard.brian == "A distant howl from the west shivers your spine.", "Brian, 50 tiles north of Alex, hears west")
    check(heard.charlie == "A distant howl from the northwest shivers your spine.", "Charlie hears northwest")
    check(heard.dave == nil, "Dave, 120 tiles away, hears nothing")
    check(#entry.members == 1 and #entry.listeners == 3, "one roller, three listeners")

    -- Alex walks away. Brian and Charlie are still near the target: the pack comes.
    alex.x, alex.y = -70, 0
    brian.x, brian.y = 0, -10
    charlie.x, charlie.y = 50, 40
    clockMs = clockMs + 61000
    local before = #made
    D.tick()
    check(#made == before + 2 and #D.pending == 0, "the pack spawns while a listener is still near")
    local wolfA, wolfB = made[before + 1], made[before + 2]
    check(math.abs(wolfA.x + 40) <= S.PACK_SPREAD + 1 and math.abs(wolfA.y + 40) <= S.PACK_SPREAD + 1,
          "spawned where the howl pointed")
    local pid = entry.id
    check(D.packs[pid] and D.packs[pid].match == nil, "no match yet")
    check(modData.WTAGarouSavage.lastSpawn.alex == hours and modData.WTAGarouSavage.lastSpawn.brian == nil
          and modData.WTAGarouSavage.lastSpawn.charlie == nil, "only the roller gets the cooldown")
    local coatA, coatB = S.Registry[wolfA].coat, S.Registry[wolfB].coat
    for _, w in ipairs({ wolfA, wolfB }) do S.Registry[w].hunt = true end

    -- Wolf B gets within 15 tiles of Brian: Brian is the match.
    wolfA.x, wolfA.y = -30, -30
    wolfB.x, wolfB.y = 0, -26                       -- 16 tiles: not yet
    clockMs = clockMs + 2000
    B.update(wolfB)
    check(D.packs[pid].match == nil, "16 tiles is not an encounter")
    wolfB.x, wolfB.y = 0, -24                       -- 14 tiles
    clockMs = clockMs + 2000
    B.update(wolfB)
    check(D.packs[pid].match == "brian", "the first player a savage comes within 15 tiles of is the match")

    -- Charlie shoots Wolf B with silver and kills it: the match moves to him.
    local silverRifle = { getFullType = function() return "WTAGarou.SilverRifle" end }
    WTAGarou.Silver = { itemIsSilver = function() return true end, firesSilver = function() return true end }
    B.onWeaponHit(charlie, wolfB, silverRifle, 2)
    check(D.packs[pid].match == "charlie", "most direct damage takes the match")
    check(D.packs[pid].damage.charlie > 0 and D.packs[pid].damage.brian == nil, "Brian dealt none (scattered silver is indirect)")
    B.onWeaponHit(brian, wolfA, { getFullType = function() return "Base.Axe" end }, 0.5)
    check(D.packs[pid].match == "charlie", "a smaller total does not take it back")
    D.onDead(wolfB)
    check(D.packs[pid] ~= nil, "the pack lives on while Wolf A does")
    WTAGarou.Silver = nil

    -- Wolf A loses Charlie and despawns: the pack is kept for Charlie only.
    S.serverHandler(charlie, "Despawn", { id = wolfA })
    local mem = modData.WTAGarouSavage.returning
    check(mem.charlie and #mem.charlie.pack == 1 and mem.charlie.pack[1].variant == "Lupus"
          and mem.charlie.pack[1].coat == coatA, "Charlie's return pack is Wolf A, same coat")
    check(mem.brian == nil and mem.alex == nil, "Brian and Alex get nothing")
    check(modData.WTAGarouSavage.lastSpawn.alex == hours, "Alex's cooldown is not lifted")
    local function chanceOf(name, ref) return (D.groupChance({ members = { { id = name, ref = ref, treeCount = 0 } } }, cmObj, 1, 0)) end
    check(chanceOf("charlie", charlie) > chanceOf("brian", brian), "Charlie's chance is raised, Brian's is the same as before")
    check(chanceOf("alex", alex) < chanceOf("brian", brian), "Alex is still on cooldown")

    -- The next summon for Charlie: exactly Wolf A, same coat; no cooldown for Charlie.
    charlie.x, charlie.y = 200, 200
    local entry2 = D.begin({ members = { { id = "charlie", ref = charlie, x = 200, y = 200, z = 0 } }, cx = 200, cy = 200 })
    check(#entry2.pack == 1 and entry2.pack[1] == "Lupus" and entry2.coats[1] == coatA, "the pack is the survivor, same coat")
    clockMs = clockMs + 61000
    local n2 = #made
    D.tick()
    check(#made == n2 + 1 and S.Registry[made[n2 + 1]].coat == coatA, "the survivor came back with its coat")
    check(modData.WTAGarouSavage.returning.charlie == nil, "Charlie's memory is used up")
    check(modData.WTAGarouSavage.lastSpawn.charlie == hours, "Charlie rolled this one, so Charlie has a cooldown now")
end

-- A pack that never met anyone is not kept.
do
    for k in pairs(S.Registry) do S.Registry[k] = nil end
    D.pending, D.packs, D.lastEngage = {}, {}, {}
    modData.WTAGarouSavage = nil
    local pk = mkZombie(300, 300)
    S.Registry[pk] = { variant = "Hispo", coat = "default", targets = {}, hunt = true, packId = 77 }
    D.packs[77] = { users = { "alice" }, match = nil, damage = {} }
    S.serverHandler(alice, "Despawn", { id = pk })
    check(next(ModData.getOrCreate("WTAGarouSavage").returning or {}) == nil, "an unmet pack is forgotten")
end

-- Everyone who heard it walks away: the spawn is cancelled.
do
    D.pending, D.packs = {}, {}
    local p1, p2 = mkPlayer("p1", 0, 0), mkPlayer("p2", 30, 0)
    activePlayers = { p1, p2 }
    D.rng = function() return ZombRand(1000000) / 1000000 end
    local e = D.begin({ members = { { id = "p1", ref = p1, x = 0, y = 0, z = 0 } }, cx = 0, cy = 0 }, { "Lupus" })
    check(#e.listeners == 2, "a player 30 tiles off hears it")
    p1.x, p2.x = 200, 230
    clockMs = clockMs + 61000
    local n = #made
    D.tick()
    check(#made == n and #D.pending == 0, "nobody left near the target: cancelled")
end
-- Tie in damage keeps the current match.
do
    D.packs[5] = { users = {}, match = "a", damage = {} }
    D.tally(5, "a", 5); D.tally(5, "b", 5)
    check(D.packs[5].match == "a", "equal damage keeps the current match")
    D.tally(5, "b", 0.1)
    check(D.packs[5].match == "b", "more damage takes it")
end
-- An old save (plain variant names) still returns, with fresh coats.
do
    local v, c = D.splitPack({ "Lupus", "Hispo" })
    check(v[1] == "Lupus" and v[2] == "Hispo" and c[1] == nil, "old memory format still reads")
end

-- ---- game manager tools ----------------------------------------------------
-- Pack specs (pure).
do
    local function spec(...) return S.ParsePackSpec({ ... }) end
    local ok, r = spec("2", "wolf", "hispo", "1", "berserker")
    check(ok and table.concat(r.pack, ",") == "Lupus,Lupus,Hispo,Crinos", "counts and bare kinds make a pack in order")
    ok, r = spec("5"); check(ok and r.size == 5 and r.pack == nil, "a lone number is a random pack of that size")
    ok, r = spec(); check(ok and r.pack == nil and r.size == nil, "no words: roll it the usual way")
    ok, r = spec("Near-Wolf"); check(ok and r.pack[1] == "Hispo", "Near-Wolf, any case")
    ok, r = spec("hispos"); check(ok and r.pack[1] == "Hispo", "plural kinds work")
    ok, r = spec("wolves"); check(ok and r.pack[1] == "Lupus", "wolves is a wolf")
    ok, r = spec("crinos", "crinos"); check(ok and #r.pack == 2, "repeating a kind repeats it")
    ok, r = spec("0"); check(not ok and type(r) == "string", "0 savages is refused")
    ok, r = spec("999"); check(not ok, "above the limit is refused")
    ok, r = spec("banana"); check(not ok and r:find("banana"), "an unknown word is named in the message")
    ok, r = spec("2", "wolf", "3"); check(not ok, "a number with no kind after it is refused")
    ok, r = spec("20", "wolf", "20", "hispo"); check(not ok, "the total is limited, not each kind")
    check(S.PackText({ "Lupus", "Lupus", "Crinos" }) == "2 Wolf, 1 Berserker", "pack text: " .. S.PackText({ "Lupus", "Lupus", "Crinos" }))
end

dofile(root .. "/42/media/lua/shared/WTAGarouAccess.lua")
dofile(root .. "/42/media/lua/client/WTAGarouSavageAdmin.lua")
local AD = S.Admin
local replies = {}
AD.onReply = function(a) replies[#replies + 1] = a.text end
local function lastReply() return replies[#replies] end

local function resetWorld()
    D.clearAll(); D.pending = {}; D.packs = {}
    activePlayers = { alice, bob }
    getNumActivePlayers = function() return #activePlayers end
    getSpecificPlayer = function(i) return activePlayers[i + 1] end
    getPlayer = function() return activePlayers[1] end
    alice.x, alice.y, bob.x, bob.y = 0, 0, 20, 0
    cell.getZombieList = function() return { size = function() return 0 end } end
end
resetWorld()

-- Refused without privilege, on the server side too.
do
    local real = WTAGarou.Access.privileged
    WTAGarou.Access.privileged = function() return false end
    local n = #made
    D.onCommand(alice, "AdminSpawn", { pack = { "Lupus" } })
    D.onCommand(alice, "AdminCountdown", { pack = { "Lupus" } })
    D.onCommand(alice, "AdminClear", {})
    D.onCommand(alice, "Debug", { pack = { "Lupus" } })
    check(#made == n and #D.pending == 0, "a player without privilege can create nothing")
    check(lastReply():find("admin"), "and is told why")
    check(not AD.allowed(alice) and AD.handle("spawn 1 wolf") and lastReply() ~= nil, "the client refuses first")
    WTAGarou.Access.privileged = real
end

-- Spawn now, at a clicked tile: exact kinds, hunting from the start.
do
    local n = #made
    D.onCommand(alice, "AdminSpawn", { x = 100, y = 120, z = 0, pack = { "Lupus", "Hispo", "Crinos" } })
    check(#made == n + 3, "three savages created")
    local kinds = {}
    for i = n + 1, #made do
        local rec = S.Registry[S.Key(made[i])]
        check(rec and rec.hunt == true, "a manual spawn starts hunting")
        kinds[#kinds + 1] = rec.variant
        check(math.abs(made[i].x - 100) <= 6 and math.abs(made[i].y - 120) <= 6, "they appear at the clicked tile")
    end
    table.sort(kinds)
    check(table.concat(kinds, ",") == "Crinos,Hispo,Lupus", "the kinds asked for")
    check(lastReply():find("Spawned 3"), "reply names the count")
    local id = S.Registry[S.Key(made[n + 1])].packId
    check(D.packs[id] and D.packs[id].damage, "pack bookkeeping exists for matching")
    -- An unloaded tile is refused.
    local m = #made
    D.onCommand(alice, "AdminSpawn", { x = 5000, y = 5000, z = 0, pack = { "Lupus" } })
    check(#made == m and lastReply():find("not loaded"), "an unloaded tile is refused")
    -- No tile: near the admin, ring 18 to 26.
    D.onCommand(alice, "AdminSpawn", { size = 4 })
    check(#made == m + 4, "a lone size makes that many")
    for i = m + 1, #made do
        local d = math.sqrt((made[i].x - alice.x) ^ 2 + (made[i].y - alice.y) ^ 2)
        check(d >= 14 and d <= 32, "near the admin, not on top of them: " .. d)
    end
    -- The limit holds even when a client lies about it.
    m = #made
    D.onCommand(alice, "AdminSpawn", { size = 500 })
    check(#made - m == S.ADMIN_MAX_PACK, "size is clamped on the server")
end

-- Countdown with a clicked target: manual, no cooldown, no returning pack.
do
    resetWorld()
    local d = ModData.getOrCreate("WTAGarouSavage")
    d.returning = d.returning or {}
    d.returning.alice = { pack = { { variant = "Crinos", coat = "default" } }, h = hours }
    d.lastSpawn = d.lastSpawn or {}
    local before = d.lastSpawn.alice
    local n = #made
    D.onCommand(alice, "AdminCountdown", { x = 250, y = 250, z = 0, pack = { "Hispo", "Hispo" }, seconds = 20 })
    check(#D.pending == 1 and D.pending[1].manual, "a manual countdown is queued")
    local e = D.pending[1]
    check(e.tx == 250 and e.ty == 250 and #e.members == 0 and #e.listeners == 0, "target is the clicked tile; nobody in the group")
    check(table.concat(e.pack, ",") == "Hispo,Hispo" and not e.returning, "exact pack, returning pack not used")
    check(e.seconds == 20 and e.spawnAt - clockMs == 20000, "countdown length is honoured")
    check(lastReply():find("Countdown"), "reply confirms")
    clockMs = clockMs + 21000
    D.tick()
    check(#made == n + 2 and #D.pending == 0, "it spawns although nobody is near the target")
    check(d.lastSpawn.alice == before, "no cooldown was started for anyone")
    check(d.returning.alice and d.returning.alice.pack[1].variant == "Crinos", "the remembered pack was not used up")
    -- Players in earshot hear the howl; the countdown cannot be cancelled by walking away.
    resetWorld()
    halo = {}
    D.onCommand(alice, "AdminCountdown", { x = 10, y = 10, z = 0, pack = { "Lupus" }, seconds = 5 })
    check(#halo >= 1 and halo[1].text:find("distant howl"), "a listener gets the howl text")
    alice.x, alice.y, bob.x, bob.y = 900, 900, 950, 950
    n = #made
    clockMs = clockMs + 6000
    D.tick()
    check(#made == n + 1, "walking away does not cancel a manual countdown")
    alice.x, alice.y, bob.x, bob.y = 0, 0, 20, 0
    -- Seconds clamp, and the default is the sandbox countdown.
    D.pending = {}
    D.onCommand(alice, "AdminCountdown", { x = 1, y = 1, seconds = 1 })
    check(D.pending[1].seconds == 3, "shortest countdown is 3 seconds")
    D.pending = {}
    D.onCommand(alice, "AdminCountdown", { x = 1, y = 1 })
    check(D.pending[1].seconds == S.CountdownMs() / 1000, "default is the usual countdown")
end

-- Cancel, clear, list.
do
    resetWorld()
    D.onCommand(alice, "AdminCountdown", { x = 1, y = 1, pack = { "Lupus" } })
    D.onCommand(alice, "AdminCountdown", { x = 2, y = 2, pack = { "Lupus" } })
    D.onCommand(alice, "AdminList", {})
    check(lastReply():find("2 countdown"), "list shows the countdowns")
    D.onCommand(alice, "AdminCancel", {})
    check(#D.pending == 0 and lastReply():find("Cancelled 2"), "cancel clears them")
    D.onCommand(alice, "AdminSpawn", { x = 10, y = 10, pack = { "Lupus", "Hispo" } })
    D.onCommand(alice, "AdminList", {})
    check(lastReply():find("2 savage") and lastReply():find("pack"), "list shows the pack")
    local first = made[#made]
    D.onCommand(alice, "AdminClear", {})
    check(next(S.Registry) == nil and first.removed, "clear removes every savage")
    check(lastReply():find("Removed 2"), "clear says how many")
end

-- Command line: console, chat body and panel all go through AD.handle.
do
    resetWorld()
    local n = #made
    savage("spawn at 50 60 2 wolf 1 berserker")
    check(#made == n + 3, "console: spawn with a tile and a pack")
    check(math.abs(made[n + 1].x - 50) <= 6 and math.abs(made[n + 1].y - 60) <= 6, "console: the tile was used")
    check(AD.handle("countdown in 30 at 7 8 hispo") and D.pending[#D.pending].seconds == 30 and D.pending[#D.pending].tx == 7,
          "countdown with seconds, tile and pack")
    local m = #D.pending
    check(AD.handle("countdown at 5") and #D.pending == m, "a bad tile starts nothing")
    AD.handle("spawn banana"); check(#made == n + 3, "an unknown kind starts nothing")
    AD.handle("cancel"); check(#D.pending == 0, "cancel by command")
    AD.handle("clear"); check(next(S.Registry) == nil, "clear by command")
    AD.handle("help"); AD.handle("nonsense")
end

-- Right-click menu: elevated players only; single player needs -debug.
do
    resetWorld()
    local added, subs = {}, {}
    local sub = { addOption = function(_, text, target, fn) subs[#subs + 1] = { text = text, fn = fn } end }
    ISContextMenu = { getNew = function() return sub end }
    local ctx = { addOption = function(_, text) added[#added + 1] = text; return { text = text } end, addSubMenu = function() end }
    ISCoordConversion = { ToWorld = function() return 123.7, 256.2 end }
    getMouseXScaled = function() return 1 end; getMouseYScaled = function() return 1 end
    getDebug = nil
    AD.fillMenu(0, ctx, {}, false)
    check(#added == 0, "single player without -debug: no menu entry")
    getDebug = function() return true end
    AD.fillMenu(0, ctx, {}, true)
    check(#added == 0, "the menu test pass adds nothing")
    AD.fillMenu(0, ctx, {}, false)
    check(added[1] == "Spawn Savage Pack" and #subs >= 5, "with -debug the entry and its sub-entries appear")
    local n = #made
    for _, o in ipairs(subs) do if o.text:find("Spawn one Wolf") then o.fn() end end
    check(#made == n + 1 and math.abs(made[#made].x - 123) <= 6 and math.abs(made[#made].y - 256) <= 6,
          "the menu spawns at the clicked tile")
    for _, o in ipairs(subs) do if o.text:find("countdown") then o.fn() end end
    check(#D.pending == 1 and D.pending[1].tx == 123 and D.pending[1].ty == 256, "the countdown targets the clicked tile")
    -- Multiplayer: elevated roles see it without -debug; a player does not.
    getDebug = nil
    local mp = isClient
    isClient = function() return true end
    local priv = WTAGarou.Access.privileged
    WTAGarou.Access.privileged = function() return true end
    added = {}; AD.fillMenu(0, ctx, {}, false)
    check(added[1] == "Spawn Savage Pack", "multiplayer admin or GM sees it")
    WTAGarou.Access.privileged = function() return false end
    added = {}; AD.fillMenu(0, ctx, {}, false)
    check(#added == 0, "multiplayer player does not")
    WTAGarou.Access.privileged = priv
    isClient = mp
    -- Fallback tile from the clicked object when the mouse conversion is missing.
    ISCoordConversion = nil
    getDebug = function() return true end
    added = {}
    AD.fillMenu(0, ctx, { { getSquare = function() return { getX = function() return 9 end, getY = function() return 8 end, getZ = function() return 0 end } end } }, false)
    check(added[1] == "Spawn Savage Pack", "falls back to the clicked object's tile")
    getDebug = nil
    resetWorld()
end

-- ---- aggro: the nearest living thing, players favoured ---------------------
do
    resetWorld()
    local wolf = mkZombie(0, 0)
    S.Registry[S.Key(wolf)] = { variant = "Lupus", coat = "default", targets = {}, hunt = true, packId = 71 }
    local zed = mkZombie(2, 0)
    local list = { zed }
    cell.getZombieList = function() return { size = function() return #list end, get = function(_, i) return list[i + 1] end } end
    activePlayers = { alice }
    alice.x, alice.y = 25, 0
    local t = B.pickTarget(wolf, S.PICK_RADIUS)
    check(t == zed, "a zombie at its feet beats a player 25 tiles away")
    alice.x = 6
    zed.x = 3
    t = B.pickTarget(wolf, S.PICK_RADIUS)
    check(t == alice, "a player a little farther than a zombie still wins")
    alice.x = 20
    t = B.pickTarget(wolf, S.PICK_RADIUS)
    check(t == zed, "a far player does not")
    -- Stickiness: the current target keeps it against a slightly nearer rival.
    local zed2 = mkZombie(0, 2.5)
    list = { zed, zed2 }
    zed.x, zed.y = 4, 0
    check(B.pickTarget(wolf, S.PICK_RADIUS, nil, zed) == zed, "the current target is kept")
    check(B.pickTarget(wolf, S.PICK_RADIUS) == zed2, "without it the nearer one is taken")
    -- Savages and the dead are never targets.
    local other = mkZombie(1, 0); S.Registry[S.Key(other)] = { variant = "Hispo", targets = {}, hunt = true, packId = 71 }
    local dead = mkZombie(1, 1); dead.hp = 0
    list = { other, dead }
    alice.x = 40
    check(B.pickTarget(wolf, S.PICK_RADIUS) == nil, "packmates and corpses are ignored")
    list = { zed }
    -- People from other mods are zombies underneath and count 5 tiles closer.
    list = {}
    local plainNear, npc = mkZombie(5, 0), mkZombie(8, 0)
    npc.md.brainId = 7
    list = { plainNear, npc }
    alice.x = 40
    check(B.isPerson(npc) and not B.isPerson(plainNear), "a Bandits-style zombie is a person, a plain one is not")
    check(B.pickTarget(wolf, S.PICK_RADIUS) == npc, "an NPC 8 tiles off beats a plain zombie 5 tiles off")
    plainNear.x = 2
    check(B.pickTarget(wolf, S.PICK_RADIUS) == plainNear, "but not one right beside it")
    ProjectALife = { NPCHitRelay = { identity = function(o) if o == plainNear then return "uid", 1 end end } }
    npc.md.brainId = nil
    check(B.isPerson(plainNear) and not B.isPerson(npc), "an A-Life shell is recognised through its relay identity")
    ProjectALife = nil
    list = { zed }
    -- In range only.
    zed.x = 45
    check(B.pickTarget(wolf, S.PICK_RADIUS) == nil, "nothing within the hunting radius")
    -- Zombies have no isGhostMode. Calling it, even inside pcall, makes the
    -- game dump a stack trace per call (it froze a hosted game), so the scan
    -- must not make a single failing call.
    zed.x = 5
    list = { zed, mkZombie(7, 0), mkZombie(9, 1) }
    local realPcall, failed = pcall, 0
    pcall = function(f, ...)
        local r = { realPcall(f, ...) }
        if not r[1] then failed = failed + 1 end
        return unpack(r)
    end
    local picked = B.pickTarget(wolf, S.PICK_RADIUS)
    pcall = realPcall
    check(picked ~= nil and failed == 0, "scanning zombies makes no failing calls (" .. failed .. " failed)")
    S.Registry[S.Key(wolf)], S.Registry[S.Key(other)] = nil, nil
    resetWorld()
end


-- ---- scattered silver: burst, burn while standing, limp, never lethal ------
do
    resetWorld()
    local savedScatter = WTAGarou.Scatter
    WTAGarou.Scatter = { FLAG = "WTAGarou_SilverScatter" }
    local function tile(zed, on)
        local objs = on and { { getModData = function() return { WTAGarou_SilverScatter = 5 } end } } or {}
        zed.getSquare = function() return { getObjects = function() return { size = function() return #objs end, get = function(_, i) return objs[i + 1] end } end } end
    end
    local zed = mkZombie(0, 0)
    local k = S.Key(zed)
    local rec = { variant = "Hispo", coat = "default", targets = {}, hunt = false, packId = 90 }
    S.Registry[k] = rec
    local plan = S.HealthPlan("Hispo", S.HealthScale())
    zed.hp = plan
    zed.md.sHp = plan
    tile(zed, false)
    local t0 = 1000000
    check(B.silverTile(zed, zed.md, rec, t0) == false and zed.hp == plan and not zed.md.sLimpUntil, "off silver: nothing happens")
    tile(zed, true)
    check(B.silverTile(zed, zed.md, rec, t0) == true, "on a silver tile")
    check(math.abs(zed.hp - (plan - plan * S.SCATTER_HIT_FRACTION)) < 1e-6, "first contact burns a fixed share of planned health")
    check(zed.md.sHp == zed.hp, "the damage guard is told, so the burn is not reduced a second time")
    check(zed.md.sLimpUntil == t0 + S.SCATTER_LIMP_SECONDS * 1000, "the limp clock starts")
    local after = zed.hp
    B.silverTile(zed, zed.md, rec, t0 + 400)
    check(zed.hp == after, "no second tick inside a second")
    B.silverTile(zed, zed.md, rec, t0 + 1100)
    check(math.abs(zed.hp - (after - plan * S.SCATTER_TICK_FRACTION)) < 1e-6, "standing on silver keeps burning once a second")
    B.silverTile(zed, zed.md, rec, t0 + 2200)
    tile(zed, false); B.silverTile(zed, zed.md, rec, t0 + 3000)
    check(zed.md.sOnSilver == nil and zed.md.sLimpUntil > t0 + 3000, "leaving silver clears the contact flag but the limp stays")
    -- Limp: pace is scaled until the clock runs out.
    clockMs = t0 + 5000
    local realNow = S.NowMs
    S.NowMs = function() return clockMs end
    B.setPace(zed, "Hispo")
    check(zed.vars.WTASavagePace == tostring(S.VARIANTS.Hispo.pace * S.SCATTER_LIMP_PACE), "limping: movement pace is halved")
    clockMs = zed.md.sLimpUntil + 1
    B.setPace(zed, "Hispo")
    check(zed.vars.WTASavagePace == tostring(S.VARIANTS.Hispo.pace), "limp over: pace is back to normal")
    -- Never lethal: stops at the floor, however long it stands there.
    tile(zed, true); zed.md.sOnSilver = nil
    for i = 1, 60 do B.silverTile(zed, zed.md, rec, t0 + 10000 + i * 1100) end
    check(zed.hp > 0 and math.abs(zed.hp - plan * S.SCATTER_FLOOR) < 1e-6, "scattered silver stops at the floor and never kills")
    -- A savage already below the floor is not healed.
    zed.hp = 0.2; zed.md.sHp = 0.2; zed.md.sOnSilver = nil
    B.silverTile(zed, zed.md, rec, t0 + 90000000)
    check(zed.hp == 0.2, "a savage already under the floor takes no more")
    S.NowMs = realNow
    WTAGarou.Scatter = savedScatter
    S.Registry[k] = nil
    resetWorld()
end

-- ---- turn state, direct strike, growls, god mode, Java marks ---------------
do
    resetWorld()
    local marks, clears, auditForms = {}, {}, {}
    WTAGarouJava = {
        markSavage = function(zed, g, a, h) table.insert(marks, { z = zed, g = g, a = a, h = h }); return true end,
        clearSavage = function(zed) table.insert(clears, zed) end,
        setAuditForm = function(zed, f) auditForms[zed] = f end,
    }
    local wolf = mkZombie(1, 0)
    local key = S.Key(wolf)
    S.Registry[key] = { variant = "Hispo", coat = "default", targets = { "alice" }, hunt = true, packId = 81, tx = 0, ty = 0, tz = 0 }
    activePlayers = { alice }
    alice.x, alice.y = 0, 0
    -- Java marks, once per zombie and form, with the form's own sounds.
    B.setPace(wolf, "Hispo")
    B.setPace(wolf, "Hispo")
    check(#marks == 1 and marks[1].z == wolf, "the Java side is told once")
    check(auditForms[wolf] == "Savage:Hispo", "the log-only sound audit files it under its variant")
    check(marks[1].g == "WTAGarou_HispoGrowl" and marks[1].a == "WTAGarou_HispoBark" and marks[1].h == "WTAGarou_HispoBark",
          "with the Hispo growl, attack and hurt sounds")
    B.cleanup(wolf)
    check(clears[1] == wolf, "cleanup unmarks it")
    B.setPace(wolf, "Hispo")
    check(#marks == 2, "marked again after an unmark")
    for variant, voice in pairs(S.VOICE) do
        check(voice.growl and voice.attack and voice.hurt and not voice.growl:find("Zombie"), variant .. " has growl, attack and hurt sounds")
    end
    WTAGarouJava = nil
    check(pcall(B.setPace, mkZombie(5, 5), "Lupus"), "no Java mod: setPace still works")

    -- The alerted turn is left at once.
    local idle = {}
    ZombieIdleState = { instance = function() return idle end }
    wolf.actionState = "turnalerted"
    function wolf:getActionStateName() return self.actionState end
    function wolf:changeState(st) self.changedTo = st; self.actionState = "idle" end
    clockMs = clockMs + 5000
    B.update(wolf)
    check(wolf.changedTo == idle, "a savage in the turn-alerted state is sent back to idle")
    wolf.changedTo = nil
    B.update(wolf)
    check(wolf.changedTo == nil, "and nothing happens in any other state")

    -- Next to a player with no engine attack: a direct strike after a few seconds.
    local hits = {}
    local origCmd2 = S.serverHandler
    S.serverHandler = function(pl, cmd, args) if cmd == "Hit" then table.insert(hits, args) end; return origCmd2(pl, cmd, args) end
    wolf.x, wolf.y = 1, 0
    wolf.actionState = "walktoward"
    wolf.md.sNear, wolf.md.sLastStrike = nil, nil
    wolf.md.sTarget = alice
    clockMs = clockMs + 1000
    B.update(wolf)
    check(#hits == 0, "no strike the moment it arrives")
    clockMs = clockMs + 2000
    B.update(wolf)
    check(#hits == 0, "none after 2 s")
    local before = #alice.damage
    clockMs = clockMs + 2000
    B.update(wolf)
    check(#hits == 1 and hits[1].fallback == true, "a direct strike after " .. S.FALLBACK_STRIKE_SECONDS .. " s")
    check(#alice.damage == before + 1, "it goes through the normal server hit and wounds the player")
    -- An engine attack in progress is left alone.
    hits = {}
    wolf.md.sNear, wolf.md.sLastStrike = nil, nil
    wolf.actionState = "attack"
    clockMs = clockMs + 1000; B.update(wolf)
    clockMs = clockMs + 5000; B.update(wolf)
    check(#hits == 0, "no direct strike while the attack state is running")
    -- Knocked to the ground: no direct strike, and a fresh grace period after.
    wolf.actionState = "onground"
    wolf.md.sNear, wolf.md.sLastStrike = nil, nil
    clockMs = clockMs + 1000; B.update(wolf)
    clockMs = clockMs + 6000; B.update(wolf)
    check(#hits == 0, "no direct strike while the savage is on the ground")
    check(wolf.md.sNear == clockMs, "the grace period restarts while it is down")
    wolf.actionState = "walktoward"
    clockMs = clockMs + 1000; B.update(wolf)
    check(#hits == 0, "back on its feet it does not strike at once")
    -- A strike from the engine attack restarts the clock.
    wolf.actionState = "walktoward"
    wolf.md.sNear, wolf.md.sLastStrike = nil, nil
    clockMs = clockMs + 1000; B.update(wolf)
    wolf.md.sLastStrike = clockMs
    clockMs = clockMs + 2500; B.update(wolf)
    check(#hits == 0, "a recent strike postpones the direct strike")
    -- A player in a car is never struck this way.
    wolf.md.sNear, wolf.md.sLastStrike = nil, nil
    function alice:getVehicle() return {} end
    clockMs = clockMs + 1000; B.update(wolf)
    clockMs = clockMs + 5000; B.update(wolf)
    check(#hits == 0, "no direct strike on a player inside a vehicle")
    alice.getVehicle = nil
    -- Out of reach resets the timer.
    wolf.x = 6
    clockMs = clockMs + 1000; B.update(wolf)
    check(wolf.md.sNear == nil, "out of reach: the timer resets")
    S.serverHandler = origCmd2

    -- God mode: the swing lands on nothing.
    D.lastHit = {}
    function alice:isGodMod() return true end
    local n = #alice.damage
    S.serverHandler(alice, "Hit", { id = key, pn = "alice", x = 1, y = 0 })
    check(#alice.damage == n, "god mode: no wound")
    alice.isGodMod = nil

    -- A landed swing makes the claw or jaw contact sound for every client.
    do
        local sentC = {}
        local origTC = S.ToClients
        S.ToClients = function(cmd, args) table.insert(sentC, { cmd = cmd, args = args }); return origTC(cmd, args) end
        D.lastHit = {}
        S.serverHandler(alice, "Hit", { id = key, pn = "alice", x = 1, y = 0 })
        local contact
        for _, e in ipairs(sentC) do if e.cmd == "Bark" and e.args.sound == S.VOICE[S.Registry[key].variant].contact then contact = e end end
        check(contact ~= nil, "a landed hit broadcasts the contact sound")
        check(S.VOICE.Crinos.contact == "ZombieScratch" and S.VOICE.Hispo.contact == "ZombieBite"
              and S.VOICE.Lupus.contact == "ZombieBite", "Berserker claws scratch, Near-Wolf and Wolf jaws bite")
        sentC = {}
        D.lastHit = {}
        function alice:isGodMod() return true end
        S.serverHandler(alice, "Hit", { id = key, pn = "alice", x = 1, y = 0 })
        check(#sentC == 1 and sentC[1].args.sound == S.VOICE[S.Registry[key].variant].contact, "a god-mode player still hears the contact sound")
        alice.isGodMod = nil
        S.ToClients = origTC
        D.lastHit = {}
    end

    -- Growl: a sound for the clients, no zombie pulled in.
    local sent = {}
    local origToClients = S.ToClients
    S.ToClients = function(cmd, args) table.insert(sent, { cmd = cmd, args = args }); return origToClients(cmd, args) end
    local heard = {}
    addSound = function(src, x, y, zc, radius) table.insert(heard, radius) end
    D.lastGrowl = {}
    S.serverHandler(alice, "Bark", { id = key, x = 1, y = 0, z = 0, growl = true })
    check(#sent == 1 and sent[1].cmd == "Bark" and sent[1].args.sound == "WTAGarou_HispoGrowl", "a growl is broadcast with the Hispo growl sound")
    check(#heard == 0, "a growl pulls no zombies")
    S.serverHandler(alice, "Bark", { id = key, x = 1, y = 0, z = 0, growl = true })
    check(#sent == 1, "growls are rate limited")
    S.ToClients = origToClients
    -- The brain growls while hunting a target.
    local growls = 0
    local origCmd3 = S.serverHandler
    S.serverHandler = function(pl, cmd, args) if cmd == "Bark" and args.growl then growls = growls + 1 end; return origCmd3(pl, cmd, args) end
    wolf.x = 3
    wolf.md.sNextGrowl = nil
    wolf.md.sNextBark = clockMs + 600000
    for _ = 1, 40 do clockMs = clockMs + 500; B.update(wolf) end
    check(growls >= 2 and growls <= 8, "about one growl every 3 to 7 s in 20 s of combat (" .. growls .. ")")
    S.serverHandler = origCmd3
    resetWorld()
end

-- ---- blocked by a door, window or wall -------------------------------------
do
    resetWorld()
    local origCell, origInstanceof = getCell, instanceof
    instanceof = function(o, cls) return type(o) == "table" and o.__class == cls end
    local objectsBySquare = {}
    local function put(x, y, o) local k = x .. "," .. y; objectsBySquare[k] = objectsBySquare[k] or {}; table.insert(objectsBySquare[k], o) end
    getCell = function() return { getGridSquare = function(_, x, y, zz)
        local list = objectsBySquare[x .. "," .. y] or {}
        return { getObjects = function() return { size = function() return #list end, get = function(_, i) return list[i + 1] end } end }
    end } end
    local function mkObj(cls, x, y, f)
        local o = { __class = cls, x = x, y = y, f = f or {}, log = {} }
        function o:getX() return self.x end
        function o:getY() return self.y end
        for _, n in ipairs({ "IsOpen", "isLocked", "isLockedByKey", "isBarricaded", "isSmashed", "isDestroyed" }) do
            o[n] = function(self) return self.f[n] == true end
        end
        function o:ToggleDoor(who) self.f.IsOpen = true; table.insert(self.log, "toggle") end
        function o:ToggleWindow(who) self.f.IsOpen = true; table.insert(self.log, "togglewin") end
        function o:smashWindow() self.f.isSmashed = true; table.insert(self.log, "smash") end
        function o:getThumpableFor() return nil end
        return o
    end
    local function mkStuck()
        local z = mkZombie(10, 10)
        z.state = "pathfind"
        function z:getActionStateName() return self.state end
        function z:setThumpTarget(o) self.thump = o end
        function z:climbThroughWindow(o) self.climbed = o end
        function z:climbThroughWindowFrame(o) self.climbedFrame = o end
        local rec = { variant = "Crinos", hunt = true, packId = 1, tx = 0, ty = 0, tz = 0 }
        local target = mkPlayer("tgt", 20, 10)
        return z, rec, target
    end
    local t0 = 1000000
    local function stuckNow(z, rec, target)
        -- one tick starts the clock, a second one after the wait fires it
        local md = z.md
        B.unstick(z, rec, md, "k", target, 10, t0)
        return B.unstick(z, rec, md, "k", target, 10, t0 + S.STUCK_SECONDS * 1000 + 1)
    end

    -- Timing: nothing happens before STUCK_SECONDS, the player keeps the escape window.
    local z, rec, target = mkStuck()
    check(B.unstick(z, rec, z.md, "k", target, 10, t0) == false, "first tick only starts the clock")
    check(B.unstick(z, rec, z.md, "k", target, 10, t0 + (S.STUCK_SECONDS - 1) * 1000) == false, "no action before the stuck time")
    check(z.path == nil and z.thump == nil, "nothing issued early")
    -- Moving resets the clock.
    z.x = 12
    check(B.unstick(z, rec, z.md, "k", target, 10, t0 + S.STUCK_SECONDS * 1000 + 1) == false, "moving farther than the threshold restarts the wait")
    -- Close to the target is not stuck.
    local zc, recc, tc = mkStuck()
    B.unstick(zc, recc, zc.md, "k", tc, 1.0, t0)
    check(B.unstick(zc, recc, zc.md, "k", tc, 1.0, t0 + 60000) == false, "next to the target is never stuck")
    -- Attack, thump and climb states never count.
    for _, st in ipairs({ "attack", "thump", "climbwindow", "onground" }) do
        local zi, ri, ti = mkStuck(); zi.state = st
        B.unstick(zi, ri, zi.md, "k", ti, 10, t0)
        check(B.unstick(zi, ri, zi.md, "k", ti, 10, t0 + 60000) == false, "state '" .. st .. "' is not stuck")
    end

    -- Closed unlocked door: opened.
    objectsBySquare = {}
    local door = mkObj("IsoDoor", 11, 10); put(11, 10, door)
    z, rec, target = mkStuck()
    check(stuckNow(z, rec, target) == true and door.f.IsOpen and door.log[1] == "toggle", "closed unlocked door is opened")
    check(z.md.sBroke == true and z.thump == nil, "opening a door does not also thump it")
    -- The retry waits STUCK_RETRY_SECONDS, not the full time.
    door.f.IsOpen = false; door.f.isLocked = true
    local tNow = t0 + S.STUCK_SECONDS * 1000 + 1
    check(B.unstick(z, rec, z.md, "k", target, 10, tNow + (S.STUCK_RETRY_SECONDS - 1) * 1000) == false, "retry not before the retry time")
    check(B.unstick(z, rec, z.md, "k", target, 10, tNow + S.STUCK_RETRY_SECONDS * 1000 + 1) == true and z.thump == door, "locked door is thumped on the retry")

    -- Barricaded door: thump. Open door: ignored (nothing to do).
    objectsBySquare = {}
    local bdoor = mkObj("IsoDoor", 11, 10, { isBarricaded = true }); put(11, 10, bdoor)
    z, rec, target = mkStuck()
    stuckNow(z, rec, target)
    check(z.thump == bdoor and #bdoor.log == 0, "barricaded door is thumped, not toggled")
    objectsBySquare = {}
    put(11, 10, mkObj("IsoDoor", 11, 10, { IsOpen = true }))
    z, rec, target = mkStuck()
    stuckNow(z, rec, target)
    check(z.thump == nil and z.climbed == nil and z.md.sDetour ~= nil, "an open door is no obstacle: walks around instead")

    -- Windows: smashed climbs, closed thumps, frame climbs.
    objectsBySquare = {}
    local smashed = mkObj("IsoWindow", 11, 10, { isSmashed = true }); put(11, 10, smashed)
    z, rec, target = mkStuck(); stuckNow(z, rec, target)
    check(z.climbed == smashed, "smashed window is climbed through")
    objectsBySquare = {}
    local closedWin = mkObj("IsoWindow", 11, 10); put(11, 10, closedWin)
    z, rec, target = mkStuck(); stuckNow(z, rec, target)
    check(z.thump == nil and closedWin.log[1] == "togglewin" and closedWin.f.IsOpen, "a Berserker tries a closed unlocked window first and opens it")
    objectsBySquare = {}
    local lockedWin = mkObj("IsoWindow", 11, 10, { isLocked = true }); put(11, 10, lockedWin)
    z, rec, target = mkStuck(); stuckNow(z, rec, target)
    check(z.thump == lockedWin and #lockedWin.log == 0, "a locked window is thumped")
    -- A wolf has no hands: closed unlocked door and window are bashed, never opened.
    objectsBySquare = {}
    local wdoor, wwin = mkObj("IsoDoor", 11, 10), mkObj("IsoWindow", 11, 10)
    put(11, 10, wdoor)
    z, rec, target = mkStuck(); rec.variant = "Hispo"; stuckNow(z, rec, target)
    check(z.thump == wdoor and #wdoor.log == 0, "a Near-Wolf bashes a closed unlocked door instead of opening it")
    objectsBySquare = {}; put(11, 10, wwin)
    z, rec, target = mkStuck(); rec.variant = "Lupus"; stuckNow(z, rec, target)
    check(z.thump == wwin and #wwin.log == 0, "a Wolf bashes a closed window")
    check(B.obstacleAction(wdoor, "door") == "open", "obstacleAction keeps its old default for a door")
    -- Going through a window that is not smashed breaks it: Berserker and Near-Wolf, not the small Wolf.
    for variant, breaks in pairs({ Crinos = true, Hispo = true, Lupus = false }) do
        objectsBySquare = {}
        local ow = mkObj("IsoWindow", 11, 10, { IsOpen = true }); put(11, 10, ow)
        z, rec, target = mkStuck(); rec.variant = variant; stuckNow(z, rec, target)
        check(z.climbed == ow and (ow.f.isSmashed == true) == breaks, variant .. " through an open window: climbs, glass broken = " .. tostring(breaks))
    end
    objectsBySquare = {}
    local sw = mkObj("IsoWindow", 11, 10, { isSmashed = true }); put(11, 10, sw)
    z, rec, target = mkStuck(); stuckNow(z, rec, target)
    check(z.climbed == sw and #sw.log == 0, "an already smashed window is not smashed again")
    objectsBySquare = {}
    local frame = mkObj("IsoWindowFrame", 11, 10); put(11, 10, frame)
    z, rec, target = mkStuck(); stuckNow(z, rec, target)
    check(z.climbedFrame == frame, "empty window frame is climbed through")

    -- Objects behind the savage or out of reach are ignored.
    objectsBySquare = {}
    put(9, 10, mkObj("IsoDoor", 9, 10))
    z, rec, target = mkStuck(); stuckNow(z, rec, target)
    check(z.thump == nil and z.md.sDetour ~= nil, "a door behind the savage is ignored")

    -- Nothing in the way: a detour to the side that then expires.
    objectsBySquare = {}
    z, rec, target = mkStuck()
    check(stuckNow(z, rec, target) == true and z.md.sDetour and z.path, "no obstacle: a detour is walked")
    check(math.abs(z.md.sDetour.y - 10) > 3, "the detour goes to the side of the line to the target")
    z.path = nil
    local tDet = t0 + S.STUCK_SECONDS * 1000 + 1
    check(B.unstick(z, rec, z.md, "k", target, 10, tDet + 1000) == true and z.path and z.path[2] == z.md.sDetour.y, "detour is kept for a few seconds")
    z.x, z.y = 13, 14   -- it walked the detour
    check(B.unstick(z, rec, z.md, "k", target, 10, tDet + S.DETOUR_SECONDS * 1000 + 100) == false, "detour ends and normal pathing resumes")
    local base = tDet + S.DETOUR_SECONDS * 1000 + 100
    check(B.unstick(z, rec, z.md, "k", target, 10, base + 5000) == false, "after moving, the full wait applies again")
    local nBreaks = z.md.sBreaks
    check(B.unstick(z, rec, z.md, "k", target, 10, base + S.STUCK_SECONDS * 1000 + 1) == true and z.md.sBreaks == nBreaks + 1, "still stuck after the detour: tries again")

    -- Wired into hunting: a stuck savage in B.update acts after the wait.
    objectsBySquare = {}
    local d2 = mkObj("IsoDoor", 11, 10); put(11, 10, d2)
    local hz = mkZombie(10, 10)
    function hz:getActionStateName() return "pathfind" end
    function hz:setThumpTarget(o) self.thump = o end
    local hkey = S.Key(hz)
    S.Registry[hkey] = { variant = "Crinos", coat = "default", targets = { "alice" }, hunt = true, packId = 82, tx = 0, ty = 0, tz = 0 }
    alice.x, alice.y = 24, 10
    activePlayers = { alice }
    local c0 = clockMs
    for _ = 1, 60 do clockMs = clockMs + 700; B.update(hz) end
    for _ = 1, 40 do clockMs = clockMs + 700; B.update(hz) end
    check(d2.f.IsOpen == true, "a savage hunting a distant player opens the door in its way after the stuck wait")
    check(clockMs - c0 >= S.STUCK_SECONDS * 1000, "and not before the escape window")
    getCell, instanceof = origCell, origInstanceof
    resetWorld()
end

-- ---- Next update: head straight for a window or door ------------------------
do
    resetWorld()
    local origCell, origInstanceof = getCell, instanceof
    instanceof = function(o, cls) return type(o) == "table" and o.__class == cls end
    local objectsBySquare = {}
    local function put(x, y, o) local k = x .. "," .. y; objectsBySquare[k] = objectsBySquare[k] or {}; table.insert(objectsBySquare[k], o) end
    getCell = function() return { getGridSquare = function(_, x, y, zz)
        local list = objectsBySquare[x .. "," .. y] or {}
        return { getObjects = function() return { size = function() return #list end, get = function(_, i) return list[i + 1] end } end }
    end } end
    local function mkObj(cls, x, y, f)
        local o = { __class = cls, x = x, y = y, f = f or {}, log = {} }
        function o:getX() return self.x end
        function o:getY() return self.y end
        for _, n in ipairs({ "IsOpen", "isLocked", "isLockedByKey", "isBarricaded", "isSmashed", "isDestroyed" }) do
            o[n] = function(self) return self.f[n] == true end
        end
        function o:ToggleDoor(who) self.f.IsOpen = true end
        function o:ToggleWindow(who) self.f.IsOpen = true; table.insert(self.log, "togglewin") end
        function o:smashWindow() self.f.isSmashed = true; table.insert(self.log, "smash") end
        function o:getThumpableFor() return nil end
        return o
    end
    local function side(c, outside) function c:getCurrentSquare() return { isOutside = function() return outside end } end end
    local function mk(zOut, pOut)
        local z = mkZombie(10, 10)
        z.state = "pathfind"
        function z:getActionStateName() return self.state end
        function z:setThumpTarget(o) self.thump = o end
        function z:climbThroughWindow(o) self.climbed = o end
        function z:climbThroughWindowFrame(o) self.climbedFrame = o end
        side(z, zOut)
        local p = mkPlayer("tgt", 20, 10)
        side(p, pOut)
        local rec = { variant = "Crinos", hunt = true, packId = 1, tx = 0, ty = 0, tz = 0 }
        return z, rec, p
    end
    local t0 = 5000000

    -- Same side of the wall: nothing happens, the normal path is used.
    local z, rec, p = mk(true, true)
    put(12, 10, mkObj("IsoWindow", 12, 10))
    check(B.seekEntry(z, rec, z.md, "k", p, 10, t0) == false and z.thump == nil, "same side of the wall: no entry search")
    -- Target inside, savage outside: a closed window and a closed door; the window wins even when the door is nearer.
    objectsBySquare = {}
    local win, door = mkObj("IsoWindow", 14, 10), mkObj("IsoDoor", 12, 11)
    put(14, 10, win); put(12, 11, door)
    z, rec, p = mk(true, false)
    check(B.seekEntry(z, rec, z.md, "k", p, 10, t0) == true, "target indoors: the savage heads for the entry at once")
    check(z.thump == nil and z.path ~= nil, "it walks toward the window first (too far to touch)")
    check(z.md.sEntry.kind == "window", "a window is chosen over a nearer door")
    check(z.path[1] < win.x + 1.5 and z.path[1] > win.x - 1.5, "the walk ends next to the window, not inside the wall")
    -- Close enough: it breaks the window (closed window = thump); no 15 s wait.
    z.x, z.y = 13.2, 10.2; z.path = nil
    check(B.seekEntry(z, rec, z.md, "k", p, 6, t0 + 100) == true and z.thump == nil and win.log[1] == "togglewin" and win.f.IsOpen,
          "next to the window a Berserker tries it first and opens it")
    check(B.seekEntry(z, rec, z.md, "k", p, 6, t0 + 600) == true and z.climbed == win and win.f.isSmashed == true,
          "then it climbs through, and the glass breaks on the way")
    -- A locked window: it attacks it.
    win.f.IsOpen, win.f.isSmashed, win.f.isLocked = false, false, true
    z.climbed = nil; z.md.sEntry = nil
    check(B.seekEntry(z, rec, z.md, "k", p, 6, t0 + 700) == true and z.thump == win, "a locked window is attacked")
    -- Broken window: it climbs through.
    win.f.isSmashed = true
    z.thump = nil; z.md.sEntry = nil
    check(B.seekEntry(z, rec, z.md, "k", p, 6, t0 + 3000) == true and z.climbed == win, "a smashed window is climbed")
    -- Already thumping: leave it alone.
    win.f.isSmashed = false
    z.md.sEntry = { o = win, kind = "window", x = 14.5, y = 10.5, until_ = t0 + 9e6 }
    z.state = "thump"; z.thump = nil; z.path = nil
    check(B.seekEntry(z, rec, z.md, "k", p, 6, t0 + 3500) == true and z.thump == nil and z.path == nil, "while it is already breaking in, nothing else is ordered")
    -- A door only: it opens it. Open doors and windows are not targets.
    objectsBySquare = {}
    local d2 = mkObj("IsoDoor", 11, 10); put(11, 10, d2)
    z, rec, p = mk(true, false); z.x, z.y = 10.6, 10.5
    check(B.seekEntry(z, rec, z.md, "k", p, 10, t0) == true and d2.f.IsOpen == true, "a closed door is opened right away")
    d2.f.IsOpen = true
    z.md.sEntry = nil
    check(B.seekEntry(z, rec, z.md, "k", p, 10, t0 + 5000) == false, "an open door is left to the normal path")
    -- Nothing around, a far target, another floor: false.
    objectsBySquare = {}
    z, rec, p = mk(true, false)
    check(B.seekEntry(z, rec, z.md, "k", p, 10, t0) == false, "no door or window near: normal behaviour")
    put(12, 10, mkObj("IsoWindow", 12, 10))
    check(B.seekEntry(z, rec, z.md, "k", p, 40, t0) == false, "a target far away is not an entry job")
    -- Off switch.
    local saved = S.ENTRY_RADIUS; S.ENTRY_RADIUS = 0
    check(B.seekEntry(z, rec, z.md, "k", p, 10, t0) == false, "ENTRY_RADIUS 0 turns it off")
    S.ENTRY_RADIUS = saved
    -- Wired into hunting.
    objectsBySquare = {}
    local w2 = mkObj("IsoWindow", 13, 10); put(13, 10, w2)
    local hz = mkZombie(12.2, 10.2)
    function hz:getActionStateName() return "pathfind" end
    function hz:setThumpTarget(o) self.thump = o end
    side(hz, true)
    local hkey = S.Key(hz)
    S.Registry[hkey] = { variant = "Hispo", coat = "default", targets = { "alice" }, hunt = true, packId = 83, tx = 0, ty = 0, tz = 0 }
    side(alice, false); alice.x, alice.y = 20, 10
    activePlayers = { alice }
    local c0 = clockMs
    for _ = 1, 4 do clockMs = clockMs + 700; B.update(hz) end
    check(hz.thump == w2 and clockMs - c0 < S.STUCK_SECONDS * 1000, "hunting a target indoors: the savage attacks the window well before the stuck wait")
    alice.getCurrentSquare = nil
    getCell, instanceof = origCell, origInstanceof
    resetWorld()
end

-- ---- Next update: a dying savage keeps its look ------------------------------
do
    resetWorld()
    local savedJava = WTAGarouJava
    local jc = {}
    WTAGarouJava = setmetatable({}, { __index = function(_, name)
        return function(...) jc[#jc + 1] = { name = name, args = { ... } }; return "ready" end
    end })
    local z = mkZombie(5, 5)
    local key = S.Key(z)
    S.Registry[key] = { variant = "Hispo", coat = "default", targets = {}, hunt = true }
    local list = { z }
    getCell = function() return { getZombieList = function() return { size = function() return #list end, get = function(_, i) return list[i + 1] end } end } end
    local realNow2 = S.NowMs
    S.NowMs = function() return clockMs end
    local function scanNow() clockMs = clockMs + 1000; C.scan() end
    scanNow()
    check(C.applied[z] ~= nil, "a savage is dressed")
    jc = {}
    -- The server reports a death: the look stays through the death animation.
    C.onCommand("Gone", { id = key, died = true })
    scanNow()
    local reverted = false
    for _, c in ipairs(jc) do if c.name == "setWolf" and c.args[2] == false then reverted = true end end
    check(C.applied[z] ~= nil and not reverted, "a savage that died keeps its wolf look")
    z.hp = 0
    scanNow()
    local marked
    for _, c in ipairs(jc) do if c.name == "markSavageCorpse" then marked = c end end
    check(marked and marked.args[4] == "Hispo", "the corpse look is registered locally at death")
    scanNow()
    local n = 0
    for _, c in ipairs(jc) do if c.name == "markSavageCorpse" then n = n + 1 end end
    check(n == 1, "and only once")
    -- The zombie leaves the world (it became a corpse): no stale entry stays.
    list = {}
    scanNow()
    check(C.applied[z] == nil, "a zombie that is gone is forgotten")
    -- A despawn (no died flag) still reverts at once.
    local z2 = mkZombie(6, 6)
    local key2 = S.Key(z2)
    S.Registry[key2] = { variant = "Hispo", coat = "default", targets = {}, hunt = true }
    list = { z2 }
    scanNow()
    jc = {}
    C.onCommand("Gone", { id = key2 })
    scanNow()
    local rev2 = false
    for _, c in ipairs(jc) do if c.name == "setWolf" and c.args[2] == false then rev2 = true end end
    check(rev2 and C.applied[z2] == nil, "a despawned savage is reverted")
    S.NowMs = realNow2
    WTAGarouJava = savedJava
    resetWorld()
end

print(string.format("savage_test: %d checks passed", checks))
