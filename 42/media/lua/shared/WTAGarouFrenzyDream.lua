--[[
    WTAGarou - the Frenzy Dream (next update)

    A Garou who falls asleep with Rage at 90 or more, a cursed werewolf who
    falls asleep under 60 percent moonlight or more, or ANY werewolf who falls
    asleep in Crinos, does not sleep through it. The order is strict, each
    step waits for the one before it to be confirmed:

      1. After 2 s of sleep fast-forward the crinos shift timer sound plays. The
         screen is held black from here until step 5.
      2. The worn items the shift would tear off are dropped, UNDAMAGED, and
         recorded in the Wardrobe (Dress knows the exact ids). The drop is
         checked, and retried, before anything else happens.
      3. The sleeper is moved to a random outdoor square (FD.pickSite), still
         asleep. The server waits until the new position is real.
      4. Every zombie near the sleeper's new position is killed where it stands.
      5. When the sleep ends: Rage 0, a full stomach (the "Full to Bursting"
         Well Fed moodle), and the Tired and Uncomfortable moodles; the
         character gets up from the ground.

    Next update: a natural dream only starts once sleep is fast-forwarding
    (every player asleep, time sped up). The 2 s countdown starts then, not
    when the character lies down, so it cannot be used as a free teleport.
    The cheat button skips this check. The zombie clear repeats for a few
    seconds after arriving, because the new area's zombies can load late.

    Skipped only for: dead, the 120 s cooldown, the sandbox switch, or waking
    before the sound. Form, vehicle and a shift in flight do not skip it.

    Everything is decided on the server (the Rage update calls FD.step). The
    owner's client only presents it: sound, wardrobe, the teleport, and the
    get-up (FD.clientReceive, command "FrenzyDream").

    Sandbox switch: WTAGarou.FrenzyDream (default on). Config: WTAGarou.FrenzyDream.
    The pure parts (trigger test, stage order, site picking) take their engine
    calls as arguments so tests/frenzy_dream_test.lua can run them with mocks.
]]
WTAGarou = WTAGarou or {}
WTAGarou.FrenzyDream = WTAGarou.FrenzyDream or {}
local FD = WTAGarou.FrenzyDream

