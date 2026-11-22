-- 0.5.9: metamorphosis noise-erosion coating + scale-weighted shift blood tests.
local root = assert(arg[1])
package.path = root .. "/42/media/lua/shared/?.lua;" .. root .. "/42/media/lua/client/?.lua;"
    .. root .. "/42/media/lua/server/?.lua;" .. package.path

local checks, clock = 0, 100.0
local paused, speed, bloodLvl = false, 1.0, 3
local server, client = false, false

local function check(ok, msg)
    checks = checks + 1
    if not ok then error("FAIL: " .. tostring(msg), 2) end
end
local function near(a, b, msg)
    check(math.abs(a - b) < 1e-5, tostring(msg) .. " (got " .. tostring(a) .. ", want " .. tostring(b) .. ")")
end

getTimestamp = function() return math.floor(clock) end
getTimestampMs = function() return clock * 1000 end
isServer = function() return server end
isClient = function() return client end
isGamePaused = function() return paused end
getGameTime = function()
    return {
        getTrueMultiplier = function() return speed end,
        getMultiplier = function() return speed end,
    }
end
UIManager = {
    getSpeedControls = function()
        return { getCurrentGameSpeed = function() return paused and 0 or 1 end }
    end,
}
getSandboxOptions = function()
    return {
        getOptionByName = function(_, name)
            if name == "BloodLevel" then
                return { getValue = function() return bloodLvl end }
            end
        end,
    }
end
Events = {}
for _, name in ipairs({ "OnTick", "OnClientCommand", "OnServerCommand", "OnGameStart",
        "OnCreatePlayer", "OnPlayerUpdate", "OnPlayerDeath", "OnClothingUpdated" }) do
    Events[name] = { handlers = {} }
    Events[name].Add = function(fn) table.insert(Events[name].handlers, fn) end
end

local preloadedPaths = {}
getTexture = function(path)
    preloadedPaths[path] = (preloadedPaths[path] or 0) + 1
    return { path = path }
end

require "WTAGarouDefinitions"
require "WTAGarouState"
require "WTAGarouShiftGore"
local G = WTAGarou.ShiftGore

-- 1. Verify all 24 erosion step PNGs exist with valid PNG signatures
for i = 1, 12 do
    for _, prefix in ipairs({ "WTAGarou_ShiftGore_", "WTAGarou_ShiftGoreWolf_" }) do
        local p = string.format("%s/common/media/textures/Body/%s%02d.png", root, prefix, i)
        local f = io.open(p, "rb")
        check(f ~= nil, "missing texture: " .. p)
        local sig = f:read(8)
        f:close()
        check(sig == "\137PNG\r\n\26\n", "invalid PNG signature: " .. p)
    end
end

G.preload()
G.preload() -- idempotent
check(preloadedPaths["media/textures/Body/WTAGarou_ShiftGore_01.png"] == 1
    and preloadedPaths["media/textures/Body/WTAGarou_ShiftGore_12.png"] == 1
    and preloadedPaths["media/textures/Body/WTAGarou_ShiftGoreWolf_01.png"] == 1
    and preloadedPaths["media/textures/Body/WTAGarou_ShiftGoreWolf_12.png"] == 1,
    "preload warms all 24 body + wolf gore step PNGs exactly once")

