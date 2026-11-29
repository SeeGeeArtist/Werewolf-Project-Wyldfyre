--[[
    WTAGarou - Savage Werewolf: client side (feature/savage-werewolf)

    - Distant howl and halo text when a summon starts.
    - Bark playback (the server adds the world noise that pulls zombies in).
    - Knockdown of the local player after a hard hit.
    - Registry mirror: "Sync", "Hunt" and "Gone" commands from the server.
    - Look: a savage is a plain zombie underneath. This file re-skins every
      registered savage through the WTAGarouJava helpers:
          Wolf, Near-Wolf   WTAGarouJava.setWolf + coat texture
          Berserker         WTAGarouJava.setCrinosCosmeticsScaled (body,
                            wolf head, digitigrade legs, tail)
          all               WTAGarouJava.setScale (variant model scale)
      Those helpers were written for players and take any character object.
      Whether they take effect on a zombie is NOT verified. Each result is
      logged once per zombie as [WTAGarou][Savage] look ... so a test run shows
      what happened. Nothing here throws if the Java side is missing.
]]

require "WTAGarouDefinitions"
require "WTAGarouWolfCoats"
require "WTAGarouSavage"

local S = WTAGarou.Savage
S.Client = S.Client or {}
local C = S.Client

C.applied = C.applied or setmetatable({}, { __mode = "k" })
local lastScan = 0

