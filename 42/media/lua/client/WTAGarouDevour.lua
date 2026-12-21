--[[
    WTAGarou - Devour Corpse, client half (0.6.0, feature/savage-werewolf)

    Right-click a corpse as a Garou or a surfaced cursed werewolf in Glabro,
    Crinos, Hispo or Lupus form: "Devour Corpse". The entry is greyed out
    while the stomach-full moodle (Well Fed, "FoodEaten") is showing, and
    absent in Homid form, for a Homid-only character, and when the sandbox
    switch WTAGarou.DevourCorpse is off. The timed action walks next to the
    corpse, plays the same feed animation as butchering, and rolls sounds
    while it runs: the form's growl, or the contact sound of the form's attack
    (scratch for Glabro and Crinos, bite for Hispo and Lupus). A sound is
    rolled when the channel starts, and again a short random gap after the
    playing sound has finished. Each sound plays on the player's own emitter
    (the engine sends it to nearby players) and the server is told so the
    zombies nearby hear it too. When the channel ends the server is asked to
    devour ("Devour"); the server does everything else and answers "Devoured".
    Not tested in game.
]]

require "TimedActions/ISBaseTimedAction"
require "WTAGarouSavage"
require "WTAGarouDevour"
require "WTAGarouAudio"

local S = WTAGarou.Savage
local V = WTAGarou.Devour
WTAGarou.DevourClient = WTAGarou.DevourClient or {}
local DC = WTAGarou.DevourClient

local function nowMs()
    if getTimestampMs then return getTimestampMs() end
    return os.time() * 1000
end

local warned = {}
local function warnOnce(key, text)
    if warned[key] then return end
    warned[key] = true
    print("[WTAGarou][Devour] " .. text)
end

-- ---------------------------------------------------------------------------
-- Sounds
-- ---------------------------------------------------------------------------
local function emitterOf(player)
    local em
    pcall(function() em = player:getEmitter() end)
    return em
end

-- Plays one rolled sound on the player's emitter. Returns the handle (or
-- true when the engine gives none) and the emitter, or nil when the sound is unknown here.
function DC.playSound(player, entry)
    if not entry then return nil end
    local em = emitterOf(player)
    if not em then return nil end
    if entry.kind == "contact" then
        -- Native bank event: normal sound-effect volume, no gain scaling (as the Crinos attack plays it).
        local known = false
        pcall(function() known = GameSounds and GameSounds.isKnownSound and GameSounds.isKnownSound(entry.name) end)
        if not known then warnOnce(entry.name, "sound " .. entry.name .. " is unknown in this installation; skipped"); return nil end
        local handle
        local ok = pcall(function() handle = em:playSound(entry.name) end)
        if not ok then return nil end
        return handle or true, em
    end
    -- Growl: a mod OGG cue, scaled by the Sound Effects slider inside Audio.play.
    local handle, emitter = WTAGarou.Audio.play(player, entry.name, em, V.GROWL_GAIN)
    if handle == nil then return nil end
    return handle, emitter or em
end

local function stillPlaying(em, handle, name)
    local playing
    local ok = pcall(function()
        if type(handle) == "number" or type(handle) == "userdata" then playing = em:isPlaying(handle) end
    end)
    if ok and playing ~= nil then return playing == true end
    ok = pcall(function() playing = em:isPlaying(name) end)
    if ok and playing ~= nil then return playing == true end
    return nil
end

-- ---------------------------------------------------------------------------
-- Timed action
-- ---------------------------------------------------------------------------
WTAGarouDevourAction = ISBaseTimedAction:derive("WTAGarouDevourAction")

function WTAGarouDevourAction:isValid()
    return self.body ~= nil and self.body:getSquare() ~= nil
end

function WTAGarouDevourAction:waitToStart()
    pcall(function() self.character:faceThisObject(self.body) end)
    local ok, turning = pcall(function() return self.character:shouldBeTurning() end)
    return ok and turning
end

-- One step of the sound rhythm: nothing while a sound plays; when it has
-- finished, wait a random gap, then roll the next one.
function WTAGarouDevourAction:rollSounds()
    local t = nowMs()
    local s = self.snd
    if s.playing then
        local still = stillPlaying(s.em, s.handle, s.name)
        if still == nil then still = (t - s.startedAt) < V.FALLBACK_SOUND_SECONDS * 1000 end
        if still then return end
        s.playing = false
        s.gapUntil = t + V.nextGap() * 1000
    end
    if t < (s.gapUntil or 0) then return end
    local form = (WTAGarou.GetData(self.character) or {}).form
    local entry = V.rollSound(form)
    if not entry then s.gapUntil = t + 1000; return end
    local handle, em = DC.playSound(self.character, entry)
    if not handle then s.gapUntil = t + 1000; return end   -- unknown sound: try again later
    s.playing, s.handle, s.em, s.name, s.startedAt = true, handle, em, entry.name, t
    self.rolled = (self.rolled or 0) + 1
    S.ToServer(self.character, "DevourNoise", { sound = entry.name })
