--[[
    WTAGarou - the Frenzy state (next update, DISABLED AND HIDDEN)

    Next update, Nov 28 test: the walk ran but the eat and attack actions did
    nothing useful, and it was annoying. Fz.DISABLED = true turns it all off:
    no natural start, the cheat refuses, the sandbox options and the panel
    buttons are gone. The code stays so it can come back. The attack no
    longer asks for the Crinos shift (the 100-Rage forced shift already
    covers that); it only charges when the werewolf is already in Crinos.

    The player KEEPS CONTROL. While a frenzy lasts, every few seconds the beast
    queues one random action for the player's own character:
      - walk:   to a random free square a few tiles away;
      - eat:    the best food near the player (meat first), in the pack or on
                the floor;
      - attack: a werewolf already in Crinos charges the nearest zombie
                within reach, swinging when close (no shift is asked for).
    Moving, or pressing the cancel key, interrupts the walk, the eat and the
    charge, exactly as it does for any queued action. The next one comes a few
    seconds later until the frenzy ends.

    What picks the action (Fz.weights): hunger raises "eat", anxiety (the
    larger of the Panic and Stress stats) and Rage raise "walk", Rage raises
    "attack" (needs a zombie in reach and a Garou/cursed character). No food in
    reach means no "eat"; no zombie means no "attack".

    Natural start (server, Fz.step): when the sandbox option FrenzyState is on,
    a werewolf in Crinos at Rage 90 or more, or any werewolf who is Very Hungry
    (hunger 45 percent or more), rolls 10 percent every 5 s, at most once per
    5 minutes. The cheat button starts one at once and ignores the option.
    Length: sandbox FrenzyDuration (default 20 s). Never during a Frenzy Dream.

    Server decides when it starts and ends; the owner's client runs the actions
    (timed actions only exist on the client).
]]
WTAGarou = WTAGarou or {}
WTAGarou.Frenzy = WTAGarou.Frenzy or {}
local Fz = WTAGarou.Frenzy

Fz.DISABLED      = true    -- Next update: off and hidden until it is reworked
Fz.RAGE_MIN       = 90
Fz.HUNGER_MIN     = 0.45
Fz.CHECK_INTERVAL = 5
Fz.CHANCE         = 0.10
Fz.COOLDOWN       = 300
Fz.ACTION_GAP_MIN = 4       -- seconds between queued actions
Fz.ACTION_GAP_MAX = 8
Fz.FIRST_DELAY    = 1.5
Fz.WALK_MIN       = 6       -- tiles
Fz.WALK_MAX       = 14
Fz.FOOD_RADIUS    = 6       -- tiles around the player searched for food on the floor
Fz.ZOMBIE_REACH   = 20      -- tiles
Fz.SWING_RANGE    = 1.6
Fz.SWING_GAP      = 0.9
Fz.ATTACK_SECONDS = 8
Fz.LINES = { "The beast pushes forward.", "Something else is in charge.", "Hunger and rage, and nothing else." }

Fz.active  = Fz.active  or setmetatable({}, { __mode = "k" })   -- server: [player] = { endsAt }
Fz.running = Fz.running or setmetatable({}, { __mode = "k" })   -- client: [player] = state

local function nowSeconds()
    if WTAGarou.NowSeconds then return WTAGarou.NowSeconds() end
    return os.time()
end
local function say(text) print("[WTAGarou][Frenzy] " .. text) end
local function rnd() if ZombRand then return ZombRand(1000) / 1000 end return math.random() end

-- ---------------------------------------------------------------------------
-- Pure logic
-- ---------------------------------------------------------------------------

function Fz.enabled()
    if Fz.DISABLED then return false end
    if WTAGarou.Settings and WTAGarou.Settings.AllowFrenzy then return WTAGarou.Settings.AllowFrenzy() end
    return false
end

function Fz.seconds()
    if WTAGarou.Settings and WTAGarou.Settings.FrenzySeconds then return WTAGarou.Settings.FrenzySeconds() end
    return 20
end

-- Stats arrive as 0..1 in Build 42, but Panic has been 0..100 in older builds.
function Fz.unit(v)
    v = tonumber(v) or 0
    if v > 1 then v = v / 100 end
    return math.max(0, math.min(1, v))
end

