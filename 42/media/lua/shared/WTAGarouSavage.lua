--[[
    WTAGarou - Savage Werewolf: shared rules and data (feature/savage-werewolf)

    A Savage Werewolf is a werewolf that gave in to the beast completely. It
    does not shapeshift and has no Rage. It is a zombie-class actor (so it
    moves, fights and syncs like one) that WTAGarou re-skins as a wolf form.

    This file holds only the rules and the maths, so it can be tested without
    the game: settings, spawn chance, pack rolls, grouping, spawn spot scoring,
    health plan, butcher yields. The game-facing code is in:
        shared/WTAGarouSavageBrain.lua    behaviour of one savage (every side)
        server/WTAGarouSavageServer.lua   spawn director, registry, damage, butchering
        client/WTAGarouSavageClient.lua   howl, halo text, sounds, model swap

    Credit: the idea of an outfit-tagged zombie boss with its own animation
    nodes and hit relay follows JayLu's Boss Zombie (Steam Workshop 3802964456).
    No Boss Zombie file or text is copied. See docs/SAVAGE_WEREWOLF.md.

    Every number marked "placeholder" has not been tuned in game.
]]

WTAGarou = WTAGarou or {}
WTAGarou.Savage = WTAGarou.Savage or {}
local S = WTAGarou.Savage

S.MODULE = "WTAGarouSavage"   -- network module name (own channel, not "WTAGarou")

-- ---------------------------------------------------------------------------
-- Variants. Berserker = Crinos, Near-Wolf = Hispo, Wolf = Lupus.
--   weight   chance to be the pack leader (never zero)
--   scale    model scale, matching the player forms in WTAGarouDefinitions
--   hp       health as a multiple of a plain zombie (placeholder)
--   damage   health points a normal hit takes off a player part (placeholder)
--   reach    attack reach in tiles (placeholder)
--   knock    chance a hit knocks a player down (placeholder)
--   mode     "wolf" = quadruped model swap, "crinos" = upright Berserker
--   pace     movement animation speed scale (placeholder, see the methods doc)
--   atk      attack animation speed on a hit (WTASavageAtkPace in the attack nodes)
--   atkMiss  attack animation speed on a miss or interruption (WTASavageAtkMissPace)
--            Next update: Wolf and Near-Wolf attacks were too quick at the old fixed
--            1.15 / 1.05, so they now run below 1. Berserker keeps 1.15 / 1.05.
-- ---------------------------------------------------------------------------
S.ORDER = { "Lupus", "Hispo", "Crinos" }
S.VARIANTS = {
    Lupus  = { id = "Lupus",  label = "Wolf",       weight = 60, scale = 1.15, hp = 8,  damage = 12, reach = 1.5, knock = 0.10, mode = "wolf",   pace = 1.05, atk = 0.80, atkMiss = 0.75 },
    Hispo  = { id = "Hispo",  label = "Near-Wolf",  weight = 30, scale = 1.55, hp = 15, damage = 18, reach = 1.8, knock = 0.25, mode = "wolf",   pace = 1.00, atk = 0.75, atkMiss = 0.70 },
    Crinos = { id = "Crinos", label = "Berserker",  weight = 10, scale = 1.65, hp = 18, damage = 26, reach = 2.0, knock = 0.45, mode = "crinos", pace = 0.95, atk = 1.15, atkMiss = 1.05 },
}

-- Who joins the leader. Every weight is above zero, so any pack of any size
-- can in theory be made of any variant, including ten Berserkers.
S.FOLLOWERS = {
    Lupus  = { Lupus = 90, Hispo = 9,  Crinos = 1  },
    Hispo  = { Lupus = 80, Hispo = 18, Crinos = 2  },
    Crinos = { Lupus = 45, Hispo = 35, Crinos = 20 },
}