local function localPlayers()
    local out = {}
    for i = 0, (getNumActivePlayers and getNumActivePlayers() or 1) - 1 do
        local p = getSpecificPlayer(i)
        if p then out[#out + 1] = p end
    end
    return out
end

-- ---------------------------------------------------------------------------
-- Sound at a point in the world
-- ---------------------------------------------------------------------------
function C.playAt(name, x, y, z)
    -- Next update: log-only entry for the sound audit (a free emitter has no character).
    if WTAGarouJava and WTAGarouJava.auditWorldSound then pcall(WTAGarouJava.auditWorldSound, name) end
    local ok = pcall(function()
        local em = getWorld():getFreeEmitter(x, y, z)
        em:playSound(name)
    end)
    if ok then return true end
    return pcall(function()
        local cell = getCell()
        local sq = cell and cell:getGridSquare(math.floor(x), math.floor(y), math.floor(z))
        if sq then getSoundManager():PlayWorldSound(name, sq, 0, 200, 1, false) end
    end)
end

-- ---------------------------------------------------------------------------
-- Look
-- ---------------------------------------------------------------------------
local function coatEntry(coat)
    local coats = WTAGarou.WolfCoats or {}
    return coats[coat] or coats.default or {}, coats.default or {}
end

local function strip(z)
    pcall(function() z:getItemVisuals():clear() end)
    pcall(function() z:resetModelNextFrame() end)
end

local function log(z, text)
    S.Log("look " .. tostring(S.Key(z)) .. ": " .. text)
end

function C.applyLook(z, rec)
    local J = WTAGarouJava
    local v = S.VARIANTS[rec.variant]
    if not (J and v) then return end
    local st = C.applied[z]
    local t = S.NowMs()
    if st and st.result == "ready" then return end
    if st and t < st.retry then return end
    if st and st.attempts >= 60 then return end
    st = st or { attempts = 0, key = rec.variant .. ":" .. tostring(rec.coat), variant = rec.variant, coat = rec.coat }
    st.attempts = st.attempts + 1
    st.retry = t + 1000
    local result = "no-java-call"
    local entry, default = coatEntry(rec.coat)
    if v.mode == "wolf" and J.setWolf then
        local ok, r = pcall(J.setWolf, z, true)
        result = ok and tostring(r) or "failed"
        if J.setWolfTexture and entry.path then pcall(J.setWolfTexture, z, entry.path)
        elseif J.setWolfCoat then pcall(J.setWolfCoat, z, rec.coat) end
        -- Next update: Lupus and Hispo savages step with the wolf step bank, at
        -- the player form's step volume. The zombie's own step is skipped for
        -- any savage that has a step sound (SavageStepPatch), so no human-shoe
        -- zombie steps are heard under a wolf. spotMul stays 1.0: a savage is
        -- not something zombies look for.
        local wst = (WTAGarou.Stealth or {})[rec.variant]
        if J.setNoise and wst and wst.wolfSteps and WTAGarou.Stealth.STEP_SOUND then
            pcall(J.setNoise, z, wst.footstepMul or 1.0, 1.0, 1.0, false, WTAGarou.Stealth.STEP_SOUND)
        end
    elseif v.mode == "crinos" and (J.setCrinosCosmeticsScaled or J.setCrinosCosmeticsParts) then
        local body = entry.crinosBody or default.crinosBody
        local head = entry.crinosHead or default.crinosHead
        local legs = entry.crinosLegs or default.crinosLegs or ""
        local tail = entry.crinosTail or default.crinosTail or ""   -- Berserker: always legs and tail
        local hs = WTAGarou.WolfHeadScaleFor and WTAGarou.WolfHeadScaleFor("Crinos") or 0.6
        local ok, r
        if J.setCrinosCosmeticsScaled then
            ok, r = pcall(J.setCrinosCosmeticsScaled, z, true, body, head, legs, tail, hs)
        else
            ok, r = pcall(J.setCrinosCosmeticsParts, z, true, body, head, legs, tail)
        end
        result = ok and tostring(r) or "failed"
        -- Next update: the same Crinos step layer, with the same volume numbers,
        -- as a player Crinos (WTAGarou.Stealth.Crinos). A zombie's own step stays.
        local st = (WTAGarou.Stealth or {}).Crinos
        if J.setNoise and st and st.stepLayer then
            pcall(J.setNoise, z, st.footstepMul or 1.0, st.spotMul or 1.0, st.spotMulSneaking or 1.0, false, st.stepLayer)
        end
    end
    if J.setScale then pcall(J.setScale, z, v.scale) end
    strip(z)
    if st.result ~= result then log(z, string.format("%s (%s) -> %s, attempt %d", rec.variant, tostring(rec.coat), result, st.attempts)) end
    st.result = result
    C.applied[z] = st
end

function C.revertLook(z)
    local J = WTAGarouJava
    C.applied[z] = nil
    pcall(function() z:clearVariable("bWTASavage") end)
    pcall(function() z:clearVariable("WTASavagePace") end)
    pcall(function() z:clearVariable("WTASavageAtkPace") end)
    pcall(function() z:clearVariable("WTASavageAtkMissPace") end)
    if S.Brain and S.Brain.unmarkJava then S.Brain.unmarkJava(z) end
    if not J then return end
    if J.setWolf then pcall(J.setWolf, z, false) end
    if J.setCrinosCosmeticsScaled then pcall(J.setCrinosCosmeticsScaled, z, false, "", "", "", "", 0.6) end
    if J.clearScale then pcall(J.clearScale, z) end
    if J.clearStealth then pcall(J.clearStealth, z) end
    pcall(function() z:resetModelNextFrame() end)
end

-- Next update: a savage that just died keeps its wolf or Crinos look while its
-- death animation plays. Before this the server's "Gone" turned it back into a
-- plain zombie for the fall, and a Crinos stayed a zombie corpse. The server
-- marks the message died = true; a despawn is still reverted at once.
C.dying = C.dying or {}            -- key -> time of the died "Gone"
C.DYING_KEEP_MS = 120000

function C.keepDying(z, key)
    local st = C.applied[z]
    local J = WTAGarouJava
    if not st or st.corpseSent then return end
    local dead = false
    pcall(function() dead = z:isDead() or z:getHealth() <= 0 end)
    if not dead then return end
    st.corpseSent = true
    local v = S.VARIANTS[st.variant]
    if v and v.mode == "wolf" and J and J.markSavageCorpse then
        local entry = coatEntry(st.coat)
        local x, y, zz = 0, 0, 0
        pcall(function() x, y, zz = z:getX(), z:getY(), z:getZ() end)
        pcall(J.markSavageCorpse, x, y, zz, st.variant, entry.path or "", v.scale)
        log(z, string.format("died as %s; corpse look registered locally at %.1f,%.1f", tostring(st.variant), x, y))
    end
end

-- Twice a second: look at the loaded zombies, dress savages, undress ex-savages.
function C.scan()
    local t = S.NowMs()
    if t - lastScan < 500 then return end
    lastScan = t
    local cell = getCell and getCell()
    if not cell then return end
    -- Kahlua has no next(); pairs() with an early exit does the same job.
    local any = false
    for _ in pairs(S.Registry) do any = true; break end
    if not any then for _ in pairs(C.applied) do any = true; break end end
    if not any then return end
    local ok, list = pcall(function() return cell:getZombieList() end)
    if not ok or not list then return end
    local seen = {}
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        local key = S.Key(z)
        local rec = key ~= nil and S.Registry[key] or nil
        if rec then
            -- Also true for zombies another client owns: the network animation
            -- nodes read this variable.
            if S.Brain and S.Brain.setPace then S.Brain.setPace(z, rec.variant)
            else pcall(function() z:setVariable("bWTASavage", true) end) end
            C.applyLook(z, rec)
        elseif C.applied[z] then
            local diedAt = key ~= nil and C.dying[key] or nil
            if diedAt and t - diedAt < C.DYING_KEEP_MS then
                C.keepDying(z, key)
            else
                C.revertLook(z)
            end
        end
        seen[z] = true
    end
    -- Zombies that left the list (a dead one becomes a corpse) are forgotten.
    local gone = {}
    for z in pairs(C.applied) do if not seen[z] then gone[#gone + 1] = z end end
    for _, z in ipairs(gone) do C.applied[z] = nil end
    for key, at in pairs(C.dying) do if t - at >= C.DYING_KEEP_MS then C.dying[key] = nil end end
end

-- ---------------------------------------------------------------------------
-- Commands from the server
-- ---------------------------------------------------------------------------
function C.onCommand(command, args)
    args = args or {}
    if command == "Sync" then
        if args.full then for k in pairs(S.Registry) do S.Registry[k] = nil end end
        for _, e in ipairs(args.list or {}) do
            S.Registry[e.id] = { variant = e.variant, coat = e.coat, tx = e.tx, ty = e.ty, tz = e.tz,
                                 targets = e.targets, hunt = e.hunt == true, packId = e.packId,
                                 rx = e.rx, ry = e.ry, rz = e.rz, rpn = e.rpn,
                                 rallyAt = e.rx and S.NowMs() or nil }
        end
    elseif command == "Hunt" then
        local rec = S.Registry[args.id]
        if rec then rec.hunt = true end
    elseif command == "Engage" then
        -- A packmate is in a fight: every member of the pack heads there.
        local t = S.NowMs()
        for key, r in pairs(S.Registry) do
            if (args.pack ~= nil and r.packId == args.pack) or key == args.from then
                r.hunt = true
                r.rx, r.ry, r.rz, r.rpn, r.rallyAt = args.x, args.y, args.z, args.pn, t
            end
        end
    elseif command == "Gone" then
        S.Registry[args.id] = nil
        if args.died then C.dying[args.id] = S.NowMs() end
    elseif command == "Corpse" then
        -- A savage died: remember where, so the butcher menu knows the body.
        C.corpses = C.corpses or {}
        C.corpses[#C.corpses + 1] = { x = args.x, y = args.y, z = args.z or 0, variant = args.variant }
        if #C.corpses > 60 then table.remove(C.corpses, 1) end
    elseif command == "CorpseLook" then
        -- Draw this savage's corpse as a wolf (Wolf and Near-Wolf only).
        local v = S.VARIANTS[args.variant]
        local J = WTAGarouJava
        if v and v.mode == "wolf" and J and J.markSavageCorpse then
            local entry = coatEntry(args.coat)
            pcall(J.markSavageCorpse, args.x, args.y, args.z or 0, args.variant, entry.path or "", v.scale)
        end
    elseif command == "CorpseGone" then
        if WTAGarouJava and WTAGarouJava.forgetSavageCorpse then pcall(WTAGarouJava.forgetSavageCorpse, args.x, args.y) end
        for i = #(C.corpses or {}), 1, -1 do
            local c = C.corpses[i]
            if math.abs(c.x - args.x) <= 1.6 and math.abs(c.y - args.y) <= 1.6 then table.remove(C.corpses, i) end
        end
    elseif command == "Howl" then
        -- args.user names the player this howl is for. On a split-screen
        -- machine only that player gets it; with no match, everyone local does.
        -- args.dir is the compass direction from this player to the spawn
        -- spot and args.bearing is the same direction as an angle, so the
        -- sound and the text agree.
        local mine, all = {}, localPlayers()
        for _, p in ipairs(all) do
            local ok, name = pcall(function() return p:getUsername() end)
            if args.user and ok and name == args.user then mine[#mine + 1] = p end
        end
        if #mine == 0 then mine = all end
        for _, p in ipairs(mine) do
            if WTAGarou.Halo then WTAGarou.Halo(p, S.HowlText(args.dir), 0.75, 0.85, 1.0) end
            local d = tonumber(args.dist) or 55
            local ang = tonumber(args.bearing) or 0
            C.playAt(S.HOWL_SOUND, p:getX() + math.cos(ang) * d, p:getY() + math.sin(ang) * d, p:getZ())
        end
    elseif command == "AdminReply" then
        if S.Admin and S.Admin.onReply then S.Admin.onReply(args) end
    elseif command == "Bark" then
        if args.sound and args.x and args.y then C.playAt(args.sound, args.x, args.y, args.z or 0) end
    elseif command == "Knock" then
        local p = getPlayer and getPlayer()
        if p then
            pcall(function()
                p:clearVariable("BumpFallType")
                p:setBumpType("stagger")
                p:setBumpDone(false)
                p:setBumpFall(true)
                p:setBumpFallType("pushedFront")
                p:reportEvent("wasBumped")
            end)
        end
    end
end

S.clientHandler = C.onCommand

if Events then
    if Events.OnServerCommand then
        Events.OnServerCommand.Add(function(module, command, args)
            if module == S.MODULE then C.onCommand(command, args) end
        end)
    end
    if Events.OnTick then Events.OnTick.Add(C.scan) end
    -- Joining a running server: ask for the savages already out there.
    if Events.OnGameStart then
        Events.OnGameStart.Add(function()
            if isClient() then S.ToServer(getPlayer(), "Hello", {}) end
        end)
    end
end
