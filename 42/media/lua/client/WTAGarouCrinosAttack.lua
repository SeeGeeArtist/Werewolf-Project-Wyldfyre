-- 0.4.50: presentation only. Keep native shove collision/damage/knockback,
-- but let the Crinos-only shove node play the human one-handed swing.
-- 0.4.69: only for the attack button. Vanilla turns a bare-hands attack into
-- a shove (doShove forced true), so isDoShove() cannot tell the spacebar
-- shove from ctrl+click; Java CrinosSwingRuntime decides per press from
-- IsoPlayer.meleePressed and writes SWING_VARIABLE. Spacebar: vanilla shove
-- node and vanilla audio. Attack button: one-handed swing + club hit sound.
WTAGarou = WTAGarou or {}
WTAGarou.CrinosAttack = WTAGarou.CrinosAttack or {}
local Attack = WTAGarou.CrinosAttack
Attack.VARIABLE = "WTAGarouCrinosUnarmed"
Attack.SWING_VARIABLE = "WTAGarouCrinosSwing"
-- 0.4.72: unarmed contact audio per beast form (Oct 18 request): the Crinos
-- claws sound like a zombie scratch, the wolf jaws like a zombie bite; every
-- unarmed hit except the stomp (isAimAtFloor), spacebar shove included.
-- Verified B42 SoundKey.ZOMBIE_SCRATCH / ZOMBIE_BITE event names (the ones
-- BodyDamage plays when a zombie lands them), not file paths. Never ask
-- getSound() to auto-create a missing sound: isKnownSound first, fail closed.
-- Next update: Near-Human (Glabro) has claws too. It uses the same one-handed
-- swing node and the same scratch sound as the Berserker war form (Crinos).
-- Glabro flings no blood (no entry in Attack.BLOOD) and its damage is unchanged.
Attack.HIT_SOUNDS = { Crinos = "ZombieScratch", Glabro = "ZombieScratch", Hispo = "ZombieBite", Lupus = "ZombieBite" }
-- Forms whose empty-handed attack-button swing plays the one-handed claw node.
Attack.CLAW_FORMS = { Crinos = true, Glabro = true }
Attack.HIT_SOUND = Attack.HIT_SOUNDS.Crinos   -- kept for older callers/tests
-- 0.4.72: those hits also fling blood (vanilla bare hands never do: the
-- BareHands script has no SplatBloodOnNoDeath, so IsoGameCharacter.Hit
-- skips splatBlood(2, 0.2) for them). Presentation only on the attacker's
-- client, exactly like vanilla's no-death splat; honours the BloodLevel
-- sandbox option (off at 1 = None). `scratch` adds a torn-clothing blood
-- decal on the zombie (IsoGameCharacter.addBlood scratched=true).
Attack.BLOOD = {
    Crinos = { splats = 3, dist = 2, alpha = 0.30, scratch = true },
    Hispo  = { splats = 2, dist = 2, alpha = 0.30, scratch = false },
    Lupus  = { splats = 1, dist = 2, alpha = 0.25, scratch = false },
}

local function bloodLevel()
    local ok, v = pcall(function()
        local o = getSandboxOptions and getSandboxOptions():getOptionByName("BloodLevel")
        return o and o:getValue()
    end)
    if ok and tonumber(v) then return tonumber(v) end
    return 3
end

-- Splatter for one unarmed hit. Returns the number of floor splats made.
function Attack.flingBlood(zombie, form)
    local cfg = zombie and Attack.BLOOD[form]
    if not cfg then return 0 end
    local level = bloodLevel()
    if level <= 1 then return 0 end
    local splats = cfg.splats
    if level == 2 then splats = math.max(1, math.floor(splats / 2))
    elseif level == 4 then splats = splats * 2
    elseif level >= 5 then splats = splats * 3 end
    local made = 0
    for _ = 1, splats do
        local ok = pcall(function() zombie:splatBlood(cfg.dist, cfg.alpha) end)
        if ok then made = made + 1 end
    end
    pcall(function() zombie:addBlood(nil, cfg.scratch == true, false, false) end)
    return made
end
local forms = setmetatable({}, {__mode="k"})
local warnedSound = {}
local diagnosticCounts=setmetatable({}, {__mode="k"})
local diagnosticPending=setmetatable({}, {__mode="k"})

-- Next update: only the primary hand has to be empty, since it is the one that
-- swings. Something carried in the off hand no longer turns the claws off. A
-- two-handed weapon fills the primary hand too, so it still does.
local function primaryFree(player)
    return player and player.getPrimaryHandItem and player:getPrimaryHandItem() == nil
end

-- Visual.refresh supplies local form or the validated remote snapshot form.
function Attack.refresh(player, form)
    if not player then return end
    forms[player] = form
    if player.setVariable then
        local enabled = Attack.CLAW_FORMS[form] == true and primaryFree(player)
            and not (player.isDead and player:isDead())
            and not (player.getVehicle and player:getVehicle())
        player:setVariable(Attack.VARIABLE, enabled == true)
        -- Remote Crinos: no input to read, so observers see the swing for
        -- every unarmed attack. Local: Java decides per press and this
        -- function runs every OnPlayerUpdate (Visual.refresh), so it must
        -- NOT touch the flag while the override is live -- 0.4.69 cleared
        -- it here each frame, the claw node started on the press frame and
        -- lost to ShoveAim one frame later (Oct 18 recorder). Only a form
        -- change / disabled override clears a stale decision.
        local remote = player.isLocalPlayer and not player:isLocalPlayer()
        if remote then
            player:setVariable(Attack.SWING_VARIABLE, enabled == true)
        elseif not enabled then
            player:setVariable(Attack.SWING_VARIABLE, false)
        end
    end