-- Voice cues and how far zombies hear them (matches WTAGarou.Voice).
-- sound  = the bark (heard by zombies, radius tiles)
-- growl  = the low growl that replaces the zombie moan while it hunts
-- attack = the bite sound (replaces the zombie bite)
-- hurt   = the sound when it is hit (replaces the zombie groan)
-- contact = the claw/jaw sound at the moment a swing lands on a player. Same
--          native events the player's unarmed forms use: Berserker claws
--          scratch, Near-Wolf and Wolf jaws bite.
S.VOICE = {
    Lupus  = { sound = "WTAGarou_WolfBark",   radius = 20, growl = "WTAGarou_WolfGrowl",
               attack = "WTAGarou_WolfAttack",  hurt = "WTAGarou_WolfBark", contact = "ZombieBite" },
    Hispo  = { sound = "WTAGarou_HispoBark",  radius = 30, growl = "WTAGarou_HispoGrowl",
               attack = "WTAGarou_HispoBark",   hurt = "WTAGarou_HispoBark", contact = "ZombieBite" },
    Crinos = { sound = "WTAGarou_CrinosRoar", radius = 45, growl = "WTAGarou_CrinosGrowl",
               attack = "WTAGarou_CrinosGrowl", hurt = "WTAGarou_CrinosGrowl", contact = "ZombieScratch" },
}
S.BARK_MIN_SECONDS, S.BARK_MAX_SECONDS = 7, 16
-- While it has something to fight it growls (no world sound, so it does not
-- pull zombies) every GROWL_MIN to GROWL_MAX seconds. This takes the place of
-- the zombie moan, which is switched off for savages.
S.GROWL_MIN_SECONDS, S.GROWL_MAX_SECONDS = 3, 7
S.GROWL_RADIUS = 25
-- The engine's own attack did not fire for this long while the savage stood
-- next to a player: it strikes anyway (see Brain.hunt).
S.FALLBACK_STRIKE_SECONDS = 3.5
-- Out of combat a savage howls now and then instead of barking.
S.IDLE_HOWL_MIN_SECONDS, S.IDLE_HOWL_MAX_SECONDS = 25, 70
S.IDLE_HOWL_SOUND, S.IDLE_HOWL_RADIUS = "WTAGarou_SavageHowl", 60
S.HOWL_SOUND = "WTAGarou_DistantHowl"
S.HOWL_TEXT = "A distant howl chills your spine."   -- used only when no direction is known
S.HOWL_TEXT_FORMAT = "A distant howl from the %s shivers your spine."

-- Compass name of a direction. Project Zomboid: +x is east, +y is south.
-- Eight points, each covering 45 degrees. Returns nil for no direction.
S.DIRECTIONS = { "east", "northeast", "north", "northwest", "west", "southwest", "south", "southeast" }
-- Angle of (dx, dy) in radians, 0..2pi, so that cos = dx and sin = dy.
-- Built on math.atan alone.
function S.Angle(dx, dy)
    dx, dy = tonumber(dx) or 0, tonumber(dy) or 0
    local a
    if dx == 0 then a = (dy >= 0) and math.pi / 2 or -math.pi / 2
    else
        a = math.atan(dy / dx)
        if dx < 0 then a = a + math.pi end
    end
    if a < 0 then a = a + math.pi * 2 end
    return a
end

function S.Cardinal(dx, dy)
    dx, dy = tonumber(dx) or 0, tonumber(dy) or 0
    if dx == 0 and dy == 0 then return nil end
    local deg = math.deg(S.Angle(dx, -dy))     -- 0 = east, counter-clockwise (north up)
    local i = math.floor((deg + 22.5) / 45) % 8
    return S.DIRECTIONS[i + 1]
end

function S.HowlText(dir)
    if not dir then return S.HOWL_TEXT end
    return string.format(S.HOWL_TEXT_FORMAT, dir)
end

-- Distances, in tiles.
S.GROUP_RADIUS   = 40    -- players this close share one spawn chance
S.ARRIVE_RADIUS  = 22    -- savage turns aggressive this close to the target spot
S.TARGET_RADIUS  = 24    -- ...or this close to a target player
S.TREE_RADIUS    = 12
S.TREE_FULL      = 40    -- this many trees counts as a full forest (placeholder)
S.SPAWN_BAND     = 8     -- spawn ring depth beyond the minimum distance
S.RELAX_TILES    = 6     -- last-try allowance below the minimum distance
S.PACK_SPREAD    = 5     -- pack members land within this many tiles
S.ENCOUNTER_RADIUS = 15  -- a savage this close to a player has met them: the pack remembers that player
S.NOTICE_RADIUS  = S.ENCOUNTER_RADIUS   -- while travelling, a player this close is a fight (zombies and animals never are)
S.HOWL_RADIUS    = 60    -- everyone this close to the target spot hears the howl
S.SPOT_JITTER    = 8     -- if the chosen spawn spot went bad, look this far around it,
S.SPOT_SECTOR_DEG = 15   -- ...and this many degrees either side of its direction,
S.SPOT_REACH     = 30    -- ...up to this many tiles farther out
S.PICK_RADIUS    = 30    -- hunting: looks for a target this far
S.PLAYER_BIAS    = 8     -- hunting: a player counts this many tiles closer than a zombie or animal at the same spot
S.NPC_BIAS       = 5     -- hunting: an NPC from another mod (a zombie underneath) counts this many tiles closer
S.ZOMBIE_AGGRO_TILES = 7     -- Next update: a plain zombie this close to a savage, with no player nearer, turns on it
S.ZOMBIE_BITE_TILES  = 0.9   -- a zombie this close (and facing it) lands a bite
S.ZOMBIE_BITE_MS     = 1600  -- one bite per zombie this often
S.ZOMBIE_BITE_HP     = 0.25  -- zombie health points a bite takes off (a Wolf has 8, so 32 bites)
S.ZOMBIE_BITES_PER_SECOND = 8 -- the server accepts at most this many reported bites a second for one savage
S.ZOMBIE_PROVOKE_MS  = 600   -- how often one zombie re-checks for a savage nearby
S.STICKY_TILES   = 3     -- hunting: the current target counts this many tiles closer, so it does not flip every swing
S.LOSE_RADIUS    = 45    -- a chased player this far away is still followed; farther is escape
S.LEAVE_RADIUS   = 60    -- before the spawn: everyone farther than this from the target spot cancels it
S.RALLY_TILES    = 8     -- a packmate that gets this close to the rally point stops converging
S.DESPAWN_MARGIN = 6     -- wander-despawn distance = min spawn distance + this (at least DESPAWN_MIN)
S.DESPAWN_MIN    = 58