-- Should a frenzy start now? ctx = { form, rage, hunger, now, lastAt, asleep, dreaming, active, dead }
-- Returns true, or false plus a reason.
function Fz.shouldStart(ctx)
    if not ctx then return false, "no data" end
    if ctx.dead or ctx.asleep or ctx.dreaming or ctx.active then return false, "busy" end
    if (tonumber(ctx.now) or 0) - (tonumber(ctx.lastAt) or -1e9) < Fz.COOLDOWN then return false, "cooldown" end
    local rageCrinos = ctx.form == "Crinos" and (tonumber(ctx.rage) or 0) >= Fz.RAGE_MIN
    local starving = Fz.unit(ctx.hunger) >= Fz.HUNGER_MIN
    if rageCrinos or starving then return true, rageCrinos and "Rage in Crinos" or "very hungry" end
    return false, "calm"
end

-- ctx = { hunger, anxiety, rage, haveFood, haveZombie, beast }
function Fz.weights(ctx)
    local hunger, anxiety = Fz.unit(ctx.hunger), Fz.unit(ctx.anxiety)
    local rage = math.max(0, math.min(100, tonumber(ctx.rage) or 0)) / 100
    return {
        eat    = ctx.haveFood and (hunger * 3) or 0,
        walk   = 0.3 + anxiety * 1.5 + rage * 0.5,
        attack = (ctx.haveZombie and ctx.beast) and (rage * 2) or 0,
    }
end

local ORDER = { "eat", "walk", "attack" }
-- roll in [0,1). Returns "eat" | "walk" | "attack" | nil.
function Fz.pick(weights, roll)
    local total = 0
    for _, k in ipairs(ORDER) do total = total + (weights[k] or 0) end
    if total <= 0 then return nil end
    local at, target = 0, (tonumber(roll) or 0) * total
    for _, k in ipairs(ORDER) do
        at = at + (weights[k] or 0)
        if (weights[k] or 0) > 0 and target < at then return k end
    end
    for i = #ORDER, 1, -1 do if (weights[ORDER[i]] or 0) > 0 then return ORDER[i] end end
    return nil
end

-- Food score: meat first, then bigger meals. nil when it is not worth eating.
function Fz.foodScore(info)
    if not info or info.rotten then return nil end
    local hunger = tonumber(info.hunger) or 0           -- positive = how much hunger it removes
    if hunger <= 0 then return nil end
    return hunger + (info.meat and 1 or 0)
end

-- ---------------------------------------------------------------------------
-- Server
-- ---------------------------------------------------------------------------

local function send(player, args)
    if WTAGarou.Net and WTAGarou.Net.ToClient then WTAGarou.Net.ToClient(player, "Frenzy", args) end
end

local function statUnit(player, key)
    local v = 0
    pcall(function()
        if CharacterStat and CharacterStat[key] then v = player:getStats():get(CharacterStat[key]) end
    end)
    return Fz.unit(v)
end

function Fz.isActive(player) return player ~= nil and Fz.active[player] ~= nil end

function Fz.start(player, d, now, seconds, why)
    if not player then return false end
    if Fz.DISABLED then say("frenzy is disabled (" .. tostring(why) .. " ignored)"); return false end
    now = now or nowSeconds()
    seconds = tonumber(seconds) or Fz.seconds()
    Fz.active[player] = { endsAt = now + seconds }
    d.lastFrenzyAt = now
    send(player, { stage = "start", seconds = seconds })
    say(string.format("frenzy started for %ds (%s)", seconds, tostring(why)))
    return true
end

function Fz.stop(player, d, why)
    if Fz.active[player] then
        Fz.active[player] = nil
        send(player, { stage = "stop" })
        say("frenzy ended (" .. tostring(why) .. ")")
    end
end

-- One call per Rage update. `dreaming` = a Frenzy Dream is running.
function Fz.step(player, d, now, asleep, dreaming)
    if not player or not d then return end
    now = now or nowSeconds()
    local act = Fz.active[player]
    if act then
        if asleep or dreaming then return Fz.stop(player, d, "asleep") end
        local dead = false
        pcall(function() dead = player:isDead() end)
        if dead then Fz.active[player] = nil; return end
        if now >= act.endsAt then Fz.stop(player, d, "time is up") end
        return
    end
    if not Fz.enabled() then return end
    if (now - (d.frenzyCheckAt or 0)) < Fz.CHECK_INTERVAL then return end
    d.frenzyCheckAt = now
    local dead = false
    pcall(function() dead = player:isDead() end)
    local ok, why = Fz.shouldStart({ form = d.form, rage = d.rage, hunger = statUnit(player, "HUNGER"),
        now = now, lastAt = d.lastFrenzyAt, asleep = asleep, dreaming = dreaming, dead = dead })
    if ok and rnd() < Fz.CHANCE then Fz.start(player, d, now, Fz.seconds(), why) end