end

function Attack.swinging(player)
    if not (player and player.getVariableBoolean) then return false end
    local ok, v = pcall(player.getVariableBoolean, player, Attack.SWING_VARIABLE)
    return ok and v == true
end

function Attack.clear(player)
    Attack.refresh(player, nil)
    if player then diagnosticPending[player]=nil end
end

-- Only collect evidence; don't force a clip or change the existing gate.
-- Wait two local updates after the swing event so selection can settle.
function Attack.onSwing(player)
    if not (player and player.isLocalPlayer and player:isLocalPlayer()
            and forms[player]=="Crinos" and primaryFree(player)
            and not (player.isAimAtFloor and player:isAimAtFloor())) then return end
    if (diagnosticCounts[player] or 0)>=2 or diagnosticPending[player] then return end
    diagnosticCounts[player]=(diagnosticCounts[player] or 0)+1
    diagnosticPending[player]=2
end
function Attack.updateDiagnostic(player)
    local ticks=diagnosticPending[player]
    if not ticks then return end
    if ticks>1 then diagnosticPending[player]=ticks-1; return end
    diagnosticPending[player]=nil
    if forms[player]~="Crinos" or not primaryFree(player) then return end
    local ok,status=pcall(function()
        if WTAGarouJava and WTAGarouJava.debugCrinosAttack then
            return WTAGarouJava.debugCrinosAttack(player)
        end
        return "diagnostic bridge unavailable; expected Java 0.4.52"
    end)
    print("[WTAGarou][CrinosAttackDiag] "..(ok and tostring(status) or "diagnostic call failed"))
end

function Attack.onEquip(player)
    -- Also covers remote equipment changes between snapshot polls.
    Attack.refresh(player, forms[player])
end

-- 0.5.9 follow-up: why a hit on a zombie by a local player did not scratch.
-- Logged for the first few, so a test log shows which condition skipped it.
local function skipReason(player, weapon)
    if not (player and player.isLocalPlayer and player:isLocalPlayer() and player.getModData) then return "not a local player" end
    if not primaryFree(player) then return "primary hand not empty" end
    if not (player.isDead and not player:isDead()) then return "dead" end
    if not (player.isAimAtFloor and not player:isAimAtFloor()) then return "stomp" end
    if not (player.isDoShove and player:isDoShove()) then return "isDoShove false" end
    if not (weapon and weapon.getType and weapon:getType() == "BareHands") then return "weapon is not BareHands" end
    return nil
end

function Attack.onHitZombie(zombie, player, bodyPart, weapon)
    local why = skipReason(player, weapon)
    if why then
        local d = player and player.getModData and player:getModData()
        if d and d.WTAGarou and d.WTAGarou.form == "Crinos" and why ~= "primary hand not empty" and why ~= "stomp" then
            Attack.skipLogs = (Attack.skipLogs or 0) + 1
            if Attack.skipLogs <= 8 then
                print("[WTAGarou][CrinosAttack] hit on a zombie did not scratch: " .. why)
            end
        end
        return
    end
    local md = player:getModData()
    local data = md and md.WTAGarou
    local sound = data and Attack.HIT_SOUNDS[data.form]
    if not (sound and WTAGarou.HasGarouTrait and WTAGarou.HasGarouTrait(player)) then return end
    if (player.getVehicle and player:getVehicle())
            or (player.isDoGrapple and player:isDoGrapple())
            or (player.isPerformingGrappleGrabAnimation and player:isPerformingGrappleGrabAnimation()) then return end
    Attack.flingBlood(zombie, data.form)
    local ok, known = pcall(function()
        return GameSounds and GameSounds.isKnownSound and GameSounds.isKnownSound(sound)
    end)
    if not ok or not known then
        if not warnedSound[sound] then
            warnedSound[sound] = true
            print("[WTAGarou][CrinosAttack] hit event " .. tostring(sound) .. " unavailable in this installation; leaving audio unchanged.")
        end
        return
    end
    -- Native bank event uses normal SFX volume, not the custom OGG correction.
    -- Only the local attacker starts it; native emitter handles MP replication.
    -- 0.5.9 follow-up: the character emitter does not start a sound that is
    -- still playing, so with swings closer together than the clip is long
    -- only every other hit scratched. Stop the old instance first so every
    -- hit makes its own sound. The first few are logged to show if it was
    -- still playing.
    local em
    pcall(function() em = player.getEmitter and player:getEmitter() end)
    local wasPlaying = false
    if em then
        pcall(function() wasPlaying = em.isPlaying and em:isPlaying(sound) == true end)
        if wasPlaying then pcall(function() em:stopSoundByName(sound) end) end
    end
    Attack.hitSoundLogs = (Attack.hitSoundLogs or 0) + 1
    if Attack.hitSoundLogs <= 12 then
        print(string.format("[WTAGarou][CrinosAttack] hit sound %s; the last one %s", tostring(sound),
            wasPlaying and "was still playing and was stopped" or "had finished"))
    end
    if player.playSound then player:playSound(sound) end
end

if Events then
    if Events.OnEquipPrimary then Events.OnEquipPrimary.Add(Attack.onEquip) end
    if Events.OnEquipSecondary then Events.OnEquipSecondary.Add(Attack.onEquip) end
    if Events.OnHitZombie then Events.OnHitZombie.Add(Attack.onHitZombie) end
    if Events.OnWeaponSwing then Events.OnWeaponSwing.Add(Attack.onSwing) end
    if Events.OnPlayerUpdate then Events.OnPlayerUpdate.Add(Attack.updateDiagnostic) end
end
return Attack