-- Tunables (real seconds unless noted).
FD.RAGE_MIN         = 90      -- Garou: Rage at the moment sleep begins
FD.CUE_DELAY        = 2       -- Next update: fast-forward begins -> crinos timer sound (was 5)
FD.STRIP_DELAY      = 3       -- sound -> clothes drop
FD.MOVE_DELAY       = 2       -- clothes drop -> teleport
FD.COOLDOWN         = 120     -- after waking, no second dream for this long
FD.STRIP_RETRIES    = 3       -- drop attempts before moving on anyway
FD.STRIP_RETRY_GAP  = 0.5
FD.MOVE_TIMEOUT     = 6       -- wait this long for the new position to be real
FD.ARRIVE_TILES     = 3
FD.TIRED_FATIGUE    = 0.72    -- CharacterStat.FATIGUE: the second Tired level
FD.UNCOMFORTABLE    = 0.5     -- CharacterStat.DISCOMFORT
FD.SLEEP_HOURS      = 4       -- cheat: how long the forced sleep lasts (game hours)
FD.MIN_DISTANCE     = 25      -- tiles from the bed
FD.MAX_DISTANCE     = 70
FD.FALLBACK_MIN     = 12      -- used when nothing fits the normal ring
FD.FALLBACK_MAX     = 35
FD.SITE_ATTEMPTS    = 80
FD.KILL_RADIUS      = 15      -- tiles around the arrival square
FD.SWEEP_GAP        = 1       -- Next update: seconds between repeat zombie sweeps
FD.SWEEP_PASSES     = 8       -- Next update: repeat sweeps after arriving (late-loading zombies)
FD.FULL_STOMACH     = 10000   -- HealthFromFoodTimer (the debug menu's own maximum)
FD.GETUP_VARIABLES  = { forceGetUp = true, pressedRunButton = true, getUpQuick = false }

FD.active = FD.active or setmetatable({}, { __mode = "k" })   -- [player] = dream table

local function nowSeconds()
    if WTAGarou.NowSeconds then return WTAGarou.NowSeconds() end
    return os.time()
end

local function say(text) print("[WTAGarou][FrenzyDream] " .. text) end

local function onServer()
    return type(isServer) == "function" and isServer() == true
end

function FD.random(n)
    if ZombRand then return ZombRand(n) end
    return math.random(0, n - 1)
end

-- ---------------------------------------------------------------------------
-- Pure logic
-- ---------------------------------------------------------------------------

function FD.enabled()
    if WTAGarou.Settings and WTAGarou.Settings.AllowFrenzyDream then
        return WTAGarou.Settings.AllowFrenzyDream()
    end
    return true
end

-- Does a character who just fell asleep dream? `ctx` = { cursed, rage,
-- moonExposure, form, dead, now, lastDreamAt, forced }.
-- Returns true, or false plus the reason (for the log).
function FD.shouldDream(ctx)
    if not ctx then return false, "no data" end
    if ctx.dead then return false, "dead" end
    if ctx.forced then return true end                       -- the cheat button
    if (tonumber(ctx.now) or 0) - (tonumber(ctx.lastDreamAt) or -1e9) < FD.COOLDOWN then
        return false, "cooldown"
    end
    if ctx.form == "Crinos" then return true end             -- always, any rage, any moon
    if ctx.cursed then
        local min = (WTAGarou.Cursed and tonumber(WTAGarou.Cursed.CURSE_EXPOSURE_MIN)) or 0.60
        if (tonumber(ctx.moonExposure) or 0) >= min then return true end
        return false, "moonlight below " .. min
    end
    if (tonumber(ctx.rage) or 0) >= FD.RAGE_MIN then return true end
    return false, "Rage below " .. FD.RAGE_MIN
end

-- Pick a random outdoor square between `lo` and `hi` tiles from (ox, oy).
-- `ok(x, y)` is the engine check (loaded, outside, walkable, dry). Returns
-- x, y or nil. `rand(n)` returns 0..n-1.
function FD.pickSite(ox, oy, lo, hi, ok, rand, attempts)
    rand = rand or FD.random
    attempts = attempts or FD.SITE_ATTEMPTS
    for _ = 1, attempts do
        local angle = rand(3600) / 3600 * 2 * math.pi
        local dist = lo + (hi - lo) * (rand(1000) / 999)
        local x = math.floor(ox + math.cos(angle) * dist)
        local y = math.floor(oy + math.sin(angle) * dist)
        if ok(x, y) then return x, y end
    end
    return nil
end

-- The ring first, then the closer fallback ring.
function FD.findSite(ox, oy, ok, rand)
    local x, y = FD.pickSite(ox, oy, FD.MIN_DISTANCE, FD.MAX_DISTANCE, ok, rand)
    if x then return x, y, "ring" end
    x, y = FD.pickSite(ox, oy, FD.FALLBACK_MIN, FD.FALLBACK_MAX, ok, rand)
    if x then return x, y, "fallback" end
    return nil
end

-- Next update: is sleep fast-forwarding right now? Every player asleep, or the
-- game clock running faster than normal. Returns true/false plus what was read.
function FD.fastForward()
    local all, mult = nil, nil
    pcall(function() all = IsoPlayer.allPlayersAsleep() end)
    pcall(function() mult = getGameTime():getTrueMultiplier() end)
    local on = all == true or (tonumber(mult) or 1) > 1.01
    return on, string.format("allAsleep=%s speed=%s", tostring(all), tostring(mult))
end

-- ---------------------------------------------------------------------------
-- Engine adapters (every call guarded; a failure skips that piece, never the dream)
-- ---------------------------------------------------------------------------

local function asleep(player)
    local ok, v = pcall(function() return player:isAsleep() end)
    return ok and v == true
end
FD.isAsleep = asleep

local function dead(player)
    local ok, v = pcall(function() return player:isDead() end)
    return ok and v == true
end

-- A walkable, dry, outdoor ground-floor square that is loaded right now.
function FD.exteriorOk(x, y)
    local ok, good = pcall(function()
        local cell = getCell()
        local sq = cell and cell:getGridSquare(x, y, 0)
        if not sq then return false end
        if not sq:isOutside() then return false end
        if sq:getRoom() ~= nil or sq:getBuilding() ~= nil then return false end
        if sq:isSolid() or sq:isSolidTrans() then return false end
        if sq.HasStairs and sq:HasStairs() then return false end
        if not sq:getFloor() then return false end
        if sq.isFree and not sq:isFree(false) then return false end
        if IsoFlagType and IsoFlagType.water and sq.Is and sq:Is(IsoFlagType.water) then return false end
        if sq.getVehicleContainer and sq:getVehicleContainer() ~= nil then return false end
        return true
    end)
    return ok and good == true
end

-- Kill every zombie within `radius` of (x, y) where it stands, without any
-- noise for the player to hear. Returns how many were killed.
function FD.killZombiesNear(player, x, y, radius)
    local killed = 0
    pcall(function()
        local list = getCell():getZombieList()
        local r2 = radius * radius
        local todo = {}
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z and not z:isDead() then
                local dx, dy = z:getX() - x, z:getY() - y
                if dx * dx + dy * dy <= r2 then todo[#todo + 1] = z end
            end
        end
        for _, z in ipairs(todo) do
            local ok = pcall(function() z:setHealth(0); z:Kill(player) end)
            if not ok then ok = pcall(function() z:removeFromWorld() end) end
            pcall(function() z:getEmitter():stopAll() end)
            if ok then killed = killed + 1 end
        end
    end)
    return killed
end

local function moodleLevel(player, name)
    local level = nil
    pcall(function()
        local mt = WTAGarou.MoodleTypeFor and WTAGarou.MoodleTypeFor(name)
        if not mt and MoodleType then mt = MoodleType[name] end
        if mt then level = player:getMoodles():getMoodleLevel(mt) end
    end)
    return level
end

local function setStat(player, key, legacy, value)
    pcall(function()
        local stats = player:getStats()
        if CharacterStat and CharacterStat[key] and stats.set then
            stats:set(CharacterStat[key], value)
        elseif legacy and stats[legacy] then
            stats[legacy](stats, value)
        end
    end)
end

-- The waking body: full stomach (HealthFromFoodTimer drives the Well Fed
-- moodle), moderately tired, uncomfortable. Idempotent; called at waking and
-- again 3 s later. Returns the three moodle levels read back.
function FD.aftermath(player)
    pcall(function() player:getBodyDamage():setHealthFromFoodTimer(FD.FULL_STOMACH) end)
    setStat(player, "HUNGER", "setHunger", 0)
    setStat(player, "FATIGUE", "setFatigue", FD.TIRED_FATIGUE)
    setStat(player, "DISCOMFORT", nil, FD.UNCOMFORTABLE)
    return FD.moodleLevels(player)
end

function FD.moodleLevels(player)
    return { full = moodleLevel(player, "FoodEaten"), tired = moodleLevel(player, "Tired"),
             uncomfortable = moodleLevel(player, "Uncomfortable") }
end

function FD.describeLevels(l)
    l = l or {}
    return string.format("full=%s tired=%s uncomfortable=%s", tostring(l.full), tostring(l.tired), tostring(l.uncomfortable))
end

-- ---------------------------------------------------------------------------
-- Server: one call per Rage update. d = WTAGarou.GetData(player).
-- ---------------------------------------------------------------------------

local function send(player, args)
    if WTAGarou.Net and WTAGarou.Net.ToClient then
        WTAGarou.Net.ToClient(player, "FrenzyDream", args)
    end
end

function FD.isActive(player)
    return player ~= nil and FD.active[player] ~= nil
end

local function begin(player, d, now, why)
    FD.active[player] = { stage = "delay", at = now + FD.CUE_DELAY, startedAt = now }
    say(string.format("asleep as %s (form %s, Rage %.0f, moon %.0f%%): %s; the dream starts in %ds",
        d.cursedActive and "cursed" or "Garou", tostring(d.form), d.rage or 0,
        (tonumber(d.moonExposure) or 0) * 100, why or "dreams", FD.CUE_DELAY))
end

-- Step 2. Drops, then CHECKS that nothing strippable is still worn. Returns
-- true when the body is clear (or the retries ran out).
local function strip(player, dream, now)
    local C, W = WTAGarou.Clothing, WTAGarou.Wardrobe
    dream.stripTries = (dream.stripTries or 0) + 1
    local before = (W and W.count and W.count(player)) or 0
    local dropped = 0
    if C and C.dropUndamaged then
        local ok, n = pcall(C.dropUndamaged, player)
        if ok then dropped = n or 0 else say("clothes drop failed: " .. tostring(n)) end
    end
    dream.droppedTotal = (dream.droppedTotal or 0) + dropped
    local entries = nil
    if onServer() and W and W.entriesSince and dropped > 0 then entries = W.entriesSince(player, before) end
    send(player, { stage = "strip", dropped = dropped, wardrobe = entries })
    local left = 0
    if C and C.stripCandidates then
        local ok, list = pcall(C.stripCandidates, player)
        if ok and list then left = #list end
    end
    say(string.format("clothes dropped: %d item(s) (attempt %d), %d still worn", dropped, dream.stripTries, left))
    if left > 0 and dream.stripTries < FD.STRIP_RETRIES then
        dream.at = now + FD.STRIP_RETRY_GAP
        return false
    end
    if left > 0 then say("some clothing would not come off; moving on") end
    return true
end

-- Step 3, send. Records where the sleeper is going; arrival is confirmed later.
local function startMove(player, dream, now)
    local ox, oy = player:getX(), player:getY()
    local x, y, how = FD.findSite(ox, oy, FD.exteriorOk)
    dream.moveFrom = { x = ox, y = oy }
    if not x then
        say("no outdoor square found; staying where the bed is")
        dream.target = nil
        return false
    end
    dream.target = { x = x + 0.5, y = y + 0.5 }
    dream.moveSentAt = now
    send(player, { stage = "move", x = x + 0.5, y = y + 0.5, z = 0 })
    say(string.format("moving %d tiles to %d,%d (%s)",
        math.floor(math.sqrt((x - ox) ^ 2 + (y - oy) ^ 2)), x, y, how))
    return true
end

local function arrived(player, target)
    local dx, dy = player:getX() - target.x, player:getY() - target.y
    return dx * dx + dy * dy <= FD.ARRIVE_TILES * FD.ARRIVE_TILES
end

-- Step 5.
local function finish(player, d, now, dream)
    d.rage = 0
    if WTAGarou.SetRage then WTAGarou.SetRage(player, 0) end
    local levels = FD.aftermath(player)
    d.lastDreamAt = now
    d.dreamForce = nil
    dream.stage, dream.at = "verify", now + 3
    send(player, { stage = "wake", radius = FD.KILL_RADIUS })
    say(string.format("woke up %s: Rage 0, %s",
        dream.arrivedAt and string.format("%.1fs after arriving", now - dream.arrivedAt) or "without a move",
        FD.describeLevels(levels)))
end

-- Returns true while a dream is running (the Rage engine stands down).
function FD.step(player, d, now)
    if not player or not d then return false end
    now = now or nowSeconds()
    local dream = FD.active[player]
    local sleeping = asleep(player)

    if not dream then
        local was = d.dreamWasAsleep == true
        d.dreamWasAsleep = sleeping
        if not sleeping then
            d.dreamSleep = nil
            return false
        end
        if not (FD.enabled() or d.dreamForce) then return false end
        -- Next update: what the character was like when sleep began (Rage, moon,
        -- form). Kept until sleep ends; judged once fast-forward starts.
        if not was or not d.dreamSleep then
            d.dreamSleep = { cursed = d.cursedActive == true, rage = d.rage,
                moonExposure = d.moonExposure, form = d.form, judged = false }
        end
        local snap = d.dreamSleep
        if not d.dreamForce then
            if snap.judged then return false end
            local ff, read = FD.fastForward()
            if not ff then
                if not snap.waitLogged then
                    snap.waitLogged = true
                    say("asleep; waiting for the sleep fast-forward before judging (" .. read .. ")")
                end
                return false
            end
            snap.judged = true
            say("sleep fast-forward started (" .. read .. ")")
        end
        local ok, why = FD.shouldDream({
            cursed = snap.cursed, rage = snap.rage, moonExposure = snap.moonExposure,
            form = snap.form, dead = dead(player), now = now, lastDreamAt = d.lastDreamAt,
            forced = d.dreamForce == true,
        })
        if not ok then
            say("asleep, no dream: " .. tostring(why))
            return false
        end
        local reason = d.dreamForce and "forced (cheat)" or (d.form == "Crinos" and "asleep in Crinos")
            or (d.cursedActive and "moonlight" or "Rage")
        begin(player, d, now, reason)
        FD.active[player].forced = d.dreamForce == true
        return true
    end
    d.dreamWasAsleep = sleeping

    if dead(player) then FD.active[player] = nil; return false end

    local stage = dream.stage
    if stage == "delay" then
        -- Woken before the sound: nothing happened yet, nothing to undo.
        if not sleeping then
            FD.active[player] = nil
            d.dreamForce = nil
            say("woke before the dream began; cancelled")
            return false
        end
        -- Next update: a natural dream needs the fast-forward to last through the
        -- countdown. If it stops (someone woke), cancel and wait for it again.
        if not dream.forced and not FD.fastForward() then
            FD.active[player] = nil
            if d.dreamSleep then d.dreamSleep.judged = false; d.dreamSleep.waitLogged = nil end
            say("sleep fast-forward stopped before the dream began; waiting again")
            return false
        end
        if now >= dream.at then
            send(player, { stage = "cue" })
            dream.stage, dream.at = "strip", now + FD.STRIP_DELAY
        end
    elseif stage == "strip" then
        -- Once the sound has played the order is fixed. If the sleeper wakes now the
        -- remaining steps still run in order, without the pauses.
        if not sleeping then dream.at = math.min(dream.at, now) end
        if now >= dream.at then
            if strip(player, dream, now) then
                dream.stage, dream.at = "move", now + (sleeping and FD.MOVE_DELAY or 0)
            end
        end
    elseif stage == "move" then
        if not sleeping then dream.at = math.min(dream.at, now) end
        if now >= dream.at then
            if startMove(player, dream, now) then
                dream.stage = "arrive"
            else
                dream.stage = "sleeping"          -- nowhere to go: stay put, still wake changed
            end
        end
    elseif stage == "arrive" then
        -- Wait until the new position is real before touching any zombie.
        local ok = arrived(player, dream.target)
        if ok or (now - dream.moveSentAt) >= FD.MOVE_TIMEOUT then
            local cx, cy = player:getX(), player:getY()
            if not ok then
                say(string.format("not at the new square after %ds; clearing around where the sleeper is", FD.MOVE_TIMEOUT))
            else
                dream.arrivedAt = now
            end
            local killed = FD.killZombiesNear(player, cx, cy, FD.KILL_RADIUS)
            say(string.format("%s; %d zombie(s) killed around %.0f,%.0f",
                ok and "arrived" or "move unconfirmed", killed, cx, cy))
            dream.stage = "sleeping"
            dream.sweepAt, dream.sweepsLeft = now + FD.SWEEP_GAP, FD.SWEEP_PASSES
            dream.killedTotal = killed
        end
    elseif stage == "sleeping" then
        -- Next update: zombies of the new area may load after the arrival sweep.
        if (dream.sweepsLeft or 0) > 0 and now >= (dream.sweepAt or 0) then
            dream.sweepsLeft = dream.sweepsLeft - 1
            dream.sweepAt = now + FD.SWEEP_GAP
            local n = FD.killZombiesNear(player, player:getX(), player:getY(), FD.KILL_RADIUS)
            dream.killedTotal = (dream.killedTotal or 0) + n
            if n > 0 then say(string.format("repeat sweep: %d more zombie(s) killed (total %d)", n, dream.killedTotal)) end
        end
        -- The engine ends the sleep. Rage, stomach and moodles come only after the
        -- whole sequence above is done.
        -- Next update: if the engine ended the sleep early, the repeat sweeps still
        -- finish first, so the screen stays black until the last action is done.
        if not sleeping and (dream.sweepsLeft or 0) <= 0 then finish(player, d, now, dream) end
    elseif stage == "verify" then
        if now >= dream.at then
            local levels = FD.aftermath(player)
            say("3 s after waking: " .. FD.describeLevels(levels))
            FD.active[player] = nil
        end
    end
    return FD.active[player] ~= nil
end

-- Cheat: dream on demand. Marks the next (or current) sleep as a dream and asks
-- the owner's client to fall asleep.
function FD.cheat(player, d)
    d.dreamForce = true
    d.dreamWasAsleep = d.dreamWasAsleep == true
    send(player, { stage = "sleep", hours = FD.SLEEP_HOURS })
    say("cheat: dream requested; the client is told to fall asleep")
end

-- ---------------------------------------------------------------------------
-- Client: presents what the server decided.
-- ---------------------------------------------------------------------------

-- Cheat sleep, the same calls the vanilla Sleep menu makes (client side).
function FD.forceSleep(player, hours)
    pcall(function() ISTimedActionQueue.clear(player) end)
    local wake = ((tonumber(hours) or FD.SLEEP_HOURS) + GameTime.getInstance():getTimeOfDay()) % 24
    pcall(function() player:setBedType("floor") end)
    pcall(function() player:setForceWakeUpTime(wake) end)
    pcall(function() player:setAsleepTime(0.0) end)
    pcall(function() player:setAsleep(true) end)
    -- Next update: in a car the server only learns about the sleep through the
    -- vanilla "onVehicleSleep" command (what the vehicle Sleep menu sends).
    local inCar = false
    pcall(function() inCar = player:getVehicle() ~= nil end)
    if inCar then
        pcall(function() player:playSound("VehicleGoToSleep") end)
        if type(isClient) == "function" and isClient() and sendClientCommand then
            pcall(function()
                sendClientCommand(player, "player", "onVehicleSleep", { id = player:getOnlineID(), isAsleep = true })
            end)
        end
    end
    pcall(function() getSleepingEvent():setPlayerFallAsleep(player, tonumber(hours) or FD.SLEEP_HOURS) end)
    pcall(function()
        local n = player:getPlayerNum()
        UIManager.setFadeBeforeUI(n, true)
        UIManager.FadeOut(n, 1)
    end)
    say("client: forced sleep for " .. tostring(hours) .. " game hours" .. (inCar and " (in a vehicle)" or ""))
end

function FD.clientReceive(player, args)
    if not (player and args) then return end
    local stage = args.stage
    if stage == "cue" then
        -- Next update: hold the screen black until the server says the dream is done.
        if WTAGarou.DreamBlackout and WTAGarou.DreamBlackout.start then pcall(WTAGarou.DreamBlackout.start, player) end
        local SS = WTAGarou.ShiftSoundsRuntime
        if SS and SS.onCountdown then pcall(SS.onCountdown, player) end
    elseif stage == "strip" then
        if WTAGarou.Clothing and WTAGarou.Clothing.presentStrip then
            pcall(WTAGarou.Clothing.presentStrip, player, { dropped = args.dropped or 0, damaged = 0,
                tore = (args.dropped or 0) > 0, modelChanged = (args.dropped or 0) > 0,
                wardrobe = args.wardrobe })
        end
    elseif stage == "sleep" then
        FD.forceSleep(player, tonumber(args.hours) or FD.SLEEP_HOURS)
    elseif stage == "move" then
        local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z) or 0
        if not (x and y) then return end
        -- Leave the car first (no damage to it), the way vanilla exit does it.
        pcall(function()
            local v = player:getVehicle()
            if v then
                local seat = v:getSeat(player)
                v:exit(player)
                pcall(function() v:setCharacterPosition(player, seat, "outside") end)
                pcall(function() player:PlayAnim("Idle") end)
                pcall(function() triggerEvent("OnExitVehicle", player) end)
                say("client: left the vehicle for the dream")
            end
        end)
        local fromX, fromY = 0, 0
        pcall(function() fromX, fromY = player:getX(), player:getY() end)
        pcall(function() player:teleportTo(x, y, z) end)
        say(string.format("client teleport %.0f,%.0f -> %.0f,%.0f, asleep=%s", fromX, fromY, x, y,
            tostring(asleep(player))))
    elseif stage == "wake" then
        if WTAGarou.DreamBlackout and WTAGarou.DreamBlackout.release then pcall(WTAGarou.DreamBlackout.release, player) end
        local lying = false
        pcall(function() lying = player:isSitOnGround() end)
        -- Next update: how many living zombies this client still sees nearby.
        local alive = 0
        pcall(function()
            local list, r = getCell():getZombieList(), tonumber(args.radius) or FD.KILL_RADIUS
            local px, py = player:getX(), player:getY()
            for i = 0, list:size() - 1 do
                local z = list:get(i)
                if z and not z:isDead() then
                    local dx, dy = z:getX() - px, z:getY() - py
                    if dx * dx + dy * dy <= r * r then alive = alive + 1 end
                end
            end
        end)
        say("client wake: asleep=" .. tostring(asleep(player)) .. " onGround=" .. tostring(lying)
            .. " livingZombiesNear=" .. alive)
        if lying and not asleep(player) then
            pcall(function()
                for name, value in pairs(FD.GETUP_VARIABLES) do player:setVariable(name, value) end
            end)
        end
    end
end

return FD