-- Times, in seconds.
S.IDLE_SECONDS   = 20    -- hunting with nothing to fight this long -> wander off
S.RALLY_SECONDS  = 90    -- a packmate's fight call stays valid this long

-- Spawn chance. Six factors, each 0..1, are added up with these weights and
-- divided by the total, so "everything at its maximum" equals the Base chance
-- setting (default 2 percent) and no more. Moon and mist are separate terms
-- (the moon reading has no mist factor in it), so a bright moon in thick mist
-- adds up instead of cancelling. Placeholder numbers: change them here.
--   night   0 in full daylight (the Daylight setting), 1 at full night
--   moon    moonlight with sky access, without the mist factor
--   fog     mist
--   trees   forest around the player
--   spawn   1 when no savage came lately, the Recovery floor right after one
--   kills   recent zombie, animal and NPC kills (scaled by Kill influence)
S.WEIGHTS = { night = 40, moon = 15, fog = 10, trees = 10, spawn = 10, kills = 15 }
S.WEIGHT_ORDER = { "night", "moon", "fog", "trees", "spawn", "kills" }
S.KILL_FULL = 100        -- recent kills that give the full kill term
S.SCENT_BOOST = 1.5      -- chance multiplier while a pack that lost the trail is waiting to return

local function clamp(v, lo, hi)
    v = tonumber(v) or lo
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end
S.clamp = clamp

-- ---------------------------------------------------------------------------
-- Sandbox settings
-- ---------------------------------------------------------------------------
local DEFAULTS = {
    Enabled = true, BaseChance = 2.0, MaxPackSize = 2, PackFalloff = 35,
    CountdownSeconds = 60, MinSpawnDistance = 46, RecoveryHours = 24,
    RecoveryFloor = 10, DaylightChance = 5, HealthPercent = 100,
    DamagePercent = 100, LycanChance = 25, MemoryHours = 48, Butcherable = true, KnoxTurn = true,
    KillInfluence = 100, KillDecayPerHour = 2.0,
}
S.DEFAULTS = DEFAULTS

function S.Opt(name)
    local sv = SandboxVars and SandboxVars.WTAGarou
    local v = sv and sv["Savage" .. name]
    if v == nil then return DEFAULTS[name] end
    return v
end
local function num(name) return tonumber(S.Opt(name)) or DEFAULTS[name] end
function S.Enabled() return S.Opt("Enabled") ~= false end
function S.MaxPack() return math.floor(clamp(num("MaxPackSize"), 1, 10)) end
function S.Falloff() return clamp(num("PackFalloff"), 5, 49) / 100 end
function S.CountdownMs() return clamp(num("CountdownSeconds"), 10, 300) * 1000 end
function S.MinDistance() return clamp(num("MinSpawnDistance"), 36, 70) end
function S.HealthScale() return clamp(num("HealthPercent"), 10, 500) / 100 end
function S.DamageScale() return clamp(num("DamagePercent"), 10, 500) / 100 end
function S.LycanChance() return clamp(num("LycanChance"), 0, 100) / 100 end
function S.KillInfluence() return clamp(num("KillInfluence"), 0, 300) / 100 end
function S.KillDecayPerHour() return clamp(num("KillDecayPerHour"), 0, 100) end

-- ---------------------------------------------------------------------------
-- Moonlight, mist and trees -> spawn chance
-- ---------------------------------------------------------------------------

-- Moon reading WITHOUT the fog factor. Same pieces as
-- WTAGarou.MoonLightExposure (sky access, moon brightness, night strength,
-- cloud) minus (1 - fog). That function is left alone on purpose.
function S.MoonSansFog(player, cm)
    cm = cm or (getClimateManager and getClimateManager())
    if not (cm and WTAGarou.MoonBrightness and WTAGarou.MoonSkyAccess) then return 0 end
    local ok, v = pcall(function()
        local access = WTAGarou.MoonSkyAccess(player)
        if access == 0 then return 0 end
        local night = clamp(cm:getNightStrength(), 0, 1)
        local cloud = clamp(cm:getCloudIntensity(), 0, 1)
        return clamp(access * WTAGarou.MoonBrightness() * night * (1 - cloud), 0, 1)
    end)
    return ok and v or 0
end

function S.Fog(cm)
    cm = cm or (getClimateManager and getClimateManager())
    if not cm then return 0 end
    local ok, v = pcall(function() return clamp(cm:getFogIntensity(), 0, 1) end)
    return ok and v or 0
end

