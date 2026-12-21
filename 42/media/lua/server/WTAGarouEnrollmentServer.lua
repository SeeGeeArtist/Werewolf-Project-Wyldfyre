-- A narrow, self-only opt-in, NOT a way around Debug* permissions.
require "WTAGarouNet"
require "WTAGarouTraitBundle"
require "WTAGarouIdentityLedger"
WTAGarou.EnrollmentServer = WTAGarou.EnrollmentServer or {}
local E = WTAGarou.EnrollmentServer
local function alive(player)
    return player and player.isDead and not player:isDead()
end
-- 0.5.4: the offer lists only the werewolf kinds the host allows
-- (AllowGarouTrait / AllowCursedTrait). Neither allowed = no offer.
local function kindAllowed(kind)
    if kind == "cursed" then return WTAGarou.Settings.AllowCursed() end
    if kind == "garou" then return WTAGarou.Settings.AllowGarou() end
    return false
end
E.kindAllowed = kindAllowed
local function offeredKinds()
    return { garou = kindAllowed("garou"), cursed = kindAllowed("cursed") }
end
local function enabled()
    if SandboxVars and SandboxVars.WTAGarou and SandboxVars.WTAGarou.AllowWerewolfOptIn == false then return false end
    local k = offeredKinds()
    return k.garou or k.cursed
end
E.enabled = enabled
local function reply(player, status, reason, kind)
    local d = WTAGarou.GetData(player)
    local k = offeredKinds()
    WTAGarou.Net.ToClient(player, "WerewolfEnrollment", {
        status = status, reason = reason, decision = d.werewolfOfferDecision,
        kind = kind or d.werewolfOfferKind, offerGarou = k.garou, offerCursed = k.cursed,
    })
end
-- Any werewolf trait or a lycanthropy bite on the save, allowed or not.
local function alreadyWerewolf(player)
    local d = WTAGarou.GetData(player)
    return WTAGarou.HasGarouTraitRaw(player) or WTAGarou.HasCursedTraitRaw(player) or d.lycanActive == true
end

-- Also used inside the existing privileged DebugTrait branch.
-- kind: "garou" (default) or "cursed".
function E.grant(player, removing, kind)
    if not alive(player) then return false end
    kind = kind == "cursed" and "cursed" or "garou"
    local ok, changed = WTAGarou.TraitBundle.apply(player, removing, kind)
    if not ok then reply(player, "error", changed, kind); return false end
    local d = WTAGarou.GetData(player)
    if kind == "garou" then d.isGarou = not removing end
    if kind == "cursed" and removing then d.lycanActive, d.lycanRevealed, d.lycanAt, d.lycanHours = nil, nil, nil, nil end
    d.werewolfOfferDecision = removing and "declined" or "accepted"
    d.werewolfOfferKind = (not removing) and kind or nil
    WTAGarou.IdentityLedger.record(player)
    -- B42.21 SyncXp is client -> server ONLY. Do not call it here or
    -- depend on an ordinary user's client sending a vanilla stats packet.
    -- Mirror the server-approved native change through the addressed reply.
    reply(player, removing and "removed" or "accepted", nil, kind)
    return true
end

function E.handle(module, command, player, args)
    if module ~= "WTAGarou" then return end
    if command ~= "RequestWerewolfOffer" and command ~= "AnswerWerewolfOffer" then return end
    if not alive(player) then return end
    args = args or {}
    -- Next update: a respawned character that is the same person keeps the
    -- earlier answer (a human who said No is not offered again).
    WTAGarou.IdentityLedger.reconcile(player)
    local d = WTAGarou.GetData(player)
    if command == "RequestWerewolfOffer" then
        if d.werewolfOfferDecision == "accepted" then
            -- Reconnect repair, idempotent. Saves from before 0.5.4 have no kind.
            local kind = d.werewolfOfferKind or "garou"
            if kindAllowed(kind) then E.grant(player, false, kind) else reply(player, "existing") end
        elseif alreadyWerewolf(player) then
            d.werewolfOfferDecision = d.werewolfOfferDecision or "existing"
            reply(player, "existing")
        elseif d.werewolfOfferDecision then
            reply(player, "declined")
        elseif not enabled() then
            reply(player, "disabled")
        else
            -- Showing a prompt is not a saved decision.
            reply(player, "offer")
        end
        return
    end
    -- No incoming argument can select another player, trait, XP amount or role.
    if type(args.accept) ~= "boolean" then reply(player, "error", "Choose Yes or No."); return end
    if not args.accept then
        if d.werewolfOfferDecision == "accepted" or alreadyWerewolf(player) then
            reply(player, "existing") -- stale No cannot undo a grant
        else
            d.werewolfOfferDecision = "declined"
            WTAGarou.IdentityLedger.record(player)
            reply(player, "declined")
        end
        return
    end
    if alreadyWerewolf(player) then reply(player, "existing"); return end
    if not enabled() then
        reply(player, "disabled", "Werewolf opt-in is disabled by the host.")
        return
    end
    -- Old clients send no kind: Garou when allowed, else the only kind left.
    local kind = args.kind
    if kind == nil then kind = kindAllowed("garou") and "garou" or "cursed" end
    if kind ~= "garou" and kind ~= "cursed" then reply(player, "error", "Choose a werewolf kind."); return end
    if not kindAllowed(kind) then
        reply(player, "disabled", (kind == "cursed" and "Cursed werewolves" or "Garou werewolves")
            .. " are disabled by the host.")
        return
    end
    E.grant(player, false, kind)
end
Events.OnClientCommand.Add(E.handle)
WTAGarou.Net.RegisterServerHandler(E.handle)
return E
