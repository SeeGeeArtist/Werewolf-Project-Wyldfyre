--[[
    WTAGarou - Drunken driving (v0.2.2, rebuilt for Build 42 in 0.4.43)

    A quadruped Garou can try to drive, but poorly: while a drunkDriving form
    (Lupus; Hispo too, though bulk forms cannot get into a seat since 0.4.39)
    is the DRIVER, the character's intoxication is held at a fixed level and
    the vanilla car controller does the rest.

    Why it never worked before: the 0.2.2 code called Stats:get/setDrunkenness,
    which Build 42 removed (stats are CharacterStat entries now), and the guard
    `if not s.setDrunkenness then return end` made it silently do nothing.

    Build 42.21 engine facts (private jar, nothing shipped):
      - CharacterStat.INTOXICATION, range 0..100.
      - MoodleStat.DRUNK thresholds 10 / 30 / 50 / 70 -> moodle levels 1..4.
      - CarController reads the DRIVER's DRUNK moodle level: above 1 it
        delays steering / throttle / brake commands (delayCommandWhileDrunk,
        timer 4 x level frames) and adds the drunk swerve.
    So LEVEL.Lupus = 65 sits in moodle level 3.

    The real intoxication is saved on taking the wheel and restored on
    leaving the driver seat, on a shift to a form that can drive, on death,
    and on load if a save caught the effect mid-drive.

    Multiplayer and co-op (Dec 19 playtest: "the drunk moodle keeps turning on
    and off in the car"): in Build 42 MP the SERVER simulates a player's stats
    and pushes a full stats snapshot to the client about once a second, so a
    value the client writes (INTOXICATION 65) is overwritten by the server's
    0 on the next snapshot, and the moodle blinks off until this code writes it
    again. The hosting player is an MP client of its own server process, so
    co-op is affected too. The effect therefore runs in the process that owns
    the stat: the server holds the level (DD.serverUpdate, called from the
    server's half-second player sweep) and pushes it to the client at once with
    syncPlayerStats. A client in MP (including the co-op host) only reports
    its moodle level; single player still writes the stat locally.
]]

WTAGarou = WTAGarou or {}
WTAGarou.DrunkDriving = WTAGarou.DrunkDriving or {}
local DD = WTAGarou.DrunkDriving

-- Intoxication (0..100) held while driving, per form.
DD.LEVEL = DD.LEVEL or { Lupus = 65, Hispo = 55 }
-- Player updates between re-applications (intoxication decays naturally).
DD.REAPPLY_UPDATES = DD.REAPPLY_UPDATES or 10

local function formOf(player)
    if WTAGarou.GetData then return WTAGarou.GetData(player).form end
    local md = player:getModData()
    return md.WTAGarou and md.WTAGarou.form or "Homid"
end

local function stats(player)
    local ok, s = pcall(function() return player:getStats() end)
    return ok and s or nil
end

--- Current intoxication 0..100 (nil when unavailable).
function DD.getIntoxication(player)
    local s = stats(player); if not s then return nil end
    if CharacterStat and CharacterStat.INTOXICATION and s.get then
        local ok, v = pcall(function() return s:get(CharacterStat.INTOXICATION) end)
        if ok and type(v) == "number" then return v end
    end
    if s.getDrunkenness then
        local ok, v = pcall(function() return s:getDrunkenness() end)
        if ok and type(v) == "number" then return v end
    end
    return nil
end

local function runsOnServer() return isServer and isServer() == true end
local function runsOnMpClient() return isClient and isClient() == true end

--- Server only: push the intoxication stat to the owning client now instead of
--- waiting for the next snapshot (which would carry the same value anyway).
function DD.pushStat(player)
    if not runsOnServer() or type(syncPlayerStats) ~= "function" then return false end
    local mask = -1
    pcall(function()
        if SyncPlayerStatsPacket and CharacterStat and CharacterStat.INTOXICATION then
            mask = SyncPlayerStatsPacket.getBitMaskForStat(CharacterStat.INTOXICATION)
        end
    end)
    return pcall(syncPlayerStats, player, mask)
end

function DD.setIntoxication(player, value)
    local s = stats(player); if not s then return false end
    value = math.max(0, math.min(100, tonumber(value) or 0))
    local wrote = false
    if CharacterStat and CharacterStat.INTOXICATION and s.set then
        wrote = pcall(function() s:set(CharacterStat.INTOXICATION, value) end)
    end
    if not wrote and s.setDrunkenness then
        wrote = pcall(function() s:setDrunkenness(value) end)
    end
    if wrote then DD.pushStat(player) end
    return wrote
end

function DD.isDriving(player)
    if not player then return false end
    local ok, driving = pcall(function()
        local vehicle = player:getVehicle()
        if not vehicle then return false end
        if vehicle.getDriver then
            if vehicle:getDriver() == player then return true end
            -- A remote player's object on the server may not be the same
            -- Lua wrapper; the seat index is the reliable answer there.
            if vehicle.getSeat then return vehicle:getSeat(player) == 0 end
            return false
        end
        return vehicle.isDriver and vehicle:isDriver(player) or false
    end)
    return ok and driving == true
end

function DD.levelFor(form)
    local fd = WTAGarou.GetForm and WTAGarou.GetForm(form) or nil
    if not (fd and fd.drunkDriving) then return nil end
    return tonumber(DD.LEVEL[tostring(form)]) or 55
end

local function moodleLevel(player)
    local level
    pcall(function() level = player:getMoodles():getMoodleLevel(MoodleType.DRUNK) end)
    return level
end

-- Where the held effect keeps its bookkeeping. On the server it lives in the
-- authoritative Garou table (survives the client modData replacement that
-- WTAGarouState guards against); in single player it stays on the player's
-- modData as before, so a save caught mid-drive still restores on load.
local function store(player)
    local md = player:getModData()
    if runsOnServer() and WTAGarou.GetData then
        local d = WTAGarou.GetData(player)
        return d, "drunkSaved", "drunkActive"
    end
    return md, "WTAGarou_SavedDrunk", "WTAGarou_DrunkDriveActive"
end

function DD.begin(player, level)
    local t, savedKey, activeKey = store(player)
    if not t[activeKey] then
        t[savedKey] = DD.getIntoxication(player) or 0
        t[activeKey] = true
        print(string.format("[WTAGarou][DrunkDriving] %s takes the wheel: intoxication %.0f -> %.0f%s",
            tostring(formOf(player)), t[savedKey], level, runsOnServer() and " (held by the server)" or ""))
    end
    local current = DD.getIntoxication(player) or 0
    if current < level then DD.setIntoxication(player, level) end
    return true
end

function DD.finish(player)
    if not player then return false end
    local t, savedKey, activeKey = store(player)
    if not t[activeKey] then return false end
    DD.setIntoxication(player, t[savedKey] or 0)
    print(string.format("[WTAGarou][DrunkDriving] off the wheel: intoxication restored to %.0f", t[savedKey] or 0))
    t[savedKey] = nil
    t[activeKey] = false
    return true
end

-- The level to hold right now (nil when the player is not drunk-driving).
local function levelNow(player)
    local driving = not player:isDead() and WTAGarou.HasGarouTrait and WTAGarou.HasGarouTrait(player)
        and DD.isDriving(player)
    return driving and DD.levelFor(formOf(player)) or nil
end

--- Server (dedicated, or the co-op host's server process): called from the
--- half-second player sweep for every online player.
function DD.serverUpdate(player)
    if not player or not runsOnServer() then return nil end
    local ok, level = pcall(levelNow, player)
    if not ok then return nil end
    if level then
        DD.begin(player, level)
        return "drunk"
    end
    local t, _, activeKey = store(player)
    if t[activeKey] then DD.finish(player); return "sober" end
    return nil
end

local counters = setmetatable({}, { __mode = "k" })
local logged = setmetatable({}, { __mode = "k" })
local lastMoodle = setmetatable({}, { __mode = "k" })
local moodleFlips = 0
--- One update for a local player. Returns "drunk", "sober" or nil.
function DD.update(player)
    if not player then return nil end
    if player.isLocalPlayer and not player:isLocalPlayer() then return nil end
    if runsOnServer() then return nil end -- the server sweep owns it
    if runsOnMpClient() then return DD.watchMoodle(player) end
    local t, _, activeKey = store(player)
    local level = levelNow(player)
    if level then
        local n = (counters[player] or DD.REAPPLY_UPDATES) + 1
        if n >= DD.REAPPLY_UPDATES or not t[activeKey] then
            n = 0
            DD.begin(player, level)
            if not logged[player] then
                local m = moodleLevel(player)
                -- Moodles refresh on their own update; log once it has caught up.
                if m and m > 0 then
                    logged[player] = true
                    print("[WTAGarou][DrunkDriving] drunk moodle level " .. tostring(m) .. " (car controller swerves above 1)")
                end
            end
        end
        counters[player] = n
        return "drunk"
    end
    counters[player] = nil
    logged[player] = nil
    if t[activeKey] then DD.finish(player); return "sober" end
    return nil
end

--- MP client (including the co-op host): the server holds the level; this only
--- reports the moodle while driving so a flicker shows up in the console. Logs
--- every change of the DRUNK moodle level while at the wheel, at most 12 lines
--- a session; remove once the playtest confirms it stays constant.
function DD.watchMoodle(player)
    local driving = not player:isDead() and WTAGarou.HasGarouTrait and WTAGarou.HasGarouTrait(player)
        and DD.isDriving(player) and DD.levelFor(formOf(player)) ~= nil
    if not driving then
        if lastMoodle[player] ~= nil then
            lastMoodle[player] = nil
            print("[WTAGarou][DrunkDriving] left the driver seat (server restores the intoxication)")
        end
        return nil
    end
    local m = moodleLevel(player) or 0
    if lastMoodle[player] ~= m then
        if lastMoodle[player] ~= nil then moodleFlips = moodleFlips + 1 end
        if moodleFlips <= 12 then
            print(string.format("[WTAGarou][DrunkDriving] DRUNK moodle level %s -> %d, intoxication %s (server holds it)",
                tostring(lastMoodle[player]), m, tostring(DD.getIntoxication(player))))
        end
        lastMoodle[player] = m
    end
    return "drunk"
end

if Events and Events.OnPlayerUpdate then Events.OnPlayerUpdate.Add(DD.update) end
if Events and Events.OnPlayerDeath then Events.OnPlayerDeath.Add(function(player) DD.finish(player) end) end

return DD