function S.Night(cm)
    cm = cm or (getClimateManager and getClimateManager())
    if not cm then return 0 end
    local ok, v = pcall(function() return clamp(cm:getNightStrength(), 0, 1) end)
    return ok and v or 0
end

-- 0..1 from a tree count.
function S.TreeNorm(count) return clamp((tonumber(count) or 0) / S.TREE_FULL, 0, 1) end

-- Share of the chance kept in daylight; 1 at full night.
function S.DayFactor(night, daylightPct)
    -- The daytime value of the day/night term (it is only one of six terms).
    local d = clamp(daylightPct, 0, 100) / 100
    return d + (1 - d) * clamp(night, 0, 1)
end

-- After a spawn the chance drops to `floorPct` percent and climbs back to
-- 100 percent in a straight line over `recoveryHours`.
function S.Recovery(hoursSince, recoveryHours, floorPct)
    if hoursSince == nil then return 1 end
    local f = clamp(floorPct, 0, 100) / 100
    local t = clamp(hoursSince / math.max(1, tonumber(recoveryHours) or 24), 0, 1)
    return f + (1 - f) * t
end

-- Recent kills. A player's count goes up by one per zombie killed and ticks
-- down by `perHour` for every in-game hour. Returns the new value.
function S.KillsNow(value, hoursPassed, perHour)
    return math.max(0, (tonumber(value) or 0) - math.max(tonumber(hoursPassed) or 0, 0) * (tonumber(perHour) or 0))
end

-- 0..1 from a (decayed) kill count.
function S.KillNorm(kills) return clamp((tonumber(kills) or 0) / S.KILL_FULL, 0, 1) end

-- Percent chance for one check. `c` holds the six factors (0..1): night, moon,
-- fog, trees, spawn, kills. The weighted sum is scaled so that all factors at
-- 1 give exactly `basePct`. Kill influence scales the kill weight (0 turns the
-- term off; the others are then scaled to fill the whole range).
--   scent   S.SCENT_BOOST while a returning pack is waiting, else 1
-- Never negative, never above 100.
function S.Score(c)
    local sum, total = 0, 0
    for _, k in ipairs(S.WEIGHT_ORDER) do
        local w = S.WEIGHTS[k]
        if k == "kills" then w = w * S.KillInfluence() end
        sum = sum + w * clamp(c and c[k] or 0, 0, 1)
        total = total + w
    end
    if total <= 0 then return 0 end
    return sum / total
end

function S.SpawnChance(basePct, c, scent)
    return clamp((tonumber(basePct) or 0) * S.Score(c) * math.max(tonumber(scent) or 1, 0), 0, 100)
end

-- Pack memory. `memoryHours` -1 means the pack is remembered for ever, 0 means
-- a pack is never remembered. (Sandbox integers cannot hold a negative zero.)
function S.MemoryHours() return clamp(num("MemoryHours"), -1, 100000) end
function S.MemoryExpired(rememberedAtHours, nowHours, memoryHours)
    memoryHours = tonumber(memoryHours) or 48
    if memoryHours < 0 then return false end
    if memoryHours == 0 then return true end
    return (tonumber(nowHours) or 0) - (tonumber(rememberedAtHours) or 0) >= memoryHours
end

-- True when every position is farther than `radius` from the target spot.
-- An empty list counts as left (nobody is there to hunt).
function S.GroupLeft(positions, tx, ty, radius)
    for _, p in ipairs(positions or {}) do
        local dx, dy = p.x - tx, p.y - ty
        if dx * dx + dy * dy <= radius * radius then return false end
    end
    return true
end

-- Distance from a savage to the nearest player beyond which a wandering
-- savage is despawned.
function S.DespawnDistance()
    return math.max(S.DESPAWN_MIN, S.MinDistance() + S.DESPAWN_MARGIN)
end

-- Wander heading for one pack. The same pack and episode give the same
-- direction on every machine, so packmates wander off together.
function S.WanderAngle(packId, episode)
    local n = (tonumber(packId) or 0) * 7 + (tonumber(episode) or 0) * 13 + 1
    return (n * 2.399963) % (math.pi * 2)
end

