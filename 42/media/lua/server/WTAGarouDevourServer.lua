--[[
    WTAGarou - Devour Corpse, server half (0.6.0, feature/savage-werewolf)

    Commands arrive on the Savage module (S.MODULE), routed from
    D.onCommand in WTAGarouSavageServer.lua:
      "Devour"       { x, y, z }  the client's channel ran to the end
      "DevourNoise"  { sound }    the client rolled a sound; the zombies hear it

    The server decides everything: sandbox switch, werewolf trait, form,
    stomach, distance, and that the corpse is still there. Nothing the client
    says is trusted beyond the corpse position and the sound name, and the
    sound name must be one of the form's own sounds. The corpse is removed
    here (like butchering, no items), the stomach and the Rage buff are set
    here, and a Knox infection is given here. The client is told afterwards
    ("Devoured") so it can show a line and set the stomach on its own side too.
    Not tested in game.
]]
require "WTAGarouDefinitions"
require "WTAGarouSavage"
require "WTAGarouDevour"

local S = WTAGarou.Savage
S.Director = S.Director or {}   -- modules load alphabetically: this file loads before WTAGarouSavageServer
local function D() return S.Director end
local V = WTAGarou.Devour

WTAGarou.DevourServer = WTAGarou.DevourServer or {}
local Dv = WTAGarou.DevourServer
Dv.lastDevour = Dv.lastDevour or {}
Dv.lastNoise = Dv.lastNoise or {}

local CORPSE_TILES = 1.6

local function log(text) print("[WTAGarou][Devour] " .. tostring(text)) end
local function nowSeconds() return S.NowMs() / 1000 end
local function who(player)
    local n
    pcall(function() n = player:getUsername() end)
    return tostring(n or player)
end

-- The nearest dead body on the square, within CORPSE_TILES of x,y.
local function bodyAt(sq, x, y)
    if not sq then return nil end
    local found, best
    pcall(function()
        local list = sq:getStaticMovingObjects()
        for i = 0, list:size() - 1 do
            local o = list:get(i)
            if instanceof(o, "IsoDeadBody") then
                local dist = math.sqrt((o:getX() - x) ^ 2 + (o:getY() - y) ^ 2)
                if dist <= CORPSE_TILES and (not best or dist < best) then found, best = o, dist end
            end
        end
    end)
    return found
end

local function removeBody(body, sq)
    pcall(function() sq:removeCorpse(body, false) end)
    pcall(function() body:removeFromWorld() end)
    pcall(function() body:removeFromSquare() end)
end

-- Full stomach: the Frenzy Dream's own calls (HealthFromFoodTimer drives the
-- Well Fed moodle) and hunger to zero. The stat is pushed to the owner when
-- the engine offers the call.
function Dv.fillStomach(player)
    pcall(function() player:getBodyDamage():setHealthFromFoodTimer(V.FULL_STOMACH) end)
    pcall(function()
        local stats = player:getStats()
        if CharacterStat and CharacterStat.HUNGER and stats.set then
            stats:set(CharacterStat.HUNGER, 0)
        elseif stats.setHunger then
            stats:setHunger(0)
        end
    end)
    if isServer and isServer() and type(syncPlayerStats) == "function" then
        local mask = -1
        pcall(function()
            if SyncPlayerStatsPacket and CharacterStat and CharacterStat.HUNGER then
                mask = SyncPlayerStatsPacket.getBitMaskForStat(CharacterStat.HUNGER)
            end
        end)
        pcall(syncPlayerStats, player, mask)
    end
end

-- Corpses of zombies that carried an NPC mark when they died (a slayer, a
-- Bandits NPC): the engine may not copy the mark onto the corpse, so the
-- death position is kept, like the savage corpse list. Newest last.
Dv.npcCorpses = Dv.npcCorpses or {}
local NPC_CORPSE_KEEP = 300
local NPC_TILES = 1.0     -- tighter than CORPSE_TILES: a plain zombie that fell next to an NPC still infects