end

-- ---------------------------------------------------------------------------
-- Client: queue the actions
-- ---------------------------------------------------------------------------

local function asleep(player)
    local ok, v = pcall(function() return player:isAsleep() end)
    return ok and v == true
end

local function busy(player)
    if ISTimedActionQueue and ISTimedActionQueue.isPlayerDoingAction then
        local ok, v = pcall(ISTimedActionQueue.isPlayerDoingAction, player)
        return ok and v == true
    end
    return false
end

local function squareAt(x, y, z)
    local ok, sq = pcall(function() return getCell():getGridSquare(x, y, z) end)
    return ok and sq or nil
end

-- A free walkable square 6 to 14 tiles away on the player's floor.
function Fz.findWalkTarget(player)
    local px, py, pz = player:getX(), player:getY(), player:getZ()
    for _ = 1, 14 do
        local angle = rnd() * 2 * math.pi
        local dist = Fz.WALK_MIN + (Fz.WALK_MAX - Fz.WALK_MIN) * rnd()
        local x, y = math.floor(px + math.cos(angle) * dist), math.floor(py + math.sin(angle) * dist)
        local sq = squareAt(x, y, math.floor(pz))
        local good = false
        if sq then pcall(function() good = sq:isFree(false) and sq:getFloor() ~= nil end) end
        if good then return x + 0.5, y + 0.5, math.floor(pz) end
    end
    return nil
end

local function foodInfo(item)
    local info = { item = item }
    pcall(function()
        info.rotten = item:isRotten()
        info.hunger = -(item:getHungChange() or 0)
        local t = item.getFoodType and item:getFoodType() or nil
        info.meat = (t ~= nil and string.find(string.lower(tostring(t)), "meat", 1, true) ~= nil)
            or (item.hasTag and ItemTag and ItemTag.MEAT and item:hasTag(ItemTag.MEAT)) or false
    end)
    return info
end

-- Best food in the pack or on the floor nearby. Returns item, onFloor.
function Fz.findFood(player)
    local best, bestScore, onFloor = nil, 0, false
    pcall(function()
        local list = player:getInventory():getAllEvalRecurse(function(it) return instanceof(it, "Food") end)
        for i = 0, list:size() - 1 do
            local info = foodInfo(list:get(i))
            local sc = Fz.foodScore(info)
            if sc and sc > bestScore then best, bestScore = info.item, sc end
        end
    end)
    pcall(function()
        local px, py, pz = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
        for dx = -Fz.FOOD_RADIUS, Fz.FOOD_RADIUS do
            for dy = -Fz.FOOD_RADIUS, Fz.FOOD_RADIUS do
                local sq = squareAt(px + dx, py + dy, pz)
                local objs = sq and sq:getWorldObjects()
                for i = 0, (objs and objs:size() or 0) - 1 do
                    local it = objs:get(i):getItem()
                    if it and instanceof(it, "Food") then
                        local sc = Fz.foodScore(foodInfo(it))
                        -- the pack wins ties: a floor item needs a walk
                        if sc and sc > bestScore + 0.25 then best, bestScore, onFloor = it, sc, true end
                    end
                end
            end
        end
    end)
    return best, onFloor
end

function Fz.findZombie(player)
    local best, bestD = nil, Fz.ZOMBIE_REACH * Fz.ZOMBIE_REACH
    pcall(function()
        local list = getCell():getZombieList()
        local px, py, pz = player:getX(), player:getY(), player:getZ()
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z and not z:isDead() and math.abs(z:getZ() - pz) < 1 then
                local dx, dy = z:getX() - px, z:getY() - py
                local dd = dx * dx + dy * dy
                if dd < bestD then best, bestD = z, dd end
            end
        end
    end)
    return best
end

local function playerNum(player)
    local ok, n = pcall(function() return player:getPlayerNum() end)
    return ok and n or 0
end

local function isBeast(player)
    return WTAGarou.HasGarouTrait and WTAGarou.HasGarouTrait(player) or false
end

