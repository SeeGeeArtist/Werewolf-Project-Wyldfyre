--[[
    WTAGarou - Savage Werewolf: behaviour of one savage (feature/savage-werewolf)

    Runs on every side that simulates the zombie: the dedicated server, the
    client that owns the zombie, or single player. A client that does not own
    it (remote zombie) skips everything here.

    Phases
      travel   Ignores zombies and animals. Walks to the target spot frozen
               when the howl started. A player that comes within
               NOTICE_RADIUS on the way is a fight, so travel ends there.
               Howls now and then.
      hunt     Starts when it gets near the target spot, near one of the
               target players, or on noticing any player. The first side to
               see that reports "Hunt" to the server, which tells everyone,
               so a change of owner never sends it back to travelling.
               Attacks the nearest living or undead thing, the nearest, with players favoured (8 tiles closer; mod NPCs 5).
               When one packmate starts a fight it reports "Engage"; the rest
               of the pack converge on that spot and join in.
      wander   Hunting with nothing to fight for IDLE_SECONDS: walks off in a
               pack-shared random direction looking for a fight. A fight
               ends the wander. If it gets farther than DespawnDistance from
               every player, it reports "Despawn" and the server removes the
               whole pack and remembers who was alive for the next summon.

    Out of combat it howls at random; in combat it barks.

    Attacks use the engine's own zombie attack state (so the animation and
    lunge work). The animation node sets WTASavageHit at the contact frame;
    that is where damage is applied. A player hit goes to the server, which
    applies the wound. Zombies and animals are hurt directly by the owner.

    Not tested in game. Credit for the method (outfit-tagged zombie, custom
    animation nodes, hit variable, server-side wound relay): JayLu, Boss Zombie.
]]

require "WTAGarouSavage"

local S = WTAGarou.Savage
S.Brain = S.Brain or {}
local B = S.Brain

B.WALK_TYPE = "WTASavageRun"
B.SEEN = B.SEEN or setmetatable({}, { __mode = "k" })
B.LAST = B.LAST or setmetatable({}, { __mode = "k" })
-- Next update: every savage this side has seen, owned here or not. A value of
-- `true` means an ordinary savage; a function(attacker, victim, hp) means
-- something else (a Werewolf Slayer) that takes zombie bites its own way.
B.KNOWN = B.KNOWN or setmetatable({}, { __mode = "k" })

local function pc(f, ...) return pcall(f, ...) end

local function canControl(z)
    if isClient() then
        local ok, remote = pcall(function() return z:isRemoteZombie() end)
        if ok and remote then return false end
    end
    return true
end

