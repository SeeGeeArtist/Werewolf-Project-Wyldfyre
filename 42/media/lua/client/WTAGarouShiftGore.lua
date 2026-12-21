-- 0.5.9: cosmetic metamorphosis noise-erosion coating + scale-weighted shift blood.
-- Works identically for Born Garou and Cursed Werewolves across voluntary shifts,
-- forced shifts, 2s 0-Rage reverts, cancellations and remote VisualSnapshot sync.
-- Never owns gameplay forms, reservations or Rage.
WTAGarou = WTAGarou or {}
WTAGarou.ShiftGore = WTAGarou.ShiftGore or {}
local G = WTAGarou.ShiftGore

local states = setmetatable({}, { __mode = "k" })
local remoteSeen = setmetatable({}, { __mode = "k" })
local appliedSteps = setmetatable({}, { __mode = "k" })
local preloaded = false

local function now()
    if getTimestampMs then
        local ok, ms = pcall(getTimestampMs)
        if ok and type(ms) == "number" then return ms / 1000 end
    end
    if getTimestamp then
        local ok, s = pcall(getTimestamp)
        if ok and type(s) == "number" then return s end
    end
    return os and os.clock and os.clock() or 0
end

local function ease(t)
    t = math.max(0, math.min(1, t))
    return t * t * (3 - 2 * t)
end

local function enabled()
    local cfg = WTAGarou.ShiftGore
    return not cfg or cfg.ENABLED ~= false
end

local function stepsCount()
    local n = tonumber(WTAGarou.ShiftGore and WTAGarou.ShiftGore.STEPS)
    if not n or n ~= n or n < 1 then return 12 end
    return math.max(1, math.min(12, math.floor(n)))
end

local function inFraction()
    local f = tonumber(WTAGarou.ShiftGore and WTAGarou.ShiftGore.IN_FRACTION)
    if not f or f ~= f or f <= 0 then return 0.5 end
    return math.max(0.05, math.min(1.0, f))
end

local function fadeSeconds()
    local s = tonumber(WTAGarou.ShiftGore and WTAGarou.ShiftGore.FADE_SECONDS)
    if not s or s ~= s or s <= 0 then return 1.0 end
    return math.max(0.1, math.min(30.0, s))
end

local function isPaused()
    local paused = false
    if isGamePaused then
        pcall(function() if isGamePaused() then paused = true end end)
    end
    if not paused and UIManager and UIManager.getSpeedControls then
        pcall(function()
            local sc = UIManager.getSpeedControls()
            if sc and sc.getCurrentGameSpeed and sc:getCurrentGameSpeed() == 0 then
                paused = true
            end
        end)
    end
    return paused
end

local function speedMult()
    local mult = 1
    if getGameTime then
        pcall(function()
            local gt = getGameTime()
            if gt and gt.getTrueMultiplier then
                mult = tonumber(gt:getTrueMultiplier()) or 1
            end
        end)
    end
    if mult ~= mult or mult < 0 then mult = 1 end
    return mult
end

local function advanceClock(state, at)
    local realDt = math.max(0, at - (state.lastAt or at))
    state.lastAt = at
    if realDt <= 0 then return 0 end
    if isPaused() then
        if state.pendingUntil then state.pendingUntil = state.pendingUntil + realDt end
        if state.expires then state.expires = state.expires + realDt end
        return 0
    end
    return math.min(realDt, 2.0) * speedMult()
end

local function startFade(state, at)
    if state.mode == "fade" then return end
    local from = tonumber(state.value) or 0
    if from <= 0 then
        state.mode, state.value, state.fadeFrom, state.elapsed, state.duration = "fade", 0, 0, 1, 1
        return
    end
    state.mode = "fade"
    state.fadeFrom = math.max(0, math.min(1, from))
    state.elapsed = 0
    state.duration = fadeSeconds()
    state.lastAt = at
end

function G.quantize(progress)
    local p = tonumber(progress)
    if not p or p ~= p or p <= 0 then return 0 end
    local steps = stepsCount()
    if p >= 1 then return steps end
    return math.max(1, math.min(steps, math.floor(p * steps + 0.5)))
end

