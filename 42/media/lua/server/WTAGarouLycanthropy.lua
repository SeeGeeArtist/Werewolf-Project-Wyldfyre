--[[
    WTAGarou - Lycanthropy (0.5.4)

    A cursed werewolf in Crinos, Hispo or Lupus can pass the curse to another
    player with a landed attack:

      1. The hit lands. OnWeaponHitCharacter fires on the server (multiplayer)
         or the local game (single player) BEFORE the wound is applied, so the
         target's body parts are snapshotted, as for silver hits.
      2. Next tick the wounded parts are found. Nothing wounded (clothing took
         it) = nothing happens, as with a zombie attack.
      3. LycanthropyBiteChance % of the time the first wounded part becomes a
         bite: SetBitten(true, false) = bitten, no Knox virus. A part that was
         already Knox-infected keeps its infection.
      4. The bitten player is infected: d.lycanActive, d.lycanAt (world
         hours) and d.lycanHours (the engine's Knox mortality duration, the
         time Knox takes to kill). Moon Rage gain scales from 0 to 1 over that
         time. Nothing shows until the infection completes or the first
         forced change, then reveal() grants the Cursed Werewolf trait and
         the Rage panel opens.

    Garou never give or get lycanthropy. Both host settings must allow it
    (AllowCursedTrait and AllowLycanthropyTransmission).
]]

require "WTAGarouDefinitions"
require "WTAGarouState"
require "WTAGarouResolve"
require "WTAGarouNet"
require "WTAGarouTraitBundle"
require "WTAGarouWaterCurse"
require "WTAGarouIdentityLedger"

WTAGarou.Lycanthropy = WTAGarou.Lycanthropy or {}
local L = WTAGarou.Lycanthropy

L.WOUND_FLAGS = { "scratched", "isCut", "isDeepWounded", "bitten", "bleeding" }
local pending = {}

local function log(text) print("[WTAGarou][Lycanthropy] " .. tostring(text)) end
local function nameOf(p)
    local ok, n = pcall(function() return p:getUsername() end)
    return ok and n or "player"
end
local function worldHours()
    local ok, h = pcall(function() return getGameTime():getWorldAgeHours() end)
    return ok and tonumber(h) or 0
end
local function isPlayer(o)
    if not o then return false end
    if instanceof then
        local ok, res = pcall(instanceof, o, "IsoPlayer")
        if ok then return res == true end
    end
    return o.getBodyDamage ~= nil and o.getModData ~= nil
end

-- Target side of the rule (also used by the spoofed debug attack).
function L.canReceive(target)
    if not WTAGarou.Settings.AllowTransmission() then return false, "disabled" end
    if not target then return false, "no_target" end
    if not isPlayer(target) then return false, "not_a_player" end
    if target.isDead and target:isDead() then return false, "dead" end
    -- Garou: never, whatever the settings say.
    if WTAGarou.HasGarouTraitRaw(target) then return false, "garou" end
    if WTAGarou.HasCursedTraitRaw(target) or WTAGarou.GetData(target).lycanActive then
        return false, "already_cursed"
    end
    return true
end

-- Pure rule: may this hit pass the curse? Returns true or false, reason.
function L.canTransmit(attacker, target)
    if not WTAGarou.Settings.AllowTransmission() then return false, "disabled" end
    if not (attacker and target) or attacker == target then return false, "no_target" end
    if not WTAGarou.IsCursed(attacker) then return false, "attacker_not_cursed" end
    local form = WTAGarou.GetData(attacker).form
    if not WTAGarou.Cursed.FORMS[form] then return false, "attacker_human" end
    return L.canReceive(target)
end

function L.snapshot(bd)
    local snap = {}
    pcall(function()
        local parts = bd:getBodyParts()
        for i = 0, parts:size() - 1 do
            local bp = parts:get(i)
            local e = { health = bp:getHealth() }
            for _, f in ipairs(L.WOUND_FLAGS) do
                local okf, v = pcall(function() return bp[f] and bp[f](bp) end)
                e[f] = okf and v == true or false
            end
            snap[i] = e
        end
    end)
    return snap
