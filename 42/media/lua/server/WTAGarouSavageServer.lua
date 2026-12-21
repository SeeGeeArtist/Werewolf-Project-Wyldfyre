--[[
    WTAGarou - Savage Werewolf: spawn director, registry, damage, butchering
    (feature/savage-werewolf). Runs on the dedicated server and in single
    player. Never on a multiplayer client.

    Flow
      1. Every in-game hour each group of nearby players rolls once.
         chance = Base chance x weighted share of six terms (day/night,
                  moon, mist, trees, time since the last spawn, recent kills)
         The terms are added with fixed weights and scaled so that all of
         them at their maximum equal the Base chance (see S.WEIGHTS).
         Recent kills are zombies, animals and NPCs; they tick down with
         in-game time.
         Moon is the moonlight reading WITHOUT the mist factor. Mist is its
         own term, so a bright moon and thick mist add up.
      2. A hit starts a countdown (default 60 s). The target spot and the
         spawn spot are both chosen at that moment. Everyone within
         HOWL_RADIUS of the target spot gets a "Howl" command: halo text
         naming the compass direction from that player to the spawn spot,
         plus a distant howl from that direction.
      3. If every player who heard the howl has walked more than
         LEAVE_RADIUS from the target spot by then, the spawn is cancelled.
         Otherwise the pack is spawned at the chosen spot (or within
         SPOT_JITTER of it if it went bad), at least MinSpawnDistance from
         every player. The spawn starts a cooldown for the group that rolled
         it only (recovers over RecoveryHours).
      3b. A savage that gets within ENCOUNTER_RADIUS of a player has met
         them: the pack is matched with that player. The match then moves to
         whoever deals the most direct weapon damage to the pack. A pack
         that wanders too far without a fight is despawned. If it was
         matched, its living members (forms and coats) are kept for the
         matched player: that player's next summon brings the same pack back
         and the chance is raised (SCENT_BOOST) until it does. A pack that
         never met anyone is not kept. The memory of a pack lasts the Pack
         memory setting (default 48 hours, 0 = none, -1 = for ever).
      4. Each savage is registered (onlineID -> variant, coat, target spot,
         target players) and the registry is sent to every client. The brain
         in shared/WTAGarouSavageBrain.lua drives it from there.

    Not tested in game. See docs/SAVAGE_WEREWOLF.md for the open items.
]]

if isClient() then return end

require "WTAGarouDefinitions"
require "WTAGarouResolve"
require "WTAGarouAccess"
require "WTAGarouSavage"

local S = WTAGarou.Savage
S.Director = S.Director or {}
local D = S.Director

D.pending = D.pending or {}
D.queue = D.queue or {}        -- spawned zombies waiting for a valid online id
D.nextId = D.nextId or 1
D.lastHit = D.lastHit or {}    -- registry key -> ms of the last accepted hit
D.lastGrowl = D.lastGrowl or {} -- registry key -> ms of the last growl
D.hitLog = D.hitLog or {}       -- reason -> ms of the last log line for it
D.lastBark = D.lastBark or {}
D.lastEngage = D.lastEngage or {}   -- packId -> ms
D.packs = D.packs or {}             -- packId -> { users = { username, ... } }
D.rng = D.rng or function() return ZombRand(1000000) / 1000000 end
local function rnd() return D.rng() end

local function now() return S.NowMs() end

-- ---------------------------------------------------------------------------
-- Players
-- ---------------------------------------------------------------------------
local function aliveOk(p)
    if not p then return false end
    local ok, dead = pcall(function() return p:isDead() end)
    if ok and dead then return false end
    local gok, ghost = pcall(function() return p:isGhostMode() end)
    return not (gok and ghost)
end