-- 2. Local channel -> finish -> complete -> 2s fade, plus step deduping
local javaGoreCalls, javaBloodCalls = {}, {}
WTAGarouJava = {
    setShiftGore = function(p, v)
        javaGoreCalls[#javaGoreCalls + 1] = { p = p, v = v }
        return true
    end,
    spawnShiftBlood = function(p, droplets, minVel, maxVel, floorBig, floorSmall, wallSplats, wallDist, wallAlpha)
        javaBloodCalls[#javaBloodCalls + 1] = {
            p = p, droplets = droplets, minVel = minVel, maxVel = maxVel,
            floorBig = floorBig, floorSmall = floorSmall,
            wallSplats = wallSplats, wallDist = wallDist, wallAlpha = wallAlpha,
        }
        return droplets + floorBig + floorSmall + wallSplats
    end,
    setScale = function() return true end,
    clear = function() end,
}

local function makeActor(id, name, localPlayer, cursed)
    local p = {
        id = id, name = name, localPlayer = localPlayer ~= false,
        data = { WTAGarou = {
            isGarou = true, origin = cursed and "cursed" or "born",
            lycanActive = cursed == true, lycanRevealed = cursed == true,
            form = "Homid", rage = 60,
        } },
        floorBig = 0, splats = 0,
    }
    function p:getOnlineID() return self.id end
    function p:getUsername() return self.name end
    function p:getModData() return self.data end
    function p:isLocalPlayer() return self.localPlayer end
    function p:isDead() return self.dead == true end
    function p:isFemale() return false end
    function p:getVehicle() return self.vehicle end
    function p:setVariable() end
    function p:clearVariable() end
    function p:splatBloodFloorBig() self.floorBig = self.floorBig + 1 end
    function p:splatBlood() self.splats = self.splats + 1 end
    return p
end

for _, cursed in ipairs({ false, true }) do
    local p = makeActor(1, cursed and "cursed" or "born", true, cursed)
    local action = {}
    javaGoreCalls, javaBloodCalls = {}, {}

    G.start(p, action)
    near(G.value(p), 0, "channel starts at 0 gore")
    G.progress(p, action, 0.5)
    near(G.value(p), 0, "first half of channel stays at 0 gore (erode-in runs over final half)")
    G.progress(p, action, 0.75)
    near(G.value(p), 0.5, "75% channel (halfway through erode-in) reaches 0.5 gore")
    local callsAtHalf = #javaGoreCalls
    G.progress(p, action, 0.7525) -- still step 6
    check(#javaGoreCalls == callsAtHalf, "staying within quantized step 6 does not re-call Java")
    G.progress(p, action, 1.0)
    near(G.value(p), 1.0, "end of channel reaches 1.0 gore (step 12)")

    G.finish(p, action)
    clock = clock + 0.15
    near(G.value(p), 1.0, "pending state holds step 12 with zero flash before TransformCompleted")

    local made, scaleUp = G.complete(p, "Homid", "Crinos")
    check(scaleUp == true and made == 10 + 2 + 5 + 3 and #javaBloodCalls == 1
        and javaBloodCalls[1].droplets == 10,
        "Homid -> Crinos triggers HEAVY shift blood for " .. p.name)
    near(G.value(p), 1.0, "Frame 0 of target form starts at 1.0 gore")

    clock = clock + 0.5
    near(G.apply(p), 0.5, "0.5s into 1s fade erodes halfway out")
    clock = clock + 0.55
    local vDone, activeDone = G.apply(p)
    check(vDone == 0 and activeDone == false and javaGoreCalls[#javaGoreCalls].v == 0,
        "1s flat fade finishes cleanly at step 0")
end

-- 3. Cancellation erodes out over 1s flat, and restarting mid-fade resumes from visible gore
local cancelActor = makeActor(2, "cancel", true, false)
local act1 = {}
G.start(cancelActor, act1)
G.progress(cancelActor, act1, 0.75)
G.cancel(cancelActor, act1)
near(G.value(cancelActor), 0.5, "cancel starts fade from current visible 0.5 gore")
clock = clock + 0.5
near(G.value(cancelActor), 0.25, "0.5s into cancelled 1s fade reaches 0.25")
local act2 = {}
G.start(cancelActor, act2)
near(G.value(cancelActor), 0.25, "restarting channel mid-fade begins smoothly at 0.25")
G.progress(cancelActor, act2, 0.5)
near(G.value(cancelActor), 0.25, "first half of restarted channel holds visible 0.25 without snapping to 0")
G.progress(cancelActor, act2, 1.0)
near(G.value(cancelActor), 1.0, "restarted channel reaches 1.0")
G.clear(cancelActor)

-- 4. Pause & game-speed scaling on fade and pending timeout
local pauseActor = makeActor(3, "pause", true, true)
G.complete(pauseActor, "Crinos", "Homid")
paused = true
clock = clock + 10.0
near(G.value(pauseActor), 1.0, "paused game freezes metamorphosis gore fade")
paused = false
speed = 2.0
clock = clock + 0.25 -- 0.25s real * 2x speed = 0.5s game fade (50% of 1s)
near(G.value(pauseActor), 0.5, "2x game speed advances 1s fade by half in 0.25 real seconds")
clock = clock + 0.30
near(G.value(pauseActor), 0.0, "2x game speed completes 1s fade in ~0.5 real seconds")
speed = 1.0

-- 5. Scale-weighted blood direction across all form transitions + BloodLevel + vehicle + fallback
local scaleUpPairs = {
    { "Homid", "Lupus" }, { "Homid", "Glabro" }, { "Homid", "Hispo" }, { "Homid", "Crinos" },
    { "Lupus", "Glabro" }, { "Glabro", "Hispo" }, { "Hispo", "Crinos" },
}
for _, pair in ipairs(scaleUpPairs) do
    local preset, up = G.bloodProfileFor(pair[1], pair[2])
    check(up == true and preset == WTAGarou.ShiftBlood.HEAVY,
        "scale-up pair uses HEAVY blood: " .. pair[1] .. " -> " .. pair[2])
end
local scaleDownPairs = {
    { "Crinos", "Hispo" }, { "Crinos", "Glabro" }, { "Crinos", "Lupus" }, { "Crinos", "Homid" },
    { "Hispo", "Glabro" }, { "Glabro", "Lupus" }, { "Glabro", "Homid" }, { "Lupus", "Homid" },
}
for _, pair in ipairs(scaleDownPairs) do
    local preset, up = G.bloodProfileFor(pair[1], pair[2])
    check(up == false and preset == WTAGarou.ShiftBlood.LIGHT,
        "scale-down pair uses LIGHT blood: " .. pair[1] .. " -> " .. pair[2])
end
check(G.bloodProfileFor("Crinos", "Crinos") == nil, "same-form transition produces no shift blood")

local bloodActor = makeActor(4, "blood", true, false)
javaBloodCalls = {}
local lightMade, lightUp = G.flingShiftBlood(bloodActor, "Crinos", "Homid")
check(lightUp == false and lightMade == 4 + 1 + 2 + 1 and javaBloodCalls[1].droplets == 4,
    "Crinos -> Homid spawns LIGHT blood counts")

bloodLvl = 1
check(G.flingShiftBlood(bloodActor, "Homid", "Crinos") == 0, "BloodLevel=1 (None) suppresses shift blood")
bloodLvl = 5
javaBloodCalls = {}
G.flingShiftBlood(bloodActor, "Homid", "Crinos")
check(javaBloodCalls[1].droplets == 30 and javaBloodCalls[1].floorBig == 6,
    "BloodLevel=5 triples HEAVY shift blood counts")
bloodLvl = 3
bloodActor.vehicle = {}
check(G.flingShiftBlood(bloodActor, "Homid", "Lupus") == 0, "seated in vehicle suppresses shift blood")
bloodActor.vehicle = nil

-- Pure-Lua fallback when older JAR lacks spawnShiftBlood
local savedSpawn = WTAGarouJava.spawnShiftBlood
WTAGarouJava.spawnShiftBlood = nil
local fbMade = G.flingShiftBlood(bloodActor, "Homid", "Glabro")
check(fbMade == 2 + 5 + 3 and bloodActor.floorBig == 2 and bloodActor.splats == 8,
    "Lua fallback calls splatBloodFloorBig and splatBlood when JAR lacks spawnShiftBlood")
WTAGarouJava.spawnShiftBlood = savedSpawn

-- 6. Multiplayer remote observer sync (ShiftVisualServer -> VisualSync -> ShiftGore)
local sA = makeActor(10, "alice", false, false)
local cOwner = makeActor(11, "bob", true, false)
local cRemote = makeActor(10, "alice", false, false)
cRemote.data.WTAGarou.isGarou = false
local packets = {}
getOnlinePlayers = function()
    local list = server and { sA, cOwner } or { cOwner, cRemote }
    return { size = function() return #list end, get = function(_, i) return list[i + 1] end }
end
getPlayer = function() return cOwner end
sendServerCommand = function(_, command, args)
    if command == "VisualSnapshot" then packets[#packets + 1] = args end
end
sendClientCommand = function() end

require "WTAGarouVisualSyncServer"
require "WTAGarouVisual"
require "WTAGarouVisualSync"
local SS, VS, CS = WTAGarou.ShiftVisualServer, WTAGarou.VisualSyncServer, WTAGarou.VisualSync

server, client = true, false
sA.data.WTAGarou.pendingForm = "Crinos"
sA.data.WTAGarou.pendingExpiresAt = math.floor(clock) + 60
local acceptArgs = { form = "Crinos", previousForm = "Homid", seconds = 5 }
SS.reply(sA, "TransformAccepted", acceptArgs)
clock = clock + 0.25
SS.receive("WTAGarou", "ShiftVisualProgress", sA, { token = acceptArgs.shiftVisualToken, progress = 0.5 })
VS.tick()
near(packets[#packets].players[1].shift.gore, 0.0, "server snapshot holds 0.0 gore at 50% channel before erode-in begins")
clock = clock + 0.25
SS.receive("WTAGarou", "ShiftVisualProgress", sA, { token = acceptArgs.shiftVisualToken, progress = 0.75 })
VS.tick()
local pktHalf = packets[#packets]
near(pktHalf.players[1].shift.gore, 0.5, "server snapshot includes normalized 0.5 gore sample at 75% channel")

server, client = false, true
CS.reset()
CS.receive("WTAGarou", "VisualSnapshot", pktHalf)
CS.tick()
clock = clock + 0.21
CS.tick()
near(G.value(cRemote), 0.5, "remote observer interpolates to 0.5 gore")

-- Complete remote shift -> observer triggers HEAVY blood + 1s fade on Crinos
javaBloodCalls = {}
server, client = true, false
sA.data.WTAGarou.form = "Crinos"
sA.data.WTAGarou.pendingForm = nil
SS.reply(sA, "TransformCompleted", { form = "Crinos" })
clock = clock + 1.05
VS.tick()
local pktDone = packets[#packets]
server, client = false, true
CS.receive("WTAGarou", "VisualSnapshot", pktDone)
CS.tick()
check(#javaBloodCalls == 1 and javaBloodCalls[1].p == cRemote and javaBloodCalls[1].droplets == 10,
    "remote observer flings HEAVY shift blood when watched Garou shifts Homid -> Crinos")
near(G.value(cRemote), 1.0, "remote observer starts 1s post-shift gore fade at 1.0")
clock = clock + 0.5
CS.tick()
near(G.value(cRemote), 0.5, "remote observer fades gore to 0.5 after 0.5s")
clock = clock + 0.55
CS.tick()
near(G.value(cRemote), 0.0, "remote observer finishes 1.0s gore fade cleanly")

print("PASS: " .. checks .. " shift gore & scale-weighted blood assertions.")