local function dist2(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end

-- All players this side knows about.
function B.players()
    local out = {}
    if (isClient() or isServer()) and getOnlinePlayers then
        local list = getOnlinePlayers()
        for i = 0, list:size() - 1 do out[#out + 1] = list:get(i) end
    else
        for i = 0, (getNumActivePlayers and getNumActivePlayers() or 1) - 1 do
            local p = getSpecificPlayer(i)
            if p then out[#out + 1] = p end
        end
    end
    return out
end

-- Zombies and animals have no isGhostMode (only players do). Calling a method
-- that does not exist is an error even inside pcall, and the game writes a
-- full stack dump to the console for each one, which froze the game when this
-- ran for every zombie in the cell. So look the method up first and call it
-- only if it is there.
local function hasMethod(c, name)
    local ok, f = pcall(function() return c[name] end)
    return ok and f ~= nil
end

local function alive(c)
    if not c then return false end
    if hasMethod(c, "isDead") then
        local ok, dead = pcall(function() return c:isDead() end)
        if ok and dead then return false end
    end
    if hasMethod(c, "isGhostMode") then
        local g, ghost = pcall(function() return c:isGhostMode() end)
        if g and ghost then return false end
    end
    return true
end

-- Pure: has the savage arrived? `watched` = positions of the target players.
function B.arrived(zx, zy, rec, watched)
    if rec.tx and dist2(zx, zy, rec.tx, rec.ty) <= S.ARRIVE_RADIUS then return true, "spot" end
    for _, p in ipairs(watched or {}) do
        if dist2(zx, zy, p.x, p.y) <= S.TARGET_RADIUS then return true, "player" end
    end
    return false
end

local function targetPositions(rec)
    local out = {}
    for _, t in ipairs(rec.targets or {}) do
        for _, p in ipairs(B.players()) do
            local match = false
            if type(t) == "number" then
                local ok, id = pcall(function() return p:getOnlineID() end)
                match = ok and id == t
            else
                local ok, n = pcall(function() return p:getUsername() end)
                match = ok and n == t
            end
            if match and alive(p) then out[#out + 1] = { x = p:getX(), y = p:getY() } end
        end
    end
    return out
end

local function anySender()
    return getPlayer and getPlayer() or nil
end

-- ---------------------------------------------------------------------------
-- Identity: variables the animation nodes and the engine look at
-- ---------------------------------------------------------------------------
-- Movement animation speed. The nodes read the number from the variable
-- WTASavagePace (a variable name in m_SpeedScale, the way A-Life does it), so
-- each form can be tuned in S.VARIANTS without touching the XML. Set before
-- bWTASavage, so a node never sees the flag without the number.
function B.setPace(z, variant)
    local v = S.VARIANTS[variant]
    local pace = v and v.pace or 1.0
    -- Limping after scattered silver: slower movement and animation.
    local md = z.getModData and z:getModData() or nil
    if md and md.sLimpUntil and S.NowMs() < md.sLimpUntil then pace = pace * S.SCATTER_LIMP_PACE end
    pc(function() z:setVariable("WTASavagePace", tostring(pace)) end)
    -- Attack animation speed per form (the attack nodes read these two names).
    pc(function() z:setVariable("WTASavageAtkPace", tostring(v and v.atk or 1.15)) end)
    pc(function() z:setVariable("WTASavageAtkMissPace", tostring(v and v.atkMiss or 1.05)) end)
    pc(function() z:setVariable("bWTASavage", true) end)
    B.markJava(z, variant)
end

-- Tells the Java side this zombie is a savage: it will not turn toward sounds
-- (the zombie "turn alerted" state froze it in a slow in-place spin and kept
-- it from attacking), its zombie moans, bites and groans are replaced with the
-- form's own growl, bite and bark. Once per zombie and variant; nothing
-- happens when the Java mod is not loaded.
B.MARKED = B.MARKED or setmetatable({}, { __mode = "k" })
function B.markJava(z, variant)
    if B.MARKED[z] == variant then return end
    local J = WTAGarouJava
    local voice = S.VOICE[variant]
    if not (J and J.markSavage and voice) then return end
    local ok = pcall(J.markSavage, z, voice.growl or "", voice.attack or "", voice.hurt or "")
    if ok then B.MARKED[z] = variant end
    -- Next update: file this savage's sounds under its variant (log-only sound audit).
    if ok and J.setAuditForm then pcall(J.setAuditForm, z, "Savage:" .. tostring(variant)) end
end

function B.unmarkJava(z)
    B.MARKED[z] = nil
    local J = WTAGarouJava
    if J and J.clearSavage then pcall(J.clearSavage, z) end
end

function B.keepIdentity(z, md, variant)
    B.setPace(z, variant)
    if not md.sInit then
        md.sInit = true
        pc(function() z:doSprinter() end)
        pc(function() z:setNoTeeth(true) end)
    end
    pc(function() if z:getWalkType() ~= B.WALK_TYPE then z:setWalkType(B.WALK_TYPE) end end)
    -- Never crawls, never lies down.
    pc(function() if z:isKnockedDown() then z:setKnockedDown(false) end end)
    pc(function() if z:isFakeDead() then z:setFakeDead(false) end end)
    pc(function() if z:isCrawling() then z:setCrawler(false); z:setCanWalk(true) end end)
end

-- Real health holds up to HP_CAP; the rest is a damage reduction.
function B.healthGuard(z, md, rec)
    local hp = z:getHealth()
    if not md.sExtra then
        local plan, extra = S.HealthPlan(rec.variant, S.HealthScale())
        md.sExtra = extra
        if not md.sPlanned then
            pc(function() z:setHealth(plan) end); md.sPlanned = true; hp = plan
            md.sPlanAt = S.NowMs()
            -- Next update: the BossZombie mod resets any zombie it takes for a boss to 2.0 health
            -- the first time it updates it (the Dec 16 playtest: "clamped inflated saved HP 30.0 -> 2.00"
            -- one frame before a Berserker died to two punches). These keys tell it this is not a new boss.
            md.bossHpChecked = true
            md.bossZombie = nil
        end
    end
    local last = md.sHp
    -- Next update: a big drop in the first seconds with no hit behind it is another mod
    -- resetting the health (see above). Put the planned health back and log it once.
    if last and hp > 0 and hp < last and md.sPlanAt and S.NowMs() - md.sPlanAt < S.PLAN_GUARD_MS
        and (last - hp) >= last * 0.5
        and not (md.sLastWeapon and S.NowMs() - (md.sLastWeaponAt or 0) < 1500) then
        pc(function() z:setHealth(last) end)
        if not md.sRestoredLogged then
            md.sRestoredLogged = true
            S.Log(string.format("%s %s: health fell from %.2f to %.2f with no hit in the first %d s; restored (another mod reset it)",
                tostring(rec.variant), tostring(S.Key(z)), last, hp, math.floor(S.PLAN_GUARD_MS / 1000)))
        end
        hp = last
    end
    local lost = last and hp < last and (last - hp) or nil
    -- Next update: a hit by an NPC counts S.NpcDamageFactor(variant) times. The
    -- hit event (B.onWeaponHit) marks it; the next health drop within the window
    -- is that hit's and is scaled once. Player hits are never marked.
    local scaled = lost
    local npcHit = false
    local npcFactor = S.NpcDamageFactor(rec.variant)
    if lost and md.sNpcAt then
        if npcFactor > 1 and S.NowMs() - md.sNpcAt <= S.HIT_WINDOW_MS and lost > 0.004 then
            scaled = lost * npcFactor
            npcHit = true
        end
        md.sNpcAt = nil
    end
    if lost and (md.sExtra > 1 or npcHit) then
        local kept = S.DamageKept(scaled, md.sExtra, false)
        local fixed = math.max(last - kept, 0)
        if hp > 0 and fixed ~= hp then
            -- Below the engine's own result only for an NPC hit; a reduction can only refund.
            if fixed > hp or npcHit then pc(function() z:setHealth(fixed) end); hp = fixed end
        end
    end
    -- 0.5.9: skip float dust (a playtest log had 14 zero lines in 14 frames).
    if lost and lost > 0.004 then B.logDamage(z, rec, md, lost, last - hp, hp) end
    md.sHp = hp
end

-- Test log: what the savage lost to each hit and how much health it has left,
-- so a fight can be checked afterwards. One line per hit, at most 80 a savage.
-- `lost` is what the engine took off, `kept` what stayed after the damage
-- reduction. The weapon is the last one reported by onWeaponHit.
function B.logDamage(z, rec, md, lost, kept, hp)
    md.sLogged = (md.sLogged or 0) + 1
    if md.sLogged > 80 then return end
    local weapon = md.sLastWeapon and S.NowMs() - (md.sLastWeaponAt or 0) < 1500 and md.sLastWeapon or "unknown"
    local plan, extra = S.HealthPlan(rec.variant, S.HealthScale())
    S.Log(string.format("%s %s took %.2f from %s (%.2f kept, reduction x%.2f); health %.1f of %.1f (zombie health points)",
        tostring(rec.variant), tostring(S.Key(z)), lost, weapon, kept, md.sExtra or 1, hp * (md.sExtra or 1), plan * extra))
end

-- ---------------------------------------------------------------------------
-- Travel, hunt, wander
-- ---------------------------------------------------------------------------
local function markHunt(z, rec, key, why)
    rec.hunt = true
    S.ToServer(anySender(), "Hunt", { id = key })
    S.Log(string.format("%s %s: hunting (%s)", tostring(rec.variant), tostring(key), why))
end

local function pathTo(z, x, y, zz)
    pc(function()
        if z.pathToLocationF then z:pathToLocationF(x, y, zz or 0)
        else z:pathToLocation(math.floor(x), math.floor(y), math.floor(zz or 0)) end
    end)
end

local function nearestPlayer(x, y)
    local best, bestD
    for _, p in ipairs(B.players()) do
        if alive(p) then
            local d = dist2(x, y, p:getX(), p:getY())
            if not bestD or d < bestD then best, bestD = p, d end
        end
    end
    return best, bestD
end

local function isPlayer(o)
    local ok, r = pcall(instanceof, o, "IsoPlayer")
    return ok and r == true
end

local function nameOf(p)
    local ok, n = pcall(function() return p:getUsername() end)
    return ok and n or nil
end

-- Nearest living or undead thing within `range`. Players come first.
-- `prefer` (a username) is treated as 5 tiles closer, so a pack leans toward
-- the player a packmate is already fighting.
-- Is this zombie really another mod's person? Project A-Life NPCs and Bandits
-- are zombies underneath; each stamps its own marker. They are fought like
-- players, only a little less eagerly (S.NPC_BIAS tiles closer, not
-- S.PLAYER_BIAS). Anything unknown counts as a plain zombie.
function B.isPerson(o)
    local yes = false
    pcall(function()
        local relay = ProjectALife and ProjectALife.NPCHitRelay
        if relay and relay.identity and relay.identity(o) ~= nil then yes = true; return end
        local md = o:getModData()
        if md and md.brainId ~= nil then yes = true end
    end)
    return yes
end

-- A zombie or an animal is only a target while it is on the savage's floor and
-- on the savage's side of the wall (inside or outside). December 20 console:
-- savages stood "blocked" for minutes next to targets they could not reach, and
-- one went in and out of a window after a zombie that kept changing sides.
-- Players are not filtered here: the entry logic (seekEntry) handles them.
function B.sameSpace(z, o)
    if not (hasMethod(z, "getCurrentSquare") and hasMethod(o, "getCurrentSquare")) then return true end
    local ok, same = pcall(function()
        if math.floor(z:getZ()) ~= math.floor(o:getZ()) then return false end
        local a, b = z:getCurrentSquare(), o:getCurrentSquare()
        if not a or not b then return true end
        return a:isOutside() == b:isOutside()
    end)
    if not ok then return true end
    return same
end

function B.pickTarget(z, range, prefer, current)
    local zx, zy = z:getX(), z:getY()
    local best, bestD, bestScore
    local function consider(o, d, bias)
        local score = d - bias - ((current ~= nil and o == current) and S.STICKY_TILES or 0)
        if not bestScore or score < bestScore then best, bestD, bestScore = o, d, score end
    end
    -- Once aggressive, a savage fights the nearest living thing: players,
    -- zombies and animals alike. A player counts PLAYER_BIAS tiles closer than
    -- they are, so a player nearly as close as a zombie still draws it, but a
    -- zombie at its feet is not ignored for a player far off.
    for _, p in ipairs(B.players()) do
        if alive(p) then
            local d = dist2(zx, zy, p:getX(), p:getY())
            if d <= range then
                consider(p, d, S.PLAYER_BIAS + ((prefer and nameOf(p) == prefer) and 5 or 0))
            end
        end
    end
    local cell = getCell and getCell()
    if not cell then return best, bestD end
    pc(function()
        local list = cell:getZombieList()
        for i = 0, list:size() - 1 do
            local o = list:get(i)
            if o ~= z and not S.Registry[S.Key(o)] and alive(o) and B.sameSpace(z, o) then
                local d = dist2(zx, zy, o:getX(), o:getY())
                if d <= range then consider(o, d, B.isPerson(o) and S.NPC_BIAS or 0) end
            end
        end
    end)
    pc(function()
        local list = cell.getAnimals and cell:getAnimals()
        if not list then return end
        for i = 0, list:size() - 1 do
            local o = list:get(i)
            if alive(o) and B.sameSpace(z, o) then
                local d = dist2(zx, zy, o:getX(), o:getY())
                if d <= range then consider(o, d, 0) end
            end
        end
    end)
    return best, bestD
end

-- Travel: ignore zombies and animals; a player close by is a fight.
local function travel(z, rec, md, key, t)
    pc(function() z:setTarget(nil) end)
    local last = B.LAST[z] or 0
    if t - last < 1000 then return end
    B.LAST[z] = t
    local p, d = nearestPlayer(z:getX(), z:getY())
    if p and d <= S.NOTICE_RADIUS then
        markHunt(z, rec, key, "noticed a player on the way")
        return
    end
    pathTo(z, rec.tx, rec.ty, rec.tz)
end

-- Tell the pack where the fight is (rate limited per savage).
local function reportEngage(z, rec, md, key, target, t)
    if md.sNextEngage and t < md.sNextEngage then return end
    md.sNextEngage = t + 5000
    S.ToServer(anySender(), "Engage", { id = key, x = target:getX(), y = target:getY(),
                                        z = target:getZ(), pn = isPlayer(target) and nameOf(target) or nil })
end

local function engaged(md, t) md.sLastFight = t; md.sWander = nil; md.sWanderSent = nil end

-- The engine decides when a zombie attacks. In the October 26 test a lone
-- wolf stood next to the player for five minutes and landed one hit. If a
-- savage has been within reach of a player for FALLBACK_STRIKE_SECONDS with no
-- strike (and is not in the middle of an attack), it strikes anyway. The hit
-- goes through the same server check, so god mode, armour and range still
-- apply. A player inside a vehicle is never hit this way.
function B.fallbackStrike(z, rec, md, key, target, d, t)
    local v = S.VARIANTS[rec.variant]
    local reach = v and v.reach or 1.8
    if d > reach then md.sNear = nil; return false end
    md.sNear = md.sNear or t
    local since = math.max(md.sNear, md.sLastStrike or 0)
    if t - since < S.FALLBACK_STRIKE_SECONDS * 1000 then return false end
    local inCar = false
    pc(function() inCar = target:getVehicle() ~= nil end)
    if inCar then return false end
    local asn = ""
    pc(function() asn = tostring(z:getActionStateName() or "") end)
    if asn == "attack" then return false end
    -- Next update: a savage knocked to the ground cannot strike. The October 27 log
    -- showed a Crinos landing direct strikes in the 'onground' state while the
    -- player was stomping it. Restart the grace period so it needs a fresh
    -- FALLBACK_STRIKE_SECONDS once it is back on its feet.
    if S.NO_STRIKE_STATES[asn] then md.sNear = t; return false end
    md.sFallbacks = (md.sFallbacks or 0) + 1
    if md.sFallbacks <= 3 or md.sFallbacks % 10 == 0 then
        S.Log(string.format("%s %s: next to a player for %.1f s with no attack (state '%s'), striking directly (#%d)",
            tostring(rec.variant), tostring(key), (t - since) / 1000, asn, md.sFallbacks))
    end
    B.strike(z, rec, key, true)
    return true
end

-- ---- blocked by a door, window or wall ------------------------------------
-- Next update. The engine only makes a zombie break a door or climb a window
-- while it is walking at a target it can see, so a savage whose target was
-- indoors stood outside the house. After STUCK_SECONDS without moving, this
-- looks at the tiles toward the target and uses the engine's own calls:
--   closed door, not locked or barricaded  -> open it
--   locked or barricaded door, closed window, barricade -> thump it
--   smashed or open window, empty window frame -> climb through
--   nothing found -> walk a few tiles to the side and come back
local function objectsAt(x, y, zz)
    local list = {}
    pc(function()
        local sq = getCell():getGridSquare(x, y, zz)
        if not sq then return end
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do list[#list + 1] = objs:get(i) end
    end)
    return list
end

local function kindOf(o)
    local k
    pc(function()
        if instanceof(o, "IsoDoor") then k = "door"
        elseif instanceof(o, "IsoWindow") then k = "window"
        elseif instanceof(o, "IsoWindowFrame") then k = "frame" end
    end)
    return k
end

-- Next update: the barricade (planks, sheet or bars) on a savage's side of a
-- door or window, or nil.
function B.barricadeOn(o, who)
    local b
    pc(function()
        if o:isBarricaded() == true then b = o:getBarricadeForCharacter(who) end
    end)
    return b
end

-- Planks that hands can pull off (not a metal sheet, not bars).
function B.plankBarricade(b)
    local ok = false
    pc(function() ok = b ~= nil and b:isMetal() ~= true and b:isMetalBar() ~= true and b:getNumPlanks() > 0 end)
    return ok
end

-- A coated barricade: planks, sheet or bars that still carry silver.
function B.coatedBarricade(b)
    local SO = WTAGarou.SilverObjects
    return b ~= nil and SO ~= nil and SO.left ~= nil and SO.left(b) > 0
end

-- "Do not go back to that one": a savage burned on a coated barricade or bars
-- remembers the door or window it was on and stops choosing it while the coat
-- is still there. The value is the barricade, so the memory ends on its own
-- when the coat wears off or the barricade is gone.
local function objKey(o)
    local k
    pc(function() k = string.format("%d:%d:%d:%s", o:getX(), o:getY(), o:getZ(), tostring(kindOf(o))) end)
    return k
end

function B.avoid(md, o, barricade)
    local k = o and objKey(o)
    if not (md and k) then return false end
    md.sAvoid = md.sAvoid or {}
    md.sAvoid[k] = barricade
    return true
end

function B.avoided(avoid, o)
    if not avoid then return false end
    local k = objKey(o)
    local ref = k and avoid[k]
    if not ref then return false end
    -- December 20: a door or window it gave up thumping (B.thumpWatch).
    if type(ref) == "table" and ref.skipUntil then
        if S.NowMs() < ref.skipUntil then return true end
        avoid[k] = nil
        return false
    end
    local still = false
    pc(function() still = o:isBarricaded() == true and B.coatedBarricade(ref) end)
    if not still then avoid[k] = nil end
    return still
end

-- What to do about one object, or nil. Pure decision, no side effects.
-- Next update: `hands` is true for a savage that can turn a handle (the
-- Berserker). It tries the door or window first, and only bashes it when it
-- is locked or barricaded. A wolf has no hands and always bashes. Omitted
-- means true, which is what every earlier caller got for a door.
-- Next update: `who` (the savage, optional) lets a savage with hands take a
-- plank barricade down instead of bashing it ("unbarricade"). Metal sheet and
-- bars are still bashed. Without `who` the answer is the old one.
function B.obstacleAction(o, kind, hands, who)
    if hands == nil then hands = true end
    local function yes(f)
        local ok, v = pcall(f)
        return ok and v == true
    end
    local function barricadeAnswer()
        if hands and who and B.plankBarricade(B.barricadeOn(o, who)) then return "unbarricade" end
        return "thump"
    end
    if kind == "door" then
        if yes(function() return o:IsOpen() end) then return nil end
        if yes(function() return o:isBarricaded() end) then return barricadeAnswer() end
        if yes(function() return o:isLocked() end) or yes(function() return o:isLockedByKey() end) then return "thump" end
        return hands and "open" or "thump"
    elseif kind == "window" then
        if yes(function() return o:isBarricaded() end) then return barricadeAnswer() end
        if yes(function() return o:isSmashed() end) or yes(function() return o:IsOpen() end)
            or yes(function() return o:isDestroyed() end) then return "climb" end
        if hands and not yes(function() return o:isLocked() end) then return "open" end
        return "thump"
    elseif kind == "frame" then
        return "climb"
    end
    return nil
end

-- Savage kinds: the Berserker has hands; the two wolves do not.
local function hasHands(variant)
    local v = S.VARIANTS[variant]
    return not (v and v.mode == "wolf")
end

-- Next update: shared by the stuck-breaker below and the entry seeker. The
-- nearest door, window or frame within `radius` tiles that points toward
-- (ux, uy), reachable within `reach`, with something to do about it. A window
-- scores `windowBonus` tiles better than a door.
-- Next update: `ctx` = { who = the savage, avoid = md.sAvoid } (optional).
function B.findObstacle(zx, zy, zz, ux, uy, radius, reach, minDot, windowBonus, hands, ctx)
    local who, avoid = ctx and ctx.who, ctx and ctx.avoid
    local best, bestKind, bestScore
    local fx, fy = math.floor(zx), math.floor(zy)
    for ox = -radius, radius do
        for oy = -radius, radius do
            local olen = math.sqrt(ox * ox + oy * oy)
            local dot = olen == 0 and 1 or (ox * ux + oy * uy) / olen
            if dot >= minDot then
                for _, o in ipairs(objectsAt(fx + ox, fy + oy, math.floor(zz))) do
                    local kind = kindOf(o)
                    if kind then
                        local ox2, oy2 = zx, zy
                        pc(function() ox2, oy2 = o:getX() + 0.5, o:getY() + 0.5 end)
                        local near = dist2(zx, zy, ox2, oy2)
                        if near <= reach and B.obstacleAction(o, kind, hands, who) and not B.avoided(avoid, o) then
                            local score = near - dot
                            if kind == "window" or kind == "frame" then score = score - (windowBonus or 0) end
                            if not bestScore or score < bestScore then best, bestKind, bestScore = o, kind, score end
                        end
                    end
                end
            end
        end
    end
    return best, bestKind
end

-- Next update: a savage whose hand or body meets a coated door, barricade or
-- window bars is burned like it would be on scattered silver (first-contact
-- damage, the same floor) and the coat spends one use. Never kills: the floor
-- holds. It does NOT limp; only scattered silver does that. `what` is only
-- for the log.
function B.coatBurn(z, md, rec, o, what)
    local SO = WTAGarou.SilverObjects
    if not (SO and SO.left and SO.left(o) > 0) then return false end
    local plan = S.HealthPlan(rec.variant, S.HealthScale())
    local floor = plan * S.SCATTER_FLOOR
    local hp = z:getHealth()
    local left = math.max(hp - plan * S.SCATTER_HIT_FRACTION, math.min(hp, floor))
    if left < hp then
        pc(function() z:setHealth(left) end)
        md.sHp = left
    end
    S.Log(string.format("%s %s touched silver-coated %s: burned %.2f, health %.1f of %.1f",
        tostring(rec.variant), tostring(S.Key(z)), tostring(what or "object"), hp - left, left, plan))
    pc(function()
        local p = getPlayer and getPlayer() or nil
        if SO.requestSpend then SO.requestSpend(p, o) end
    end)
    return true
end

-- Kept for older callers: opening a coated door.
function B.doorBurn(z, md, rec, o) return B.coatBurn(z, md, rec, o, "door handle") end

-- Next update: hands take one plank off a barricade. In single player the
-- plank comes off here; in multiplayer the server does it (it owns the
-- barricade), and the savage is only a client-side report. At most one plank
-- every S.PLANK_SECONDS. A coated barricade burns the savage on that first
-- plank, and the savage then walks away from it for good.
function B.removePlank(z, o, md, rec)
    local bar = B.barricadeOn(o, z)
    if not B.plankBarricade(bar) then return false end
    local t = S.NowMs()
    if md.sPlankAt and t - md.sPlankAt < S.PLANK_SECONDS * 1000 then return false end
    md.sPlankAt = t
    local SO = WTAGarou.SilverObjects
    local coated = B.coatedBarricade(bar)
    local sq, idx
    pc(function() sq = bar:getSquare(); idx = bar:getObjectIndex() end)
    local mp = SO and SO.singlePlayer and not SO.singlePlayer()
    if mp then
        local p = getPlayer and getPlayer() or nil
        if WTAGarou.Net and WTAGarou.Net.ToServer and p and sq then
            WTAGarou.Net.ToServer(p, B.CMD_REMOVE_PLANK, { x = sq:getX(), y = sq:getY(), z = sq:getZ(), idx = idx })
        end
    else
        pc(function() bar:removePlank(nil) end)
    end
    S.Log(string.format("%s %s took a plank off a %s barricade", tostring(rec.variant), tostring(S.Key(z)),
        coated and "coated" or "plain"))
    if coated then
        B.coatBurn(z, md, rec, bar, "barricade")
        B.avoid(md, o, bar)
        md.sEntry = nil
    end
    return true
end
B.CMD_REMOVE_PLANK = "SavageRemovePlank"

-- Do the engine's own call for one obstacle. Returns the action name.
-- Next update: a closed window is tried first by a savage with hands (opened,
-- not smashed), and a Berserker or Near-Wolf going through a window that is not
-- already smashed breaks the glass on the way (they are too big to slip through).
-- Next update: `md` and `rec` (optional) let a savage that opens a coated door
-- burn its hand on it. Bashing and smashing never burn.
function B.actOn(z, o, kind, variant, md, rec, forceHands)
    local hands = forceHands or hasHands(variant)
    local act = B.obstacleAction(o, kind, hands, z)
    if act == "unbarricade" then
        if md and rec then pc(function() B.removePlank(z, o, md, rec) end) end
    elseif act == "open" and kind == "window" then
        pc(function() o:ToggleWindow(z) end)
    elseif act == "open" then
        -- Next update: Dec 3 console: IsoDoor.ToggleDoor(zombie) threw "player is
        -- null" (the engine wants an IsoPlayer there). If the door is still shut
        -- after the call, the silent toggle opens it; an open door is left alone.
        local ok = pc(function() o:ToggleDoor(z) end)
        if not ok then
            local open = false
            pc(function() open = o:IsOpen() == true end)
            if not open then
                pc(function() o:ToggleDoorSilent() end)
                S.Log(string.format("%s: ToggleDoor failed, opened the door silently", tostring(variant)))
            end
        end
        if kind == "door" and md and rec then pc(function() B.doorBurn(z, md, rec, o) end) end
    elseif act == "climb" and kind == "frame" then
        pc(function() z:climbThroughWindowFrame(o) end)
    elseif act == "climb" then
        if (variant == "Crinos" or variant == "Hispo") then
            local smashed = false
            pc(function() smashed = o:isSmashed() == true end)
            if not smashed then
                pc(function() o:smashWindow() end)
                S.Log(string.format("%s went through a window and smashed it", tostring(variant)))
            end
        end
        pc(function() z:climbThroughWindow(o) end)
    else
        local target
        pc(function() target = o:getThumpableFor(z) end)
        target = target or o
        -- Next update: bashing coated planks, sheet or bars would burn the
        -- savage on every blow. It takes the one burn, does not start the
        -- bash, and stops choosing this obstacle.
        if md and rec and (WTAGarou.SilverObjects and WTAGarou.SilverObjects.kindOf(target)) == "barricade" and B.coatedBarricade(target) then
            B.coatBurn(z, md, rec, target, "barricade")
            pc(function() z:setThumpTarget(nil) end)
            B.avoid(md, o, target)
            md.sEntry = nil
        else
            pc(function() z:setThumpTarget(target) end)
            if md then md.sThumpObj, md.sThumpKind = o, kind end   -- for B.thumpWatch
        end
    end
    return act
end

local function outdoors(c)
    local out
    pc(function() out = c:getCurrentSquare():isOutside() end)
    return out
end

-- Next update: do not wait to be stuck. A savage hunting a target on the other
-- side of a wall (one outside, one inside) heads straight for the nearest
-- window, or failing that a door, and breaks or climbs it. Returns true when
-- this turn was spent on that. Never touches an ordinary path: a savage and
-- target on the same side of the wall return false at once.
function B.seekEntry(z, rec, md, key, target, d, t)
    if (S.ENTRY_RADIUS or 0) <= 0 then return false end
    local zx, zy, zz = z:getX(), z:getY(), z:getZ()
    local so, to = outdoors(z), outdoors(target)
    if so == nil or to == nil or so == to or d > S.ENTRY_MAX_TARGET
        or math.floor(zz) ~= math.floor(target:getZ()) then
        md.sEntry = nil
        return false
    end
    local v = S.VARIANTS[rec.variant]
    local reach = v and v.reach or 1.8
    local asn = ""
    pc(function() asn = tostring(z:getActionStateName() or "") end)
    -- Already breaking in, climbing or fighting: let that finish.
    if S.STUCK_IGNORE_STATES[asn] and md.sEntry then return true end
    local e = md.sEntry
    if not e or t >= e.until_ then
        local tx, ty = target:getX(), target:getY()
        local len = math.max(0.001, dist2(zx, zy, tx, ty))
        local o, kind = B.findObstacle(zx, zy, zz, (tx - zx) / len, (ty - zy) / len,
            S.ENTRY_RADIUS, S.ENTRY_RADIUS + 1, 0.2, S.ENTRY_WINDOW_BONUS, hasHands(rec.variant),
            { who = z, avoid = md.sAvoid })
        if not o then md.sEntry = nil; return false end
        e = { o = o, kind = kind, until_ = t + S.ENTRY_RECHECK_SECONDS * 1000 }
        pc(function() e.x, e.y = o:getX() + 0.5, o:getY() + 0.5 end)
        md.sEntry = e
        md.sEntries = (md.sEntries or 0) + 1
        if md.sEntries <= 3 or md.sEntries % 10 == 0 then
            S.Log(string.format("%s %s: target is %s, heading for the nearest %s (#%d)",
                tostring(rec.variant), tostring(key), so and "indoors" or "outdoors", kind, md.sEntries))
        end
    end
    local act = B.obstacleAction(e.o, e.kind, hasHands(rec.variant), z)
    if not act or B.avoided(md.sAvoid, e.o) then md.sEntry = nil; return false end   -- already open: the normal path takes it
    local near = dist2(zx, zy, e.x or zx, e.y or zy)
    local need = math.max(S.STUCK_DOOR_REACH, reach)
    if act == "thump" then need = S.THUMP_REACH end     -- December 20: bash from next to it
    if near <= need then
        B.actOn(z, e.o, e.kind, rec.variant, md, rec)
        md.sStuckAt = nil        -- the stuck-breaker starts over after this
        return true
    end
    -- Walk to a point just on this side of it, not into the wall.
    local ux, uy = (zx - e.x) / near, (zy - e.y) / near
    pathTo(z, e.x + ux * 0.8, e.y + uy * 0.8, zz)
    return true
end

-- December 20 (console: a Lupus stood in the "thump" state for over 3 minutes
-- at a door, swinging at it and never getting through, while the stuck-breaker
-- ignores that state on purpose). After THUMP_GIVEUP_SECONDS of thumping the
-- savage lets go: an unlocked, unbarricaded door is simply opened (silently, as
-- B.actOn does when ToggleDoor fails); anything else is left alone for
-- THUMP_SKIP_SECONDS so the stuck-breaker picks another way in or walks around.
S.THUMP_GIVEUP_SECONDS = 20
S.THUMP_SKIP_SECONDS = 60
function B.thumpWatch(z, rec, md, key, t)
    local asn = ""
    pc(function() asn = tostring(z:getActionStateName() or "") end)
    if asn ~= "thump" then md.sThumpAt, md.sThumpFarAt = nil, nil; return false end
    md.sThumpAt = md.sThumpAt or t
    -- December 20: swinging at a door that is not next to it is swinging at thin air.
    -- Two seconds of that and it lets go at once.
    local far = false
    if md.sThumpObj then far = B.distTo(z, md.sThumpObj) > S.THUMP_REACH + 0.5 end
    if far then md.sThumpFarAt = md.sThumpFarAt or t else md.sThumpFarAt = nil end
    local farLong = md.sThumpFarAt and t - md.sThumpFarAt >= 2000
    if not farLong and t - md.sThumpAt < S.THUMP_GIVEUP_SECONDS * 1000 then return false end
    md.sThumpAt, md.sThumpFarAt = nil, nil
    md.sThumpGiveups = (md.sThumpGiveups or 0) + 1
    local o, kind = md.sThumpObj, md.sThumpKind
    pc(function() z:setThumpTarget(nil) end)
    local did = "left it alone for a while"
    local function yes(f) local ok, v = pcall(f); return ok and v == true end
    if o and kind == "door" and not yes(function() return o:IsOpen() end)
        and not yes(function() return o:isBarricaded() end)
        and not yes(function() return o:isLocked() end) and not yes(function() return o:isLockedByKey() end) then
        pc(function() o:ToggleDoorSilent() end)
        did = "opened the unlocked door"
    elseif o then
        md.sAvoid = md.sAvoid or {}
        local k = objKey(o)
        if k then md.sAvoid[k] = { skipUntil = t + S.THUMP_SKIP_SECONDS * 1000 } end
        md.sEntry = nil
    end
    md.sStuckAt, md.sBroke = nil, nil
    if md.sThumpGiveups <= 5 or md.sThumpGiveups % 10 == 0 then
        S.Log(string.format("%s %s: thumped a %s %s; %s (#%d)", tostring(rec.variant),
            tostring(key), tostring(kind or "something"),
            farLong and "from more than 2 tiles away" or string.format("for %d s without getting through", S.THUMP_GIVEUP_SECONDS),
            did, md.sThumpGiveups))
    end
    return true
end

-- A Knox-turned player's savage with nothing to fight that has not moved for a
-- whole wander leg is probably shut in (the Lupus in the console never left
-- the house it rose in). It opens the nearest unlocked door or window, or pulls
-- planks off a barricade, as if it had hands. Returns true when it acted.
function B.wanderFree(z, rec, md, key, t)
    local zx, zy, zz = z:getX(), z:getY(), z:getZ()
    local ang = md.sWander or 0
    local o, kind = B.findObstacle(zx, zy, zz, math.cos(ang), math.sin(ang), 2, S.STUCK_DOOR_REACH, -1,
        S.STUCK_WINDOW_BONUS, true, { who = z, avoid = md.sAvoid })
    if not o then return false end
    local act = B.actOn(z, o, kind, rec.variant, md, rec, true)
    md.sWFreed = (md.sWFreed or 0) + 1
    if md.sWFreed <= 5 or md.sWFreed % 10 == 0 then
        S.Log(string.format("%s %s: shut in, %s a %s (#%d)", tostring(rec.variant), tostring(key), tostring(act), tostring(kind), md.sWFreed))
    end
    return true
end

function B.stuckFor(md, zx, zy, d, reach, asn, t)
    if d <= math.max((reach or 1.8) + 0.5, S.STUCK_MIN_TARGET) or S.STUCK_IGNORE_STATES[asn or ""] then
        md.sStuckAt = nil; md.sBroke = nil
        return false
    end
    if not md.sStuckAt or dist2(zx, zy, md.sStuckX or zx, md.sStuckY or zy) >= S.STUCK_MOVE_TILES then
        md.sStuckAt, md.sStuckX, md.sStuckY, md.sBroke = t, zx, zy, nil
        return false
    end
    local wait = md.sBroke and S.STUCK_RETRY_SECONDS or S.STUCK_SECONDS
    return t - md.sStuckAt >= wait * 1000
end

-- Distance from the savage to the middle of a door or window tile.
function B.distTo(z, o)
    local d = 0
    pc(function() d = dist2(z:getX(), z:getY(), o:getX() + 0.5, o:getY() + 0.5) end)
    return d
end

function B.unstick(z, rec, md, key, target, d, t)
    local v = S.VARIANTS[rec.variant]
    local reach = v and v.reach or 1.8
    local zx, zy, zz = z:getX(), z:getY(), z:getZ()
    -- A detour already under way: keep walking it.
    if md.sDetour and t < (md.sDetourUntil or 0) and d > reach then
        pathTo(z, md.sDetour.x, md.sDetour.y, zz)
        return true
    end
    md.sDetour = nil
    local asn = ""
    pc(function() asn = tostring(z:getActionStateName() or "") end)
    if not B.stuckFor(md, zx, zy, d, reach, asn, t) then return false end
    md.sBroke = true
    md.sStuckAt = t          -- next attempt after STUCK_RETRY_SECONDS
    md.sBreaks = (md.sBreaks or 0) + 1
    local tx, ty = target:getX(), target:getY()
    local len = math.max(0.001, dist2(zx, zy, tx, ty))
    local ux, uy = (tx - zx) / len, (ty - zy) / len
    -- Nearest object on this tile or the ones toward the target. Windows win
    -- over doors (Next update).
    local best, bestKind = B.findObstacle(zx, zy, zz, ux, uy, 1, S.STUCK_DOOR_REACH, 0.3, S.STUCK_WINDOW_BONUS, hasHands(rec.variant),
        { who = z, avoid = md.sAvoid })
    -- December 20: bashing only works next to the door. A door 2 tiles off made the
    -- savage stand and swing at thin air in the thump state, so a door that is
    -- farther than THUMP_REACH and would only be bashed does not count.
    if best and B.obstacleAction(best, bestKind, hasHands(rec.variant), z) == "thump" and B.distTo(z, best) > S.THUMP_REACH then
        best = nil
    end
    local why
    if best then
        why = bestKind .. " " .. B.actOn(z, best, bestKind, rec.variant, md, rec)
    else
        local sign = (md.sBreaks % 2 == 1) and 1 or -1
        md.sDetour = { x = zx + (-uy * sign) * S.DETOUR_TILES + ux, y = zy + (ux * sign) * S.DETOUR_TILES + uy }
        md.sDetourUntil = t + S.DETOUR_SECONDS * 1000
        pathTo(z, md.sDetour.x, md.sDetour.y, zz)
        why = "nothing in the way, walking around"
    end
    if md.sBreaks <= 3 or md.sBreaks % 10 == 0 then
        S.Log(string.format("%s %s: blocked for %.0f s at %.1f tiles from its target, %s (#%d)",
            tostring(rec.variant), tostring(key), S.STUCK_SECONDS, d, why, md.sBreaks))
    end
    return true
end

-- Next update: a savage plays its own attack animation on a zombie, animal or
-- NPC, as it does on a player. The engine only starts that animation (state
-- "attack", nodes WTASavageAttack*) for a player, and it refuses a script that
-- sets its bAttack variable (the console said "read-only variable battack").
-- So the mod has its own variable, bWTASavageStrike, and its own node
-- WTASavageStrikeOther in the lunge, walktoward and pathfind sets: face the
-- target, set the variable. The animation's contact frame already comes
-- back as B.strike, which hurts the target, so the damage then comes from the
-- animation. If no contact frame arrives within STRIKE_WAIT_MS (the engine
-- refused the state) the damage is dealt directly, as before.
S.STRIKE_WAIT_MS = 1100
function B.strikeOther(z, rec, md, key, target, t)
    -- Resolve the last attempt first.
    if md.sAnimAt and t - md.sAnimAt >= S.STRIKE_WAIT_MS then
        local landed = (md.sLastStrike or 0) >= md.sAnimAt
        pc(function() z:setVariable("bWTASavageStrike", false) end)
        md.sAnimAt = nil
        if not landed then
            md.sAnimMiss = (md.sAnimMiss or 0) + 1
            if md.sAnimMiss <= 3 then
                S.Log(string.format("%s %s: no attack animation on a zombie target (state '%s'), striking directly (#%d)",
                    tostring(rec.variant), tostring(key), tostring(md.sAnimState), md.sAnimMiss))
            end
            B.hurtOther(z, rec, target)
        end
    end
    if md.sAnimAt then return end           -- an attempt is under way
    if md.sNextStrike and t < md.sNextStrike then return end
    md.sNextStrike = t + 1400
    local asn = ""
    pc(function() asn = tostring(z:getActionStateName() or "") end)
    if S.NO_STRIKE_STATES[asn] then return end
    md.sAnimState = asn
    pc(function() if z.faceThisObject then z:faceThisObject(target) end end)
    local ok = pc(function() z:setVariable("bWTASavageStrike", true) end)
    if ok then
        md.sAnimAt = t
        md.sAnimTries = (md.sAnimTries or 0) + 1
        if md.sAnimTries <= 3 then
            S.Log(string.format("%s %s: attack animation requested on a zombie target (state '%s', #%d)",
                tostring(rec.variant), tostring(key), asn, md.sAnimTries))
        end
    else
        B.hurtOther(z, rec, target)
    end
end

local function attackTarget(z, rec, md, key, target, d, t)
    md.sTarget = target
    pc(function() z:setTarget(target) end)
    local v = S.VARIANTS[rec.variant]
    if not isPlayer(target) then
        -- Things the engine will not attack (zombies, animals): walk up, then strike directly.
        if d > (v.reach or 1.8) then
            pathTo(z, target:getX(), target:getY(), target:getZ())
        else
            B.strikeOther(z, rec, md, key, target, t)
        end
    elseif d > S.PICK_RADIUS * 0.5 then
        pathTo(z, target:getX(), target:getY(), target:getZ())   -- chasing from afar
    else
        B.fallbackStrike(z, rec, md, key, target, d, t)
    end
end

local function rallyFresh(rec, t)
    return rec.rx and rec.rallyAt and (t - rec.rallyAt) < S.RALLY_SECONDS * 1000
end

local function wander(z, rec, md, key, t)
    -- A Knox-turned player's savage does not walk off or despawn: it roams near
    -- where it is, changing direction every 12 s, until the server releases it.
    if rec.persist and md.sWander and md.sWanderAt and t - md.sWanderAt >= 12000 then
        -- Did the last 12 s leg get anywhere? Two legs in a row without moving: look for a door or window.
        local zx, zy = z:getX(), z:getY()
        local moved = md.sWX and dist2(zx, zy, md.sWX, md.sWY) or 99
        md.sWX, md.sWY = zx, zy
        md.sWStill = (moved < 1.5) and ((md.sWStill or 0) + 1) or 0
        if md.sWStill >= 2 then B.wanderFree(z, rec, md, key, t) end
        md.sWander = nil
    end
    if not md.sWander then
        md.sWanderN = (md.sWanderN or 0) + 1
        md.sWander = S.WanderAngle(rec.packId or 0, md.sWanderN + (rec.persist and type(key) == "number" and key or 0))
        md.sWanderAt = t
        S.Log(string.format("%s %s: nothing to fight, wandering (%.0f deg)%s", tostring(rec.variant), tostring(key),
            math.deg(md.sWander), rec.persist and ", kept alive for its owner" or ""))
    end
    pc(function() z:setTarget(nil) end)
    local reach = rec.persist and 15 or 40
    pathTo(z, z:getX() + math.cos(md.sWander) * reach, z:getY() + math.sin(md.sWander) * reach, z:getZ())
    if rec.persist then return end
    local p, d = nearestPlayer(z:getX(), z:getY())
    if (not p or d > S.DespawnDistance()) and not md.sWanderSent then
        md.sWanderSent = true
        S.Log(string.format("%s %s: too far from everyone, despawning the pack", tostring(rec.variant), tostring(key)))
        S.ToServer(anySender(), "Despawn", { id = key })
    end
end

local function hunt(z, rec, md, key, t)
    local last = B.LAST[z] or 0
    if t - last < 700 then return end
    B.LAST[z] = t
    local zx, zy = z:getX(), z:getY()
    if B.thumpWatch(z, rec, md, key, t) then return end
    local target, d = B.pickTarget(z, S.PICK_RADIUS, rec.rpn, md.sTarget)
    -- A player already being chased stays the target until well out of reach.
    if not target and md.sTarget and isPlayer(md.sTarget) and alive(md.sTarget) then
        local dd = dist2(zx, zy, md.sTarget:getX(), md.sTarget:getY())
        if dd <= S.LOSE_RADIUS then target, d = md.sTarget, dd end
    end
    if target then
        engaged(md, t)
        reportEngage(z, rec, md, key, target, t)
        if B.seekEntry(z, rec, md, key, target, d, t) then return end
        if B.unstick(z, rec, md, key, target, d, t) then return end
        attackTarget(z, rec, md, key, target, d, t)
        return
    end
    md.sTarget = nil
    md.sStuckAt, md.sBroke, md.sDetour = nil, nil, nil
    if not md.sLastFight then md.sLastFight = t end
    -- A packmate is fighting somewhere: go and join.
    if rallyFresh(rec, t) and dist2(zx, zy, rec.rx, rec.ry) > S.RALLY_TILES then
        md.sLastFight = t
        md.sWander = nil
        pathTo(z, rec.rx, rec.ry, rec.rz)
        return
    end
    if t - md.sLastFight >= S.IDLE_SECONDS * 1000 then
        wander(z, rec, md, key, t)
    else
        pathTo(z, rec.tx, rec.ty, rec.tz)   -- nobody around yet: back to the target spot, not standing still
    end
end

-- Zombie or animal victim, hurt by the side that owns the savage.
function B.hurtOther(z, rec, target)
    local v = S.VARIANTS[rec.variant]
    if not (v and alive(target)) then return end
    pc(function()
        local left = target:getHealth() - (v.damage * S.DamageScale()) / 6
        target:setHealth(math.max(left, 0))
        if left <= 0 then
            if target.Kill then target:Kill(z) end
        end
    end)
end

-- Contact frame of a player hit (set by the animation node).
function B.strike(z, rec, key, fallback)
    local target
    pc(function() target = z:getTarget() end)
    if not alive(target) then return end
    local md = z:getModData()
    local now = S.NowMs()
    -- Next update: the swing node can play twice inside one request; a second contact
    -- frame less than 0.7 s after the first is the same swing.
    if not isPlayer(target) and not fallback and md.sLastStrike and now - md.sLastStrike < 700 then return end
    md.sLastStrike = now
    md.sStrikes = (md.sStrikes or 0) + 1
    if isPlayer(target) then
        local pn, pid
        pc(function() pn = target:getUsername() end)
        pc(function() pid = target:getOnlineID() end)
        S.ToServer(anySender() or target, "Hit", { id = key, pn = pn, pid = pid, x = z:getX(), y = z:getY(), z = z:getZ(),
                                                   fallback = fallback and true or nil })
    else
        B.hurtOther(z, rec, target)
    end
end

-- In combat it barks (every 7 to 16 s) and growls in between (every 3 to 7 s;
-- the growl replaces the zombie moan and pulls no zombies). Out of combat it
-- howls now and then.
local function voice(z, rec, md, key, t, inCombat)
    if inCombat then
        if not md.sNextGrowl then
            md.sNextGrowl = t + (S.GROWL_MIN_SECONDS + ZombRand(1000) / 1000 *
                (S.GROWL_MAX_SECONDS - S.GROWL_MIN_SECONDS)) * 1000
        elseif t >= md.sNextGrowl then
            md.sNextGrowl = nil
            S.ToServer(anySender(), "Bark", { id = key, x = z:getX(), y = z:getY(), z = z:getZ(), growl = true })
        end
        if md.sNextBark and t < md.sNextBark then return end
        local span = (S.BARK_MAX_SECONDS - S.BARK_MIN_SECONDS)
        md.sNextBark = t + (S.BARK_MIN_SECONDS + ZombRand(span * 1000) / 1000) * 1000
        S.ToServer(anySender(), "Bark", { id = key, x = z:getX(), y = z:getY(), z = z:getZ() })
    else
        md.sNextGrowl = nil
        if not md.sNextHowl then
            md.sNextHowl = t + (S.IDLE_HOWL_MIN_SECONDS + ZombRand(1000) / 1000 *
                (S.IDLE_HOWL_MAX_SECONDS - S.IDLE_HOWL_MIN_SECONDS)) * 1000
        end
        if t < md.sNextHowl then return end
        md.sNextHowl = nil
        S.ToServer(anySender(), "Bark", { id = key, x = z:getX(), y = z:getY(), z = z:getZ(), howl = true })
    end
end

-- ---------------------------------------------------------------------------
-- Per-frame entry point
-- ---------------------------------------------------------------------------
function B.cleanup(z)
    B.unmarkJava(z)
    pc(function() z:clearVariable("bWTASavage") end)
    pc(function() z:clearVariable("WTASavagePace") end)
    pc(function() z:clearVariable("WTASavageAtkPace") end)
    pc(function() z:clearVariable("WTASavageAtkMissPace") end)
    pc(function() z:clearVariable("WTASavageHit") end)
    pc(function() z:clearVariable("bWTASavageStrike") end)
    B.SEEN[z] = nil
    B.KNOWN[z] = nil
end

-- Within ENCOUNTER_RADIUS of any player: tell the server, once per savage, so
-- the pack can be matched with that player.
function B.meet(z, rec, md, key, t)
    if rec.met or (md.sNextMeet and t < md.sNextMeet) then return end
    md.sNextMeet = t + 1000
    local p, d = nearestPlayer(z:getX(), z:getY())
    if p and d <= S.ENCOUNTER_RADIUS then
        local pn = nameOf(p)
        if pn then
            rec.met = true
            S.ToServer(anySender() or p, "Encounter", { id = key, pn = pn })
        end
    end
end

-- Scattered silver under the savage. The tile is a plain world object with
-- the mod's sprite and a mod data flag; the flag is only reliable on the
-- machine that placed it, so the sprite name is checked too.
local function scatterSprites()
    local set = B.SCATTER_SET
    if set then return set end
    local SS = WTAGarou.ScatterSprites
    if not (SS and SS.PATHS) then return nil end
    set = {}
    for _, p in ipairs(SS.PATHS) do set[p] = true end
    B.SCATTER_SET = set
    return set
end

function B.onScatter(z)
    local found = false
    pc(function()
        local sq = z:getSquare()
        if not sq then return end
        local flag = WTAGarou.Scatter and WTAGarou.Scatter.FLAG
        local set = scatterSprites()
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            local omd = o and o.getModData and o:getModData() or nil
            if flag and omd and omd[flag] then found = true; return end
            if set then
                local sp = o and o.getSprite and o:getSprite() or nil
                local nm = sp and sp.getName and sp:getName() or nil
                if nm and set[nm] then found = true; return end
            end
        end
    end)
    return found
end

-- Called every update on the machine that controls the savage, after
-- healthGuard. Writes md.sHp so the damage guard does not mistake the burn
-- for a hit and reduce it a second time.
function B.silverTile(z, md, rec, t)
    if not B.onScatter(z) then md.sOnSilver = nil; return false end
    local plan = S.HealthPlan(rec.variant, S.HealthScale())
    local floor = plan * S.SCATTER_FLOOR
    local first = not md.sOnSilver
    md.sOnSilver = true
    md.sLimpUntil = t + S.SCATTER_LIMP_SECONDS * 1000
    if not first and md.sSilverTickAt and t - md.sSilverTickAt < 1000 then return true end
    md.sSilverTickAt = t
    local hp = z:getHealth()
    local dmg = plan * (first and S.SCATTER_HIT_FRACTION or S.SCATTER_TICK_FRACTION)
    local left = math.max(hp - dmg, math.min(hp, floor))
    if left < hp then
        pc(function() z:setHealth(left) end)
        md.sHp = left
    end
    if first then
        S.Log(string.format("%s %s stepped on scattered silver: burned %.2f, health %.1f of %.1f, limping for %d s",
            tostring(rec.variant), tostring(S.Key(z)), hp - left, left, plan, S.SCATTER_LIMP_SECONDS))
    end
    return true
end

-- December 20 diagnostic (not a fix): savages stood still "blocked" for minutes,
-- swung at nothing, and the server saw hits from savages 7-28 tiles from the
-- player. One line per savage every 20 s, at most DIAG_MAX lines per session, so
-- the next console shows who owns the zombie, what state it is in, where it is
-- and what it is aiming at. Off by default; set B.DIAG = true to log again.
B.DIAG = false
B.DIAG_MAX = 80
B.DIAG_LINES = B.DIAG_LINES or 0
function B.diag(z, rec, md, key, t)
    if not B.DIAG or B.DIAG_LINES >= B.DIAG_MAX then return end
    if md.sDiagAt and t - md.sDiagAt < 20000 then return end
    md.sDiagAt = t
    B.DIAG_LINES = B.DIAG_LINES + 1
    local remote, asn, moving, crawl, down = "?", "?", "?", "?", "?"
    pc(function() remote = tostring(z:isRemoteZombie()) end)
    pc(function() asn = tostring(z:getActionStateName()) end)
    pc(function() moving = tostring(z:isMoving()) end)
    pc(function() crawl = tostring(z:isCrawling()) end)
    pc(function() down = tostring(z:isKnockedDown() or z:isOnFloor()) end)
    local tgt = "none"
    local tg = md.sTarget
    if tg then
        local kind = isPlayer(tg) and "player" or (B.isPerson(tg) and "person" or "creature")
        tgt = string.format("%s %.1f tiles, dz %.0f, same space %s", kind, dist2(z:getX(), z:getY(), tg:getX(), tg:getY()),
            tg:getZ() - z:getZ(), tostring(B.sameSpace(z, tg)))
    end
    S.Log(string.format("diag %s %s: remote=%s state=%s moving=%s crawling=%s down=%s at %.1f,%.1f,%.0f hunt=%s persist=%s target=%s",
        tostring(rec.variant), tostring(key), remote, asn, moving, crawl, down, z:getX(), z:getY(), z:getZ(),
        tostring(rec.hunt == true), tostring(rec.persist == true), tgt))
end

function B.update(z)
    local key = S.Key(z)
    local rec = key ~= nil and S.Registry[key] or nil
    if not rec then
        if B.SEEN[z] then B.cleanup(z) end   -- recycled zombie that used to be a savage
        return
    end
    B.setPace(z, rec.variant)
    B.KNOWN[z] = B.KNOWN[z] or true      -- Next update: plain zombies can turn on it (B.provoke), even when another machine owns it
    if not canControl(z) then return end
    B.SEEN[z] = true
    local md = z:getModData()
    local t = S.NowMs()
    pc(B.diag, z, rec, md, key, t)

    B.keepIdentity(z, md, rec.variant)
    B.healthGuard(z, md, rec)
    B.silverTile(z, md, rec, t)
    B.leaveTurn(z)

    local hit = false
    pc(function() hit = z:getVariableBoolean("WTASavageHit") end)
    if hit then
        pc(function() z:setVariable("WTASavageHit", false) end)
        B.strike(z, rec, key)
    end

    if not rec.hunt then
        local ok, why = B.arrived(z:getX(), z:getY(), rec, targetPositions(rec))
        if ok then markHunt(z, rec, key, why) end
    end

    B.meet(z, rec, md, key, t)

    if rec.hunt then hunt(z, rec, md, key, t) else travel(z, rec, md, key, t) end
    voice(z, rec, md, key, t, rec.hunt and md.sTarget ~= nil)
end

-- A zombie that hears a sound off to one side enters the "turn alerted" state
-- and plays a 2.7 second turn-in-place clip, during which it cannot attack.
-- A savage barks, howls and is surrounded by noise, so it did that all the
-- time: the wolf pivoted in a slow, odd spin and the pack "ran into" the
-- player without attacking. The Java side stops the state from starting
-- (SavageTurnPatch); this is the fallback when the Java mod is not loaded.
function B.leaveTurn(z)
    local asn
    pc(function() asn = z:getActionStateName() end)
    if asn ~= "turnalerted" then return false end
    local idle = ZombieIdleState and ZombieIdleState.instance and ZombieIdleState.instance()
    if not idle then return false end
    local ok = pc(function() z:changeState(idle) end)
    if ok then B.LAST[z] = 0 end   -- pick a target again on the next pass
    return ok
end

-- Silver weapons hurt a savage badly. The existing silver system only looks
-- at Garou players, so this is a separate hook.
local function isSilver(weapon)
    if not weapon then return false end
    local Si = WTAGarou.Silver
    if Si and Si.itemIsSilver then
        if Si.itemIsSilver(weapon) == true then return true end
        -- Silver rounds in a gun count too.
        if Si.firesSilver and Si.firesSilver(weapon) == true then return true end
        return false
    end
    local ok, ft = pcall(function() return tostring(weapon:getFullType()) end)
    return ok and ft:find("[Ss]ilver") ~= nil
end

function B.onWeaponHit(attacker, target, weapon, damage)
    local key = S.Key(target)
    local rec = key ~= nil and S.Registry[key] or nil
    if not rec then return end
    local silver = isSilver(weapon)
    pc(function()
        local md = target:getModData()
        local who = isPlayer(attacker) and "a player" or "something"
        -- 0.5.9 log only: distance and the target's posture, to find out why about a third of
        -- rifle hits report a weapon damage near 0.06 while the rest report 1.2 and up.
        local extraInfo = ""
        pc(function()
            local dd = dist2(attacker:getX(), attacker:getY(), target:getX(), target:getY())
            local floor = target.isOnFloor and target:isOnFloor() or false
            local down = target.isKnockedDown and target:isKnockedDown() or false
            extraInfo = string.format(" at %.1f tiles, floor=%s, knockedDown=%s", dd, tostring(floor), tostring(down))
        end)
        md.sLastWeapon = string.format("%s with %s (weapon damage %s)%s", who,
            weapon and weapon.getFullType and tostring(weapon:getFullType()) or "bare hands",
            tostring(damage and string.format("%.2f", tonumber(damage) or 0) or "?"), extraInfo)
        md.sLastWeaponAt = S.NowMs()
        -- Next update: remember a hit by an NPC (not a player) so healthGuard can scale it.
        md.sNpcAt = (attacker ~= nil and not isPlayer(attacker)) and S.NowMs() or nil
    end)
    -- Direct weapon damage counts toward who the pack is matched with. Only
    -- the attacker's own machine reports it. Silver counts extra, like its
    -- extra bite. Scattered silver and traps never come through here.
    if isPlayer(attacker) then
        local mine = true
        pc(function() if attacker.isLocalPlayer then mine = attacker:isLocalPlayer() end end)
        if mine then
            local dmg = math.max(tonumber(damage) or 0.5, 0.3) * (silver and S.SILVER_FACTOR or 1)
            S.ToServer(attacker, "Damage", { id = key, dmg = dmg })
        end
    end
    if not silver then return end
    pc(function()
        local extra = math.max(tonumber(damage) or 0.5, 0.3) * (S.SILVER_FACTOR - 1)
        target:setHealth(math.max(target:getHealth() - extra, 0))
    end)
end


-- ---------------------------------------------------------------------------
-- Next update: plain zombies fight back
-- ---------------------------------------------------------------------------
-- Dec 3 test: zombies never went for a savage. A zombie only hunts what the
-- engine calls an enemy, and a savage is another zombie. So each plain zombie
-- (on the machine that owns it) looks for a savage close by and, when no
-- player is nearer than the savage, takes it as its target the way Bandits
-- does (spotted, aggro, target). The bite is ours: the engine does not hurt a
-- zombie with a zombie bite, so a zombie that is in reach and facing the
-- savage takes S.ZOMBIE_BITE_HP off it once per S.ZOMBIE_BITE_MS. The loss
-- goes through the same health reduction as a weapon hit (B.healthGuard).
-- Zombies from other mods that carry a brain (B.isPerson) drive themselves and
-- are left alone.
function B.hurtSavage(sav, attacker, hp)
    local key = S.Key(sav)
    local rec = key ~= nil and S.Registry[key] or nil
    if not (rec and alive(sav)) or not (tonumber(hp) and hp > 0) then return false end
    local ok = pc(function()
        local md = sav:getModData()
        md.sLastWeapon, md.sLastWeaponAt = "a plain zombie's bite", S.NowMs()
        local h = sav:getHealth()
        local extra = md.sExtra or 1
        local kept = extra > 1 and S.DamageKept(hp, extra, false) or hp
        local left = math.max(h - kept, 0)
        sav:setHealth(left)
        md.sHp = left                       -- already reduced, so healthGuard does not cut it again
        md.sBitten = (md.sBitten or 0) + 1
        if md.sBitten <= 5 then
            S.Log(string.format("%s %s bitten by a plain zombie: -%.2f, health %.1f of %.1f (zombie health points)",
                tostring(rec.variant), tostring(key), kept, left * extra, S.HealthPlan(rec.variant, S.HealthScale()) * extra))
        end
        if left <= 0 and sav.Kill then sav:Kill(attacker) end
    end)
    return ok
end

local function biteSavage(zombie, sav)
    local custom = B.KNOWN[sav]
    if type(custom) == "function" then return custom(zombie, sav, S.ZOMBIE_BITE_HP) end
    if isClient() then
        local sender = anySender()
        local key = S.Key(sav)
        if sender and key ~= nil then S.ToServer(sender, "ZombieBite", { id = key }) end
        return true
    end
    return B.hurtSavage(sav, zombie, S.ZOMBIE_BITE_HP)
end
B.biteSavage = biteSavage

function B.provoke(zombie)
    local anyKnown = false
    for _ in pairs(B.KNOWN) do anyKnown = true; break end
    if not anyKnown then return false end
    if not canControl(zombie) then return false end
    local md = zombie:getModData()
    if not md then return false end
    local t = S.NowMs()
    if md.sPvAt and t - md.sPvAt < S.ZOMBIE_PROVOKE_MS then return false end
    md.sPvAt = t
    if B.KNOWN[zombie] then return false end
    local key = S.Key(zombie)
    if key ~= nil and S.Registry[key] then return false end
    if B.isPerson(zombie) or not alive(zombie) then return false end
    local zx, zy, zz = zombie:getX(), zombie:getY(), zombie:getZ()
    local best, bestD
    for sav in pairs(B.KNOWN) do
        if alive(sav) then
            local ok, d, dz = pcall(function() return dist2(zx, zy, sav:getX(), sav:getY()), math.abs(sav:getZ() - zz) end)
            if ok and dz < 1 and d <= S.ZOMBIE_AGGRO_TILES and (not bestD or d < bestD) then best, bestD = sav, d end
        end
    end
    if not best then return false end
    -- A player nearer than the savage keeps the zombie's attention.
    local cur
    pc(function() cur = zombie:getTarget() end)
    if cur and isPlayer(cur) then
        local ok, d = pcall(function() return dist2(zx, zy, cur:getX(), cur:getY()) end)
        if ok and d <= bestD then return false end
    end
    pc(function() zombie:spotted(best, true) end)
    pc(function() zombie:addAggro(best, 1) end)
    pc(function() zombie:setTarget(best) end)
    if bestD > S.ZOMBIE_BITE_TILES then
        pc(function() if zombie:CanSee(best) then zombie:pathToCharacter(best) end end)
        return true
    end
    pc(function() zombie:faceThisObject(best) end)
    if md.sBiteAt and t - md.sBiteAt < S.ZOMBIE_BITE_MS then return true end
    local walled = false
    pc(function() walled = zombie:getSquare():isSomethingTo(best:getSquare()) == true end)
    if walled then return true end
    md.sBiteAt = t
    biteSavage(zombie, best)
    return true
end

if Events then
    if Events.OnZombieUpdate then Events.OnZombieUpdate.Add(B.update) end
    if Events.OnZombieUpdate then Events.OnZombieUpdate.Add(B.provoke) end
    if Events.OnWeaponHitCharacter then Events.OnWeaponHitCharacter.Add(B.onWeaponHit) end
end