end

function WTAGarouDevourAction:update()
    pcall(function() self.character:faceThisObject(self.body) end)
    pcall(function() self.character:setMetabolicTarget(Metabolics.HeavyWork) end)
    self:rollSounds()
end

function WTAGarouDevourAction:start()
    local node = (S.feedNodeFor and S.feedNodeFor(self.character)) or "Loot"
    pcall(function() self:setActionAnim(node) end)
    pcall(function() self.character:SetVariable("LootPosition", "Low") end)
    pcall(function() self:setOverrideHandModels(nil, nil) end)
    self.snd = { gapUntil = nowMs() }
end

function WTAGarouDevourAction:stop()
    -- A cancelled meal cuts the sound that is playing (stopSound is the engine's networked stop).
    local s = self.snd
    if s and s.playing and s.em and s.handle and s.handle ~= true then
        pcall(function() s.em:stopSound(s.handle) end)
    end
    ISBaseTimedAction.stop(self)
end

function WTAGarouDevourAction:perform()
    print(string.format("[WTAGarou][Devour] channel finished (%d sound(s) rolled); asking the server at %.1f,%.1f",
        self.rolled or 0, self.bx or 0, self.by or 0))
    S.ToServer(self.character, "Devour", { x = self.bx, y = self.by, z = self.bz })
    ISBaseTimedAction.perform(self)
end

-- The channel is as long as butchering this corpse: a savage uses its variant's time.
function DC.secondsFor(body)
    local variant = S.Client and S.Client.savageVariant and S.Client.savageVariant(body) or nil
    local def = variant and S.BUTCHER[variant] or nil
    return V.channelSeconds(def and def.seconds or nil)
end

function WTAGarouDevourAction:new(character, body)
    local o = ISBaseTimedAction.new(self, character)
    o.body = body
    o.bx, o.by, o.bz = body:getX(), body:getY(), body:getZ()
    o.stopOnWalk, o.stopOnRun = true, true
    o.maxTime = DC.secondsFor(body) * 20        -- the same pace as the butcher action
    return o
end

-- ---------------------------------------------------------------------------
-- Context menu
-- ---------------------------------------------------------------------------
local function addTip(option, text)
    pcall(function()
        local tip = ISWorldObjectContextMenu.addToolTip()
        tip.description = text
        option.toolTip = tip
    end)
end

-- Corpses of NPC-marked zombies (slayers, Bandits), told by the server: a client
-- cannot read a corpse's mod data in multiplayer.
DC.npcCorpses = DC.npcCorpses or {}
local NPC_TILES = 1.0
function DC.onNpcCorpse(args)
    if not args or not args.x or not args.y then return end
    DC.npcCorpses[#DC.npcCorpses + 1] = { x = args.x, y = args.y, z = args.z or 0 }
    if #DC.npcCorpses > 300 then table.remove(DC.npcCorpses, 1) end
end

local function npcCorpseNear(x, y, z)
    for i = #DC.npcCorpses, 1, -1 do
        local c = DC.npcCorpses[i]
        if math.floor(c.z or 0) == math.floor(z or 0) and math.sqrt((c.x - x) ^ 2 + (c.y - y) ^ 2) <= NPC_TILES then return true end
    end
    return false
end

-- The client's best guess whether devouring this body infects (same rule as the
-- server's V.infects). The server decides in the end.
function DC.predictInfects(body)
    local info = {}
    pcall(function() info.zombie = body:isZombie() == true end)
    pcall(function() info.pending = (tonumber(body:getReanimateTime()) or 0) > 0 end)
    local md
    pcall(function() md = body:getModData() end)
    info.npcMark = V.hasNpcMark(md)
    local ok, x, y, z = pcall(function() return body:getX(), body:getY(), body:getZ() end)
    if ok and not info.npcMark and npcCorpseNear(x, y, z) then info.npcMark = true end
    pcall(function() info.savage = (md and md.wtaSavage == true) or (S.Client and S.Client.savageVariant and S.Client.savageVariant(body)) ~= nil end)
    pcall(function()
        info.transmissionOff = SandboxVars and SandboxVars.ZombieLore and tonumber(SandboxVars.ZombieLore.Transmission) == 4
    end)
    return V.infects(info)
end

-- Temporary diagnostic (December 20): the menu said "stomach full" after the
-- Well Fed moodle was gone. One line per 5 s with the numbers behind the check;
-- switch off (DC.DIAG = false) once solved.
DC.DIAG = false
function DC.diagFull(player)
    if not DC.DIAG then return end
    local now = (getTimestampMs and getTimestampMs()) or 0
    if DC.diagAt and now - DC.diagAt < 5000 then return end
    DC.diagAt = now
    local timer, hunger = "?", "?"
    pcall(function() timer = tostring(player:getBodyDamage():getHealthFromFoodTimer()) end)
    pcall(function()
        local stats = player:getStats()
        if CharacterStat and CharacterStat.HUNGER and stats.get then hunger = tostring(stats:get(CharacterStat.HUNGER))
        elseif stats.getHunger then hunger = tostring(stats:getHunger()) end
    end)
    print(string.format("[WTAGarou][Devour] menu says full: Well Fed moodle level %s, health-from-food timer %s, hunger %s",
        tostring(V.stomachLevel and V.stomachLevel(player) or "?"), timer, hunger))
end

function DC.fillMenu(playerNum, context, worldObjects, test)
    local player = getSpecificPlayer(playerNum)
    if not player then return end
    local state = V.stateOf(player)
    -- Hidden unless the character could devour at all; only a full stomach greys it out.
    local full = state.full
    if full then DC.diagFull(player) end
    state.full = false
    if not V.check(state) then return end
    local bodies = (S.Client and S.Client.menuBodies and S.Client.menuBodies(worldObjects)) or {}
    local body
    for _, o in ipairs(bodies) do
        local gone = false
        pcall(function() local md = o:getModData(); gone = md and md.wtaButchered == true end)
        if not gone then body = o; break end
    end
    if not body then return end
    if test then return true end
    local function go()
        local s2 = V.stateOf(player)
        if not V.check(s2) then return end
        local sq = body:getSquare()
        if sq and luautils.walkAdj(player, sq) then
            ISTimedActionQueue.add(WTAGarouDevourAction:new(player, body))
        end
    end
    local opt = context:addOption("Devour Corpse", worldObjects, go)
    if full then
        opt.notAvailable = true
        addTip(opt, "Your stomach is full. Wait until the Well Fed moodle is gone.")
    else
        local effect = (WTAGarou.IsCursed and WTAGarou.IsCursed(player))
            and "Your Crinos Rage cost is one 90-second step lower for a while."
            or "Your pull toward the Baseline Rage is doubled for a while."
        local infected = DC.predictInfects(body)
        local tip = "Devour the corpse. No items. Your stomach fills. " .. effect
        if infected then
            tip = tip .. " You can smell the sickness on this corpse: devouring it infects you with the Knox virus."
            -- A werewolf smells the infection. The vanilla menu draws an option with
            -- badColor in the game's "bad" highlight colour (red by default;
            -- ISContextMenu.lua).
            opt.badColor = true
        else
            tip = tip .. " A zombie corpse, or a body that died infected and has not risen yet, would infect you with the Knox virus; this one does not."
        end
        addTip(opt, tip)
    end
end

if Events and Events.OnFillWorldObjectContextMenu then
    Events.OnFillWorldObjectContextMenu.Add(DC.fillMenu)
end

-- ---------------------------------------------------------------------------
-- The server's answer
-- ---------------------------------------------------------------------------
local function localPlayerNamed(name)
    local first
    for i = 0, (getNumActivePlayers and getNumActivePlayers() or 1) - 1 do
        local p = getSpecificPlayer(i)
        if p then
            first = first or p
            local ok, n = pcall(function() return p:getUsername() end)
            if ok and n == name then return p end
        end
    end
    return first
end

function DC.onDevoured(args)
    args = args or {}
    local player = localPlayerNamed(args.user)
    if not player then return end
    -- The owner's own copy of the stomach: harmless when the server's already arrived.
    pcall(function() player:getBodyDamage():setHealthFromFoodTimer(V.FULL_STOMACH) end)
    pcall(function()
        local stats = player:getStats()
        if CharacterStat and CharacterStat.HUNGER and stats.set then stats:set(CharacterStat.HUNGER, 0) end
    end)
    local mins = math.floor((tonumber(args.seconds) or 0) / 60 + 0.5)
    local text = args.cursed and string.format("Devoured. Berserker Rage cost eased for about %d min.", mins)
        or string.format("Devoured. Baseline pull doubled for about %d min.", mins)
    if args.knox then text = text .. " The corpse was infected." end
    -- December 20: a line in the Rage panel log, no halo text over the head.
    if WTAGarou.PanelLog then pcall(WTAGarou.PanelLog, player, text) end
    print("[WTAGarou][Devour] " .. text)
end

return DC
