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

-- Next update: the Dec 16 playtest: two Berserker corpses stayed human ("fur sheet ... is not
-- loaded yet") because the corpse fur sheet only started loading at the moment of death, and
-- the corpse is drawn about 20 ms later. The sheet is now requested when a Berserker is first
-- dressed (and for the coat of every Berserker that is announced), long before it can die.
C.corpseSheets = C.corpseSheets or {}
function C.preloadCorpseSheet(path)
    if type(path) ~= "string" or path == "" or C.corpseSheets[path] then return end
    C.corpseSheets[path] = true
    local sheet = string.gsub(path, "WTAGarou_Wolf", "WTAGarou_CrinosCorpse")
    if sheet == path or not getTexture then return end
    pcall(getTexture, sheet)
    S.Log("preloading the Berserker corpse sheet " .. sheet)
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
    -- Next update: the Dec 13 test showed Berserker looks on Bandits and plain
    -- zombies. Name what the look is going onto, once per zombie, so a reused
    -- online id shows up in the log (a Bandits member carries a brainId).
    if st.attempts == 1 then
        local outfit, brain = "?", "no"
        pcall(function() outfit = tostring(z:getOutfitName()) end)
        pcall(function() local md = z:getModData(); if md and md.brainId ~= nil then brain = "yes" end end)
        S.Log(string.format("look %s: going onto a zombie with outfit=%s, bandit brain=%s", tostring(S.Key(z)), outfit, brain))
    end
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
        C.preloadCorpseSheet(entry.path or default.path)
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
    pcall(function() z:clearVariable("bWTASavageStrike") end)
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
    if v and (v.mode == "wolf" or st.variant == "Crinos") and J and J.markSavageCorpse then
        local entry = coatEntry(st.coat)
        local x, y, zz = 0, 0, 0
        pcall(function() x, y, zz = z:getX(), z:getY(), z:getZ() end)
        pcall(J.markSavageCorpse, x, y, zz, st.variant, entry.path or "", v.scale or 1)
        log(z, string.format("died as %s; corpse look registered locally at %.1f,%.1f", tostring(st.variant), x, y))
    end
end

-- December 20 diagnostic (not a fix): plain zombies looked like a Berserker or a
-- Near-Wolf but moved like zombies. If a savage's record outlives its zombie,
-- the engine may hand that online id to a new plain zombie and it would be
-- dressed from the stale record. Every 30 s, at most 20 lines: how many records
-- this client holds, and how many of them are a loaded zombie right now. A key
-- found on two zombies at once is listed too. Remove once solved.
C.DIAG = false   -- off by default; set true to log the registry again
C.DIAG_MAX = 20
C.diagLines = C.diagLines or 0
function C.diagRegistry(found, t)
    if not C.DIAG or C.diagLines >= C.DIAG_MAX then return end
    if C.diagAt and t - C.diagAt < 30000 then return end
    C.diagAt = t
    local total, loaded, stale, dup = 0, 0, {}, {}
    for key in pairs(S.Registry) do
        total = total + 1
        if found[key] then loaded = loaded + 1 else stale[#stale + 1] = tostring(key) end
    end
    for key, n in pairs(found) do if n > 1 then dup[#dup + 1] = tostring(key) end end
    if total == 0 then return end
    if #stale == 0 and #dup == 0 and C.diagLines > 0 then return end
    C.diagLines = C.diagLines + 1
    S.Log(string.format("diag registry: %d record(s), %d on a loaded zombie, not loaded: [%s], on two zombies: [%s]",
        total, loaded, table.concat(stale, ","), table.concat(dup, ",")))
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
    local found = {}
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        local key = S.Key(z)
        local rec = key ~= nil and S.Registry[key] or nil
        if rec then
            found[key] = (found[key] or 0) + 1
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
    C.diagRegistry(found, t)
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
            -- Next update: first 40 only; shows whether a Berserker's record reached this client.
            C.syncLogs = (C.syncLogs or 0) + 1
            if C.syncLogs <= 40 then S.Log(string.format("sync %s: %s", tostring(e.id), tostring(e.variant))) end
            S.Registry[e.id] = { variant = e.variant, coat = e.coat, tx = e.tx, ty = e.ty, tz = e.tz,
                                 targets = e.targets, hunt = e.hunt == true, packId = e.packId, persist = e.persist == true, owner = e.owner,
                                 rx = e.rx, ry = e.ry, rz = e.rz, rpn = e.rpn,
                                 rallyAt = e.rx and S.NowMs() or nil }
        end
    elseif command == "Persist" then
        -- A Knox-turned player's savage is an ordinary savage again (server/WTAGarouSavageServer.lua D.persistTick).
        local rec = S.Registry[args.id]
        if rec then rec.persist = args.persist == true end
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
        C.corpses[#C.corpses + 1] = { x = args.x, y = args.y, z = args.z or 0, variant = args.variant, earTaken = args.earTaken, fangTaken = args.fangTaken }
        if #C.corpses > 60 then table.remove(C.corpses, 1) end
    elseif command == "EarTaken" then
        -- Next update: the ear of this corpse is gone (the client cannot read a corpse's mod data in multiplayer).
        for _, c in ipairs(C.corpses or {}) do
            if math.abs(c.x - args.x) <= 1.6 and math.abs(c.y - args.y) <= 1.6 then c.earTaken = true end
        end
    elseif command == "FangTaken" then
        -- Next update: the fangs of this corpse are gone (same reason as EarTaken).
        for _, c in ipairs(C.corpses or {}) do
            if math.abs(c.x - args.x) <= 1.6 and math.abs(c.y - args.y) <= 1.6 then c.fangTaken = true end
        end
    elseif command == "CorpseLook" then
        -- Draw this savage's corpse as a wolf (Wolf and Near-Wolf) or in Crinos fur (Berserker).
        local v = S.VARIANTS[args.variant]
        local J = WTAGarouJava
        if v and (v.mode == "wolf" or args.variant == "Crinos") and J and J.markSavageCorpse then
            local entry = coatEntry(args.coat)
            pcall(J.markSavageCorpse, args.x, args.y, args.z or 0, args.variant, entry.path or "", v.scale or 1)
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
            local say = WTAGarou.HaloLog or WTAGarou.Halo
            if say then say(p, S.HowlText(args.dir), 0.75, 0.85, 1.0) end
            local d = tonumber(args.dist) or 55
            local ang = tonumber(args.bearing) or 0
            C.playAt(S.HOWL_SOUND, p:getX() + math.cos(ang) * d, p:getY() + math.sin(ang) * d, p:getZ())
        end
    elseif command == "AdminReply" then
        if S.Admin and S.Admin.onReply then S.Admin.onReply(args) end
    elseif command == "Bark" then
        if args.sound and args.x and args.y then C.playAt(args.sound, args.x, args.y, args.z or 0) end
    elseif command == "NpcCorpse" then
        -- 0.6.0: a zombie with an NPC mark died here; the Devour menu reads this (client/WTAGarouDevour.lua).
        if WTAGarou.DevourClient and WTAGarou.DevourClient.onNpcCorpse then WTAGarou.DevourClient.onNpcCorpse(args) end
    elseif command == "Devoured" then
        -- 0.6.0: the server finished a Devour Corpse (client/WTAGarouDevour.lua).
        if WTAGarou.DevourClient and WTAGarou.DevourClient.onDevoured then WTAGarou.DevourClient.onDevoured(args) end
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