local function pathTo(player, x, y, z)
    pcall(function()
        ISTimedActionQueue.add(ISPathFindAction:pathToLocationF(player, x, y, z))
    end)
end

local function queueAction(player, run, now)
    local d = WTAGarou.GetData and WTAGarou.GetData(player) or {}
    local food, onFloor = Fz.findFood(player)
    local zombie = isBeast(player) and Fz.findZombie(player) or nil
    local w = Fz.weights({
        hunger = statUnit(player, "HUNGER"),
        anxiety = math.max(statUnit(player, "PANIC"), statUnit(player, "STRESS")),
        rage = d.rage, haveFood = food ~= nil, haveZombie = zombie ~= nil, beast = isBeast(player),
    })
    local kind = Fz.pick(w, rnd())
    say(string.format("pick %s (eat %.2f, walk %.2f, attack %.2f)", tostring(kind), w.eat, w.walk, w.attack))
    if kind == "eat" and food then
        pcall(function() ISInventoryPaneContextMenu.eatItem(food, 1, playerNum(player)) end)
        say("eating " .. tostring(onFloor and "food from the floor" or "food from the pack"))
    elseif kind == "walk" then
        local x, y, z = Fz.findWalkTarget(player)
        if x then pathTo(player, x, y, z) end
    elseif kind == "attack" and zombie then
        -- Next update: no shift. Only a werewolf already in Crinos charges.
        if d.form ~= "Crinos" then say("attack skipped: not in Crinos"); return end
        run.attack = { target = zombie, untilAt = now + Fz.ATTACK_SECONDS, nextSwing = 0 }
    end
end

local function pressed(player)
    local v = false
    pcall(function() v = player:pressedMovement(false) or player:pressedCancelAction() end)
    return v
end

-- The charge: walk at the zombie, swing when close. Any player movement ends it.
local function chargeTick(player, run, now)
    local at = run.attack
    local z = at.target
    local dead = true
    pcall(function() dead = z:isDead() end)
    if dead or now >= at.untilAt or pressed(player) then
        if at.swung then pcall(function() player:pressedAttack(false) end) end
        run.attack = nil
        return
    end
    local d = WTAGarou.GetData and WTAGarou.GetData(player) or {}
    if d.form ~= "Crinos" then return end                 -- still channelling the shift
    if at.swung then pcall(function() player:pressedAttack(false) end); at.swung = false end
    local dx, dy = z:getX() - player:getX(), z:getY() - player:getY()
    if dx * dx + dy * dy > Fz.SWING_RANGE * Fz.SWING_RANGE then
        if not busy(player) then pathTo(player, z:getX(), z:getY(), z:getZ()) end
    elseif now >= at.nextSwing then
        at.nextSwing = now + Fz.SWING_GAP
        pcall(function() player:faceThisObject(z) end)
        local ok = pcall(function() player:pressedAttack(true) end)
        at.swung = ok
        if not run.loggedSwing then
            run.loggedSwing = true
            say("first swing sent (pressedAttack call ok=" .. tostring(ok) .. ")")
        end
    end
end

function Fz.clientTick(player)
    local run = Fz.running[player]
    if not run then return end
    local now = nowSeconds()
    local dead = false
    pcall(function() dead = player:isDead() end)
    if dead or asleep(player) or now >= run.endsAt then
        Fz.running[player] = nil
        return
    end
    if run.attack then chargeTick(player, run, now) end
    if now >= run.nextAt then
        run.nextAt = now + Fz.ACTION_GAP_MIN + (Fz.ACTION_GAP_MAX - Fz.ACTION_GAP_MIN) * rnd()
        if not busy(player) and not run.attack then queueAction(player, run, now) end
    end
end

function Fz.clientReceive(player, args)
    if not (player and args) then return end
    if args.stage == "start" then
        local now = nowSeconds()
        Fz.running[player] = { endsAt = now + (tonumber(args.seconds) or Fz.seconds()), nextAt = now + Fz.FIRST_DELAY }
        pcall(function() player:Say(Fz.LINES[math.floor(rnd() * #Fz.LINES) + 1]) end)
        say("client: frenzy for " .. tostring(args.seconds) .. "s")
    elseif args.stage == "stop" then
        Fz.running[player] = nil
    end
end

if Events and Events.OnPlayerUpdate and Events.OnPlayerUpdate.Add then
    Events.OnPlayerUpdate.Add(function(player) Fz.clientTick(player) end)
end

return Fz