-- ---------------------------------------------------------------------------
-- Groups: players within GROUP_RADIUS of each other (chained) share a roll.
-- players = { {id=..., x=..., y=...}, ... }  ->  { {members=..., cx=, cy=}, ... }
-- ---------------------------------------------------------------------------
function S.Cluster(players, radius)
    radius = radius or S.GROUP_RADIUS
    local n, parent = #players, {}
    for i = 1, n do parent[i] = i end
    local function find(i)
        while parent[i] ~= i do parent[i] = parent[parent[i]]; i = parent[i] end
        return i
    end
    for i = 1, n do
        for j = i + 1, n do
            local a, b = players[i], players[j]
            local dx, dy = a.x - b.x, a.y - b.y
            if dx * dx + dy * dy <= radius * radius then
                parent[find(i)] = find(j)
            end
        end
    end
    local byRoot, order = {}, {}
    for i = 1, n do
        local r = find(i)
        if not byRoot[r] then byRoot[r] = { members = {}, cx = 0, cy = 0 }; order[#order + 1] = r end
        local g = byRoot[r]
        g.members[#g.members + 1] = players[i]
        g.cx = g.cx + players[i].x
        g.cy = g.cy + players[i].y
    end
    local groups = {}
    for _, r in ipairs(order) do
        local g = byRoot[r]
        g.cx, g.cy = g.cx / #g.members, g.cy / #g.members
        groups[#groups + 1] = g
    end
    return groups
end

-- ---------------------------------------------------------------------------
-- Pack rolls. rnd() returns [0,1).
-- ---------------------------------------------------------------------------

-- Size 1 is the most likely. Each extra member joins with probability
-- `falloff` (below 0.5), so the chance of size n is falloff^(n-1) shrinking
-- fast. Size 10 is possible only when maxPack is 10.
function S.RollPackSize(maxPack, falloff, rnd)
    maxPack = math.floor(clamp(maxPack, 1, 10))
    falloff = clamp(falloff, 0.05, 0.49)
    local size = 1
    while size < maxPack and rnd() < falloff do size = size + 1 end
    return size
end

local function weighted(weights, rnd)
    local total = 0
    for _, id in ipairs(S.ORDER) do total = total + math.max(weights[id] or 0, 0.0001) end
    local roll = rnd() * total
    for _, id in ipairs(S.ORDER) do
        roll = roll - math.max(weights[id] or 0, 0.0001)
        if roll < 0 then return id end
    end
    return S.ORDER[#S.ORDER]
end

function S.LeaderWeights()
    local w = {}
    for _, id in ipairs(S.ORDER) do w[id] = S.VARIANTS[id].weight end
    return w
end

-- Returns a list of variant ids, leader first.
function S.RollPack(size, rnd)
    local pack = { weighted(S.LeaderWeights(), rnd) }
    for _ = 2, size do pack[#pack + 1] = weighted(S.FOLLOWERS[pack[1]], rnd) end
    return pack
end

-- ---------------------------------------------------------------------------
-- Admin pack specs ("2 wolf hispo 1 berserker"). Used by the console, chat and
-- panel commands of game managers.
-- ---------------------------------------------------------------------------
S.ADMIN_MAX_PACK = 30    -- most savages one admin command may create

S.ALIASES = {
    lupus = "Lupus", wolf = "Lupus", wolves = "Lupus", w = "Lupus",
    hispo = "Hispo", nearwolf = "Hispo", ["near-wolf"] = "Hispo", near = "Hispo", nw = "Hispo",
    crinos = "Crinos", berserker = "Crinos", berserkers = "Crinos", berzerker = "Crinos", b = "Crinos",
}

-- Variant id for a typed word, or nil.
function S.ParseVariant(word)
    if word == nil then return nil end
    local w = string.lower(tostring(word))
    if S.ALIASES[w] then return S.ALIASES[w] end
    if w:sub(-1) == "s" and S.ALIASES[w:sub(1, -2)] then return S.ALIASES[w:sub(1, -2)] end   -- "hispos"
    return nil
end

-- Words to a pack. Returns ok, result:
--   ok == true,  result = { pack = { "Lupus", ... } }   exact kinds
--   ok == true,  result = { size = n }                  a random pack of n
--   ok == true,  result = {}                            nothing given: roll the usual way
--   ok == false, result = a plain error message
-- "3 hispo 2 crinos" = three Near-Wolves and two Berserkers; "lupus lupus hispo"
-- = two Wolves and a Near-Wolf; a lone number is a random pack of that size.
function S.ParsePackSpec(words)
    words = words or {}
    if #words == 0 then return true, {} end
    if #words == 1 and tonumber(words[1]) then
        local n = math.floor(tonumber(words[1]))
        if n < 1 then return false, "a pack needs at least 1 savage" end
        if n > S.ADMIN_MAX_PACK then return false, "most savages at once: " .. S.ADMIN_MAX_PACK end
        return true, { size = n }
    end
    local pack, i = {}, 1
    while i <= #words do
        local w = words[i]
        local n = tonumber(w)
        if n then
            n = math.floor(n)
            local id = S.ParseVariant(words[i + 1])
            if not id then return false, "a number must be followed by a kind (wolf, hispo, crinos): " .. tostring(w) end
            if n < 1 then return false, "counts start at 1: " .. tostring(w) end
            for _ = 1, n do pack[#pack + 1] = id end
            i = i + 2
        else
            local id = S.ParseVariant(w)
            if not id then return false, "not a savage kind: " .. tostring(w) .. " (wolf, hispo, crinos)" end
            pack[#pack + 1] = id
            i = i + 1
        end
        if #pack > S.ADMIN_MAX_PACK then return false, "most savages at once: " .. S.ADMIN_MAX_PACK end
    end
    return true, { pack = pack }
end

-- "2 Wolf, 1 Berserker" for messages.
function S.PackText(pack)
    local counts, order = {}, {}
    for _, id in ipairs(pack or {}) do
        if not counts[id] then counts[id] = 0; order[#order + 1] = id end
        counts[id] = counts[id] + 1
    end
    local out = {}
    for _, id in ipairs(order) do
        local v = S.VARIANTS[id]
        out[#out + 1] = counts[id] .. " " .. (v and v.label or id)
    end
    return table.concat(out, ", ")
end

-- Random coat key from the WolfCoats table (sorted so a seeded roll repeats).
function S.RollCoat(rnd)
    local keys = WTAGarou.WolfCoatKeys and WTAGarou.WolfCoatKeys() or { "default" }
    return keys[math.floor(rnd() * #keys) + 1] or "default"
end

-- ---------------------------------------------------------------------------
-- Health. A zombie's health value is capped near 32 by the network packet, so
-- up to HP_CAP is real health and the rest is a damage reduction (`extra`
-- divides the damage taken). Placeholder base: a plain zombie is about 2.
-- ---------------------------------------------------------------------------
S.ZOMBIE_HP = 2.0
S.PLAN_GUARD_MS = 6000 -- Next update: seconds after the health plan is set in which an unexplained big drop is undone
S.HP_CAP = 30.0
-- Next update: a hit from an NPC (Bandits and the like, which may hit softer than a
-- player on purpose) takes this many times the health the engine took off, by
-- form: smaller forms less, so a Wolf does not die four times faster. The Dec 13
-- hosted test logged 259 Bandits assault rifle hits at 0.4 health each on a 36
-- point Berserker. A player's hit is never scaled (a shotgun killed a Berserker in
-- one blast). Plain zombies do not fight savages, so only NPC attackers count.
-- 1.0 for a form turns it off.
S.NPC_DAMAGE_FACTOR = { Lupus = 2.0, Hispo = 2.0, Crinos = 4.0 }
S.HIT_WINDOW_MS = 400
-- Next update: a Garou or cursed form's flat melee bonus (0.15 Wolf, 0.75 Near-Wolf, 1.0 Berserker)
-- is tuned against a zombie with 2 health. Against a savage with 16 to 36 zombie-health points it
-- was a scratch (Dec 15 log: 0.15 a bite, 107 bites for one Wolf). The bonus counts this many times
-- when the victim is a savage. Firearms and weapon damage are untouched; 1.0 turns it off.
S.PLAYER_MELEE_VS_SAVAGE = 3.0
function S.PlayerMeleeVsSavage() return S.PLAYER_MELEE_VS_SAVAGE or 1.0 end
function S.NpcDamageFactor(variantId)
    return S.NPC_DAMAGE_FACTOR[variantId] or 1.0
end

function S.HealthPlan(variantId, healthScale)
    local v = S.VARIANTS[variantId] or S.VARIANTS.Lupus
    local total = S.ZOMBIE_HP * v.hp * clamp(healthScale or 1, 0.1, 5)
    local hp = math.min(total, S.HP_CAP)
    return hp, total / hp
end

-- Action states in which a downed savage must not make a direct strike.
S.NO_STRIKE_STATES = { onground = true, getup = true, falldown = true }

-- Blocked by a door, window or wall while hunting. The savage must be
-- farther than STUCK_MIN_TARGET from its target and have moved less than
-- STUCK_MOVE_TILES for STUCK_SECONDS before Brain.unstick acts, so a player
-- who gets behind a closed door still has that long to get away. After the
-- first attempt it retries every STUCK_RETRY_SECONDS.
S.STUCK_SECONDS       = 6     -- Next update: was 15
S.STUCK_RETRY_SECONDS = 4
S.STUCK_MOVE_TILES    = 0.75
S.STUCK_MIN_TARGET    = 2.5
S.STUCK_DOOR_REACH    = 2.2    -- only touch a door or window this close
S.HIT_SLACK           = 1.2    -- December 20: the server accepts a reported hit up to reach + this (was + 3, and Berserker hits landed at 3 to 5 tiles in old logs)
S.THUMP_REACH         = 1.7    -- December 20: bashing needs the savage next to the door; farther than this it swings at thin air
S.STUCK_WINDOW_BONUS  = 1.0    -- a window counts this many tiles closer than a door
-- Next update: a savage whose target is on the other side of a wall (one
-- outside, one inside) does not wait to be stuck. It heads for the nearest
-- window (or door) within ENTRY_RADIUS tiles and breaks or climbs it.
S.ENTRY_RADIUS         = 7     -- 0 turns it off
S.ENTRY_MAX_TARGET     = 25    -- only while the target is this close
S.ENTRY_WINDOW_BONUS   = 3     -- a window counts this many tiles closer than a door
S.ENTRY_RECHECK_SECONDS = 2
S.DETOUR_TILES        = 5      -- nothing to open: walk this far to the side first
S.DETOUR_SECONDS      = 5
-- Action states in which standing still is not being stuck.
S.STUCK_IGNORE_STATES = { attack = true, thump = true, climbwindow = true, climbfence = true,
    onground = true, getup = true, falldown = true, hitreaction = true, staggerback = true,
    bumped = true, climbrope = true }

-- Scattered silver. A savage that steps on a tile takes a burst of damage,
-- keeps burning while it stands there, and limps for several minutes. All
-- fractions are of the savage's planned health (S.HealthPlan), and silver
-- ignores the damage reduction. Scattered silver never kills outright: it
-- stops at SCATTER_FLOOR of planned health, so the last blow is the player's.
S.SCATTER_HIT_FRACTION  = 0.14   -- on first contact with a tile
S.SCATTER_TICK_FRACTION = 0.05   -- per second while it stays on silver (at most once a second)
S.SCATTER_FLOOR         = 0.05
S.PLANK_SECONDS         = 3      -- a savage with hands takes one plank off a barricade this often
S.SCATTER_LIMP_SECONDS  = 240    -- a fresh step restarts the clock
S.SCATTER_LIMP_PACE     = 0.5    -- multiplies the variant's pace while limping

-- Damage actually kept after the reduction. Silver cuts the reduction.
S.SILVER_FACTOR = 3.0
function S.DamageKept(lost, extra, silver)
    extra = math.max(tonumber(extra) or 1, 1)
    if silver then extra = math.max(1, extra / S.SILVER_FACTOR) end
    return (tonumber(lost) or 0) / extra
end

-- ---------------------------------------------------------------------------
-- Spawn spot scoring. Higher is better. A candidate must be loaded, free and
-- at least `minDist` from every player. A spot no player has line of sight
-- to is preferred, then cover (trees), then outdoors.
-- ---------------------------------------------------------------------------
function S.ScoreSpot(c)
    if not c.loaded or not c.free then return nil end
    if c.nearestPlayer < c.minDist then return nil end
    local score = 0
    if c.hidden then score = score + 6 end
    score = score + math.min(c.trees or 0, 8) * 0.5
    if c.indoors then score = score - 4 end
    -- Staying near the minimum is good: the savage must arrive in reasonable time.
    score = score - math.max(c.nearestPlayer - c.minDist, 0) * 0.05
    return score
end

-- Position of pack member i (1-based) around a spawn point.
function S.PackOffset(i, rnd)
    if i == 1 then return 0, 0 end
    local a = rnd() * math.pi * 2
    local r = 1.5 + rnd() * (S.PACK_SPREAD - 1.5)
    return math.floor(math.cos(a) * r + 0.5), math.floor(math.sin(a) * r + 0.5)
end

-- ---------------------------------------------------------------------------
-- Butchering. A savage has no inventory, no clothes and no silver on it. The
-- corpse is butchered with a knife for what an animal gives: meat, a hide,
-- an ear and a fang for trophies (Lupus/Hispo/Crinos Ear and Fang, by form). Bigger forms give more. Counts are { min, max }.
-- Hide is the vanilla crude leather (the item a butchered animal gives), so it
-- tans like any other hide.
-- ---------------------------------------------------------------------------
S.BUTCHER = {
    Lupus  = { seconds = 8,  yields = { { "WTAGarou.WerewolfMeat", 2, 3 }, { "Base.Leather_Crude_Small", 1, 2 } } },
    Hispo  = { seconds = 14, yields = { { "WTAGarou.WerewolfMeat", 4, 6 }, { "Base.Leather_Crude_Large", 1, 1 } } },
    Crinos = { seconds = 20, yields = { { "WTAGarou.WerewolfMeat", 6, 9 }, { "Base.Leather_Crude_Large", 1, 2 } } },
}

-- Next update: the ear is a trophy, one per corpse, named for the form. It can be
-- cut off on its own ("Take ear") or comes with the butchering when it is
-- still there. Once it is gone, butchering gives meat and hide only.
S.EARS = { Lupus = "WTAGarou.LupusEar", Hispo = "WTAGarou.HispoEar", Crinos = "WTAGarou.CrinosEar" }
S.EAR_NAMES = { Lupus = "Lupus Ear", Hispo = "Hispo Ear", Crinos = "Crinos Ear" }
S.TAKE_EAR_SECONDS = 4

function S.EarItem(variantId) return S.EARS[variantId] or S.EARS.Lupus end

-- Next update: a fang, a second trophy. A corpse has one fang (S.FANGS_PER_CORPSE), like the one ear, named for the form.
-- They can be pulled on their own ("Take fang") or come with the butchering when still there.
-- Once taken, butchering gives meat, hide and the ear only. Fangs are the material for the
-- Fang Earrings and the Trophy Necklace (the necklace also holds ears).
S.FANGS = { Lupus = "WTAGarou.LupusFang", Hispo = "WTAGarou.HispoFang", Crinos = "WTAGarou.CrinosFang" }
S.FANG_NAMES = { Lupus = "Lupus Fang", Hispo = "Hispo Fang", Crinos = "Crinos Fang" }
S.TAKE_FANG_SECONDS = 5
S.FANGS_PER_CORPSE = 1

function S.FangItem(variantId) return S.FANGS[variantId] or S.FANGS.Lupus end

-- Knife tags that allow butchering (ItemTag names, lower case, no namespace).
S.KNIFE_TAGS = { butcheranimal = true, sharpknife = true, butcherknife = true }

-- Returns a list of { item=, count= }. `exists(fullType)` can drop an item that
-- is not in this build.
-- `earTaken` true: the ear was already cut off, so there is none to give.
-- `fangTaken` true (Next update): the same for the fang.
function S.ButcherYield(variantId, rnd, exists, earTaken, fangTaken)
    local def = S.BUTCHER[variantId] or S.BUTCHER.Lupus
    local out = {}
    for _, e in ipairs(def.yields) do
        if not exists or exists(e[1]) then
            out[#out + 1] = { item = e[1], count = e[2] + math.floor(rnd() * (e[3] - e[2] + 1)) }
        end
    end
    local ear = S.EarItem(variantId)
    if not earTaken and (not exists or exists(ear)) then out[#out + 1] = { item = ear, count = 1 } end
    local fang = S.FangItem(variantId)
    if not fangTaken and (not exists or exists(fang)) then out[#out + 1] = { item = fang, count = S.FANGS_PER_CORPSE } end
    return out
end

local function tagName(t)
    local str = tostring(t or "")
    str = str:match("^[^:]*:(.*)$") or str
    return str:lower()
end

-- Next update: a knife is only needed in the Homid form (and for a player who is not a Garou). Every
-- other form has claws and teeth, so Take Ear and Butcher work bare-pawed in Glabro, Crinos, Hispo
-- and Lupus. With a knife in the pack nothing changes.
S.KNIFE_FREE_FORMS = { Glabro = true, Crinos = true, Hispo = true, Lupus = true }

function S.FormOf(player)
    local form
    pcall(function()
        local md = player and player:getModData()
        form = md and md.WTAGarou and md.WTAGarou.form or nil
    end)
    return form
end

function S.NeedsKnife(player)
    return not S.KNIFE_FREE_FORMS[S.FormOf(player)]
end

function S.IsKnife(item)
    if not (item and item.getTags) then return false end
    local found = false
    pcall(function()
        local tags = item:getTags()
        if not tags then return end
        local it = tags.iterator and tags:iterator() or nil
        while it and it:hasNext() do
            if S.KNIFE_TAGS[tagName(it:next())] then found = true; return end
        end
        if type(tags) == "table" then
            for _, t in ipairs(tags) do if S.KNIFE_TAGS[tagName(t)] then found = true; return end end
        end
    end)
    return found
end

-- First knife in a container, looking inside bags too.
function S.FindKnife(container, depth)
    depth = depth or 0
    if not container or depth > 3 then return nil end
    local found
    pcall(function()
        local items = container:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if S.IsKnife(it) then found = it; return end
        end
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            local ok, isBag = pcall(function() return it:IsInventoryContainer() end)
            if ok and isBag then
                local inner = S.FindKnife(it:getInventory(), depth + 1)
                if inner then found = inner; return end
            end
        end
    end)
    return found
end

-- ---------------------------------------------------------------------------
-- Small helpers shared by server, client and brain.
-- ---------------------------------------------------------------------------
function S.Log(text) print("[WTAGarou][Savage] " .. tostring(text)) end

function S.NowMs()
    if getTimestampMs then return getTimestampMs() end
    return (getTimestamp and getTimestamp() or 0) * 1000
end

function S.WorldHours()
    local ok, h = pcall(function() return getGameTime():getWorldAgeHours() end)
    return ok and tonumber(h) or 0
end

-- Registry mirror: onlineID -> { variant, coat, tx, ty, tz, targets, hunt, packId,
-- rx, ry, rpn, rallyAt }.
-- The server owns it; clients keep a copy fed by "Sync" and "Hunt" commands.
S.Registry = S.Registry or {}

-- Registry key of a zombie. Multiplayer uses the online id (plain data that
-- can cross the network); single player has no ids, so the object is the key.
function S.Key(zombie)
    if not zombie then return nil end
    if isServer() or isClient() then
        local ok, id = pcall(function() return zombie:getOnlineID() end)
        if ok and type(id) == "number" and id >= 0 then return id end
        return nil
    end
    return zombie
end

-- Network helpers. SP has no network, so commands are handed over directly.
S.serverHandler, S.clientHandler = S.serverHandler, S.clientHandler

function S.ToServer(player, command, args)
    args = args or {}
    if isClient() then
        sendClientCommand(player, S.MODULE, command, args)
    elseif S.serverHandler then
        S.serverHandler(player, command, args)
    end
end

function S.ToClients(command, args)
    args = args or {}
    if isServer() then
        sendServerCommand(S.MODULE, command, args)
    elseif not isClient() and S.clientHandler then
        S.clientHandler(command, args)
    end
end

function S.ToClient(player, command, args)
    args = args or {}
    if isServer() then
        sendServerCommand(player, S.MODULE, command, args)
    elseif not isClient() and S.clientHandler then
        S.clientHandler(command, args)
    end
end

