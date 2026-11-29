--[[
    WTAGarou - Sound log (next update, log only, off by default)

    Purpose: find out what the game's world sounds look like before any
    "overstimulation" rule is designed. Nothing here changes the game.

    Every noise the zombie AI reacts to (gunshots, alarms, shouts, footsteps,
    thumps, generators, radios) fires Events.OnWorldSound(x, y, z, radius,
    volume, source). While the log is on, each sound that reaches a local
    player (distance <= radius) is put into a bucket by kind of source, radius
    and volume. The first time a bucket appears it is printed at once, and a
    summary table (counts, nearest and farthest distance) is printed every
    60 s and when the log is turned off.

    Turn it on:  /garou soundlog on     (console: garou("soundlog on"))
    Turn it off: /garou soundlog off    summary now: /garou soundlog summary
    Panel: "Sound log" button (toggles) and "Sound summary".

    Log lines start with [WTAGarou][SoundLog]. A header line gives the
    player's detection range (the engine's own hearing formula, from
    getDetectionRange) and whether Keen Hearing, Hard of Hearing or Deaf is set.
    To test: fire a gun, set off an alarm, drive and honk, run a generator, walk
    in a crowd; then copy the summary table.
]]
WTAGarou = WTAGarou or {}
WTAGarou.SoundLog = WTAGarou.SoundLog or {}
local SL = WTAGarou.SoundLog

SL.SUMMARY_SECONDS = 60
SL.MAX_ROWS = 30
SL.enabled = SL.enabled or false
SL.buckets = SL.buckets or {}
SL.total = SL.total or 0
SL.startedAt = SL.startedAt or nil

local function say(text) print("[WTAGarou][SoundLog] " .. text) end

local function now()
    if getTimestampMs then return getTimestampMs() / 1000 end
    return os.time()
end

-- Source kinds. Order matters: the first match wins.
local KINDS = {
    { "zombie", "IsoZombie" }, { "animal", "IsoAnimal" }, { "player", "IsoPlayer" },
    { "vehicle", "BaseVehicle" }, { "generator", "IsoGenerator" }, { "television", "IsoTelevision" },
    { "radio", "IsoRadio" }, { "radio", "IsoWaveSignal" }, { "fire", "IsoFire" },
    { "item", "InventoryItem" }, { "item", "IsoWorldInventoryObject" }, { "door", "IsoDoor" },
    { "window", "IsoWindow" }, { "thumpable", "IsoThumpable" },
}

-- What made the sound? "none" when the engine gave no source.
function SL.classify(source, listener)
    if source == nil then return "none" end
    if listener ~= nil and source == listener then return "self" end
    if instanceof then
        for _, k in ipairs(KINDS) do
            local ok, is = pcall(instanceof, source, k[2])
            if ok and is then return k[1] end
        end
    end
    local ok, text = pcall(tostring, source)
    if ok and type(text) == "string" then
        local name = string.match(text, "^([%w_%.]+)[@:]") or string.sub(text, 1, 24)
        return "other:" .. name
    end
    return "other"
end

local function localPlayers()
    local out = {}
    if getNumActivePlayers and getSpecificPlayer then
        for i = 0, (getNumActivePlayers() or 1) - 1 do
            local p = getSpecificPlayer(i)
            if p and not p:isDead() then out[#out + 1] = p end
        end
    elseif getPlayer then
        local p = getPlayer()
        if p then out[1] = p end
    end
    return out
end

-- Pure bookkeeping, separate from the engine so tests can drive it.
function SL.record(kind, radius, volume, dist)
    local key = string.format("%s|%d|%d", kind, radius, volume)
    local b = SL.buckets[key]
    SL.total = SL.total + 1
    if not b then
        b = { kind = kind, radius = radius, volume = volume, count = 0, dmin = dist, dmax = dist }
        SL.buckets[key] = b
        say(string.format("new: %-12s radius %3d volume %3d, %.1f tiles away", kind, radius, volume, dist))
    end
    b.count = b.count + 1
    if dist < b.dmin then b.dmin = dist end
    if dist > b.dmax then b.dmax = dist end
    return b
end

function SL.onSound(x, y, z, radius, volume, source)
    if not SL.enabled then return end
    radius, volume = tonumber(radius) or 0, tonumber(volume) or 0
    for _, p in ipairs(localPlayers()) do
        local dx, dy = (x or 0) - p:getX(), (y or 0) - p:getY()
        local dist = math.sqrt(dx * dx + dy * dy)
        if dist <= radius then
            SL.record(SL.classify(source, p), radius, volume, dist)
            break
        end
    end
    local t = now()
    if SL.nextSummary and t >= SL.nextSummary then
        SL.summary()
    end
end

function SL.summary()
    SL.nextSummary = now() + SL.SUMMARY_SECONDS
    local rows = {}
    for _, b in pairs(SL.buckets) do rows[#rows + 1] = b end
    table.sort(rows, function(a, b)
        if a.radius ~= b.radius then return a.radius > b.radius end
        if a.volume ~= b.volume then return a.volume > b.volume end
        return a.kind < b.kind
    end)
    local seconds = SL.startedAt and (now() - SL.startedAt) or 0
    say(string.format("summary: %d sounds in %d s, %d kinds of sound (biggest radius first)", SL.total, seconds, #rows))
    for i = 1, math.min(#rows, SL.MAX_ROWS) do
        local b = rows[i]
        say(string.format("  %-12s radius %3d volume %3d  x%-5d nearest %.1f  farthest %.1f",
            b.kind, b.radius, b.volume, b.count, b.dmin, b.dmax))
    end
    if #rows > SL.MAX_ROWS then say(string.format("  ... %d smaller rows not shown", #rows - SL.MAX_ROWS)) end
    return rows
end

local function hasTrait(p, name)
    local ok, v = pcall(function()
        local c = CharacterTrait and CharacterTrait[name]
        return c ~= nil and p:hasTrait(c) == true
    end)
    return ok and v or false
end

function SL.header()
    for _, p in ipairs(localPlayers()) do
        local range = "unavailable"
        pcall(function() range = string.format("%.2f", p:getDetectionRange()) end)
        say(string.format("player %s: detection range %s tiles; keen=%s hardOfHearing=%s deaf=%s",
            tostring(p:getPlayerNum()), range, tostring(hasTrait(p, "KEEN_HEARING")),
            tostring(hasTrait(p, "HARD_OF_HEARING")), tostring(hasTrait(p, "DEAF"))))
    end
end

function SL.start()
    if SL.enabled then return false end
    SL.enabled = true
    SL.buckets, SL.total, SL.startedAt = {}, 0, now()
    SL.nextSummary = now() + SL.SUMMARY_SECONDS
    if Events and Events.OnWorldSound and Events.OnWorldSound.Add then Events.OnWorldSound.Add(SL.onSound) end
    say("on. Only sounds that reach you are counted; the first of each kind prints at once.")
    SL.header()
    return true
end

function SL.stop()
    if not SL.enabled then return false end
    SL.summary()
    SL.enabled = false
    if Events and Events.OnWorldSound and Events.OnWorldSound.Remove then Events.OnWorldSound.Remove(SL.onSound) end
    say("off.")
    return true
end

function SL.toggle()
    if SL.enabled then SL.stop() else SL.start() end
    return SL.enabled
end

return SL