function G.preload()
    if preloaded or not getTexture then return end
    preloaded = true
    local steps = stepsCount()
    for i = 1, steps do
        local suffix = string.format("%02d.png", i)
        pcall(getTexture, "media/textures/Body/WTAGarou_ShiftGore_" .. suffix)
        pcall(getTexture, "media/textures/Body/WTAGarou_ShiftGoreWolf_" .. suffix)
    end
end

function G.clear(player)
    if not player then return end
    states[player] = nil
    remoteSeen[player] = nil
    appliedSteps[player] = nil
    if WTAGarouJava and WTAGarouJava.setShiftGore then
        pcall(WTAGarouJava.setShiftGore, player, 0)
    end
end

function G.value(player)
    if not player or not enabled() then
        if player then states[player] = nil end
        return 0, false
    end
    local state = states[player]
    if not state then return 0, false end
    local at = now()
    local dt = advanceClock(state, at)
    if state.remote and state.mode == "channel" then
        if at >= state.expires then
            state.value = state.destination
            startFade(state, at)
        else
            state.sampleElapsed = (state.sampleElapsed or 0) + dt
            local t = math.max(0, math.min(1, state.sampleElapsed / 0.2))
            state.value = state.initial + (state.destination - state.initial) * t
            return state.value, true
        end
    end
    if not state.remote and state.mode == "pending" and at >= state.pendingUntil then
        startFade(state, at)
    end
    if state.mode == "fade" then
        state.elapsed = (state.elapsed or 0) + dt
        if (state.fadeFrom or 0) <= 0 or state.elapsed >= state.duration then
            states[player] = nil
            return 0, false
        end
        state.value = state.fadeFrom * (1 - ease(state.elapsed / state.duration))
        return state.value, true
    end
    return state.value, true
end

function G.apply(player, force)
    if not player then return 0, false end
    local val, active = G.value(player)
    local step = G.quantize(val)
    if force or appliedSteps[player] ~= step then
        appliedSteps[player] = step
        if WTAGarouJava and WTAGarouJava.setShiftGore then
            pcall(WTAGarouJava.setShiftGore, player, step > 0 and val or 0)
        end
    end
    return val, active
end

function G.start(player, owner)
    if not player or not enabled() then return end
    local initial = G.value(player)
    local at = now()
    states[player] = {
        owner = owner,
        mode = "channel",
        initial = initial,
        value = initial,
        lastAt = at,
    }
    G.apply(player)
end

function G.progress(player, owner, progress)
    local state = states[player]
    if not state or state.owner ~= owner or state.mode ~= "channel" then return end
    progress = tonumber(progress)
    if not progress or progress ~= progress then return end
    state.lastAt = now()
    local frac = inFraction()
    local t = ease((progress - (1 - frac)) / frac)
    state.value = state.initial + (1 - state.initial) * t
    G.apply(player)
end

function G.cancel(player, owner)
    local state = states[player]
    if not state or state.owner ~= owner then return end
    startFade(state, now())
    G.apply(player)
end

function G.finish(player, owner)
    local state = states[player]
    if not state or state.owner ~= owner then return end
    local at = now()
    state.value = 1.0
    state.mode = "pending"
    state.pendingUntil = at + 5
    state.lastAt = at
    G.apply(player)
end

function G.denied(player)
    local state = states[player]
    if state and state.mode == "pending" then
        startFade(state, now())
        G.apply(player)
    end
end

local function bloodLevel()
    local ok, v = pcall(function()
        local o = getSandboxOptions and getSandboxOptions():getOptionByName("BloodLevel")
        return o and o:getValue()
    end)
    if ok and tonumber(v) then return tonumber(v) end
    return 3
end

local function scaleBloodCount(n, level)
    n = math.max(0, math.floor(tonumber(n) or 0))
    if n <= 0 or level <= 1 then return 0 end
    if level == 2 then return math.max(1, math.floor(n / 2)) end
    if level == 4 then return n * 2 end
    if level >= 5 then return n * 3 end
    return n
end