end

-- Pure: indexes of the parts that took a new wound.
function L.woundedParts(before, after)
    local hit = {}
    for i, now in pairs(after) do
        local was = before[i]
        if was then
            local changed = (now.health or 100) < (was.health or 100) - 0.01
            if not changed then
                for _, f in ipairs(L.WOUND_FLAGS) do
                    if now[f] and not was[f] then changed = true; break end
                end
            end
            if changed then hit[#hit + 1] = i end
        end
    end
    table.sort(hit)
    return hit
end

-- Start the hidden infection. Returns true when it started.
-- source: "bite" (default), "pact" or "water".
function L.infect(target, hours, source)
    if not target then return false end
    local d = WTAGarou.GetData(target)
    if d.lycanActive then return false end
    local dur = tonumber(hours)
    if not dur then
        pcall(function()
            local bd = target:getBodyDamage()
            if bd and bd.pickMortalityDuration then dur = tonumber(bd:pickMortalityDuration()) end
        end)
    end
    if not dur or dur <= 0 then dur = WTAGarou.Cursed.FALLBACK_INCUBATION_HOURS or 48 end
    d.lycanActive = true
    d.lycanRevealed = nil
    d.lycanAt = worldHours()
    d.lycanHours = dur
    d.lycanProgress = 0
    d.lycanSource = source or "bite"
    d.cursedInit = nil
    log(string.format("%s infected (%s); the curse ripens over %.1f game hours",
        nameOf(target), tostring(d.lycanSource), dur))
    if WTAGarou.Net and WTAGarou.Net.ToClient and WTAGarou.RageSyncArgs then
        WTAGarou.Net.ToClient(target, "RageSync", WTAGarou.RageSyncArgs(d))
    end
    return true
end

-- The curse surfaces: grant the trait, tell the owner.
function L.reveal(player, d, reason)
    d = d or WTAGarou.GetData(player)
    if d.lycanRevealed then return false end
    d.lycanRevealed = true
    d.lycanProgress = 1
    local ok, err = WTAGarou.TraitBundle.apply(player, false, "cursed")
    if not ok then log("trait grant failed (the curse still works from save data): " .. tostring(err)) end
    log(nameOf(player) .. ": the curse surfaced (" .. tostring(reason) .. ", source=" .. tostring(d.lycanSource or "bite") .. ")")
    WTAGarou.Net.ToClient(player, "LycanthropyRevealed", { reason = reason, source = d.lycanSource or "bite" })
    if WTAGarou.RageSyncArgs then WTAGarou.Net.ToClient(player, "RageSync", WTAGarou.RageSyncArgs(d)) end
    return true
end

-- Turn one wounded part into a lycanthropy bite (no Knox).
function L.biteOn(bp)
    local hadKnox = false
    pcall(function() hadKnox = bp:IsInfected() == true end)
    local ok = pcall(function() bp:SetBitten(true, false) end)
    if not ok then ok = pcall(function() bp:SetBitten(true) end) end
    if ok and not hadKnox then pcall(function() bp:SetInfected(false) end) end
    return ok
end

function L.queue(attacker, target)
    local ok = L.canTransmit(attacker, target)
    if not ok then return false end
    local bd = target.getBodyDamage and target:getBodyDamage()
    if not bd then return false end
    pending[#pending + 1] = { attacker = attacker, target = target, before = L.snapshot(bd) }
    return true
end

-- roll(): 0..99, injectable for tests. pushDamage: engine body push.
function L.resolve(roll, pushDamage)
    if #pending == 0 then return 0 end
    local queue = pending; pending = {}
    roll = roll or function() return ZombRand(100) end
    pushDamage = pushDamage or (sendDamage and function(pl) sendDamage(pl) end) or function() end
    local bitten = 0
    for _, hit in ipairs(queue) do
        local target = hit.target
        -- Re-check: the target may have been bitten by another hit this tick.
        local allowed
        if hit.spoof then allowed = L.canReceive(target) else allowed = L.canTransmit(hit.attacker, target) end
        if allowed then
            local bd = target:getBodyDamage()
            local parts = bd and L.woundedParts(hit.before, L.snapshot(bd)) or {}
            if #parts > 0 and roll() < WTAGarou.Settings.BiteChance() then
                local bp = nil
                pcall(function() bp = bd:getBodyParts():get(parts[1]) end)
                if bp and L.biteOn(bp) then
                    pcall(function() bd:calculateOverallHealth() end)
                    pcall(pushDamage, target)
                    L.infect(target, hit.hours)
                    bitten = bitten + 1
                    hit.bitPart = parts[1]
                end
            end
        end
    end
    return bitten
end
function L.pendingCount() return #pending end

-- ---------------------------------------------------------------------------
-- Spoofed attack (debug). Stands in for a cursed werewolf hitting `target`:
-- a scratch lands on a random unhurt part, then the real resolve() runs it
-- (wound check, bite roll, bite, infection, sync). Only the attacker side of
-- the rule is skipped. Runs where the real thing runs: the server in
-- multiplayer, the local game in single player.
L.SPOOF = { INTERVAL_MS = 1000, MAX_TRIES = 60, DAMAGE = 2 }
local spoofing = {}
local function partName(bp)
    local ok, n = pcall(function() return tostring(BodyPartType.ToString(bp:getType())) end)
    if ok and n then return n end
    ok, n = pcall(function() return tostring(bp:getType()) end)
    return ok and n or "a body part"
end
-- Returns hit (true/false), reason, bitten part name or nil.
function L.spoofHit(target, roll, pushDamage, hours)
    local ok, reason = L.canReceive(target)
    if not ok then return false, reason end
    local bd = target:getBodyDamage()
    if not bd then return false, "no_body" end
    local before = L.snapshot(bd)
    local parts, fresh = bd:getBodyParts(), {}
    for i = 0, parts:size() - 1 do
        local bp = parts:get(i)
        local hurt = false
        pcall(function() hurt = bp:scratched() or bp:bitten() or bp:isCut() or bp:isDeepWounded() end)
        if not hurt then fresh[#fresh + 1] = i end
    end
    if #fresh == 0 then for i = 0, parts:size() - 1 do fresh[#fresh + 1] = i end end
    local pick = fresh[((ZombRand and ZombRand(#fresh)) or 0) + 1]
    local bp = parts:get(pick)
    pcall(function() bp:setScratched(true, true) end)      -- true: no Knox from the scratch
    pcall(function() bp:AddDamage(L.SPOOF.DAMAGE) end)
    pcall(function() bd:calculateOverallHealth() end)
    pushDamage = pushDamage or (sendDamage and function(pl) sendDamage(pl) end) or function() end
    pcall(pushDamage, target)
    local hit = { spoof = true, target = target, before = before, hours = hours }
    pending[#pending + 1] = hit
    local n = L.resolve(roll, pushDamage)
    return true, nil, n > 0 and partName(parts:get(hit.bitPart or pick)) or nil, partName(bp)
end

local function spoofNotify(player, args)
    if WTAGarou.Net and WTAGarou.Net.ToClient then WTAGarou.Net.ToClient(player, "DebugSpoofBite", args) end
end
function L.spoofStart(player, hours)
    local ok, reason = L.canReceive(player)
    if not ok then spoofNotify(player, { status = "refused", reason = reason }); return false end
    if WTAGarou.Settings.BiteChance() <= 0 then
        spoofNotify(player, { status = "refused", reason = "bite_chance_zero" }); return false
    end
    spoofing[player] = { tries = 0, nextAt = 0, hours = hours }
    log(nameOf(player) .. ": spoofed werewolf attacks started")
    spoofNotify(player, { status = "started", chance = WTAGarou.Settings.BiteChance() })
    return true
end
function L.spoofStop(player, why)
    local s = spoofing[player]
    spoofing[player] = nil
    if s then spoofNotify(player, { status = "stopped", reason = why or "cancelled", tries = s.tries }) end
    return s ~= nil
end
function L.spoofing(player) return spoofing[player] ~= nil end
function L.spoofTick(nowMs)
    for player, s in pairs(spoofing) do
        if not player or (player.isDead and player:isDead()) then
            spoofing[player] = nil
        elseif nowMs >= s.nextAt then
            s.nextAt = nowMs + L.SPOOF.INTERVAL_MS
            s.tries = s.tries + 1
            local hitOk, reason, bitten, scratched = L.spoofHit(player, nil, nil, s.hours)
            if not hitOk then
                spoofing[player] = nil
                spoofNotify(player, { status = "stopped", reason = reason, tries = s.tries })
            elseif bitten then
                spoofing[player] = nil
                local d = WTAGarou.GetData(player)
                spoofNotify(player, { status = "bitten", part = bitten, tries = s.tries, hours = d.lycanHours })
            else
                spoofNotify(player, { status = "miss", part = scratched, tries = s.tries })
                if s.tries >= L.SPOOF.MAX_TRIES then L.spoofStop(player, "max_tries") end
            end
        end
    end
end
if Events and Events.OnTick then
    Events.OnTick.Add(function()
        local any = false
        for _ in pairs(spoofing) do any = true; break end
        if not any then return end
        local now = getTimestampMs and getTimestampMs() or (getTimestamp() * 1000)
        L.spoofTick(now)
    end)
end

-- ---------------------------------------------------------------------------
-- 0.5.6: Selene's pact (Knox virus exchanged for hidden lycanthropy under
-- >= 60 percent nighttime moonlight).
-- ---------------------------------------------------------------------------

-- True only for a real, fatal Knox infection. Fake / hypochondriac infection
-- sets isIsFakeInfected / IsFakeInfected without setting isInfected / bp:IsInfected.
function L.hasRealKnoxInfection(player)
    if not (player and player.getBodyDamage) then return false end
    local bd = player:getBodyDamage()
    if not bd then return false end
    local real = false
    pcall(function() if bd.isInfected and bd:isInfected() == true then real = true end end)
    if real then return true end
    pcall(function() if bd.IsInfected and bd:IsInfected() == true then real = true end end)
    if real then return true end
    pcall(function()
        local parts = bd:getBodyParts()
        for i = 0, parts:size() - 1 do
            local bp = parts:get(i)
            if bp and bp.IsInfected and bp:IsInfected() == true then real = true; break end
        end
    end)
    return real
end

-- Purge the Knox virus while leaving physical wounds (bites, scratches,
-- lacerations, bleeding, missing health) untouched.
function L.clearKnox(player, pushDamage)
    if not (player and player.getBodyDamage) then return false end
    local bd = player:getBodyDamage()
    if not bd then return false end
    if WTAGarou.ClearZombieInfection then
        WTAGarou.ClearZombieInfection(player, bd)
    else
        local stats = player.getStats and player:getStats() or nil
        if stats and CharacterStat and stats.set then
            for _, key in ipairs({ "ZOMBIE_INFECTION", "ZOMBIE_FEVER" }) do
                local stat = CharacterStat[key]
                if stat then pcall(function() stats:set(stat, 0) end) end
            end
        end
        pcall(function()
            local parts = bd:getBodyParts()
            for i = 0, parts:size() - 1 do
                local bp = parts:get(i)
                pcall(function() if bp.SetInfected then bp:SetInfected(false) end end)
                pcall(function() if bp.SetFakeInfected then bp:SetFakeInfected(false) end end)
                pcall(function() if bp.DisableFakeInfection then bp:DisableFakeInfection() end end)
            end
        end)
        pcall(function() if bd.setInfectionLevel then bd:setInfectionLevel(0) end end)
        pcall(function() if bd.setInfected then bd:setInfected(false) end end)
        pcall(function() if bd.setIsFakeInfected then bd:setIsFakeInfected(false) end end)
        pcall(function() if bd.setReduceFakeInfection then bd:setReduceFakeInfection(false) end end)
        pcall(function() if bd.setInfectionTime then bd:setInfectionTime(-1) end end)
        pcall(function() if bd.setInfectionMortalityDuration then bd:setInfectionMortalityDuration(-1) end end)
    end
    pcall(function() bd:calculateOverallHealth() end)
    pushDamage = pushDamage or (sendDamage and function(pl) sendDamage(pl) end) or nil
    if pushDamage then pcall(pushDamage, player) end
    return true
end

-- A new character of the same person gets the accepted pact and its gestation
-- back (the ledger copied them at death). The Knox virus is purged again, as
-- accepting the pact does, in case a respawn mod restored an old infection.
function L.reconcilePactDeath(player, d)
    local led = WTAGarou.IdentityLedger
    if not (led and led.reconcilePact) then return false end
    d = d or WTAGarou.GetData(player)
    if not led.reconcilePact(player, d, worldHours()) then return false end
    if L.hasRealKnoxInfection(player) then L.clearKnox(player) end
    log(nameOf(player) .. ": Selene's pact restored after respawn (hidden lycanthropy continues)")
    if WTAGarou.Net and WTAGarou.Net.ToClient and WTAGarou.RageSyncArgs then
        WTAGarou.Net.ToClient(player, "RageSync", WTAGarou.RageSyncArgs(d))
    end
    return true
end

-- A character dies: a running pact gestation is copied for the next character
-- of the same person. Nothing on the dying character is changed.
function L.onCharacterDeath(character)
    if isClient and isClient() then return end
    if not isPlayer(character) then return end
    local led = WTAGarou.IdentityLedger
    if not (led and led.notePactDeath) then return end
    local ok, err = pcall(led.notePactDeath, character, worldHours())
    if not ok then log("pact death note failed: " .. tostring(err)) end
end
if Events and Events.OnCharacterDeath then Events.OnCharacterDeath.Add(L.onCharacterDeath) end

function L.canOfferPact(player, checkExposure)
    if not WTAGarou.Settings.AllowPact() then return false, "disabled" end
    if not player or not isPlayer(player) then return false, "not_a_player" end
    if player.isDead and player:isDead() then return false, "dead" end
    if WTAGarou.HasGarouTraitRaw(player) then return false, "garou" end
    local d = WTAGarou.GetData(player)
    if WTAGarou.HasCursedTraitRaw(player) or d.lycanActive then return false, "already_cursed" end
    if d.knoxPactDecision ~= nil then return false, "already_decided" end
    if not L.hasRealKnoxInfection(player) then return false, "not_knox_infected" end
    if checkExposure ~= false then
        local exposure = WTAGarou.UpdateNightMoonExposure
            and WTAGarou.UpdateNightMoonExposure(player, d)
            or WTAGarou.MoonLightExposure(player, 0)
        local need = (WTAGarou.Cursed and tonumber(WTAGarou.Cursed.CURSE_EXPOSURE_MIN)) or 0.60
        if (tonumber(exposure) or 0) < need then return false, "low_moon" end
    end
    return true
end

function L.pactTick(player, d, now)
    d = d or WTAGarou.GetData(player)
    L.reconcilePactDeath(player, d)
    local ok = L.canOfferPact(player, true)
    if not ok then return false end
    now = tonumber(now) or (WTAGarou.NowSeconds and WTAGarou.NowSeconds()) or 0
    local resend = (WTAGarou.Cursed and tonumber(WTAGarou.Cursed.PACT_RESEND_SECONDS)) or 5
    if d.lastPactOfferAt ~= nil and (now - d.lastPactOfferAt) < resend then return false end
    d.lastPactOfferAt = now
    WTAGarou.Net.ToClient(player, "KnoxPactOffer", {})
    return true
end

function L.handlePact(module, command, player, args)
    if module ~= "WTAGarou" or command ~= "AnswerKnoxPact" then return end
    if not player or (player.isDead and player:isDead()) then return end
    args = args or {}
    local d = WTAGarou.GetData(player)
    L.reconcilePactDeath(player, d)
    if type(args.accept) ~= "boolean" then
        WTAGarou.Net.ToClient(player, "KnoxPactResult", { status = "error", reason = "invalid_choice" })
        return
    end
    if d.knoxPactDecision ~= nil then
        WTAGarou.Net.ToClient(player, "KnoxPactResult", { status = "existing", decision = d.knoxPactDecision })
        return
    end
    if not args.accept then
        d.knoxPactDecision = "refused"
        log(nameOf(player) .. ": refused Selene's pact")
        WTAGarou.Net.ToClient(player, "KnoxPactResult", { status = "refused", decision = "refused" })
        return
    end
    -- Re-validate everything except live cloud cover so reading the modal
    -- cannot race a passing cloud.
    local ok, reason = L.canOfferPact(player, false)
    if not ok then
        WTAGarou.Net.ToClient(player, "KnoxPactResult", { status = "error", reason = reason })
        return
    end
    L.infect(player, nil, "pact")
    L.clearKnox(player)
    d.knoxPactDecision = "accepted"
    log(nameOf(player) .. ": accepted Selene's pact; Knox virus purged")
    WTAGarou.Net.ToClient(player, "KnoxPactResult", {
        status = "accepted",
        decision = "accepted",
        hours = d.lycanHours,
    })
    if WTAGarou.RageSyncArgs then WTAGarou.Net.ToClient(player, "RageSync", WTAGarou.RageSyncArgs(d)) end
end
if Events and Events.OnClientCommand then Events.OnClientCommand.Add(L.handlePact) end
if WTAGarou.Net and WTAGarou.Net.RegisterServerHandler then WTAGarou.Net.RegisterServerHandler(L.handlePact) end

-- Give the character a real Knox infection (infected flag, one infected body
-- part, infection time and mortality duration set when still unset). Used by
-- the debug command below and by Devour Corpse on a zombie corpse.
function L.applyKnox(player, why)
    if not (player and player.getBodyDamage) then return false end
    local bd = player:getBodyDamage()
    if not bd then return false end
    pcall(function() if bd.setInfected then bd:setInfected(true) end end)
    pcall(function()
        local parts = bd:getBodyParts()
        if parts and parts:size() > 0 then
            local bp = parts:get(0)
            if bp and bp.SetInfected then bp:SetInfected(true) end
        end
    end)
    pcall(function()
        if bd.setInfectionTime and (not bd.getInfectionTime or (bd:getInfectionTime() or -1) < 0) then
            bd:setInfectionTime(worldHours())
        end
        if bd.setInfectionMortalityDuration and (not bd.getInfectionMortalityDuration or (bd:getInfectionMortalityDuration() or -1) <= 0) then
            local dur = (bd.pickMortalityDuration and tonumber(bd:pickMortalityDuration())) or 48
            bd:setInfectionMortalityDuration(dur)
        end
        bd:calculateOverallHealth()
    end)
    if sendDamage then pcall(sendDamage, player) end
    log(nameOf(player) .. ": Knox virus applied (" .. tostring(why or "unknown") .. ")")
    return true
end

-- Debug: infect or clear Knox virus on self for testing Selene's pact.
function L.setDebugKnox(player, enabled)
    if not (player and player.getBodyDamage) then return false end
    if not enabled then
        L.clearKnox(player)
        log(nameOf(player) .. ": Knox virus cleared (debug)")
        return true
    end
    return L.applyKnox(player, "debug")
end

-- Debug: clear a lycanthropy infection, pact lock and the cursed trait so a
-- tester can trigger any curse method again. Wounds heal like any wound.
function L.cure(player)
    local d = WTAGarou.GetData(player)
    d.lycanActive, d.lycanRevealed, d.lycanAt, d.lycanHours, d.lycanProgress, d.lycanSource = nil, nil, nil, nil, nil, nil
    d.knoxPactDecision, d.lastPactOfferAt = nil, nil
    d.cursedInit = nil
    if WTAGarou.HasCursedTraitRaw(player) then WTAGarou.TraitBundle.apply(player, true, "cursed") end
    log(nameOf(player) .. ": lycanthropy cured (debug)")
end

if Events and Events.OnWeaponHitCharacter then
    Events.OnWeaponHitCharacter.Add(function(attacker, target, weapon, damage)
        -- A multiplayer client does not own bodies; the server decides.
        if isClient and isClient() then return end
        L.queue(attacker, target)
    end)
end
if Events and Events.OnTick then
    Events.OnTick.Add(function() if #pending > 0 then L.resolve() end end)
end

-- Debug (admin / single player): /garou cursed, /garou uncursed, /garou bite [hours],
-- /garou spoofbite [hours|stop], /garou cure, /garou cursedrage [mode], /garou knox [off].
local function onDebug(module, command, player, args)
    if module ~= "WTAGarou" then return end
    if command ~= "DebugCursedTrait" and command ~= "DebugLycanBite" and command ~= "DebugSpoofBite"
        and command ~= "DebugLycanCure" and command ~= "DebugCursedRage" and command ~= "DebugKnox" then return end
    local allowed
    if WTAGarou.Access and WTAGarou.Access.privileged then allowed = WTAGarou.Access.privileged(player)
    else allowed = not (isServer and isServer()) end
    if not allowed then log("refused " .. command .. " from an unprivileged player"); return end
    args = args or {}
    if command == "DebugCursedTrait" then
        if WTAGarou.EnrollmentServer then WTAGarou.EnrollmentServer.grant(player, args.remove == true, "cursed") end
    elseif command == "DebugLycanBite" then
        if WTAGarou.HasGarouTraitRaw(player) then log("debug bite refused: Garou never get lycanthropy"); return end
        L.infect(player, tonumber(args.hours))
    elseif command == "DebugSpoofBite" then
        if args.stop then
            if not L.spoofStop(player, "cancelled") then spoofNotify(player, { status = "stopped", reason = "not_running", tries = 0 }) end
        else
            L.spoofStart(player, tonumber(args.hours))
        end
        return
    elseif command == "DebugCursedRage" then
        -- 0.5.5: switch the cursed human-form descent for the whole server.
        local C = WTAGarou.Cursed
        local mode = args.mode
        if mode ~= "threshold" and mode ~= "constant" then
            mode = C.DESCENT_MODE == "threshold" and "constant" or "threshold"
        end
        C.DESCENT_MODE = mode
        log("cursed Rage descent mode -> " .. mode)
        if WTAGarou.Net and WTAGarou.Net.ToClient then
            WTAGarou.Net.ToClient(player, "DebugCursedRage", { mode = mode })
        end
    elseif command == "DebugLycanCure" then
        L.cure(player)
        spoofNotify(player, { status = "cured" })
    elseif command == "DebugKnox" then
        local enable = args.enable ~= false
        L.setDebugKnox(player, enable)
        if WTAGarou.Net and WTAGarou.Net.ToClient then
            WTAGarou.Net.ToClient(player, "DebugKnox", { infected = enable })
        end
    end
    local d = WTAGarou.GetData(player)
    if WTAGarou.RageSyncArgs then WTAGarou.Net.ToClient(player, "RageSync", WTAGarou.RageSyncArgs(d)) end
end
if Events and Events.OnClientCommand then Events.OnClientCommand.Add(onDebug) end
if WTAGarou.Net and WTAGarou.Net.RegisterServerHandler then WTAGarou.Net.RegisterServerHandler(onDebug) end

return L