function D.players()
    local out = {}
    if isServer() and getOnlinePlayers then
        local list = getOnlinePlayers()
        for i = 0, list:size() - 1 do
            local p = list:get(i)
            if aliveOk(p) then
                out[#out + 1] = { id = p:getUsername(), ref = p, x = p:getX(), y = p:getY(), z = p:getZ() }
            end
        end
    else
        for i = 0, (getNumActivePlayers and getNumActivePlayers() or 1) - 1 do
            local p = getSpecificPlayer(i)
            if aliveOk(p) then
                out[#out + 1] = { id = (p.getUsername and p:getUsername()) or ("player" .. i), ref = p,
                                  x = p:getX(), y = p:getY(), z = p:getZ() }
            end
        end
    end
    return out
end

local function playerByName(name)
    for _, e in ipairs(D.players()) do if e.id == name then return e.ref end end
    return nil
end

local function playerByOnlineId(id)
    if isServer() and getPlayerByOnlineID then
        local ok, p = pcall(getPlayerByOnlineID, id)
        if ok then return p end
    end
    for _, e in ipairs(D.players()) do
        local ok, oid = pcall(function() return e.ref:getOnlineID() end)
        if ok and oid == id then return e.ref end
    end
    return nil
end

-- ---------------------------------------------------------------------------
-- Persistent data: when each player last had a savage spawn for them
-- ---------------------------------------------------------------------------
local function data()
    local d = ModData.getOrCreate("WTAGarouSavage")
    d.lastSpawn = d.lastSpawn or {}
    d.kills = d.kills or {}          -- username -> { v = count, h = world hours it was last updated }
    d.returning = d.returning or {}  -- username -> { pack = { variant, ... } } waiting to come back
    return d
end

-- Remembered pack of one player, or nil. Forgotten once older than the Pack
-- memory setting (0 = never forgotten).
function D.rememberedPack(id)
    local d = data()
    local r = d.returning[id]
    if not r then return nil end
    if S.MemoryExpired(r.h, S.WorldHours(), S.MemoryHours()) then
        d.returning[id] = nil
        S.Log("the remembered pack of " .. tostring(id) .. " was forgotten (memory time ran out)")
        return nil
    end
    return r
end

-- Recent kills of a player, after the in-game-time decay.
function D.killsOf(id)
    local e = data().kills[id]
    if not e then return 0 end
    return S.KillsNow(e.v, S.WorldHours() - (e.h or 0), S.KillDecayPerHour())
end

function D.addKill(id, n)
    if not id then return end
    local d = data()
    d.kills[id] = { v = D.killsOf(id) + (n or 1), h = S.WorldHours() }
end

local function hoursSince(id)
    local last = data().lastSpawn[id]
    if last == nil then return nil end
    return math.max(0, S.WorldHours() - last)
end

-- ---------------------------------------------------------------------------
-- Trees near a player (loaded squares only)
-- ---------------------------------------------------------------------------
function D.countTrees(player)
    local cell = getCell and getCell()
    if not cell then return 0 end
    local px, py, pz = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local r, n = S.TREE_RADIUS, 0
    for dx = -r, r, 2 do
        for dy = -r, r, 2 do
            local sq = cell:getGridSquare(px + dx, py + dy, pz)
            if sq then
                local ok, has = pcall(function() return sq:HasTree() end)
                if ok and has then n = n + 1 end
            end
        end
    end
    -- Sampled every 2nd tile in each direction: scale the count back up.
    return n * 4
end

-- ---------------------------------------------------------------------------
-- Hourly roll
-- ---------------------------------------------------------------------------
function D.groupChance(group, cm, night, fog)
    local moon, trees, rec, kills, scent = 0, 0, 0, 0, 1
    for _, m in ipairs(group.members) do
        moon = moon + S.MoonSansFog(m.ref, cm)
        trees = trees + (m.treeCount or D.countTrees(m.ref))
        rec = rec + S.Recovery(hoursSince(m.id), S.Opt("RecoveryHours"), S.Opt("RecoveryFloor"))
        kills = kills + D.killsOf(m.id)
        if D.rememberedPack(m.id) then scent = S.SCENT_BOOST end
    end
    local n = #group.members
    moon, trees, rec, kills = moon / n, trees / n, rec / n, kills / n
    local terms = {
        night = S.DayFactor(night, S.Opt("DaylightChance")),
        moon = moon, fog = fog, trees = S.TreeNorm(trees), spawn = rec, kills = S.KillNorm(kills),
    }
    local chance = S.SpawnChance(S.Opt("BaseChance"), terms, scent)
    return chance, { night = night, terms = terms, moon = moon, fog = fog, trees = trees, recovery = rec,
                     kills = kills, scent = scent }
end

local function inPending(group)
    for _, entry in ipairs(D.pending) do
        for _, m in ipairs(group.members) do
            for _, name in ipairs(entry.members) do if name == m.id then return true end end
        end
    end
    return false
end

function D.hourly()
    if not S.Enabled() then return end
    local players = D.players()
    if #players == 0 then return end
    local cm = getClimateManager and getClimateManager()
    local night, fog = S.Night(cm), S.Fog(cm)
    for _, group in ipairs(S.Cluster(players)) do
        if not inPending(group) then
            local chance, why = D.groupChance(group, cm, night, fog)
            if rnd() * 100 < chance then
                S.Log(string.format("hit: group of %d, chance %.2f%% (night %.2f moon %.2f mist %.2f trees %.0f recovery %.2f kills %.0f scent %.1f)",
                    #group.members, chance, why.night, why.moon, why.fog, why.trees, why.recovery, why.kills, why.scent))
                D.begin(group)
            else
                S.Log(string.format("roll: group of %d, chance %.2f%%, no pack", #group.members, chance))
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Summon: howl now, spawn after the countdown
-- ---------------------------------------------------------------------------
-- A remembered pack is a list of { variant, coat }. Older saves stored plain
-- variant names; those come back with fresh coats.
local function splitPack(list)
    local variants, coats = {}, {}
    for i, e in ipairs(list or {}) do
        if type(e) == "table" then variants[i], coats[i] = e.variant, e.coat
        else variants[i] = e end
    end
    return variants, coats
end
D.splitPack = splitPack

-- The biggest pack waiting to come back for anyone in the group. Returns the
-- memory record and the name of the player it is kept under, or nil.
function D.returningPack(group)
    local best, bestName
    for _, m in ipairs(group.members) do
        local r = D.rememberedPack(m.id)
        if r and r.pack and #r.pack > 0 and (not best or #r.pack > #best.pack) then best, bestName = r, m.id end
    end
    return best, bestName
end

function D.begin(group, forcedPack)
    local back, backName
    if not forcedPack and not group.manual then back, backName = D.returningPack(group) end
    local variants, coats = forcedPack, nil
    if back then variants, coats = splitPack(back.pack) end
    local size = variants and #variants or S.RollPackSize(S.MaxPack(), S.Falloff(), rnd)
    local entry = {
        returning = back ~= nil, returningFrom = backName,
        id = D.nextId, members = {}, listeners = {}, tx = group.cx, ty = group.cy,
        tz = math.floor(group.cz or (group.members[1] and group.members[1].z) or 0),
        bearing = rnd() * math.pi * 2,
        pack = variants or S.RollPack(size, rnd), coats = coats,
        manual = group.manual == true,
        seconds = group.seconds or (S.CountdownMs() / 1000),
        spawnAt = now() + (group.seconds and group.seconds * 1000 or S.CountdownMs()), tries = 0,
    }
    D.nextId = D.nextId + 1
    local heard = {}
    for _, m in ipairs(group.members) do
        entry.members[#entry.members + 1] = m.id
        entry.listeners[#entry.listeners + 1] = m.id
        heard[#heard + 1] = m
    end
    -- Everyone within earshot of the target spot hears the howl, not only the
    -- player who rolled it.
    local players = D.players()
    for _, p in ipairs(players) do
        local isMember = false
        for _, name in ipairs(entry.members) do if name == p.id then isMember = true end end
        if not isMember and math.sqrt((p.x - entry.tx) ^ 2 + (p.y - entry.ty) ^ 2) <= S.HOWL_RADIUS then
            entry.listeners[#entry.listeners + 1] = p.id
            heard[#heard + 1] = p
        end
    end
    -- The spawn spot is chosen now, so the howl can point at it.
    entry.spot = D.chooseSpot(entry, players)
    D.pending[#D.pending + 1] = entry
    for _, m in ipairs(heard) do
        local dx, dy = entry.spot.x - m.x, entry.spot.y - m.y
        S.ToClient(m.ref, "Howl", { user = m.id, dir = S.Cardinal(dx, dy), bearing = S.Angle(dx, dy), dist = 55,
                                    seconds = entry.seconds })
    end
    S.Log(string.format("summon %d: pack of %d (%s)%s, target %.0f,%.0f, spawn spot %d,%d, %d heard the howl, spawn in %d s",
        entry.id, size, table.concat(entry.pack, ","),
        (back and " (the pack that lost the trail)") or (entry.manual and " (started by a game manager)") or "",
        entry.tx, entry.ty, entry.spot.x, entry.spot.y, #heard, entry.seconds))
    return entry
end

-- ---------------------------------------------------------------------------
-- Spawn spot
-- ---------------------------------------------------------------------------
local function lineBlocked(cell, from, x, y)
    if not (LosUtil and LosUtil.lineClear and LosUtil.TestResults) then return false end
    local ok, res = pcall(LosUtil.lineClear, cell, math.floor(from.x), math.floor(from.y), math.floor(from.z),
                          x, y, 0, false)
    return ok and res == LosUtil.TestResults.Blocked
end

-- Score one tile as a spawn spot, or nil when it cannot be used.
local function scoreAt(cell, x, y, minDist, players, group)
    local sq = cell:getGridSquare(x, y, 0)
    if not sq then return nil end
    local cand = { loaded = true, minDist = minDist, nearestPlayer = 1e9, trees = 0 }
    local okFree, free = pcall(function() return sq:isFree(false) and sq:TreatAsSolidFloor() end)
    cand.free = okFree and free
    for _, p in ipairs(players) do
        local d = math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2)
        if d < cand.nearestPlayer then cand.nearestPlayer = d end
    end
    local hidden = #group > 0
    for _, p in ipairs(group) do
        if not lineBlocked(cell, p, x, y) then hidden = false; break end
    end
    cand.hidden = hidden
    pcall(function()
        cand.indoors = sq:getRoom() ~= nil
        for dx = -3, 3 do for dy = -3, 3 do
            local n = cell:getGridSquare(x + dx, y + dy, 0)
            if n and n:HasTree() then cand.trees = cand.trees + 1 end
        end end
    end)
    return S.ScoreSpot(cand)
end

local function listenerRefs(entry, players)
    local group = {}
    for _, p in ipairs(players) do
        for _, name in ipairs(entry.listeners or entry.members) do
            if p.id == name then group[#group + 1] = p end
        end
    end
    return group
end

-- Picked when the howl sounds: any direction around the target spot, on the
-- spawn ring. The howl then points at this spot. If nothing usable is loaded
-- yet, an unchecked point on a random bearing stands in; the spawn looks
-- around it later.
function D.chooseSpot(entry, players)
    local minDist = S.MinDistance()
    local cell = getCell and getCell()
    if cell then
        local group = listenerRefs(entry, players)
        local best, bestScore
        for i = 1, 48 do
            local ang = rnd() * math.pi * 2
            local dist = minDist + rnd() * S.SPAWN_BAND
            local x = math.floor(entry.tx + math.cos(ang) * dist)
            local y = math.floor(entry.ty + math.sin(ang) * dist)
            local score = scoreAt(cell, x, y, minDist, players, group)
            if score and (not bestScore or score > bestScore) then best, bestScore = { x = x, y = y, z = 0 }, score end
        end
        if best then return best end
    end
    local dist = minDist + S.SPAWN_BAND / 2
    return { x = math.floor(entry.tx + math.cos(entry.bearing) * dist),
             y = math.floor(entry.ty + math.sin(entry.bearing) * dist), z = 0 }
end

-- At spawn time: the chosen spot if it still works (loaded, free, far enough
-- from every player). If not (a player walked toward it, or the tile is
-- blocked), the best tile close to it: within SPOT_JITTER of the spot, or in
-- the same direction from the target spot (SPOT_SECTOR_DEG either side), up
-- to SPOT_REACH tiles farther out. So the pack still comes from the direction
-- the howl gave.
function D.findSpot(entry, players, relaxed)
    local cell = getCell and getCell()
    if not cell then return nil end
    if not entry.spot then entry.spot = D.chooseSpot(entry, players) end
    local minDist = S.MinDistance() - (relaxed and S.RELAX_TILES or 0)
    local group = listenerRefs(entry, players)
    local spot = entry.spot
    if scoreAt(cell, spot.x, spot.y, minDist, players, group) then return spot end
    local best, bestScore
    local function consider(x, y)
        x, y = math.floor(x), math.floor(y)
        local score = scoreAt(cell, x, y, minDist, players, group)
        if score and (not bestScore or score > bestScore) then best, bestScore = { x = x, y = y, z = 0 }, score end
    end
    for i = 1, 24 do
        local ang = rnd() * math.pi * 2
        local r = rnd() * S.SPOT_JITTER
        consider(spot.x + math.cos(ang) * r, spot.y + math.sin(ang) * r)
    end
    local base = S.Angle(spot.x - entry.tx, spot.y - entry.ty)
    local baseDist = math.sqrt((spot.x - entry.tx) ^ 2 + (spot.y - entry.ty) ^ 2)
    local sector = math.rad(S.SPOT_SECTOR_DEG)
    for i = 1, 48 do
        local ang = base + (rnd() * 2 - 1) * sector
        local dist = baseDist - 4 + rnd() * (S.SPOT_REACH + 4)
        consider(entry.tx + math.cos(ang) * dist, entry.ty + math.sin(ang) * dist)
    end
    return best
end

-- ---------------------------------------------------------------------------
-- Creating and registering a savage
-- ---------------------------------------------------------------------------
-- Next update: the Dec 15 playtest found clothes in a savage's inventory. A zombie added with no
-- outfit is dressed in a random one a moment later, after bareBody has already run. A savage is
-- now added in an outfit name that no clothing file has, so it is dressed in nothing. When that
-- outfit is refused, the old no-outfit spawn is used and bareBody and onDead still strip it.
-- Next update: the name must NOT start with "Naked". The Bandits mod removes every living
-- zombie whose outfit name starts with "Naked" and that has no bandit entry (its orphan cull,
-- BanditSave.lua, every ten game minutes). The Dec 16 playtest lost savages to it.
D.OUTFIT = "WTAGarouSavage"
D.outfitLogs = D.outfitLogs or 0
local function addZombie(x, y, z, outfit)
    return pcall(addZombiesInOutfit, x, y, z, 1, outfit, nil, false, false, false, false, false, false,
                 1.0, false, 0, false, false)
end

function D.createZombie(x, y, z)
    if not addZombiesInOutfit then return nil end
    local ok, list = addZombie(x, y, z, D.OUTFIT)
    local usedOutfit = ok and list and list:size() >= 1
    if not usedOutfit then
        ok, list = addZombie(x, y, z, nil)
    end
    if not ok or not list or list:size() < 1 then
        S.Log("addZombiesInOutfit failed at " .. x .. "," .. y .. ": " .. tostring(list))
        return nil
    end
    if D.outfitLogs < 6 then
        D.outfitLogs = D.outfitLogs + 1
        S.Log("savage added " .. (usedOutfit and ("in outfit " .. D.OUTFIT) or "with no outfit (the outfit was refused)"))
    end
    return list:get(0)
end

local function entryFor(zombie, info)
    return { variant = info.variant, coat = info.coat, tx = info.tx, ty = info.ty, tz = info.tz,
             targets = info.targets, hunt = info.hunt == true, packId = info.packId,
             persist = info.persist == true, owner = info.owner }
end

function D.announce(key, rec)
    rec.since = now()
    S.Registry[key] = rec
    S.ToClients("Sync", { list = { { id = key, variant = rec.variant, coat = rec.coat, tx = rec.tx, ty = rec.ty,
        tz = rec.tz, targets = rec.targets, hunt = rec.hunt, packId = rec.packId, persist = rec.persist, owner = rec.owner } } })
end

-- A werewolf carries nothing and wears nothing: no clothes, no weapons, no
-- items. (The client side also clears the clothing visuals.)
local function bareBody(zombie)
    pcall(function() zombie:getInventory():removeAllItems() end)
    pcall(function() zombie:getWornItems():clear() end)
    pcall(function() zombie:getAttachedItems():clear() end)
    pcall(function() zombie:getItemVisuals():clear() end)
    pcall(function() zombie:resetModelNextFrame() end)
end
D.bareBody = bareBody

-- Next update: empties what a dying savage carries before its corpse is made (no model reset).
local function stripCarried(zombie)
    pcall(function() zombie:getInventory():removeAllItems() end)
    pcall(function() zombie:getWornItems():clear() end)
    pcall(function() zombie:getAttachedItems():clear() end)
end
D.stripCarried = stripCarried

local function applyPlan(zombie, variant)
    local hp = S.HealthPlan(variant, S.HealthScale())
    pcall(function() zombie:setHealth(hp) end)
    pcall(function() zombie:getModData().sPlanned = true end)
end

-- Next update: the Dec 15 test spawned two Berserkers that never got a look,
-- with nothing in the log. These lines say whether the server registered them.
D.regLogs = D.regLogs or 0
local function regLog(text)
    if D.regLogs < 60 then D.regLogs = D.regLogs + 1; S.Log(text) end
end

function D.register(zombie, info)
    local key = S.Key(zombie)
    if key == nil then return false end
    regLog(string.format("register %s: %s, coat %s, online id %s", tostring(key), tostring(info.variant), tostring(info.coat), tostring(key)))
    local md = zombie:getModData()
    md.wtaSavage, md.wtaVariant, md.wtaCoat = true, info.variant, info.coat
    bareBody(zombie)
    applyPlan(zombie, info.variant)
    D.announce(key, entryFor(zombie, info))
    return true
end

function D.spawn(entry)
    local players = D.players()
    local spot = D.findSpot(entry, players, entry.tries >= 4)
    if not spot then return false end
    return D.place(entry, spot, players)
end

-- Create the pack at `spot` and register it.
function D.place(entry, spot, players)
    players = players or D.players()
    local targets = {}
    for _, p in ipairs(players) do
        for _, name in ipairs(entry.listeners or entry.members) do
            if p.id == name then
                local ok, oid = pcall(function() return p.ref:getOnlineID() end)
                targets[#targets + 1] = ok and oid or p.id
            end
        end
    end
    local made = 0
    for i, variant in ipairs(entry.pack) do
        local ox, oy = S.PackOffset(i, rnd)
        local z = D.createZombie(spot.x + ox, spot.y + oy, spot.z)
        if z then
            local coat = (entry.coats and entry.coats[i]) or S.RollCoat(rnd)
            local info = { variant = variant, coat = coat, tx = entry.tx, ty = entry.ty, tz = entry.tz,
                           targets = targets, packId = entry.id, hunt = entry.hunt == true }
            if not D.register(z, info) then
                D.queue[#D.queue + 1] = { zombie = z, info = info, born = now() }
                regLog(string.format("register: %s has no online id yet, retrying for up to 15 s", tostring(variant)))
            end
            made = made + 1
        end
    end
    if made > 0 then
        local h = S.WorldHours()
        -- Only the group that rolled the spawn starts a cooldown (a manual
        -- spawn has no group, so nobody does).
        for _, name in ipairs(entry.members) do data().lastSpawn[name] = h end
        -- The returning pack (if one was used) is back: forget it for the
        -- player it was kept under, and only that player.
        if entry.returning and entry.returningFrom then data().returning[entry.returningFrom] = nil end
        D.packs[entry.id] = { users = entry.members, match = nil, damage = {} }
        S.Log(string.format("summon %d: spawned %d at %d,%d (%.0f tiles from target)", entry.id, made, spot.x, spot.y,
            math.sqrt((spot.x - entry.tx) ^ 2 + (spot.y - entry.ty) ^ 2)))
    end
    return made > 0
end

-- Spawned zombies can take a tick to get an online id. Retry for 5 s.
function D.flushQueue()
    for i = #D.queue, 1, -1 do
        local q = D.queue[i]
        if D.register(q.zombie, q.info) then
            table.remove(D.queue, i)
        elseif now() - q.born > 15000 then
            -- Next update: was 5 s and silent. A zombie dropped here stays a plain zombie.
            regLog(string.format("register: gave up on a %s after 15 s, it has no online id and stays a plain zombie", tostring(q.info.variant)))
            pcall(function() q.zombie:removeFromWorld(); q.zombie:removeFromSquare() end)
            table.remove(D.queue, i)
        end
    end
end

-- True when none of the players who heard the howl is still near the target spot (or
-- none is online any more).
function D.groupLeft(entry)
    -- A countdown a game manager started always spawns, whoever walks away.
    if entry.manual then return false end
    local positions = {}
    for _, p in ipairs(D.players()) do
        for _, name in ipairs(entry.listeners or entry.members) do
            if p.id == name then positions[#positions + 1] = { x = p.x, y = p.y } end
        end
    end
    return S.GroupLeft(positions, entry.tx, entry.ty, S.LEAVE_RADIUS)
end

-- Next update: a savage can be removed from the world by something other than a death or
-- our own despawn (the Dec 16 playtest: another mod's cleanup). Its record then stayed, so
-- the pack manager counted a savage that did not exist. Every 5 seconds the registered ids are
-- compared with the zombies that exist; a record whose zombie has been missing for 3 checks in
-- a row (and is older than 10 seconds) is dropped, the clients are told, and it is logged.
D.MISSING_CHECKS = 3
D.MISSING_GRACE_MS = 10000
D.missing = D.missing or {}
local lastSweep = 0
function D.sweepVanished()
    local t = now()
    if t >= lastSweep and t - lastSweep < 5000 then return 0 end
    lastSweep = t
    local any = false
    for key in pairs(S.Registry) do if type(key) == "number" then any = true; break end end
    if not any then D.missing = {}; return 0 end
    local cell = getCell and getCell()
    if not cell then return 0 end
    local present = {}
    local okList = pcall(function()
        local list = cell:getZombieList()
        for i = 0, list:size() - 1 do
            local ok, id = pcall(function() return list:get(i):getOnlineID() end)
            if ok and id ~= nil then present[id] = true end
        end
    end)
    if not okList then return 0 end
    local gone = {}
    for key, rec in pairs(S.Registry) do
        if type(key) == "number" then
            if present[key] then
                D.missing[key] = nil
            elseif t - (rec.since or 0) >= D.MISSING_GRACE_MS then
                D.missing[key] = (D.missing[key] or 0) + 1
                if D.missing[key] >= D.MISSING_CHECKS then gone[#gone + 1] = key end
            end
        end
    end
    for _, key in ipairs(gone) do
        local rec = S.Registry[key]
        S.Registry[key] = nil
        D.missing[key] = nil
        D.lastHit[key], D.lastBark[key], D.lastGrowl[key] = nil, nil, nil
        S.ToClients("Gone", { id = key })
        S.Log(string.format("%s %s vanished: its zombie is no longer in the world and it did not die here (removed by something else, such as another mod's cleanup); the record is dropped",
            tostring(rec.variant), tostring(key)))
        if rec.packId ~= nil then
            local others = false
            for _, r in pairs(S.Registry) do if r.packId == rec.packId then others = true; break end end
            if not others then D.packs[rec.packId], D.lastEngage[rec.packId] = nil, nil end
        end
    end
    return #gone
end

local lastTick = 0
function D.tick()
    local t = now()
    if t - lastTick < 1000 then return end
    lastTick = t
    pcall(D.sweepVanished)
    if #D.queue > 0 then D.flushQueue() end
    if D.knoxTick then pcall(D.knoxTick) end
    if D.persistTick then pcall(D.persistTick) end
    for i = #D.pending, 1, -1 do
        local entry = D.pending[i]
        if t >= entry.spawnAt and D.groupLeft(entry) then
            S.Log(string.format("summon %d: the group left the target area, spawn cancelled", entry.id))
            table.remove(D.pending, i)
        elseif t >= entry.spawnAt then
            if D.spawn(entry) then
                table.remove(D.pending, i)
            else
                entry.tries = entry.tries + 1
                entry.spawnAt = t + 5000
                if entry.tries > 6 then
                    S.Log("summon " .. entry.id .. ": no valid spawn spot, dropped")
                    table.remove(D.pending, i)
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Damage to players (server authority) and knockdown (local player's client)
-- ---------------------------------------------------------------------------
D.PARTS = {
    { "Head", 1 }, { "Neck", 1 }, { "Torso_Upper", 4 }, { "Torso_Lower", 3 }, { "Groin", 1 },
    { "UpperArm_L", 2 }, { "UpperArm_R", 2 }, { "ForeArm_L", 2 }, { "ForeArm_R", 2 },
    { "Hand_L", 1 }, { "Hand_R", 1 }, { "UpperLeg_L", 2 }, { "UpperLeg_R", 2 },
    { "LowerLeg_L", 2 }, { "LowerLeg_R", 2 }, { "Foot_L", 1 }, { "Foot_R", 1 },
}

function D.pickPart()
    local total = 0
    for _, e in ipairs(D.PARTS) do total = total + e[2] end
    local roll = rnd() * total
    for _, e in ipairs(D.PARTS) do
        roll = roll - e[2]
        if roll < 0 then return e[1] end
    end
    return D.PARTS[1][1]
end

-- One log line per reason every 2 seconds, so a test log shows how the fight
-- went without a line for every swing.
function D.hitNote(reason, text)
    local t = now()
    if D.hitLog[reason] and t - D.hitLog[reason] < 2000 then return end
    D.hitLog[reason] = t
    S.Log(text)
end

function D.hurtPlayer(player, variant)
    local v = S.VARIANTS[variant]
    if not (v and aliveOk(player)) then return false end
    -- God mode: the swing lands but does nothing.
    local god = false
    pcall(function() god = player:isGodMod() == true end)
    if god then return false, "god mode" end
    local dmg = v.damage * S.DamageScale()
    local partName = D.pickPart()
    local wounded, part = false, nil
    local ok, err = pcall(function()
        local bd = player:getBodyDamage()
        local bpType = BodyPartType[partName]
        part = bd:getBodyPart(bpType)
        local defense = 0
        pcall(function() defense = player:getBodyPartClothingDefense(BodyPartType.ToIndex(bpType), false, false) or 0 end)
        defense = S.clamp(defense, 0, 100)
        -- Like a zombie attack: protective clothing can stop the wound outright.
        if rnd() * 100 < defense then return end
        dmg = dmg * (1 - defense / 100 * 0.5)
        part:AddDamage(dmg)
        if dmg >= 20 then part:setDeepWounded(true)
        elseif dmg >= 8 then part:setCut(true)
        else part:setScratched(true, true) end
        wounded = true
    end)
    if not ok then S.Log("hurtPlayer failed: " .. tostring(err)); return false end
    if wounded then D.maybeBite(player, part) end
    if rnd() < v.knock then S.ToClient(player, "Knock", { v = variant }) end
    return true, wounded and "wounded" or "armour"
end

-- A wounded part becomes a lycanthropy bite with the savage bite chance. Same
-- rules as the cursed werewolf: the host settings must allow transmission and
-- Garou and the already cursed are skipped (WTAGarou.Lycanthropy.canReceive).
function D.maybeBite(player, part)
    local L = WTAGarou.Lycanthropy
    if not (L and L.canReceive and L.biteOn and L.infect) then return false end
    if rnd() >= S.LycanChance() then return false end
    if not L.canReceive(player) then return false end
    if not L.biteOn(part) then return false end
    pcall(function() player:getBodyDamage():calculateOverallHealth() end)
    if sendDamage then pcall(sendDamage, player) end
    L.infect(player, nil, "bite")
    S.Log("a savage bite passed lycanthropy")
    return true
end

-- ---------------------------------------------------------------------------
-- Commands from clients
-- ---------------------------------------------------------------------------
-- A packmate started a fight: the rest of its pack head there and join in.
function D.engage(args)
    local rec = S.Registry[args.id]
    local x, y = tonumber(args.x), tonumber(args.y)
    if not (rec and x and y) then return end
    local t = now()
    local pid = rec.packId
    if pid ~= nil and D.lastEngage[pid] and t - D.lastEngage[pid] < 4000 then return end
    if pid ~= nil then D.lastEngage[pid] = t end
    local z = tonumber(args.z) or 0
    for key, r in pairs(S.Registry) do
        if pid ~= nil and r.packId == pid or key == args.id then
            r.hunt = true
            r.rx, r.ry, r.rz, r.rpn, r.rallyAt = x, y, z, args.pn, t
        end
    end
    S.ToClients("Engage", { pack = pid, from = args.id, x = x, y = y, z = z, pn = args.pn })
end

-- ---------------------------------------------------------------------------
-- Pairing: each pack is matched with one player. The first player a savage
-- gets within ENCOUNTER_RADIUS of is the match. After that the match moves
-- to whoever has done the most direct weapon damage to the pack (silver
-- counts extra). Scattered silver and traps are indirect and do not count.
-- Only a matched pack is remembered when it despawns (see despawnPack).
-- ---------------------------------------------------------------------------
function D.meet(packId, name)
    local info = packId ~= nil and D.packs[packId] or nil
    if not (info and name) or info.match then return false end
    info.match = name
    S.Log(string.format("pack %s met %s: matched", tostring(packId), tostring(name)))
    return true
end

function D.tally(packId, name, amount)
    local info = packId ~= nil and D.packs[packId] or nil
    amount = tonumber(amount) or 0
    if not (info and name and amount > 0) then return false end
    info.damage[name] = (info.damage[name] or 0) + amount
    if not info.match then
        info.match = name
    elseif name ~= info.match and info.damage[name] > (info.damage[info.match] or 0) then
        S.Log(string.format("pack %s: %s now has the most damage on it (%.1f against %.1f), match moves from %s",
            tostring(packId), name, info.damage[name], info.damage[info.match] or 0, tostring(info.match)))
        info.match = name
    end
    return true
end

-- The server's own handle on a zombie: SP uses the object as the key, a
-- server finds it by online id in the loaded zombie list.
function D.findZombie(key)
    if type(key) ~= "number" then return key end
    local cell = getCell and getCell()
    if not cell then return nil end
    local found
    pcall(function()
        local list = cell:getZombieList()
        for i = 0, list:size() - 1 do
            local o = list:get(i)
            local ok, id = pcall(function() return o:getOnlineID() end)
            if ok and id == key then found = o; return end
        end
    end)
    return found
end

local function removeZombie(z)
    if not z then return end
    pcall(function() z:removeFromWorld() end)
    pcall(function() z:removeFromSquare() end)
end

-- Remove a whole pack that lost its quarry. A pack that met a player is kept
-- for that player (the match): the living members, with their forms and coats,
-- come back at the player's next summon. A pack that never met anyone is
-- simply gone. The roller's cooldown is left alone.
function D.despawnPack(packId, fromKey)
    local living = {}
    for key, r in pairs(S.Registry) do
        if (packId ~= nil and r.packId == packId) or key == fromKey then living[#living + 1] = { key = key, rec = r } end
    end
    if #living == 0 then return 0 end
    local variants, kept = {}, {}
    for _, e in ipairs(living) do
        variants[#variants + 1] = e.rec.variant
        kept[#kept + 1] = { variant = e.rec.variant, coat = e.rec.coat }
    end
    local info = packId ~= nil and D.packs[packId] or nil
    local matchName = info and info.match or nil
    if matchName then
        data().returning[matchName] = { pack = kept, h = S.WorldHours() }
    end
    for _, e in ipairs(living) do
        removeZombie(D.findZombie(e.key))
        S.Registry[e.key] = nil
        D.lastHit[e.key], D.lastBark[e.key], D.lastGrowl[e.key] = nil, nil, nil
        S.ToClients("Gone", { id = e.key })
    end
    if packId ~= nil then D.packs[packId], D.lastEngage[packId] = nil, nil end
    if matchName then
        S.Log(string.format("pack %s despawned (%s); it will look for %s again",
            tostring(packId), table.concat(variants, ","), tostring(matchName)))
    else
        S.Log(string.format("pack %s despawned (%s); it never met a player, so it is not remembered",
            tostring(packId), table.concat(variants, ",")))
    end
    return #living
end

function D.sendFullSync(player)
    local list = {}
    for key, rec in pairs(S.Registry) do
        list[#list + 1] = { id = key, variant = rec.variant, coat = rec.coat, tx = rec.tx, ty = rec.ty, tz = rec.tz,
                            targets = rec.targets, hunt = rec.hunt, packId = rec.packId,
                            rx = rec.rx, ry = rec.ry, rz = rec.rz, rpn = rec.rpn, persist = rec.persist, owner = rec.owner }
    end
    S.ToClient(player, "Sync", { list = list, full = true })
end

-- ---------------------------------------------------------------------------
-- Game manager tools. Every command below is refused unless
-- WTAGarou.Access.privileged(player) (single player, or an admin / moderator /
-- GM / overseer on a server). The client sends them from the console, the chat
-- (/savage ...), the right-click menu and the Savage Pack Manager panel.
-- ---------------------------------------------------------------------------
local function privileged(player)
    return WTAGarou.Access and WTAGarou.Access.privileged and WTAGarou.Access.privileged(player) or false
end

local function reply(player, text)
    S.Log("admin: " .. text)
    S.ToClient(player, "AdminReply", { text = text })
end

-- Pack from a command: `pack` is a list of kinds, `size` a random pack of that
-- many; neither means "roll it the usual way".
local function packFromArgs(args)
    if type(args.pack) == "table" then
        local out = {}
        for _, id in ipairs(args.pack) do
            if S.VARIANTS[id] and #out < S.ADMIN_MAX_PACK then out[#out + 1] = id end
        end
        if #out > 0 then return out end
    elseif tonumber(args.size) then
        local n = math.max(1, math.min(math.floor(tonumber(args.size)), S.ADMIN_MAX_PACK))
        return S.RollPack(n, rnd)
    end
    return nil
end

local function playersNear(x, y, radius)
    local names = {}
    for _, p in ipairs(D.players()) do
        if math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2) <= radius then names[#names + 1] = p.id end
    end
    return names
end

-- Start a countdown at x,y,z with no group behind it: no cooldown is used or
-- started, no returning pack is picked up, and it spawns even if nobody is
-- near the target when it ends.
function D.beginAt(x, y, z, pack, seconds)
    return D.begin({ members = {}, cx = x, cy = y, cz = z or 0, manual = true, seconds = seconds }, pack)
end

-- A free, loaded tile `lo`..`hi` tiles from x,y, or nil.
function D.nearSpot(x, y, z, lo, hi)
    local cell = getCell and getCell()
    if not cell then return nil end
    for _ = 1, 40 do
        local ang = rnd() * math.pi * 2
        local r = lo + rnd() * (hi - lo)
        local sx, sy = math.floor(x + math.cos(ang) * r), math.floor(y + math.sin(ang) * r)
        local sq = cell:getGridSquare(sx, sy, z)
        local ok, free = pcall(function() return sq and sq:isFree(false) and sq:TreatAsSolidFloor() end)
        if ok and free then return { x = sx, y = sy, z = z } end
    end
    return nil
end

-- Create a pack immediately and already hunting. `at` is the clicked tile
-- ({x,y,z}); without it the pack appears 18-26 tiles from `player`.
-- Returns true, count or false, reason.
function D.spawnNow(player, pack, at)
    local cell = getCell and getCell()
    if not cell then return false, "no world is loaded" end
    local spot
    if at then
        local x, y, z = math.floor(at.x), math.floor(at.y), math.floor(at.z or 0)
        if not cell:getGridSquare(x, y, z) then return false, "that tile is not loaded" end
        spot = { x = x, y = y, z = z }
    else
        spot = D.nearSpot(player:getX(), player:getY(), math.floor(player:getZ()), 18, 26)
        if not spot then return false, "no free loaded tile near you" end
    end
    pack = pack or S.RollPack(S.RollPackSize(rnd), rnd)
    local entry = { id = D.nextId, members = {}, listeners = playersNear(spot.x, spot.y, S.HOWL_RADIUS),
                    tx = spot.x, ty = spot.y, tz = spot.z, pack = pack, manual = true, hunt = true, tries = 0 }
    D.nextId = D.nextId + 1
    if not D.place(entry, spot, D.players()) then return false, "the savages could not be created" end
    return true, #pack, spot
end

-- Remove every savage without remembering any pack.
function D.clearAll()
    local keys, n = {}, 0
    for key in pairs(S.Registry) do keys[#keys + 1] = key end
    for _, key in ipairs(keys) do
        removeZombie(D.findZombie(key))
        S.Registry[key] = nil
        D.lastHit[key], D.lastBark[key], D.lastGrowl[key] = nil, nil, nil
        S.ToClients("Gone", { id = key })
        n = n + 1
    end
    D.packs, D.lastEngage = {}, {}
    return n
end

function D.cancelCountdowns()
    local n = #D.pending
    D.pending = {}
    return n
end

function D.status()
    local packs, count = {}, 0
    for _, r in pairs(S.Registry) do
        count = count + 1
        local id = r.packId or 0
        packs[id] = packs[id] or {}
        packs[id][#packs[id] + 1] = r.variant
    end
    local ids = {}
    for id in pairs(packs) do ids[#ids + 1] = id end
    table.sort(ids)
    local lines = { string.format("%d savage(s) in %d pack(s), %d countdown(s) running", count, #ids, #D.pending) }
    for _, id in ipairs(ids) do
        local info = D.packs[id]
        lines[#lines + 1] = string.format("pack %s: %s%s", tostring(id), S.PackText(packs[id]),
            info and info.match and (", matched to " .. info.match) or "")
    end
    for _, e in ipairs(D.pending) do
        lines[#lines + 1] = string.format("countdown %d: %s at %d,%d, %d s left", e.id, S.PackText(e.pack),
            e.tx, e.ty, math.max(0, math.ceil((e.spawnAt - now()) / 1000)))
    end
    return lines
end

function D.adminCommand(player, command, args)
    if not privileged(player) then
        reply(player, "Only an admin or game manager can use the savage pack tools.")
        return
    end
    if command == "AdminCountdown" then
        local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z)
        if not (x and y) then x, y, z = player:getX(), player:getY(), player:getZ() end
        local seconds = tonumber(args.seconds)
        if seconds then seconds = math.max(3, math.min(seconds, 600)) end
        local e = D.beginAt(x, y, math.floor(z or 0), packFromArgs(args), seconds)
        if not e then reply(player, "The countdown could not start (no loaded spawn spot).") return end
        reply(player, string.format("Countdown %d started at %d,%d: %s in %d s, %d player(s) will hear the howl.",
            e.id, math.floor(x), math.floor(y), S.PackText(e.pack), e.seconds, #(e.listeners or {})))
    elseif command == "AdminSpawn" then
        local at
        if tonumber(args.x) and tonumber(args.y) then at = { x = tonumber(args.x), y = tonumber(args.y), z = tonumber(args.z) or 0 } end
        local ok, a, b = D.spawnNow(player, packFromArgs(args), at)
        if ok then
            reply(player, string.format("Spawned %d savage(s) at %d,%d. They are already hunting.", a, b.x, b.y))
        else
            reply(player, "Nothing spawned: " .. tostring(a))
        end
    elseif command == "AdminCancel" then
        reply(player, string.format("Cancelled %d countdown(s).", D.cancelCountdowns()))
    elseif command == "AdminClear" then
        reply(player, string.format("Removed %d savage(s). No pack was remembered.", D.clearAll()))
    elseif command == "AdminList" then
        reply(player, table.concat(D.status(), "\n"))
    end
end

-- Next update: a savage with hands (the Berserker) takes one plank off a
-- barricade. The savage runs on a client, but the barricade belongs to the
-- server, so the client asks. Checked here: the sender is within reach of the
-- barricade (the savage may be far from its player), it is a barricade of
-- planks, and not more than one plank per S.PLANK_SECONDS from one sender.
D.lastPlank = D.lastPlank or {}
function D.removePlank(player, args)
    local SO = WTAGarou.SilverObjects
    if not (SO and player and args) then return false end
    local sq
    pcall(function() sq = getCell():getGridSquare(tonumber(args.x), tonumber(args.y), tonumber(args.z or 0)) end)
    if not sq then return false end
    local ok, d = pcall(function()
        return math.max(math.abs(player:getX() - (sq:getX() + 0.5)), math.abs(player:getY() - (sq:getY() + 0.5)))
    end)
    if not ok or d > SO.SPEND_REACH then return false end
    local who = tostring(player)
    pcall(function() who = player:getUsername() or who end)
    local t = now()
    if D.lastPlank[who] and t - D.lastPlank[who] < (S.PLANK_SECONDS or 3) * 500 then return false end
    local bar = SO.objectAt(sq, args.idx, "barricade")
    local B = S.Brain
    if not (bar and B and B.plankBarricade(bar)) then return false end
    D.lastPlank[who] = t
    local removed = false
    pcall(function()
        bar:removePlank(nil)
        removed = true
        if bar:getNumPlanks() > 0 and bar.sendObjectChange and IsoObjectChange then bar:sendObjectChange(IsoObjectChange.STATE) end
    end)
    return removed
end

function D.onCommand(player, command, args)
    args = args or {}
    if type(command) == "string" and command:sub(1, 5) == "Admin" then
        D.adminCommand(player, command, args)
    elseif command == "Hello" then
        D.sendFullSync(player)
        D.sendCorpses(player)
    elseif command == "Butcher" then
        D.butcher(player, args)
    elseif command == "TakeEar" then
        D.takeEar(player, args)
    elseif command == "TakeFang" then
        D.takeFang(player, args)
    elseif command == "Devour" or command == "DevourNoise" then
        -- 0.6.0: Devour Corpse (server/WTAGarouDevourServer.lua).
        if WTAGarou.DevourServer then WTAGarou.DevourServer.onCommand(player, command, args) end
    elseif command == "ZombieBite" then
        D.zombieBite(player, args)
    elseif command == "Hunt" then
        local rec = S.Registry[args.id]
        if rec and not rec.hunt then
            rec.hunt = true
            S.ToClients("Hunt", { id = args.id })
        end
    elseif command == "Bark" and args.growl then
        -- The low growl that replaces the zombie moan. A sound only: it does
        -- not pull zombies in.
        local rec = S.Registry[args.id]
        local t = now()
        local voice = rec and S.VOICE[rec.variant]
        local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z) or 0
        if voice and voice.growl and x and y and (not D.lastGrowl[args.id] or t - D.lastGrowl[args.id] > 2000) then
            D.lastGrowl[args.id] = t
            S.ToClients("Bark", { x = x, y = y, z = z, sound = voice.growl })
        end
    elseif command == "Bark" then
        local rec = S.Registry[args.id]
        local t = now()
        if rec and (not D.lastBark[args.id] or t - D.lastBark[args.id] > 4000) then
            D.lastBark[args.id] = t
            local voice = S.VOICE[rec.variant]
            if args.howl then voice = { sound = S.IDLE_HOWL_SOUND, radius = S.IDLE_HOWL_RADIUS } end
            local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z) or 0
            if voice and x and y and addSound then
                -- Server-side world sound: this is what pulls zombies in.
                pcall(addSound, nil, math.floor(x), math.floor(y), math.floor(z), voice.radius, voice.radius)
                S.ToClients("Bark", { x = x, y = y, z = z, sound = voice.sound })
            end
        end
    elseif command == "Engage" then
        D.engage(args)
    elseif command == "Encounter" then
        -- A savage got within ENCOUNTER_RADIUS of a player.
        local rec = S.Registry[args.id]
        if rec and args.pn and playerByName(args.pn) then D.meet(rec.packId, args.pn) end
    elseif command == "Damage" then
        -- The sender dealt direct weapon damage to a savage. The sender is
        -- the player, never the name in the message.
        local rec = S.Registry[args.id]
        local name
        pcall(function() name = player:getUsername() end)
        if rec and name and D.tally(rec.packId, name, math.min(tonumber(args.dmg) or 0, 200)) then
            -- The pack turns toward whoever is hurting it.
            D.engage({ id = args.id, x = player:getX(), y = player:getY(), z = player:getZ(), pn = name })
        end
    elseif command == "SavageRemovePlank" then
        D.removePlank(player, args)
    elseif command == "Despawn" then
        local rec = S.Registry[args.id]
        if rec then D.despawnPack(rec.packId, args.id) end
    elseif command == "Hit" then
        local rec = S.Registry[args.id]
        local t = now()
        if not rec or (D.lastHit[args.id] and t - D.lastHit[args.id] < 400) then return end
        local target = (args.pn and playerByName(args.pn)) or playerByOnlineId(args.pid)
        if not target then D.hitNote("nohit-target", "a hit from " .. tostring(args.id) .. " named a player the server cannot find"); return end
        -- The reported savage position must be near the victim.
        local sx, sy = tonumber(args.x), tonumber(args.y)
        if not (sx and sy) then return end
        local v = S.VARIANTS[rec.variant]
        local d = math.sqrt((target:getX() - sx) ^ 2 + (target:getY() - sy) ^ 2)
        if d > (v and v.reach or 2) + (S.HIT_SLACK or 1.2) then
            D.hitNote("nohit-far", string.format("a hit from %s was ignored: %.1f tiles from the player", tostring(args.id), d))
            return
        end
        D.lastHit[args.id] = t
        local landed, why = D.hurtPlayer(target, rec.variant)
        -- The swing connected (a god-mode player is still touched): the claw
        -- scratch or jaw bite, like a player's unarmed form. The engine never
        -- plays it because the wound is applied here, not by a zombie bite.
        if landed or why == "god mode" then
            local voice = S.VOICE[rec.variant]
            if voice and voice.contact then
                S.ToClients("Bark", { x = sx, y = sy, z = tonumber(args.z) or target:getZ(), sound = voice.contact })
            end
        end
        D.hitNote("hit-" .. tostring(why or landed),
            string.format("%s %s hit %s at %.1f tiles: %s%s", tostring(rec.variant), tostring(args.id),
                tostring(args.pn), d, tostring(why or (landed and "landed" or "refused")),
                args.fallback and " [direct strike]" or ""))
    elseif command == "Debug" then
        -- Admin or single player only: summon a pack right now, no countdown.
        if not privileged(player) then return end
        D.debugSummon(player, args.pack)
    end
end

S.serverHandler = D.onCommand
if Events and Events.OnClientCommand then
    Events.OnClientCommand.Add(function(module, command, player, args)
        if module == S.MODULE then D.onCommand(player, command, args) end
    end)
end

-- Spawns a pack for `player` with a short countdown. Lua console in single
-- player: WTAGarou.Savage.Director.debugSummon(getPlayer(), {"Lupus","Hispo"})
function D.debugSummon(player, pack)
    local e
    for _, p in ipairs(D.players()) do
        if p.ref == player then
            e = D.begin({ members = { p }, cx = p.x, cy = p.y }, type(pack) == "table" and pack or nil)
        end
    end
    if e then e.spawnAt = now() + 5000 end
    return e
end

-- ---------------------------------------------------------------------------
-- Death: loot, registry cleanup
-- ---------------------------------------------------------------------------
-- Who gets the kill: the last attacker if it is a player, else the nearest
-- player within 12 tiles.
function D.killerName(zombie)
    local name
    pcall(function()
        local a = zombie:getAttackedBy()
        if a and instanceof(a, "IsoPlayer") then name = a:getUsername() end
    end)
    if name then return name end
    local zx, zy = zombie:getX(), zombie:getY()
    local best, bestD
    for _, p in ipairs(D.players()) do
        local d = math.sqrt((p.x - zx) ^ 2 + (p.y - zy) ^ 2)
        if d <= 12 and (not bestD or d < bestD) then best, bestD = p.id, d end
    end
    return best
end

-- Corpses of savages this server saw die. The client cannot read a corpse's
-- mod data in multiplayer, so it gets these positions (command "Corpse").
D.corpses = D.corpses or {}
local CORPSE_TILES = 1.6

function D.corpseNear(x, y, z)
    for i, c in ipairs(D.corpses) do
        if math.floor(c.z) == math.floor(z or 0)
            and math.sqrt((c.x - x) ^ 2 + (c.y - y) ^ 2) <= CORPSE_TILES then return c, i end
    end
    return nil
end

-- Next update (log only): Dec 3 test, plain zombies near a savage died without
-- the savage attacking them. Nothing in this mod hurts a zombie, so each such
-- death near a savage is logged with what the engine says killed it. Capped.
D.nearLogLeft = D.nearLogLeft or 30
function D.logDeathNearSavage(zombie)
    if D.nearLogLeft <= 0 then return end
    local zx, zy = zombie:getX(), zombie:getY()
    local nearest
    for key in pairs(S.Registry) do
        local z = D.findZombie(key)
        if z and z ~= zombie then
            local ok, dx, dy = pcall(function() return z:getX() - zx, z:getY() - zy end)
            if ok then
                local d = math.sqrt(dx * dx + dy * dy)
                if d <= 10 and (not nearest or d < nearest) then nearest = d end
            end
        end
    end
    if not nearest then return end
    D.nearLogLeft = D.nearLogLeft - 1
    local by = "nobody recorded"
    pcall(function()
        local a = zombie:getAttackedBy()
        if a then
            by = tostring(a:getObjectName()) .. (instanceof(a, "IsoPlayer") and (" " .. tostring(a:getUsername())) or "")
        end
    end)
    print(string.format("[WTAGarou][Savage] plain zombie died %.1f tiles from a savage; attackedBy=%s; burning=%s; crawler=%s",
        nearest, by, tostring(pcall(function() return zombie:isOnFire() end) and zombie:isOnFire()),
        tostring(pcall(function() return zombie:isCrawling() end) and zombie:isCrawling())))
end

function D.onDead(zombie)
    local key = S.Key(zombie)
    local rec = key ~= nil and S.Registry[key] or nil
    if not rec then
        pcall(D.logDeathNearSavage, zombie)
        -- A plain zombie: count it toward the killer's recent kills.
        D.addKill(D.killerName(zombie), 1)
        return
    end
    S.Registry[key] = nil
    D.lastHit[key], D.lastBark[key], D.lastGrowl[key] = nil, nil, nil
    stripCarried(zombie)
    -- Next update: died = true tells clients to keep the savage's look through
    -- its death animation instead of turning it back into a plain zombie.
    S.ToClients("Gone", { id = key, died = true })
    -- The last member of a pack is dead: nothing to remember.
    if rec.packId ~= nil then
        local others = false
        for _, r in pairs(S.Registry) do if r.packId == rec.packId then others = true; break end end
        if not others then D.packs[rec.packId], D.lastEngage[rec.packId] = nil, nil end
    end
    -- No loot, no inventory. The corpse is butchered instead; the body keeps
    -- the zombie's mod data, so it keeps the savage tag and the variant.
    local md = zombie:getModData()
    md.wtaSavage, md.wtaVariant, md.wtaButchered = true, rec.variant, false
    -- Tell clients where it died, so a Wolf or Near-Wolf corpse is drawn as a
    -- wolf instead of a zombie body. A client cannot read the corpse's mod data.
    S.ToClients("CorpseLook", { x = zombie:getX(), y = zombie:getY(), z = zombie:getZ(), variant = rec.variant, coat = rec.coat })
    if S.Opt("Butcherable") == false then return end
    local c = { x = zombie:getX(), y = zombie:getY(), z = zombie:getZ(), variant = rec.variant, h = S.WorldHours() }
    D.corpses[#D.corpses + 1] = c
    if #D.corpses > 60 then table.remove(D.corpses, 1) end
    S.ToClients("Corpse", { x = c.x, y = c.y, z = c.z, variant = c.variant })
    S.Log(string.format("%s died at %.0f,%.0f; the corpse can be butchered", tostring(rec.variant), c.x, c.y))
end

-- A killed animal also counts toward the killer's recent kills.
function D.onCharacterDead(character)
    local ok, animal = pcall(instanceof, character, "IsoAnimal")
    if ok and animal then D.addKill(D.killerName(character), 1) end
end

-- ---------------------------------------------------------------------------
-- Butchering (command "Butcher" from the timed action on the client)
-- ---------------------------------------------------------------------------
local function savageBodyAt(sq, x, y)
    if not sq then return nil end
    local found
    pcall(function()
        local list = sq:getStaticMovingObjects()
        for i = 0, list:size() - 1 do
            local o = list:get(i)
            if instanceof(o, "IsoDeadBody") and math.sqrt((o:getX() - x) ^ 2 + (o:getY() - y) ^ 2) <= CORPSE_TILES then
                found = o; return
            end
        end
    end)
    return found
end

-- Returns the corpse and its variant when it is a savage that has not been
-- butchered yet, else nil and a reason.
function D.findButcherable(x, y, z)
    local cell = getCell and getCell()
    local sq = cell and cell:getGridSquare(math.floor(x), math.floor(y), math.floor(z))
    local body = savageBodyAt(sq, x, y)
    if not body then return nil, "no corpse there" end
    local md = body:getModData()
    local known, idx = D.corpseNear(body:getX(), body:getY(), body:getZ())
    local variant = (md and md.wtaVariant) or (known and known.variant)
    local tagged = (md and md.wtaSavage == true) or known ~= nil
    if not tagged or not S.VARIANTS[variant] then return nil, "not a savage" end
    if md and md.wtaButchered == true then return nil, "already butchered" end
    local earTaken = (md and md.wtaEarTaken == true) or (known ~= nil and known.earTaken == true)
    local fangTaken = (md and md.wtaFangTaken == true) or (known ~= nil and known.fangTaken == true)
    return body, variant, sq, idx, earTaken, fangTaken
end

local function removeBody(body, sq)
    pcall(function() sq:removeCorpse(body, false) end)
    pcall(function() body:removeFromWorld() end)
    pcall(function() body:removeFromSquare() end)
end

-- Shared checks of Butcher and TakeEar: setting on, player alive and close,
-- a savage corpse that is still there, a sharp knife (Homid form only: the other forms have claws). Returns body, variant,
-- square, list index, earTaken, or nil.
local function harvestable(player, args, what)
    -- Next update: every silent exit now logs why. The Dec 13 hosted test ran
    -- the Take Ear and Butcher actions to the end and nothing reached the
    -- server log, so there was no way to tell which check said no.
    local who = player and tostring(player:getUsername()) or "nobody"
    S.Log(string.format("%s requested by %s at %s,%s", what, who, tostring(args and args.x), tostring(args and args.y)))
    if S.Opt("Butcherable") == false then S.Log(what .. " refused: butchering is off in the sandbox options"); return nil end
    -- Ghost mode (an admin who is invisible) may still harvest; only a dead player may not.
    local deadOk, dead = pcall(function() return player == nil or player:isDead() end)
    if deadOk and dead then S.Log(what .. " refused: the player is dead"); return nil end
    local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z) or 0
    if not (x and y) then S.Log(what .. " refused: no position in the request"); return nil end
    local far = math.sqrt((player:getX() - x) ^ 2 + (player:getY() - y) ^ 2)
    if far > 3.5 then S.Log(string.format("%s refused: %.1f tiles from the corpse", what, far)); return nil end
    local body, variant, sq, idx, earTaken, fangTaken = D.findButcherable(x, y, z)
    if not body then S.Log(what .. " refused: " .. tostring(variant)); return nil end
    if S.NeedsKnife(player) and not S.FindKnife(player:getInventory()) then
        S.Log(what .. " refused: no knife (form " .. tostring(S.FormOf(player)) .. ")")
        return nil
    end
    return body, variant, sq, idx, earTaken, x, y, z, fangTaken
end

local function give(player, drops)
    local inv = player:getInventory()
    local parts = {}
    for _, d in ipairs(drops) do
        parts[#parts + 1] = d.count .. " " .. d.item
        for _ = 1, d.count do
            local ok, item = pcall(function() return inv:AddItem(d.item) end)
            if ok and item and sendAddItemToContainer and isServer() then pcall(sendAddItemToContainer, inv, item) end
        end
    end
    return parts
end

local function itemExists(ft)
    local sm = getScriptManager and getScriptManager()
    return sm == nil or sm:FindItem(ft) ~= nil
end

function D.butcher(player, args)
    local body, variant, sq, idx, earTaken, x, y, z, fangTaken = harvestable(player, args, "butcher")
    if not body then return false end
    pcall(function() body:getModData().wtaButchered = true end)
    if idx then table.remove(D.corpses, idx) end
    -- The ear comes along only if it is still there (Next update: one per corpse).
    local drops = S.ButcherYield(variant, rnd, itemExists, earTaken, fangTaken)
    local parts = give(player, drops)
    removeBody(body, sq)
    S.ToClients("CorpseGone", { x = x, y = y, z = z })
    S.Log(string.format("%s butchered by %s%s%s: %s", tostring(variant), tostring(player:getUsername()),
        earTaken and " (ear already taken)" or "", fangTaken and " (fang already taken)" or "", table.concat(parts, ", ")))
    return true
end

-- Next update: "Take ear". Cuts the one ear off a savage corpse for the trophy and leaves
-- the body in place, still butcherable (meat and hide only after this). One
-- ear for each corpse, whatever the player does.
function D.takeEar(player, args)
    local body, variant, sq, idx, earTaken, x, y, z = harvestable(player, args or {}, "take ear")
    if not body then return false end
    if earTaken then S.Log("take ear refused: the ear is already gone"); return false end
    local ear = S.EarItem(variant)
    if not itemExists(ear) then S.Log("take ear refused: " .. ear .. " is not in this build"); return false end
    pcall(function() body:getModData().wtaEarTaken = true end)
    local c = idx and D.corpses[idx] or nil
    if c then c.earTaken = true end
    local parts = give(player, { { item = ear, count = 1 } })
    S.ToClients("EarTaken", { x = x, y = y, z = z })
    S.Log(string.format("%s ear taken by %s: %s", tostring(variant), tostring(player:getUsername()), table.concat(parts, ", ")))
    return true
end

-- Next update: "Take fang". Pulls the fang from a savage corpse and leaves the body in
-- place, still butcherable. One fang for each corpse, whatever the player does.
function D.takeFang(player, args)
    local body, variant, sq, idx, earTaken, x, y, z, fangTaken = harvestable(player, args or {}, "take fang")
    if not body then return false end
    if fangTaken then S.Log("take fang refused: the fang is already gone"); return false end
    local fang = S.FangItem(variant)
    if not itemExists(fang) then S.Log("take fang refused: " .. fang .. " is not in this build"); return false end
    pcall(function() body:getModData().wtaFangTaken = true end)
    local c = idx and D.corpses[idx] or nil
    if c then c.fangTaken = true end
    local parts = give(player, { { item = fang, count = S.FANGS_PER_CORPSE } })
    S.ToClients("FangTaken", { x = x, y = y, z = z })
    S.Log(string.format("%s fang taken by %s: %s", tostring(variant), tostring(player:getUsername()), table.concat(parts, ", ")))
    return true
end

-- Next update: a client reports a plain zombie biting a savage that client does
-- not own (a client cannot hurt a zombie owned elsewhere). The bite size is
-- ours, so the report carries only the savage's id. Capped per savage, so a
-- modified client cannot kill one with a flood of reports.
D.biteWindow = D.biteWindow or {}
function D.zombieBite(player, args)
    if not aliveOk(player) then return false end
    local key = args and tonumber(args.id)
    local rec = key ~= nil and S.Registry[key] or nil
    if not rec then return false end
    local t = now()
    local w = D.biteWindow[key]
    if not w or t - w.t > 1000 then w = { t = t, n = 0 }; D.biteWindow[key] = w end
    w.n = w.n + 1
    if w.n > S.ZOMBIE_BITES_PER_SECOND then return false end
    local sav = D.findZombie(key)
    if not (sav and S.Brain and S.Brain.hurtSavage) then return false end
    return S.Brain.hurtSavage(sav, nil, S.ZOMBIE_BITE_HP)
end

-- ---------------------------------------------------------------------------
-- Next update: the Knox virus turns a werewolf into a savage werewolf.
-- A Garou or cursed werewolf who dies of the Knox virus (the Wyrm Infection)
-- does not rise as a plain zombie. The engine reanimates the player's corpse
-- in Java, so Lua only notes where and in what form the werewolf died, then
-- watches that spot for the reanimated player and registers that zombie as a
-- savage with the same coat. Lore: the Wyrm's own plan, a Black Spiral Dancer.
-- Not tested in game (see docs/REGRESSION_CONTRACT.md).
-- ---------------------------------------------------------------------------
D.KNOX_FORMS = { Lupus = "Lupus", Hispo = "Hispo", Crinos = "Crinos" }
D.KNOX_BEAST_POOL = { "Crinos", "Hispo", "Lupus" }   -- Berserker, Near-Wolf, Wolf
D.KNOX_RADIUS = 4.0
D.KNOX_EXPIRE_HOURS = 120
-- A Knox-turned player's savage is kept (no distance cull, no wander-off
-- despawn) while its owner is dead and connected. It is released when the owner
-- plays a living character again, when the owner has been gone this long, or
-- at the hard cap below. Not tested in game.
D.KNOX_ABSENT_SECONDS = 120
D.KNOX_PERSIST_MAX_SECONDS = 1800

function D.knoxTurnEnabled() return S.Enabled() and S.Opt("KnoxTurn") ~= false end

-- Variant a dying werewolf turns into. A beast form worn at death is kept
-- (Berserker, Near-Wolf, Wolf). Homid and Glabro, or an unknown form, shift to
-- a random one of the three on death (December 20 request).
function D.knoxVariant(d, roll)
    d = d or {}
    local kept = D.KNOX_FORMS[d.form or ""]
    if kept then return kept end
    local pool = D.KNOX_BEAST_POOL
    local r = roll
    if r == nil then r = rnd() end
    local i = math.floor((tonumber(r) or 0) * #pool) + 1
    if i < 1 then i = 1 elseif i > #pool then i = #pool end
    return pool[i]
end

-- Name the savage's owner is known by (same ids as D.players()).
local function ownerIdOf(player)
    local n
    pcall(function() n = player:getUsername() end)
    if n and n ~= "" then return n end
    local num
    pcall(function() num = player:getPlayerNum() end)
    return "player" .. tostring(num or 0)
end

-- "alive" (a living character of that name is in the world), "dead" (a dead one
-- is still connected), or "absent".
function D.ownerState(owner)
    for _, e in ipairs(D.players()) do if e.id == owner then return "alive" end end
    local list
    if isServer() and getOnlinePlayers then
        pcall(function() list = getOnlinePlayers() end)
        if list then
            for i = 0, list:size() - 1 do
                local p = list:get(i)
                if p and ownerIdOf(p) == owner then return "dead" end
            end
        end
        return "absent"
    end
    for i = 0, (getNumActivePlayers and getNumActivePlayers() or 1) - 1 do
        local p = getSpecificPlayer(i)
        if p and ownerIdOf(p) == owner then return "dead" end
    end
    return "absent"
end

local function knoxList()
    local m = data()
    m.knoxTurns = m.knoxTurns or {}
    return m.knoxTurns
end

-- Remember a dying infected werewolf. Returns the entry or nil.
function D.noteKnoxDeath(player)
    if not D.knoxTurnEnabled() or not player then return nil end
    if not (instanceof and instanceof(player, "IsoPlayer")) then return nil end
    if not (WTAGarou.HasGarouTrait and WTAGarou.HasGarouTrait(player)) then return nil end
    local okBd, bd = pcall(function() return player:getBodyDamage() end)
    if not okBd or not bd or not WTAGarou.HasZombieInfection then return nil end
    local okInf, infected = pcall(WTAGarou.HasZombieInfection, player, bd)
    if not (okInf and infected) then return nil end
    local d = WTAGarou.GetData(player)
    local coat = WTAGarou.ValidWolfCoat and WTAGarou.ValidWolfCoat(d.wolfCoat) and d.wolfCoat or nil
    local entry = { x = player:getX(), y = player:getY(), z = player:getZ(),
        variant = D.knoxVariant(d), coat = coat or S.RollCoat(rnd), h = S.WorldHours(), owner = ownerIdOf(player) }
    local list = knoxList()
    list[#list + 1] = entry
    S.Log(string.format("a werewolf died of the Knox virus at %.0f,%.0f; waiting for the body to rise as a %s",
        entry.x, entry.y, entry.variant))
    return entry
end

local function reanimatedPlayer(zombie)
    local ok, res = pcall(function() return zombie:isReanimatedPlayer() end)
    if ok then return res == true, true end
    return false, false
end

-- Turn one reanimated zombie into a savage. Returns true when registered.
function D.knoxTurnZombie(zombie, entry)
    local md = zombie:getModData()
    if md.wtaSavage then return true end
    md.wtaKnoxTurn = true
    local info = { variant = entry.variant, coat = entry.coat, tx = entry.x, ty = entry.y, tz = entry.z,
                   targets = {}, hunt = true, persist = entry.owner ~= nil, owner = entry.owner }
    if D.register(zombie, info) then return true end
    D.queue[#D.queue + 1] = { zombie = zombie, info = info, born = now() }
    return true
end

-- Once a second: end the persistence of Knox-turned savages whose owner is back
-- in a living character, gone for good, or past the hard cap.
function D.persistTick()
    local t = now()
    for key, rec in pairs(S.Registry) do
        if rec.persist then
            rec.persistSince = rec.persistSince or t
            local state = D.ownerState(rec.owner)
            local why
            if state == "alive" then why = "its owner plays a living character again"
            elseif state == "absent" then
                rec.persistAbsentAt = rec.persistAbsentAt or t
                if t - rec.persistAbsentAt >= D.KNOX_ABSENT_SECONDS * 1000 then why = "its owner left" end
            else rec.persistAbsentAt = nil end
            if not why and t - rec.persistSince >= D.KNOX_PERSIST_MAX_SECONDS * 1000 then why = "the time cap passed" end
            if rec.persistState ~= state then
                rec.persistState = state
                S.Log(string.format("Knox savage %s: owner %s is %s", tostring(key), tostring(rec.owner), state))
            end
            if why then
                rec.persist = false
                S.Log(string.format("Knox savage %s is an ordinary savage again: %s", tostring(key), why))
                S.ToClients("Persist", { id = key, persist = false })
            end
        end
    end
end

local knoxWarned = false
function D.knoxTick()
    local list = knoxList()
    if #list == 0 then return end
    local nowH = S.WorldHours()
    local cell = getCell and getCell() or nil
    local zombies = cell and cell.getZombieList and cell:getZombieList() or nil
    for i = #list, 1, -1 do
        local e = list[i]
        local done = false
        if nowH - (e.h or 0) > D.KNOX_EXPIRE_HOURS or not D.knoxTurnEnabled() then
            done = true
        elseif zombies then
            for j = 0, zombies:size() - 1 do
                local z = zombies:get(j)
                if z and math.abs(z:getZ() - e.z) < 1 then
                    local dx, dy = z:getX() - e.x, z:getY() - e.y
                    if dx * dx + dy * dy <= D.KNOX_RADIUS * D.KNOX_RADIUS and not z:getModData().wtaSavage then
                        local isRe, known = reanimatedPlayer(z)
                        if not known and not knoxWarned then
                            knoxWarned = true
                            S.Log("IsoZombie:isReanimatedPlayer is unavailable; Knox turning is skipped")
                        end
                        if isRe and D.knoxTurnZombie(z, e) then
                            S.Log(string.format("the Knox virus turned a werewolf into a %s savage at %.0f,%.0f",
                                e.variant, z:getX(), z:getY()))
                            done = true
                            break
                        end
                    end
                end
            end
        end
        if done then table.remove(list, i) end
    end
end

function D.onKnoxDeath(character) pcall(D.noteKnoxDeath, character) end

function D.sendCorpses(player)
    for _, c in ipairs(D.corpses) do
        S.ToClient(player, "Corpse", { x = c.x, y = c.y, z = c.z, variant = c.variant, earTaken = c.earTaken, fangTaken = c.fangTaken })
    end
end

if Events then
    if Events.EveryHours then Events.EveryHours.Add(D.hourly) end
    if Events.OnTick then Events.OnTick.Add(D.tick) end
    if Events.OnZombieDead then Events.OnZombieDead.Add(D.onDead) end
    if Events.OnCharacterDeath then
        Events.OnCharacterDeath.Add(D.onCharacterDead)
        Events.OnCharacterDeath.Add(D.onKnoxDeath)
    end
end