function Dv.noteDeath(zombie)
    local md
    pcall(function() md = zombie:getModData() end)
    if not V.hasNpcMark(md) then return end
    local ok, x, y, z = pcall(function() return zombie:getX(), zombie:getY(), zombie:getZ() end)
    if not ok then return end
    Dv.npcCorpses[#Dv.npcCorpses + 1] = { x = x, y = y, z = z }
    if #Dv.npcCorpses > NPC_CORPSE_KEEP then table.remove(Dv.npcCorpses, 1) end
    -- Clients cannot read a corpse's mod data in multiplayer: tell them where it fell
    -- so the Devour menu can tell an NPC corpse (no infection) from a zombie corpse.
    pcall(S.ToClients, "NpcCorpse", { x = x, y = y, z = z })
end
if Events and Events.OnZombieDead then Events.OnZombieDead.Add(Dv.noteDeath) end

local function recordedNpcCorpse(x, y, z)
    for i = #Dv.npcCorpses, 1, -1 do
        local c = Dv.npcCorpses[i]
        if math.floor(c.z or 0) == math.floor(z or 0)
            and math.sqrt((c.x - x) ^ 2 + (c.y - y) ^ 2) <= NPC_TILES then return i end
    end
    return nil
end

-- A plain zombie corpse infects, and so does a human body that died infected
-- and has not risen yet (V.infects). A savage werewolf, a slayer, a Bandits
-- NPC and a human body that did not die infected do not. The sandbox
-- Transmission setting "None" (4) turns Knox infection off for the world.
local function infects(body, isSavage)
    local info = { savage = isSavage }
    pcall(function() info.zombie = body:isZombie() == true end)
    -- A body that died infected has a reanimate time (the hour it will rise).
    -- A body that did not die infected has none (0).
    pcall(function() info.pending = (tonumber(body:getReanimateTime()) or 0) > 0 end)
    local md
    pcall(function() md = body:getModData() end)
    info.npcMark = V.hasNpcMark(md)
    if not info.npcMark then
        local ok, x, y, z = pcall(function() return body:getX(), body:getY(), body:getZ() end)
        if ok and recordedNpcCorpse(x, y, z) then info.npcMark = true end
    end
    pcall(function()
        info.transmissionOff = SandboxVars and SandboxVars.ZombieLore and tonumber(SandboxVars.ZombieLore.Transmission) == 4
    end)
    return V.infects(info)
end

function Dv.devour(player, args)
    local name = who(player)
    local ok, why = V.check(V.stateOf(player))
    if not ok then log(name .. " refused: " .. why); return false end
    local t = nowSeconds()
    if Dv.lastDevour[name] and t - Dv.lastDevour[name] < V.COOLDOWN_SECONDS then
        log(name .. " refused: a second request inside " .. V.COOLDOWN_SECONDS .. " s")
        return false
    end
    local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z) or 0
    if not (x and y) then log(name .. " refused: no position"); return false end
    local far = math.sqrt((player:getX() - x) ^ 2 + (player:getY() - y) ^ 2)
    if far > V.REACH then log(string.format("%s refused: %.1f tiles from the corpse", name, far)); return false end
    local cell = getCell and getCell()
    local sq = cell and cell:getGridSquare(math.floor(x), math.floor(y), math.floor(z))
    local body = bodyAt(sq, x, y)
    if not body then log(name .. " refused: no corpse there"); return false end
    local md = body:getModData()
    if md and md.wtaButchered == true then log(name .. " refused: already butchered"); return false end
    local known, idx = D().corpseNear(body:getX(), body:getY(), body:getZ())
    local isSavage = (md and md.wtaSavage == true) or known ~= nil
    local variant = (md and md.wtaVariant) or (known and known.variant)

    Dv.lastDevour[name] = t
    local giveKnox = infects(body, isSavage)      -- read before the body leaves the world
    local npcIdx = recordedNpcCorpse(body:getX(), body:getY(), body:getZ())
    if npcIdx then table.remove(Dv.npcCorpses, npcIdx) end
    pcall(function() md.wtaButchered = true end)
    if idx then table.remove(D().corpses, idx) end
    removeBody(body, sq)
    S.ToClients("CorpseGone", { x = x, y = y, z = z })

    Dv.fillStomach(player)
    local d = WTAGarou.GetData(player)
    local level = WTAGarou.ResolveLevelOf and WTAGarou.ResolveLevelOf(player) or 0
    local seconds = V.grant(d, level)
    local knox = false
    if giveKnox and WTAGarou.Lycanthropy and WTAGarou.Lycanthropy.applyKnox then
        knox = WTAGarou.Lycanthropy.applyKnox(player, "devoured a zombie corpse") == true
    end
    local effect = d.cursedActive and "Crinos Rage cost one step lower" or "baseline pull doubled"
    log(string.format("%s devoured a %s corpse in %s form: %s for %.0f s (Resolve %d); Knox %s",
        name, isSavage and ("savage " .. tostring(variant)) or "plain", tostring(d.form),
        effect, seconds, level, knox and "given" or "not given"))
    S.ToClient(player, "Devoured", { user = name, seconds = seconds, knox = knox, cursed = d.cursedActive == true })
    if WTAGarou.RageSyncArgs and WTAGarou.Net and WTAGarou.Net.ToClient then
        pcall(WTAGarou.Net.ToClient, player, "RageSync", WTAGarou.RageSyncArgs(d))
    end
    return true
end

-- A devour sound was rolled on the player's client. Zombies near the player
-- hear it; players hear it through the engine's networked emitter. The
-- position is the server's own, and the sound must be one the player's
-- current form may roll.
function Dv.noise(player, args)
    local name = who(player)
    -- A full stomach is fine here: the last sound of a channel can land after the meal.
    local s = V.stateOf(player); s.full = false
    local ok = V.check(s)
    if not ok then return false end
    if not V.soundAllowed(s.form, args and args.sound) then return false end
    local t = nowSeconds()
    if Dv.lastNoise[name] and t - Dv.lastNoise[name] < V.NOISE_MIN_GAP_SECONDS then return false end
    Dv.lastNoise[name] = t
    local r = V.NOISE_RADIUS
    if addSound then
        pcall(addSound, player, math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ()), r, r)
    end
    return true
end

function Dv.onCommand(player, command, args)
    args = args or {}
    if command == "Devour" then return Dv.devour(player, args) end
    if command == "DevourNoise" then return Dv.noise(player, args) end
end

return Dv