function G.bloodProfileFor(previousForm, targetForm)
    local cfg = WTAGarou.ShiftBlood
    if not cfg or cfg.ENABLED == false then return nil, false end
    if not previousForm or not targetForm or previousForm == targetForm then return nil, false end
    local fromScale = (WTAGarou.GetForm and WTAGarou.GetForm(previousForm).modelScale) or 1.0
    local toScale = (WTAGarou.GetForm and WTAGarou.GetForm(targetForm).modelScale) or 1.0
    local scaleUp = toScale > fromScale
    return scaleUp and cfg.HEAVY or cfg.LIGHT, scaleUp
end

function G.flingShiftBlood(player, previousForm, targetForm)
    if not player or (player.isDead and player:isDead()) then return 0, false end
    if player.getVehicle and player:getVehicle() then return 0, false end
    local preset, scaleUp = G.bloodProfileFor(previousForm, targetForm)
    if not preset then return 0, false end
    local level = bloodLevel()
    if level <= 1 then return 0, scaleUp end

    local droplets = scaleBloodCount(preset.droplets, level)
    local floorBig = scaleBloodCount(preset.floorBig, level)
    local floorSmall = scaleBloodCount(preset.floorSmall, level)
    local wallSplats = scaleBloodCount(preset.wallSplats, level)
    local minVel = tonumber(preset.minVel) or 0.3
    local maxVel = tonumber(preset.maxVel) or 1.2
    local wallDist = math.max(1, math.floor(tonumber(preset.wallDist) or 2))
    local wallAlpha = tonumber(preset.wallAlpha) or 0.25

    if WTAGarouJava and WTAGarouJava.spawnShiftBlood then
        local ok, made = pcall(
            WTAGarouJava.spawnShiftBlood,
            player, droplets, minVel, maxVel, floorBig, floorSmall, wallSplats, wallDist, wallAlpha
        )
        if ok and type(made) == "number" then return made, scaleUp end
    end

    -- Pure-Lua fallback if an older JAR without spawnShiftBlood is loaded.
    local made = 0
    for _ = 1, floorBig do
        if player.splatBloodFloorBig then
            local ok = pcall(function() player:splatBloodFloorBig() end)
            if ok then made = made + 1 end
        end
    end
    for _ = 1, wallSplats + floorSmall do
        if player.splatBlood then
            local ok = pcall(function() player:splatBlood(wallDist, wallAlpha) end)
            if ok then made = made + 1 end
        end
    end
    return made, scaleUp
end

function G.complete(player, previousForm, targetForm)
    if not player then return 0, false end
    if enabled() then
        local at = now()
        states[player] = {
            mode = "fade",
            postComplete = true,
            value = 1.0,
            fadeFrom = 1.0,
            elapsed = 0,
            duration = fadeSeconds(),
            lastAt = at,
        }
        -- Push step 12 before Visual.refresh mounts the target form so Frame 0
        -- of the new form starts fully coated and erodes clean over FADE_SECONDS.
        G.apply(player, true)
    end
    return G.flingShiftBlood(player, previousForm, targetForm)
end

function G.remote(player, shift, receivedAt)
    if not player or not enabled() then
        G.clear(player)
        return
    end
    local cur = states[player]
    if not shift then
        if cur and cur.mode == "fade" then return end
        if cur and cur.remote and cur.mode == "channel" then
            startFade(cur, now())
            G.apply(player)
        end
        return
    end
    local old = remoteSeen[player]
    if old and (shift.token < old.token
            or (shift.token == old.token and shift.revision <= old.revision)) then
        return
    end
    remoteSeen[player] = { token = shift.token, revision = shift.revision }
    if type(shift.gore) ~= "number" then return end

    local at = now()
    local age = math.max(0, at - (receivedAt or at))
    local visible = cur and G.value(player) or shift.gore
    if age >= 3 then
        states[player] = nil
        G.apply(player)
        return
    end
    if shift.mode == "return" then
        local dur = fadeSeconds()
        if age >= dur then
            states[player] = nil
            G.apply(player)
            return
        end
        states[player] = {
            remote = true,
            mode = "fade",
            value = visible,
            fadeFrom = math.max(visible, shift.gore),
            elapsed = age,
            duration = dur,
            lastAt = at,
        }
    else
        states[player] = {
            remote = true,
            mode = "channel",
            value = visible,
            initial = visible,
            destination = shift.gore,
            sampleElapsed = 0,
            expires = (receivedAt or at) + 3,
            lastAt = at,
        }
    end
    G.apply(player)
end
